class_name NetSession
extends Node
## Online co-op connection (리슨 서버). The host's game runs everything;
## friends (up to 3) send their input and get the host's world back.
##
## Lives at [code]/root/NetSession[/code] on every machine, outside the game
## scene, so the connection survives a scene reload (travel to the next
## region, restart). RPCs reach the same node path on the other side.
##
## Two ways in, same game above them (only Godot's [MultiplayerAPI]):
## - Steam ([SteamLink]): a friends-only lobby, invites from the Steam
##   overlay or the friends list, Steam's relay network. No address typing.
## - IP: ENet over UDP (LAN, port forwarding or a virtual LAN), port
##   [constant PORT]. Always there, also without Steam.
##
## People can come in while a run is under way, and someone who drops out
## (or quits and starts the game again) gets their own survivor back: the
## host knows them by [method player_key], and a bot minds the seat meanwhile.
## A friend whose connection breaks tries again on its own a few times.
##
## [codeblock]
## var net := NetSession.ensure(get_tree())
## net.host()                       # host: open the room (IP)
## net.host_steam()                 # host: open a Steam lobby, then invite
## net.join("192.168.0.12:24680")   # friend: connect by IP
## net.join_steam(lobby_id)         # friend: join a Steam lobby
## [/codeblock]
## Design: design/gdd/online-coop.md.

## Lobby list changed (someone joined or left).
signal lobby_changed
## Friend side: connected to the host.
signal joined
## Friend side: could not connect, or the host went away. [param why] is shown.
signal failed(why: String)
## Host side: a friend's connection dropped mid-run.
signal friend_left(peer_id: int, seat: int, who: String)
## Host side: someone came in while the run is under way (new or back).
signal friend_joined_midrun(peer_id: int, seat: int, back: bool)
## A Steam invite was accepted (see [SteamLink.invite_accepted]).
signal invite_accepted(lobby_id: int)

const PORT := 24680
const MAX_FRIENDS := 3
## Times a friend tries to get back in after the connection broke.
const RETRIES := 4
## Seconds without a word before a connection counts as dropped (ENet).
const TIMEOUT_MS := 6000
## Seconds a Steam join may take before giving up.
const STEAM_JOIN_SECONDS := 20.0
const KEY_PATH := "user://player_key.txt"
## Snapshot and input channel (unreliable); channel 0 carries reliable messages.
const FAST := 1

enum Role { OFF, HOST, CLIENT }

var role := Role.OFF
## Host: peer id → {"seat", "name", "job", "xp", "blueprints"}. Friends get
## the same list (as [member seats]).
var friends: Dictionary = {}
## Lobby list as everyone sees it: Array of {"seat", "name", "job", "level"}.
var seats: Array = []
## Friend side: my seat (1..3), -1 before the host assigns one.
var my_seat := -1
## Friend side: what the host told us to start (seed, region, team...).
## The game reads it in _ready and plays as a mirror of the host.
var start_cfg: Dictionary = {}
## Host side: config for the next scene load (travel, restart), read once.
var relaunch_cfg: Dictionary = {}
## The game in the current scene ([Game]) that receives messages.
var game: Node = null
## What this player brings to the lobby: name, job, xp, blueprints.
var me: Dictionary = {}
## Last address typed to join (shown again next time).
var last_address := "127.0.0.1"
## How this game got in last time, for reconnecting: {} or
## {"kind": "ip", "address": ...} / {"kind": "steam", "lobby": id}.
var last_route: Dictionary = {}
## "ip" or "steam" while a room is open.
var transport := ""
## Host: key → seat of people who dropped out of the run under way.
var away: Dictionary = {}
## Friend: reconnect tries since the connection broke (0 = connected).
var retries := 0
## Steam (lobbies, invites, relay); [method SteamLink.is_ready] tells if usable.
var steam: SteamLink
var _peer: MultiplayerPeer
var _steam_wait := 0.0
static var _the: NetSession


## The session node, creating it under the root the first time (deferred
## when the root is still busy, e.g. from the first scene's _ready; it is
## usable at once all the same).
static func ensure(tree: SceneTree) -> NetSession:
	if is_instance_valid(_the):
		return _the
	var n := tree.root.get_node_or_null("NetSession") as NetSession
	if n == null:
		n = NetSession.new()
		n.name = "NetSession"
		n.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(n)
	_the = n
	return n


## The session if one is open (hosting or joined), else null.
static func active(tree: SceneTree) -> NetSession:
	var n := ensure(tree)
	return n if n.role != Role.OFF else null


func _init() -> void:
	# Steam starts with the session (before it is in the tree), so the first
	# screen already knows whether invites work.
	steam = SteamLink.new()
	steam.name = "SteamLink"
	add_child(steam)
	steam.start()


