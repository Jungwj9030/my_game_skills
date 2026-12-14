class_name Hud
extends CanvasLayer
## On-screen HUD: clock, team status, stash, prompts, message log, pause and
## result screens. Reads game state each frame; the game never calls into the
## HUD except for [method push_message], [method set_paused] and
## [method show_results].

const MESSAGE_SECONDS := 5.0
const MAX_MESSAGES := 5

var game: Game
var _canvas: Control
var _messages: Array[Dictionary] = []
var _paused := false
var _results := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)


## Adds [param msg] to the message log.
func push_message(msg: String) -> void:
	_messages.append({"text": msg, "t": MESSAGE_SECONDS})
	while _messages.size() > MAX_MESSAGES:
		_messages.pop_front()


## Shows or hides the pause overlay.
func set_paused(p: bool) -> void:
	_paused = p


## Shows the result screen.
func show_results(_won: bool) -> void:
	_results = true


func _process(delta: float) -> void:
	for m in _messages:
		m["t"] = float(m["t"]) - delta
	_messages = _messages.filter(func(m: Dictionary) -> bool: return float(m["t"]) > 0.0)
	_canvas.queue_redraw()


func _text(pos: Vector2, s: String, size: int, col: Color = Color.WHITE, width: float = -1,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_canvas.draw_string_outline(game.font, pos, s, align, width, size, 4, Color(0, 0, 0, 0.8))
	_canvas.draw_string(game.font, pos, s, align, width, size, col)


func _bar(r: Rect2, ratio: float, col: Color) -> void:
	_canvas.draw_rect(r, Color(0, 0, 0, 0.55))
	_canvas.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(ratio, 0, 1), r.size.y)), col)


