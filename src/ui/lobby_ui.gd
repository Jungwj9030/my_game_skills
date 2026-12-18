class_name LobbyUi
extends CanvasLayer
## Online co-op screens: on the team screen H opens a room (a Steam lobby
## when Steam is running, else by IP), K opens one by IP and J joins one by
## IP; Steam friends come in from invites. The lobby lists who is in, and the
## host starts with Enter. In a run F2 brings friends in (opens a room around
## a solo run, or the Steam invite list).
## Draws only while [member Game.in_lobby] (or the join box) is up; the rest
## of the start screens are the [Hud]'s.
## Design: design/gdd/online-coop.md.

var game: Game
var _canvas: Control
var _box: LineEdit
var _joining := false
var _status := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_lobby)
	add_child(_canvas)
	_box = LineEdit.new()
	_box.placeholder_text = "예: 192.168.0.12"
	_box.add_theme_font_override("font", game.font)
	_box.add_theme_font_size_override("font_size", 22)
	_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.visible = false
	_box.text_submitted.connect(func(t: String) -> void: _join(t))
	add_child(_box)


func _process(_delta: float) -> void:
	if game == null:
		return
	var vs := _canvas.get_viewport_rect().size
	_box.size = Vector2(380, 44)
	_box.position = Vector2(vs.x * 0.5 - 190, vs.y * 0.42)
	_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if game == null or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := (event as InputEventKey).physical_keycode
	if k == KEY_F2 and not game.in_menu() and not game.settings_open:
		get_viewport().set_input_as_handled()
		game.invite_friends()
		return
	if game.choosing_team and not game.codex_open:
		if k == KEY_H:
			get_viewport().set_input_as_handled()
			game.open_room(NetSession.ensure(get_tree()).steam_ready())
		elif k == KEY_K:
			get_viewport().set_input_as_handled()
			game.open_room(false)
		elif k == KEY_J:
			get_viewport().set_input_as_handled()
			_open_join_box()
		return
	if _joining:
		if k == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close_join_box()
			game.in_lobby = false
			game.choosing_team = true
		return
	if not game.in_lobby:
		return
	get_viewport().set_input_as_handled()
	if k == KEY_ESCAPE:
		game.leave_room()
		return
	if (k == KEY_F2 or k == KEY_I) and game.net and not game.net.invite() and game.net.is_host():
		game.toast(game.net.how_to_join())
	if game.net == null or not game.net.is_host():
		return
	if k >= KEY_1 and k <= KEY_4:
		game.lobby_team = k - KEY_1 + 1
		game.sfx.play_ui("click")
	elif k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
		game.start_online()


func _open_join_box() -> void:
	_joining = true
	_status = ""
	game.choosing_team = false
	game.in_lobby = true
	_box.text = NetSession.ensure(get_tree()).last_address
	_box.visible = true
	_box.grab_focus()
	_box.caret_column = _box.text.length()


func _close_join_box() -> void:
	_joining = false
	_box.visible = false
	_box.release_focus()


func _join(text: String) -> void:
	_close_join_box()
	game.in_lobby = false
	game.join_room(text if text.strip_edges() != "" else "127.0.0.1")