func _ready() -> void:
	steam.invite_accepted.connect(func(id: int) -> void: invite_accepted.emit(id))
	steam.lobby_entered.connect(_on_steam_lobby)
	steam.failed.connect(func(why: String) -> void:
		if role != Role.OFF and transport == "steam":
			close()
			failed.emit(why))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void:
		var how := transport
		close()
		failed.emit("방장에게 닿지 못했다 (방이 닫혔거나 스팀 연결 문제)" if how == "steam"
			else "연결하지 못했다. 주소와 방장 컴퓨터의 방화벽(UDP %d)을 확인해라" % PORT))
	multiplayer.server_disconnected.connect(func() -> void:
		close()
		failed.emit("방장과 연결이 끊겼다"))


func _process(delta: float) -> void:
	if _steam_wait > 0.0:
		_steam_wait -= delta
		if _steam_wait <= 0.0 and is_client() and _peer == null:
			close()
			failed.emit("스팀 방에 들어가지 못했다 (시간 초과)")


## True when Steam lobbies and invites can be used on this computer.
func steam_ready() -> bool:
	return steam != null and steam.is_ready()


## Who this player is to hosts, the same every time this computer joins
## (the Steam ID with Steam, else a random id saved in user://), so a host
## can give back their survivor after they drop out. [param extra] (e.g. the
## character id) keeps two characters on one computer apart.
func player_key(extra: String = "") -> String:
	if steam and steam.my_id != 0:
		return "steam:%d:%s" % [steam.my_id, extra]
	var token := ""
	if FileAccess.file_exists(KEY_PATH):
		token = FileAccess.get_file_as_string(KEY_PATH).strip_edges()
	if token == "":
		token = "%x%x" % [randi(), Time.get_ticks_usec()]
		var f := FileAccess.open(KEY_PATH, FileAccess.WRITE)
		if f:
			f.store_string(token)
	return "pc:%s:%s" % [token, extra]


## True for the host.
func is_host() -> bool:
	return role == Role.HOST


## True for a friend.
func is_client() -> bool:
	return role == Role.CLIENT


## Opens a room on [param port] (IP). Returns "" or an error text.
func host(port: int = PORT) -> String:
	close()
	var e := ENetMultiplayerPeer.new()
	# One spare slot: someone coming back may arrive before their old
	# connection has timed out.
	var err := e.create_server(port, MAX_FRIENDS + 1)
	if err != OK:
		return "방을 열지 못했다 (포트 %d 사용 중?)" % port
	_peer = e
	multiplayer.multiplayer_peer = _peer
	role = Role.HOST
	transport = "ip"
	friends.clear()
	away.clear()
	_refresh_seats()
	return ""


## Opens a room over Steam: a friends-only lobby friends are invited to
## ([method invite]). Returns "" or an error text.
func host_steam() -> String:
	close()
	if not steam_ready():
		return steam.status if steam and steam.status != "" else "스팀을 쓸 수 없다"
	var p := steam.new_peer()
	var err: int = p.call("create_host", 0) if p else ERR_UNAVAILABLE
	if err != OK:
		return "스팀 방을 열지 못했다 (코드 %d)" % err
	_peer = p
	multiplayer.multiplayer_peer = _peer
	role = Role.HOST
	transport = "steam"
	friends.clear()
	away.clear()
	steam.make_lobby()
	_refresh_seats()
	return ""


## Opens the Steam overlay's friend list to invite people into this room.
## False when this room is not a Steam one (tell friends the address).
func invite() -> bool:
	return transport == "steam" and steam.invite()


## Connects to "ip[:port]". Returns "" or an error text; [signal joined] or
## [signal failed] follows.
func join(address: String) -> String:
	close()
	last_address = address
	last_route = {"kind": "ip", "address": address}
	var a := NetCodec.parse_address(address, PORT)
	var e := ENetMultiplayerPeer.new()
	var err := e.create_client(str(a["host"]), int(a["port"]))
	if err != OK:
		return "주소가 잘못됐다"
	_set_timeouts(e.get_peer(1))
	_peer = e
	multiplayer.multiplayer_peer = _peer
	role = Role.CLIENT
	transport = "ip"
	my_seat = -1
	return ""


## Joins Steam lobby [param lobby_id] and connects to its owner over the
## relay. Returns "" or an error text; [signal joined] or [signal failed]
## follows.
func join_steam(lobby_id: int) -> String:
	close()
	if not steam_ready():
		return steam.status if steam and steam.status != "" else "스팀을 쓸 수 없다"
	last_route = {"kind": "steam", "lobby": lobby_id}
	steam.pending_lobby = 0
	role = Role.CLIENT
	transport = "steam"
	my_seat = -1
	_steam_wait = STEAM_JOIN_SECONDS
	steam.enter_lobby(lobby_id)
	return ""


