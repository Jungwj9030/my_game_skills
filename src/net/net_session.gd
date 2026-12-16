class_name NetSession
extends Node
## Online co-op connection (리슨 서버). The host's game runs everything;
## friends (up to 3) send their input and get the host's world back.
##
## Lives at [code]/root/NetSession[/code] on every machine, outside the game
## scene, so the connection survives a scene reload (travel to the next
## region, restart). RPCs reach the same node path on the other side.
##
## Transport: ENet over UDP (direct IP / LAN, port [constant PORT]). A Steam
## lobby/relay transport can replace [method host] and [method join] later
## (e.g. SteamMultiplayerPeer); everything above them only uses Godot's
## [MultiplayerAPI].
##
## [codeblock]
## var net := NetSession.ensure(get_tree())
## net.host()                       # host: open the room
## net.join("192.168.0.12:24680")   # friend: connect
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

const PORT := 24680
const MAX_FRIENDS := 3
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
var _peer: ENetMultiplayerPeer


## The session node, creating it under the root the first time.
static func ensure(tree: SceneTree) -> NetSession:
	var n := tree.root.get_node_or_null("NetSession")
	if n == null:
		n = NetSession.new()
		n.name = "NetSession"
		n.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child(n)
	return n as NetSession


## The session if one is open (hosting or joined), else null.
static func active(tree: SceneTree) -> NetSession:
	var n := tree.root.get_node_or_null("NetSession") as NetSession
	if n and n.role != Role.OFF:
		return n
	return null


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void:
		close()
		failed.emit("연결하지 못했다. 주소와 방장 컴퓨터의 방화벽(UDP %d)을 확인해라" % PORT))
	multiplayer.server_disconnected.connect(func() -> void:
		close()
		failed.emit("방장과 연결이 끊겼다"))


## True for the host.
func is_host() -> bool:
	return role == Role.HOST


## True for a friend.
func is_client() -> bool:
	return role == Role.CLIENT


## Opens a room on [param port]. Returns "" or an error text.
func host(port: int = PORT) -> String:
	close()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, MAX_FRIENDS)
	if err != OK:
		_peer = null
		return "방을 열지 못했다 (포트 %d 사용 중?)" % port
	multiplayer.multiplayer_peer = _peer
	role = Role.HOST
	friends.clear()
	_refresh_seats()
	return ""


## Connects to "ip[:port]". Returns "" or an error text; [signal joined] or
## [signal failed] follows.
func join(address: String) -> String:
	close()
	last_address = address
	var a := NetCodec.parse_address(address, PORT)
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(str(a["host"]), int(a["port"]))
	if err != OK:
		_peer = null
		return "주소가 잘못됐다"
	multiplayer.multiplayer_peer = _peer
	role = Role.CLIENT
	my_seat = -1
	return ""


## Leaves the room (or closes it for everyone).
func close() -> void:
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = null
	role = Role.OFF
	friends.clear()
	seats.clear()
	my_seat = -1
	start_cfg = {}


## Addresses friends can type to reach this computer.
func address_text() -> String:
	return NetCodec.address_text(Array(IP.get_local_addresses()), PORT)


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

func _on_peer_connected(_id: int) -> void:
	pass  # The friend introduces itself with _hello.


func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not friends.has(id):
		return
	var f: Dictionary = friends[id]
	friends.erase(id)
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
	var g := _game()
	if g and g.net_running():
		_refuse.rpc_id(id, "이미 게임이 시작됐다. 다음 판에 들어와라")
		return
	var taken: Array = []
	for k in friends:
		taken.append(int(friends[k]["seat"]))
	var seat := NetCodec.free_seat(taken)
	if seat < 0:
		_refuse.rpc_id(id, "방이 가득 찼다 (최대 4명)")
		return
	friends[id] = {"seat": seat, "name": _friend_name(info), "job": str(info.get("job", "nurse")),
		"xp": int(info.get("xp", 0)), "level": int(info.get("level", 1)), "blueprints": info.get("blueprints", [])}
	_seat.rpc_id(id, seat)
	_refresh_seats()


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


@rpc("authority", "call_remote", "reliable")
func _start(cfg: Dictionary) -> void:
	start_cfg = cfg
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


## Friend: my scene is built; send me everything that already exists.
func send_ready() -> void:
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
	_snap.rpc(snap)


@rpc("authority", "call_remote", "unreliable_ordered", FAST)
func _snap(snap: Dictionary) -> void:
	var g := _game()
	if g:
		g.net_apply_snapshot(snap)


## Host: a reliable message [param kind] to every friend, or only to
## [param peer] when it is not 0.
func send_msg(kind: String, args: Array, peer: int = 0) -> void:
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
	_held.rpc_id(1, data)


@rpc("any_peer", "call_remote", "unreliable_ordered", FAST)
func _held(data: PackedFloat32Array) -> void:
	var g := _game()
	var id := multiplayer.get_remote_sender_id()
	if g and friends.has(id):
		g.net_on_input(int(friends[id]["seat"]), data)


## Friend: a one-off action (roll, eat, throw, ping...).
func send_action(action: String, args: Array = []) -> void:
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
