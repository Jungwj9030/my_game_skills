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
var _alert_text := ""
var _alert_t := 0.0
var _card_rects: Array[Rect2] = []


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


## Shows a 재난문자-style banner for a few seconds.
func show_alert(msg: String) -> void:
	_alert_text = msg
	_alert_t = 7.0


## Shows the result screen.
func show_results(_won: bool) -> void:
	_results = true


func _unhandled_input(event: InputEvent) -> void:
	if game == null or not game.choosing_profession:
		return
	var pick := -1
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k >= KEY_1 and k <= KEY_4:
			pick = k - KEY_1
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		for i in _card_rects.size():
			if _card_rects[i].has_point((event as InputEventMouseButton).position):
				pick = i
	if pick >= 0 and pick < Profession.IDS.size():
		get_viewport().set_input_as_handled()
		game.choose_profession(Profession.IDS[pick])


func _process(delta: float) -> void:
	_alert_t = maxf(_alert_t - delta / maxf(Engine.time_scale, 0.001), 0.0)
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
			_text(Vector2(150, y + 19), "쓰러짐", 15, Color("ff6b6b"))
		elif s.profession.id != "":
			_text(Vector2(24, y + 19), s.profession.display_name(), 13, Color(1, 1, 1, 0.7), 200, HORIZONTAL_ALIGNMENT_RIGHT)
		_bar(Rect2(24, y + 26, 200, 9), s.stats.hp / s.stats.max_hp, Color("d84a4a"))
		_bar(Rect2(24, y + 39, 200, 7), s.stats.hunger / s.stats.max_hunger, Color("e0a040"))
		y += 60
	_text(Vector2(14, y + 14), "빨강 = 체력 · 주황 = 배고픔", 12, Color(1, 1, 1, 0.6))
	# Stash and weapon.
	var st := game.stash
	var stash_line := "음식 %d   약 %d   판자 %d   탄약 %d   고철 %d   천 %d" % [st.count("food"), st.count("med"),
		st.count("planks"), st.count("ammo"), st.count("scrap"), st.count("cloth")]
	_canvas.draw_rect(Rect2(10, vs.y - 78, 520, 68), Color(0, 0, 0, 0.45))
	_text(Vector2(22, vs.y - 50), stash_line, 18)
	var lo := game.player.loadout
	var melee := "[1] " + lo.display_name("melee")
	var gun := "[2] " + lo.display_name("gun")
	var wtext := ("▶%s   %s" if game.player.weapon == "melee" else "%s   ▶%s") % [melee, gun]
	_text(Vector2(22, vs.y - 22), "%s   F 먹기 · H 약 · Q 핑 · Esc" % wtext, 14, Color(1, 1, 1, 0.85))
	_draw_goals(Vector2(10, y + 30))
	_draw_workbench(vs)
	_draw_crate_arrow(vs)
	if _alert_t > 0.0:
		_draw_alert(vs)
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
		var ratio := p.interact_ratio()
		if ratio > 0.0:
			_bar(Rect2(vs.x * 0.5 - 90, vs.y * 0.5 + 100, 180, 10), ratio, Color("f2d14b"))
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
			"1 근접 무기 · 2 총 · F 먹기 · H 약 · Q 핑", "작업대 옆에서 Tab(또는 C)으로 고르고 E 길게: 제작", "Esc 계속하기"]
		for k in help.size():
			_text(Vector2(0, vs.y * 0.4 + 50 + k * 30), help[k], 18, Color(1, 1, 1, 0.85), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	if _results:
		_draw_results(vs)
	if game.choosing_profession:
		_draw_profession_select(vs)


func _draw_profession_select(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.78))
	_text(Vector2(0, vs.y * 0.18), "누구로 살아남을까?", 34, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(0, vs.y * 0.18 + 36), "나머지 셋은 동료(봇)가 맡는다. 서로 잘하는 일이 다르니 나눠서 하자.", 16,
		Color(1, 1, 1, 0.75), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_card_rects.clear()
	var n := Profession.IDS.size()
	var w := minf(260.0, (vs.x - 80) / n - 16)
	var h := 230.0
	var x0 := vs.x * 0.5 - (w * n + 16 * (n - 1)) * 0.5
	var y0 := vs.y * 0.18 + 70
	var defs := game.balance.dict("professions")
	var mouse := _canvas.get_local_mouse_position()
	for i in n:
		var p := Profession.from_defs(defs, Profession.IDS[i])
		var r := Rect2(x0 + i * (w + 16), y0, w, h)
		_card_rects.append(r)
		var hover := r.has_point(mouse)
		_canvas.draw_rect(r, Color(0.14, 0.15, 0.18, 0.95) if not hover else Color(0.22, 0.24, 0.3, 0.98))
		_canvas.draw_rect(Rect2(r.position, Vector2(w, 6)), Game.VEST_COLORS[i] if i < Game.VEST_COLORS.size() else Color.WHITE)
		_text(r.position + Vector2(16, 44), "[%d] %s" % [i + 1, p.display_name()], 24, Color("f2d14b"))
		var lines := p.summary().split(", ")
		for k in lines.size():
			_text(r.position + Vector2(16, 82 + k * 26), "· " + lines[k], 15, Color(1, 1, 1, 0.9), w - 24)
	_text(Vector2(0, y0 + h + 44), "숫자 1~4 또는 클릭으로 고르기", 18, Color(1, 1, 1, 0.8), vs.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_workbench(vs: Vector2) -> void:
	var p := game.player
	if game.choosing_profession or p.stats.is_downed or game.ended or p.plane_pos().distance_to(game.world.workbench_pos) > 3.2:
		return
	var book := game.recipes
	var w := 340.0
	var x := vs.x - w - 14
	var y := 160.0
	_canvas.draw_rect(Rect2(x, y, w, 40 + 26 * book.order.size()), Color(0, 0, 0, 0.6))
	_text(Vector2(x + 12, y + 26), "작업대 · Tab/C 고르기 · E 길게 만들기", 15, Color("f2d14b"))
	var cy := y + 52
	for id in book.order:
		var cost := book.cost(id)
		var parts: Array[String] = []
		for item in cost:
			parts.append("%s %d" % [Game.ITEM_NAMES.get(item, item), int(cost[item])])
		var ok := game.craft_blocker(p, id) == ""
		var sel := id == p.craft_choice
		var col := Color(1, 1, 1, 0.95) if ok else Color(1, 1, 1, 0.4)
		if sel:
			_canvas.draw_rect(Rect2(x + 4, cy - 19, w - 8, 25), Color(0.95, 0.8, 0.3, 0.25))
		_text(Vector2(x + 12, cy), ("▶ " if sel else "   ") + book.display_name(id), 15, col)
		_text(Vector2(x + 12, cy), ", ".join(parts), 14, col, w - 24, HORIZONTAL_ALIGNMENT_RIGHT)
		cy += 26


func _draw_goals(at: Vector2) -> void:
	if game.goals == null or game.cycle.phase != DayNightCycle.Phase.DAY:
		return
	var list := game.goals.goals
	_canvas.draw_rect(Rect2(at, Vector2(300, 30 + 22 * list.size())), Color(0, 0, 0, 0.45))
	_text(at + Vector2(10, 21), "오늘의 목표 (%d/%d)" % [game.goals.done_count(), list.size()], 16, Color("f2d14b"))
	var gy := at.y + 44
	for g in list:
		var done: bool = g["done"]
		var count := int(g.get("count", 1))
		var prog := "" if done or count <= 1 or g["kind"] == "board" else " %d/%d" % [int(g["progress"]), count]
		_text(Vector2(at.x + 10, gy), ("✔ " if done else "□ ") + str(g.get("text", "")) + prog, 14,
			Color(0.6, 1.0, 0.6, 0.9) if done else Color(1, 1, 1, 0.9))
		gy += 22


func _draw_crate_arrow(vs: Vector2) -> void:
	var c := game.crate
	if c == null or not is_instance_valid(c) or not c.has_loot():
		return
	var cam := game.camera
	var world_pos := c.global_position + Vector3(0, 1, 0)
	var sp := cam.unproject_position(world_pos)
	var on_screen := not cam.is_position_behind(world_pos) and Rect2(Vector2(40, 40), vs - Vector2(80, 80)).has_point(sp)
	var d := game.player.plane_pos().distance_to(c.plane_pos())
	if on_screen:
		_text(sp + Vector2(-60, -40), "보급 상자 %dm" % int(d), 15, Color("ff8a70"), 120, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var center := vs * 0.5
	var dir := (sp - center).normalized()
	var edge := center + dir * minf(vs.x * 0.45, vs.y * 0.42) / maxf(absf(dir.x) * 0.9, absf(dir.y)) * 0.9
	edge = edge.clamp(Vector2(50, 50), vs - Vector2(50, 50))
	var a := dir.angle()
	var pts := PackedVector2Array([edge + Vector2.from_angle(a) * 18, edge + Vector2.from_angle(a + 2.5) * 14, edge + Vector2.from_angle(a - 2.5) * 14])
	_canvas.draw_colored_polygon(pts, Color("ff5a40"))
	_text(edge + Vector2(-60, 34), "보급 상자 %dm" % int(d), 14, Color("ff8a70"), 120, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_alert(vs: Vector2) -> void:
	var a := clampf(_alert_t, 0.0, 1.0)
	var w := minf(760.0, vs.x - 40)
	var r := Rect2(Vector2(vs.x * 0.5 - w * 0.5, 84), Vector2(w, 64))
	_canvas.draw_rect(r, Color(0.08, 0.08, 0.1, 0.88 * a))
	_canvas.draw_rect(Rect2(r.position, Vector2(6, r.size.y)), Color(0.9, 0.2, 0.2, a))
	_text(r.position + Vector2(18, 22), "긴급재난문자", 14, Color(1, 0.45, 0.4, a))
	_text(r.position + Vector2(18, 48), _alert_text, 15, Color(1, 1, 1, a), w - 30)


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
	_text(Vector2(x0 + 560, y), "제작", 18, Color(1, 1, 1, 0.7))
	for s in game.survivors:
		y += 34
		_text(Vector2(x0, y), "%s · %s%s" % [s.display_name, s.profession.display_name(), " BOT" if s.is_bot else ""], 20, s.vest_color.lightened(0.3))
		_text(Vector2(x0 + 220, y), str(s.stats.kills), 20)
		_text(Vector2(x0 + 340, y), str(s.stats.revives_given), 20)
		_text(Vector2(x0 + 460, y), str(s.stats.items_found), 20)
		_text(Vector2(x0 + 560, y), str(s.stats.items_crafted), 20)
	_text(Vector2(0, y + 60), "R 다시 하기", 22, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