func _on_steam_lobby(_lobby_id: int, owner: int) -> void:
	if not is_client() or transport != "steam" or _peer != null:
		return
	var p := steam.new_peer()
	var err: int = p.call("create_client", owner, 0) if p else ERR_UNAVAILABLE
	if err != OK:
		close()
		failed.emit("방장에게 연결하지 못했다 (코드 %d)" % err)
		return
	_steam_wait = 0.0
	_peer = p
	multiplayer.multiplayer_peer = _peer


## Friend: tries the last way in again (after the connection broke).
## Returns "" or an error text.
func rejoin() -> String:
	match str(last_route.get("kind", "")):
		"ip":
			return join(str(last_route["address"]))
		"steam":
			return join_steam(int(last_route["lobby"]))
	return "다시 들어갈 방이 없다"


## ENet: notice a dead connection in seconds, not half a minute.
func _set_timeouts(p: ENetPacketPeer) -> void:
	if p:
		p.set_timeout(0, TIMEOUT_MS / 2, TIMEOUT_MS)


## Leaves the room (or closes it for everyone).
func close() -> void:
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = null
	if steam:
		steam.leave()
	role = Role.OFF
	transport = ""
	friends.clear()
	away.clear()
	seats.clear()
	my_seat = -1
	start_cfg = {}
	_steam_wait = 0.0


## Testing (--net-drop-at): the connection breaks as if the network went away.
func drop_for_test() -> void:
	close()
	failed.emit("테스트: 연결 끊김")


## True while connected (host with a room open, or friend in a room).
func live() -> bool:
	return _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Addresses friends can type to reach this computer.
func address_text() -> String:
	return NetCodec.address_text(Array(IP.get_local_addresses()), PORT)


## Host: how friends get in, in one line (for the lobby and toasts).
func how_to_join() -> String:
	if transport == "steam":
		return "스팀 친구 초대 (F2) · 친구 목록에서 '게임 참가'로도 들어온다"
	return "친구에게 알려줄 주소: " + address_text()


## Number of people in the room, host included.
func humans() -> int:
	return 1 + friends.size() if is_host() else maxi(seats.size(), 1)


## Host: peer id of the friend in [param seat], or 0.
func peer_of(seat: int) -> int:
	for id in friends:
		if int(friends[id]["seat"]) == seat:
			return int(id)
	return 0


## Host: renumbers friends' seats 1, 2, 3 in joining order (no gaps after
## someone left) and tells each their seat.
func compact_seats() -> void:
	var ids := friends.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return int(friends[a]["seat"]) < int(friends[b]["seat"]))
	for k in ids.size():
		friends[ids[k]]["seat"] = k + 1
		_seat.rpc_id(int(ids[k]), k + 1)
	_refresh_seats()


func _refresh_seats() -> void:
	seats = [{"seat": 0, "name": str(me.get("name", "방장")), "job": str(me.get("job", "")), "level": int(me.get("level", 1))}]
	for id in friends:
		var f: Dictionary = friends[id]
		seats.append({"seat": int(f["seat"]), "name": str(f.get("name", "친구")), "job": str(f.get("job", "")),
			"level": int(f.get("level", 1))})
	seats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["seat"]) < int(b["seat"]))
	lobby_changed.emit()
	if is_host():
		_lobby.rpc(seats)


# --- connection events -------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	# The friend introduces itself with _hello.
	if is_host() and _peer is ENetMultiplayerPeer:
		_set_timeouts((_peer as ENetMultiplayerPeer).get_peer(id))


func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not friends.has(id):
		return
	_drop(id)


## Host: forgets friend [param id]; mid-run their seat is kept for them.
func _drop(id: int) -> void:
	var f: Dictionary = friends[id]
	friends.erase(id)
	var g := _game()
	if g and g.net_running() and str(f.get("key", "")) != "":
		away[str(f["key"])] = int(f["seat"])
	_refresh_seats()
	friend_left.emit(id, int(f["seat"]), str(f.get("name", "친구")))


func _on_connected() -> void:
	_hello.rpc_id(1, me)
	joined.emit()