func _text(pos: Vector2, s: String, size: int, col: Color = Color.WHITE, width: float = -1,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_canvas.draw_string_outline(game.font, pos, s, align, width, size, 5, Color(0, 0, 0, 0.8))
	_canvas.draw_string(game.font, pos, s, align, width, size, col)


func _draw_lobby() -> void:
	if game == null or game.font == null:
		return
	var vs := _canvas.get_viewport_rect().size
	var session := NetSession.ensure(get_tree())
	if game.choosing_team and not game.codex_open:
		# Hint under the team cards.
		var hint := "온라인:  H 스팀 방 만들기 (친구 초대)  ·  K IP로 방 만들기  ·  J IP로 들어가기" if session.steam_ready() \
			else "온라인:  H 방 만들기  ·  J 친구 방에 들어가기 (IP)"
		_text(Vector2(0, vs.y - 34), hint, 18, Color("8fe0ff"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		if not session.steam_ready():
			_text(Vector2(0, vs.y - 12), session.steam.status, 13,
				Color(1, 1, 1, 0.45), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if not game.in_lobby:
		if not game.in_menu() and not game.ended and game.net and game.net.is_host():
			_text(Vector2(0, vs.y - 12), "F2 친구 부르기 · 사람 %d명" % game.net.humans(), 14, Color(0.56, 0.88, 1.0, 0.55),
				vs.x - 16, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.03, 0.05, 0.9))
	if _joining:
		_text(Vector2(0, vs.y * 0.28), "친구 방에 들어가기", 34, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(0, vs.y * 0.28 + 40), "방장 화면에 보이는 주소를 입력하고 Enter. 같은 와이파이가 아니면 방장이 공유기에서 UDP %d 포트를 열어야 한다." % NetSession.PORT,
			15, Color(1, 1, 1, 0.75), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(0, vs.y * 0.42 + 90), "Esc 돌아가기", 16, Color(1, 1, 1, 0.6), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var net := game.net
	if net == null:
		return
	var host := net.is_host()
	_text(Vector2(0, vs.y * 0.14), "온라인 방" if host else "친구 방", 34, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	if host and net.transport == "steam":
		_text(Vector2(0, vs.y * 0.14 + 40), "F2 또는 I: 스팀 친구 초대", 22, Color("f2d14b"), vs.x,
			HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(0, vs.y * 0.14 + 68), "주소도 포트도 필요 없다. 친구는 초대를 수락하거나 친구 목록에서 '게임 참가'를 누르면 된다 · 시작한 뒤에도 들어올 수 있다",
			14, Color(1, 1, 1, 0.65), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	elif host:
		_text(Vector2(0, vs.y * 0.14 + 40), "친구에게 알려줄 주소: " + net.address_text(), 20, Color("f2d14b"), vs.x,
			HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(0, vs.y * 0.14 + 68), "같은 집·와이파이면 그대로, 다른 곳이면 공유기에서 UDP %d 포트를 열거나 Tailscale·ZeroTier 같은 가상 랜을 써라" % NetSession.PORT,
			14, Color(1, 1, 1, 0.65), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	elif net.seats.is_empty():
		var where := "스팀 방" if net.transport == "steam" else net.last_address
		_text(Vector2(0, vs.y * 0.14 + 40), "%s에 연결하는 중…" % where, 20, Color("8fe0ff"), vs.x,
			HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_text(Vector2(0, vs.y * 0.14 + 40), "들어왔다! 방장이 시작하기를 기다리는 중…", 20, Color("9fe08a"), vs.x,
			HORIZONTAL_ALIGNMENT_CENTER)
	var team := NetCodec.team_size(game.lobby_team, net.humans()) if host else maxi(net.seats.size(), 1)
	var w := 250.0
	var x0 := vs.x * 0.5 - (w * 4 + 16 * 3) * 0.5
	var y0 := vs.y * 0.14 + 100
	var defs := game.balance.dict("professions")
	for k in 4:
		var r := Rect2(x0 + k * (w + 16), y0, w, 130)
		var who: Dictionary = {}
		for sd in net.seats:
			if int(sd["seat"]) == k:
				who = sd
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(2)
		var col: Color = Game.VEST_COLORS[k]
		if not who.is_empty():
			sb.bg_color = Color(0.13, 0.15, 0.19, 0.97)
			sb.border_color = col
		else:
			sb.bg_color = Color(0.08, 0.09, 0.11, 0.9)
			sb.border_color = Color(1, 1, 1, 0.08)
		_canvas.draw_style_box(sb, r)
		_canvas.draw_rect(Rect2(r.position + Vector2(14, 16), Vector2(18, 18)), col)
		var mine := (host and k == 0) or (not host and k == net.my_seat)
		if not who.is_empty():
			_text(r.position + Vector2(42, 32), str(who.get("name", "")) + (" (나)" if mine else ""), 20, col.lightened(0.4))
			var job := Profession.from_defs(defs, str(who.get("job", ""))).display_name()
			_text(r.position + Vector2(16, 66), "%s · Lv%d" % [job, int(who.get("level", 1))], 16, Color(1, 1, 1, 0.85))
			_text(r.position + Vector2(16, 96), "방장" if k == 0 else "친구", 14, Color(1, 1, 1, 0.55))
		elif k < team:
			_text(r.position + Vector2(42, 32), "동료 봇", 20, Color(1, 1, 1, 0.55))
			_text(r.position + Vector2(16, 66), "친구가 들어오면 바뀐다", 14, Color(1, 1, 1, 0.45))
		else:
			_text(r.position + Vector2(42, 32), "빈자리", 20, Color(1, 1, 1, 0.3))
	var y := y0 + 170
	if host:
		var sc := TeamScaling.from_defs(game.balance.dict("team_scaling"), team)
		var extra := game.balance.dict("team_scaling.per_extra_person")
		var people := net.humans()
		var zm := sc.zombie_mul * (1.0 + float(extra.get("zombies", 0.0)) * (people - 1))
		_text(Vector2(0, y), "사람 %d명 + 봇 %d명 · 좀비 수 ×%.2f" % [people, team - people, zm], 18, Color(1, 0.8, 0.75), vs.x,
			HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(0, y + 34), "1~4 인원(빈자리는 봇)  ·  Enter 시작  ·  Esc 방 닫기", 18, Color(1, 1, 1, 0.85), vs.x,
			HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_text(Vector2(0, y + 34), "Esc 나가기", 18, Color(1, 1, 1, 0.7), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
