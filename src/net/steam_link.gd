class_name SteamLink
extends Node
## Steam side of online co-op: friends-only lobby, invites through the Steam
## overlay, "게임 참가" from the friends list, and Steam's relay network
## (no IP addresses, no port forwarding).
##
## Uses the GodotSteam GDExtension (addons/godotsteam) only through
## [method Engine.get_singleton] and [method ClassDB.instantiate], so the game
## still runs, with only the IP way, when the addon or the Steam client is
## missing: [method is_ready] is then false and [member status] says why.
##
## The app ID is the project setting [code]steam/initialization/app_id[/code]
## (480, Valve's test app "Spacewar", until the game has its own).
## Design: design/gdd/online-coop.md.

## A lobby the host made is ready to invite into.
signal lobby_ready(lobby_id: int)
## Friend: entered a lobby owned by [param owner] (connect to them next).
signal lobby_entered(lobby_id: int, owner: int)
## The player accepted an invite (overlay, friends list, or the game was
## started with +connect_lobby).
signal invite_accepted(lobby_id: int)
## Making or entering a lobby failed.
signal failed(why: String)

## Steamworks values (see the SDK's ELobbyType, EResult, EChatRoomEnterResponse).
const LOBBY_FRIENDS_ONLY := 1
const RESULT_OK := 1
const ENTER_OK := 1
const MAX_MEMBERS := 4
## Lobby data key that marks our lobbies.
const TAG_KEY := "game"
const TAG := "namjjogeuro"

## Why Steam is not in use ("" when it is).
var status := "스팀 꺼짐"
## The lobby this game is in, 0 for none.
var lobby_id := 0
## This player's Steam ID, 0 without Steam.
var my_id := 0
## Lobby id from +connect_lobby or an invite, not yet acted on.
var pending_lobby := 0
var _steam: Object = null
var _started := false


## Starts Steam once (safe to call again). False when it is not available.
func start() -> bool:
	if _started:
		return is_ready()
	_started = true
	if not Engine.has_singleton("Steam"):
		status = "스팀 애드온이 아직 없어 IP로만 연결된다"
		return false
	var steam := Engine.get_singleton("Steam")
	var ok := false
	if steam.has_method("get_steam_init_result"):
		# The project setting initialize_on_startup may have started it already.
		var r: Variant = steam.call("get_steam_init_result")
		ok = r is Dictionary and int((r as Dictionary).get("status", -1)) == 0 and int(steam.call("getSteamID")) != 0
	if not ok:
		var app := int(ProjectSettings.get_setting("steam/initialization/app_id", 480))
		var res: Variant = steam.call("steamInitEx", app, false)
		ok = res is Dictionary and int((res as Dictionary).get("status", 1)) == 0
	if not ok:
		status = "스팀이 꺼져 있다 · 스팀을 켜고 게임을 다시 시작하면 초대로 들어올 수 있다"
		return false
	_steam = steam
	my_id = int(steam.call("getSteamID"))
	status = ""
	steam.connect("lobby_created", _on_lobby_created)
	steam.connect("lobby_joined", _on_lobby_joined)
	steam.connect("join_requested", func(lobby: int, _friend: int) -> void: _accept(lobby))
	steam.connect("join_game_requested", func(_user: int, connect: String) -> void:
		var id := NetCodec.connect_lobby_arg(connect.split(" "))
		if id != 0:
			_accept(id))
	pending_lobby = NetCodec.connect_lobby_arg(OS.get_cmdline_args())
	return true


## True when Steam is running and the relay peer class exists.
func is_ready() -> bool:
	return _steam != null and ClassDB.class_exists("SteamMultiplayerPeer")


func _process(_delta: float) -> void:
	if _steam:
		_steam.call("run_callbacks")


## The player's Steam name ("" without Steam).
func persona_name() -> String:
	return str(_steam.call("getPersonaName")) if _steam else ""


## A new Steam relay [MultiplayerPeer] (not yet hosting or connected).
func new_peer() -> MultiplayerPeer:
	return ClassDB.instantiate("SteamMultiplayerPeer") as MultiplayerPeer


## Host: makes a friends-only lobby for 4; [signal lobby_ready] follows.
func make_lobby() -> void:
	leave()
	_steam.call("createLobby", LOBBY_FRIENDS_ONLY, MAX_MEMBERS)


## Friend: enters lobby [param id]; [signal lobby_entered] follows.
func enter_lobby(id: int) -> void:
	if lobby_id != id:
		leave()
	_steam.call("joinLobby", id)


## Leaves the current lobby (if any) and clears the "게임 참가" button.
func leave() -> void:
	if _steam == null:
		return
	if lobby_id != 0:
		_steam.call("leaveLobby", lobby_id)
	lobby_id = 0
	_steam.call("clearRichPresence")


## Opens the Steam overlay's invite list for the current lobby. False when
## there is no lobby to invite into.
func invite() -> bool:
	if _steam == null or lobby_id == 0:
		return false
	_steam.call("activateGameOverlayInviteDialog", lobby_id)
	return true


func _on_lobby_created(result: int, id: int) -> void:
	if result != RESULT_OK or id == 0:
		failed.emit("스팀 방을 만들지 못했다 (코드 %d)" % result)
		return
	lobby_id = id
	_steam.call("setLobbyJoinable", id, true)
	_steam.call("setLobbyData", id, TAG_KEY, TAG)
	_steam.call("setRichPresence", "connect", "+connect_lobby %d" % id)
	lobby_ready.emit(id)


func _on_lobby_joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	if response != ENTER_OK:
		failed.emit("스팀 방에 들어가지 못했다 (방이 닫혔거나 꽉 찼다)")
		return
	lobby_id = id
	var owner := int(_steam.call("getLobbyOwner", id))
	if owner == my_id:
		return  # Our own new lobby: the host is already listening.
	_steam.call("setRichPresence", "connect", "+connect_lobby %d" % id)
	lobby_entered.emit(id, owner)


func _accept(id: int) -> void:
	if id == 0:
		return
	pending_lobby = id
	invite_accepted.emit(id)