# --- lobby -------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _hello(info: Dictionary) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	var key := str(info.get("key", ""))
	# Back before their old connection timed out: drop the old one.
	for old in friends.keys():
		if key != "" and str(friends[old].get("key", "")) == key:
			_drop(old)
			if _peer:
				_peer.disconnect_peer(old)
	var g := _game()
	if g and g.net_running():
		var back := key != "" and away.has(key)
		var at: int = g.net_seat_for(key)
		if at < 0:
			_refuse.rpc_id(id, "자리가 없다 (사람 4명이 꽉 찼다)")
			return
		away.erase(key)
		friends[id] = _friend_entry(info, at)
		_seat.rpc_id(id, at)
		_refresh_seats()
		friend_joined_midrun.emit(id, at, back)
		return
	var taken: Array = []
	for k in friends:
		taken.append(int(friends[k]["seat"]))
	var seat := NetCodec.free_seat(taken)
	if seat < 0:
		_refuse.rpc_id(id, "방이 가득 찼다 (최대 4명)")
		return
	friends[id] = _friend_entry(info, seat)
	_seat.rpc_id(id, seat)
	_refresh_seats()


func _friend_entry(info: Dictionary, seat: int) -> Dictionary:
	return {"seat": seat, "name": _friend_name(info), "gender": CharacterProfile.clean_gender(info.get("gender", "")),
		"job": str(info.get("job", "nurse")),
		"xp": int(info.get("xp", 0)), "level": int(info.get("level", 1)), "blueprints": info.get("blueprints", []),
		"key": str(info.get("key", "")).left(96)}


@rpc("authority", "call_remote", "reliable")
func _refuse(why: String) -> void:
	close()
	failed.emit(why)


@rpc("authority", "call_remote", "reliable")
func _seat(seat: int) -> void:
	my_seat = seat


@rpc("authority", "call_remote", "reliable")
func _lobby(list: Array) -> void:
	seats = list
	lobby_changed.emit()


# --- run start / scene changes -----------------------------------------------

## Host: everyone starts (or moves on to) the run described by [param cfg].
func send_start(cfg: Dictionary) -> void:
	_start.rpc(cfg)


## Host: friend [param peer] (just came in mid-run) loads the run [param cfg].
func send_start_to(peer: int, cfg: Dictionary) -> void:
	_start.rpc_id(peer, cfg)


@rpc("authority", "call_remote", "reliable")
func _start(cfg: Dictionary) -> void:
	start_cfg = cfg
	retries = 0
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


## Friend: my scene is built; send me everything that already exists.
func send_ready() -> void:
	if live():
		_ready_for_world.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _ready_for_world() -> void:
	var g := _game()
	if is_host() and g:
		g.net_send_world(multiplayer.get_remote_sender_id())


# --- host → friends during a run ---------------------------------------------

func _game() -> Game:
	return game as Game if is_instance_valid(game) else null


## Host: a world snapshot to every friend (unreliable, newest wins).
func send_snapshot(snap: Dictionary) -> void:
	if live() and not friends.is_empty():
		_snap.rpc(snap)


@rpc("authority", "call_remote", "unreliable_ordered", FAST)
func _snap(snap: Dictionary) -> void:
	var g := _game()
	if g:
		g.net_apply_snapshot(snap)


## Host: a reliable message [param kind] to every friend, or only to
## [param peer] when it is not 0.
func send_msg(kind: String, args: Array, peer: int = 0) -> void:
	if not live() or friends.is_empty():
		return
	if peer != 0:
		_msg.rpc_id(peer, kind, args)
	else:
		_msg.rpc(kind, args)


@rpc("authority", "call_remote", "reliable")
func _msg(kind: String, args: Array) -> void:
	var g := _game()
	if g:
		g.net_on_msg(kind, args)


# --- friend → host -----------------------------------------------------------

## Friend: this frame's held input (see [method NetCodec.pack_input]).
func send_input(data: PackedFloat32Array) -> void:
	if live():
		_held.rpc_id(1, data)


@rpc("any_peer", "call_remote", "unreliable_ordered", FAST)
func _held(data: PackedFloat32Array) -> void:
	var g := _game()
	var id := multiplayer.get_remote_sender_id()
	if g and friends.has(id):
		g.net_on_input(int(friends[id]["seat"]), data)


## Friend: a one-off action (roll, eat, throw, ping...).
func send_action(action: String, args: Array = []) -> void:
	if live():
		_action.rpc_id(1, action, args)


@rpc("any_peer", "call_remote", "reliable")
func _action(action: String, args: Array) -> void:
	var g := _game()
	var id := multiplayer.get_remote_sender_id()
	if g and friends.has(id):
		g.net_on_action(int(friends[id]["seat"]), action, args)


## A friend's name as they typed it, made safe ([CharacterName]); "친구" if empty.
static func _friend_name(info: Dictionary) -> String:
	var n := CharacterName.clean(str(info.get("name", "")), 12)
	return n if n != "" else "친구"