func _draw_hud() -> void:
	if game == null or game.font == null:
		return
	var vs := _canvas.get_viewport_rect().size
	var c := game.cycle
	# Clock.
	var mm := int(c.time_left) / 60
	var ss := int(c.time_left) % 60
	var clock := ""
	var col := Color.WHITE
	if c.phase == DayNightCycle.Phase.NIGHT:
		clock = "%d번째 밤 · 새벽까지 %d:%02d" % [c.night_index, mm, ss]
		col = Color("9db8ff")
	elif c.phase == DayNightCycle.Phase.DAY:
		clock = "%d일차 낮 · 해 지기까지 %d:%02d" % [c.night_index, mm, ss]
		col = Color("ff8a5c") if c.is_dusk() else Color.WHITE
	_canvas.draw_rect(Rect2(vs.x * 0.5 - 220, 8, 440, 40), Color(0, 0, 0, 0.45))
	_text(Vector2(vs.x * 0.5 - 220, 37), clock, 22, col, 440, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(vs.x * 0.5 - 220, 66), "밤 %d / %d" % [mini(c.night_index, c.nights_to_win), c.nights_to_win], 15,
		Color(1, 1, 1, 0.8), 440, HORIZONTAL_ALIGNMENT_CENTER)
	# Team.
	var y := 14.0
	for s in game.survivors:
		_canvas.draw_rect(Rect2(10, y, 230, 54), Color(0, 0, 0, 0.45))
		_canvas.draw_rect(Rect2(10, y, 6, 54), s.vest_color)
		var tag := s.display_name + (" BOT" if s.is_bot else " (나)")
		_text(Vector2(24, y + 19), tag, 16, s.vest_color.lightened(0.3))
		if s.stats.is_downed:
			_text(Vector2(120, y + 19), "쓰러짐", 15, Color("ff6b6b"))
		_bar(Rect2(24, y + 26, 200, 9), s.stats.hp / s.stats.max_hp, Color("d84a4a"))
		_bar(Rect2(24, y + 39, 200, 7), s.stats.hunger / s.stats.max_hunger, Color("e0a040"))
		y += 60
	_text(Vector2(14, y + 14), "빨강 = 체력 · 주황 = 배고픔", 12, Color(1, 1, 1, 0.6))
	# Stash and weapon.
	var st := game.stash
	var stash_line := "음식 %d   약 %d   판자 %d   탄약 %d" % [st.count("food"), st.count("med"), st.count("planks"), st.count("ammo")]
	_canvas.draw_rect(Rect2(10, vs.y - 78, 420, 68), Color(0, 0, 0, 0.45))
	_text(Vector2(22, vs.y - 50), stash_line, 18)
	var weapon := "방망이 [1]" if game.player.weapon == "bat" else "권총 [2]"
	_text(Vector2(22, vs.y - 22), "무기: %s   F 먹기 · H 약 · Q 핑 · Esc 일시정지" % weapon, 14, Color(1, 1, 1, 0.8))
	# Barricades.
	var bx := vs.x - 230
	_canvas.draw_rect(Rect2(bx - 10, 14, 230, 30 + 22 * game.world.barricades.size()), Color(0, 0, 0, 0.45))
	_text(Vector2(bx, 36), "바리케이드", 16)
	var by := 58.0
	for b in game.world.barricades:
		_text(Vector2(bx, by), b.label, 14)
		_bar(Rect2(bx + 80, by - 11, 120, 10), b.state.hp / b.state.max_hp(), Color("c9903c"))
		by += 22
	# Interact prompt.
	var p := game.player
	if not p.stats.is_downed and not game.ended:
		var prompt := p.interact_label()
		if prompt != "":
			_text(Vector2(0, vs.y * 0.5 + 90), prompt, 18, Color("f2d14b"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	elif p.stats.is_downed and not game.ended:
		_text(Vector2(0, vs.y * 0.5 + 90), "쓰러졌다! 동료가 살려주기를 기다려라", 20, Color("ff6b6b"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	# Messages.
	var my := vs.y - 100.0
	for k in range(_messages.size() - 1, -1, -1):
		var m := _messages[k]
		var a := clampf(float(m["t"]), 0.0, 1.0)
		_text(Vector2(vs.x - 620, my), m["text"], 16, Color(1, 1, 1, a), 600, HORIZONTAL_ALIGNMENT_RIGHT)
		my -= 24
	if _paused:
		_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.6))
		_text(Vector2(0, vs.y * 0.4), "일시정지", 40, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		var help := ["WASD 이동 · 마우스 조준 · 왼쪽 클릭 공격", "E 길게: 뒤지기 / 판자 막기 / 동료 살리기",
			"1 방망이 · 2 권총 · F 먹기 · H 약 · Q 핑", "Esc 계속하기"]
		for k in help.size():
			_text(Vector2(0, vs.y * 0.4 + 50 + k * 30), help[k], 18, Color(1, 1, 1, 0.85), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	if _results:
		_draw_results(vs)


func _draw_results(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.7))
	var title := "구조 헬기 도착! 세 번의 밤을 버텼다" if game.won else "전원 쓰러짐… 게임 오버"
	_text(Vector2(0, vs.y * 0.28), title, 36, Color("9dff9d") if game.won else Color("ff6b6b"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var x0 := vs.x * 0.5 - 300
	var y := vs.y * 0.28 + 60
	_text(Vector2(x0, y), "생존자", 18, Color(1, 1, 1, 0.7))
	_text(Vector2(x0 + 220, y), "처치", 18, Color(1, 1, 1, 0.7))
	_text(Vector2(x0 + 340, y), "부활", 18, Color(1, 1, 1, 0.7))
	_text(Vector2(x0 + 460, y), "파밍", 18, Color(1, 1, 1, 0.7))
	for s in game.survivors:
		y += 34
		_text(Vector2(x0, y), s.display_name + (" BOT" if s.is_bot else ""), 20, s.vest_color.lightened(0.3))
		_text(Vector2(x0 + 220, y), str(s.stats.kills), 20)
		_text(Vector2(x0 + 340, y), str(s.stats.revives_given), 20)
		_text(Vector2(x0 + 460, y), str(s.stats.items_found), 20)
	_text(Vector2(0, y + 60), "R 다시 하기", 22, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
