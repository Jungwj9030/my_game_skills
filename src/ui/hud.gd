class_name Hud
extends CanvasLayer
## On-screen HUD: clock, team status, stash, prompts, message log, pause and
## result screens. Reads game state each frame; the game never calls into the
## HUD except for [method push_message], [method set_paused],
## [method show_alert], [method hit_marker] and [method show_results].
## Panels are rounded StyleBoxFlat boxes; item and job icons are drawn shapes,
## so the HUD needs no image files.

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
var _marker_t := 0.0
var _marker_kill := false
var _time := 0.0
## Bottom of the top-right panel (바리케이드 / 밤 자리); side cards sit under it.
var _right_y := 10.0
## Where the workbench sign or list was drawn this frame (empty: none).
var _bench_rect := Rect2()
## Rows of the open workbench list this frame: [Rect2, recipe id] (for clicks).
var _bench_rows: Array = []
var _lag: Dictionary = {}
## Item → the action that uses it, shown as a key badge on the item bar.
const _ITEM_KEYS := {"food": "eat", "med": "use_med", "antidote": "use_antidote", "decoy": "throw_decoy", "molotov": "throw_molotov"}
## Shorter item names where the item bar is tight.
const _BAR_NAMES := {"decoy": "미끼", "adrenaline": "아드레날린"}
## True while the help key is held (the controls sheet is shown).
var _help_held := false
## Context key hints under the item bar, refreshed every quarter second.
var _hints: Array = []
var _hints_at := 0.0
## Character waiting on "정말 지울까?" on the character screen (index in
## the roster), or -1. Deleting loses the character's XP for good, so the
## Delete key only asks; Y deletes, N or Esc keeps it.
var confirm_delete := -1
var _confirm_yes := Rect2()
var _confirm_no := Rect2()
## Character whose records the codex screen shows (index in the roster).
var codex_char := 0
## Name box on the new-character name screen (a real LineEdit, so Korean
## typed with the IME composes as usual).
var _name_edit: LineEdit
var _name_ok: Button
var _name_dice: Button
## 남자 / 여자 toggles on the name screen.
var _gender_m: Button
var _gender_f: Button
## Last name the screen suggested: switching gender swaps it for one that
## suits, but never replaces a name the player typed.
var _suggested := ""
var _inv: InventoryView


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)
	_build_name_box()


func _build_name_box() -> void:
	_name_edit = LineEdit.new()
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.placeholder_text = "이름을 적어 주세요"
	_name_edit.visible = false
	_name_edit.text_submitted.connect(func(t: String) -> void: _submit_name(t))
	_name_edit.text_changed.connect(func(_t: String) -> void:
		if game:
			game.name_problem = "")
	_name_edit.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_ESCAPE:
			_name_edit.accept_event()
			game.cancel_name()
		elif e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_TAB:
			_name_edit.accept_event()
			_pick_gender(CharacterProfile.other_gender(game.naming_gender)))
	add_child(_name_edit)
	_name_ok = Button.new()
	_name_ok.text = "이 이름으로"
	_name_ok.visible = false
	_name_ok.pressed.connect(func() -> void: _submit_name(_name_edit.text))
	add_child(_name_ok)
	_name_dice = Button.new()
	_name_dice.text = "추천 이름"
	_name_dice.visible = false
	_name_dice.pressed.connect(func() -> void:
		_name_edit.text = game.suggested_name() if game.renaming < 0 else game._new_name()
		_suggested = _name_edit.text
		_name_edit.caret_column = _name_edit.text.length()
		_name_edit.grab_focus())
	add_child(_name_dice)
	_gender_m = Button.new()
	_gender_m.text = "남자"
	_gender_m.visible = false
	_gender_m.focus_mode = Control.FOCUS_NONE
	_gender_m.pressed.connect(func() -> void: _pick_gender(CharacterProfile.MALE))
	add_child(_gender_m)
	_gender_f = Button.new()
	_gender_f.text = "여자"
	_gender_f.visible = false
	_gender_f.focus_mode = Control.FOCUS_NONE
	_gender_f.pressed.connect(func() -> void: _pick_gender(CharacterProfile.FEMALE))
	add_child(_gender_f)


## Name screen: the character becomes [param g]. An untouched suggested
## name is swapped for one that suits the new gender.
func _pick_gender(g: String) -> void:
	if game == null or not game.set_naming_gender(g):
		return
	if game.renaming < 0 and _name_edit.text == _suggested:
		_name_edit.text = game._new_name()
		_suggested = _name_edit.text
		_name_edit.select_all()
	_style_gender()
	_name_edit.grab_focus()


## Highlights the chosen gender button.
func _style_gender() -> void:
	var f := game.naming_gender == CharacterProfile.FEMALE
	_style_box(_gender_m, Color(0.2, 0.3, 0.42, 0.98) if not f else Color(0.12, 0.13, 0.16, 0.9),
		Color("8ec5ff") if not f else Color(1, 1, 1, 0.2))
	_style_box(_gender_f, Color(0.42, 0.22, 0.3, 0.98) if f else Color(0.12, 0.13, 0.16, 0.9),
		Color("ff9ec4") if f else Color(1, 1, 1, 0.2))
	_gender_m.add_theme_color_override("font_color", Color.WHITE if not f else Color(1, 1, 1, 0.55))
	_gender_f.add_theme_color_override("font_color", Color.WHITE if f else Color(1, 1, 1, 0.55))


## Rounded panel look for a LineEdit or Button (normal, hover, focus, pressed).
func _style_box(c: Control, bg: Color, border: Color) -> void:
	for state in ["normal", "hover", "focus", "pressed", "read_only"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg.lightened(0.12) if state in ["hover", "pressed"] else bg
		sb.set_corner_radius_all(10)
		sb.border_color = border if state != "normal" or c is LineEdit else border.darkened(0.3)
		sb.set_border_width_all(2)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		c.add_theme_stylebox_override(state, sb)


func _submit_name(t: String) -> void:
	if game and game.naming_character and not game.confirm_name(t):
		_name_edit.grab_focus()


## Shows the name box while the name screen is up (styled on first show,
## when the game font exists).
func _sync_name_box(vs: Vector2) -> void:
	var on := game != null and game.naming_character
	if on and not _name_edit.visible:
		var hi := int(game.balance.dict("character_name").get("max_length", 8))
		_name_edit.max_length = hi
		for c in [_name_edit, _name_ok, _name_dice, _gender_m, _gender_f]:
			c.add_theme_font_override("font", game.font)
		_gender_m.add_theme_font_size_override("font_size", 20)
		_gender_f.add_theme_font_size_override("font_size", 20)
		_style_gender()
		_name_edit.add_theme_font_size_override("font_size", 30)
		_name_ok.add_theme_font_size_override("font_size", 20)
		_name_dice.add_theme_font_size_override("font_size", 16)
		_style_box(_name_edit, Color(0.1, 0.11, 0.14, 0.98), Color("f2d14b"))
		_style_box(_name_ok, Color(0.24, 0.36, 0.22, 0.98), Color("9fe08a"))
		_style_box(_name_dice, Color(0.16, 0.17, 0.21, 0.98), Color(1, 1, 1, 0.25))
		_name_edit.text = game.suggested_name()
		_suggested = _name_edit.text
		_name_edit.select_all()
		_name_edit.grab_focus()
	_name_edit.visible = on
	_name_ok.visible = on
	_name_dice.visible = on
	_gender_m.visible = on
	_gender_f.visible = on
	if on:
		_gender_m.size = Vector2(130, 44)
		_gender_m.position = Vector2(vs.x * 0.5 - 135, vs.y * 0.16 + 118)
		_gender_f.size = Vector2(130, 44)
		_gender_f.position = Vector2(vs.x * 0.5 + 5, vs.y * 0.16 + 118)
		_name_edit.size = Vector2(360, 56)
		_name_edit.position = Vector2(vs.x * 0.5 - 180, vs.y * 0.42)
		_name_ok.size = Vector2(170, 44)
		_name_ok.position = Vector2(vs.x * 0.5 - 175, vs.y * 0.42 + 76)
		_name_dice.size = Vector2(170, 44)
		_name_dice.position = Vector2(vs.x * 0.5 + 5, vs.y * 0.42 + 76)
	elif _name_edit.has_focus():
		_name_edit.release_focus()


## Adds [param msg] to the message log ("{k:action}" tokens become this
## player's keys, so a host's message names each friend's own keys).
func push_message(msg: String) -> void:
	_chime(msg)
	_messages.append({"text": game.relabel(msg) if game else msg, "t": MESSAGE_SECONDS})
	while _messages.size() > MAX_MESSAGES:
		_messages.pop_front()


## Shows or hides the pause overlay.
func set_paused(p: bool) -> void:
	_paused = p


## Shows a 재난문자-style banner for a few seconds.
func show_alert(msg: String) -> void:
	_chime(msg)
	_alert_text = game.relabel(msg) if game else msg
	_alert_t = 7.0


## Seconds the alert banner stays on screen.
func alert_left() -> float:
	return _alert_t


## The 재난문자 alarm or a place's announcement chime for [param msg].
func _chime(msg: String) -> void:
	if game and game.sfx and game.balance:
		var snd := Broadcasts.sound_for(msg, game.balance)
		if snd != "":
			game.sfx.play_ui(snd, -3.0)


## True while the pause overlay is up.
func is_paused() -> bool:
	return _paused


## Shows the result screen.
func show_results(_won: bool) -> void:
	_results = true


func _unhandled_input(event: InputEvent) -> void:
	if game and game.inventory_open and not game.in_menu() and not _paused:
		if _inv == null:
			_inv = InventoryView.new(game)
		if _inv.input(event):
			get_viewport().set_input_as_handled()
		return
	if game == null or not game.in_menu() or game.in_lobby:
		return
	if game.at_title:
		# Any key or click moves on (O still opens the settings, Esc does nothing).
		var go: bool = event is InputEventMouseButton and event.pressed
		if event is InputEventKey and event.pressed and not event.echo:
			go = not ((event as InputEventKey).physical_keycode in [KEY_O, KEY_ESCAPE])
		if go:
			game.leave_title()
			get_viewport().set_input_as_handled()
		return
	if game.naming_character:
		if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
			game.cancel_name()
			get_viewport().set_input_as_handled()
		return
	if confirm_delete >= 0:
		if not game.choosing_character or confirm_delete >= game.roster.characters.size():
			confirm_delete = -1
		else:
			_confirm_input(event)
			get_viewport().set_input_as_handled()
			return
	var pick := -1
	if game.codex_open:
		if event is InputEventKey and event.pressed and not event.echo:
			var ck := (event as InputEventKey).physical_keycode
			if ck >= KEY_1 and ck <= KEY_4:
				codex_char = ck - KEY_1
			elif ck in [KEY_ESCAPE, KEY_C, KEY_TAB, KEY_K]:
				game.codex_open = false
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if (k == KEY_C or k == KEY_TAB or k == KEY_K) and game.choosing_character:
			game.codex_open = true
			codex_char = 0
			var last := game.roster.find(game.roster.last_id)
			if last:
				codex_char = game.roster.characters.find(last)
			get_viewport().set_input_as_handled()
			return
		if k >= KEY_1 and k <= KEY_5:
			pick = k - KEY_1
		elif k == KEY_ENTER or k == KEY_KP_ENTER:
			# Enter: the quickest way in (last character, then four people).
			if game.choosing_character:
				var last := game.roster.find(game.roster.last_id)
				pick = game.roster.characters.find(last) if last else 0
			elif game.choosing_team:
				pick = 3
		elif k == KEY_M and game.choosing_team:
			game.cycle_mix()
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_B and game.choosing_team:
			game.cycle_bot_skill()
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_D and game.choosing_team:
			game.cycle_zombie_difficulty()
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_R and game.choosing_character:
			var at := _canvas.get_local_mouse_position()
			for i in _card_rects.size():
				if _card_rects[i].has_point(at) and i < game.roster.characters.size():
					_card_rects.clear()
					game.rename_character(i)
					break
			get_viewport().set_input_as_handled()
			return
		elif (k == KEY_DELETE or k == KEY_BACKSPACE) and game.choosing_character:
			var mouse := _canvas.get_local_mouse_position()
			for i in _card_rects.size():
				if _card_rects[i].has_point(mouse) and i < game.roster.characters.size():
					confirm_delete = i
					game.sfx.play_ui("click")
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		for i in _card_rects.size():
			if _card_rects[i].has_point((event as InputEventMouseButton).position):
				pick = i
	if pick < 0:
		return
	get_viewport().set_input_as_handled()
	if game.choosing_character:
		_card_rects.clear()
		game.choose_character(pick)
	elif game.choosing_team:
		if pick < 4:
			_card_rects.clear()
			game.choose_team(pick + 1)
	elif pick < Profession.IDS.size():
		game.choose_profession(Profession.IDS[pick])


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.001)
	_alert_t = maxf(_alert_t - real, 0.0)
	_marker_t = maxf(_marker_t - real, 0.0)
	_time += real
	if game:
		_sync_name_box(_canvas.get_viewport_rect().size)
	for m in _messages:
		m["t"] = float(m["t"]) - delta
	_messages = _messages.filter(func(m: Dictionary) -> bool: return float(m["t"]) > 0.0)
	# The crosshair replaces the OS cursor while playing.
	var aiming := game != null and not game.in_menu() and not _paused and not _results and not game.settings_open \
			and not game.inventory_open \
			and DisplayServer.get_name() != "headless"
	var want := Input.MOUSE_MODE_HIDDEN if aiming else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want
	# Hold H: the whole controls sheet over the running game.
	_help_held = game != null and not game.in_menu() and not game.settings_open and not game.inventory_open \
			and InputMap.has_action("help") and Input.is_action_pressed("help")
	_canvas.queue_redraw()


## Flashes the crosshair hit marker (gold on a kill).
func hit_marker(killed: bool) -> void:
	_marker_t = 0.16
	_marker_kill = killed


func _text(pos: Vector2, s: String, size: int, col: Color = Color.WHITE, width: float = -1,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	s = game.relabel(s)  # "{k:eat}" → the player's key (and the chosen language)
	if width > 0.0:
		# Longer translations shrink to fit their box instead of running off it.
		var full := game.font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if full > width:
			size = maxi(int(size * width / full), 9)
	_canvas.draw_string_outline(game.font, pos, s, align, width, size, 4, Color(0, 0, 0, 0.8))
	_canvas.draw_string(game.font, pos, s, align, width, size, col)


## Rounded translucent panel; [param accent] draws a coloured strip on the left.
func _panel(r: Rect2, accent: Color = Color(0, 0, 0, 0), alpha: float = 0.72) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, alpha)
	sb.set_corner_radius_all(8)
	sb.border_color = Color(1, 1, 1, 0.07)
	sb.set_border_width_all(1)
	_canvas.draw_style_box(sb, r)
	if accent.a > 0.0:
		var st := StyleBoxFlat.new()
		st.bg_color = accent
		st.corner_radius_top_left = 8
		st.corner_radius_bottom_left = 8
		_canvas.draw_style_box(st, Rect2(r.position, Vector2(5, r.size.y)))


## Rounded bar with a dark track; the fill lags slightly in [param key].
func _bar(r: Rect2, ratio: float, col: Color, key: String = "") -> void:
	ratio = clampf(ratio, 0.0, 1.0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.55)
	track.set_corner_radius_all(int(r.size.y * 0.5))
	_canvas.draw_style_box(track, r)
	if key != "":
		# Recent damage shows as a pale chunk that drains after the real bar.
		var lag := float(_lag.get(key, ratio))
		lag = ratio if ratio > lag else lerpf(lag, ratio, 0.04)
		_lag[key] = lag
		if lag > ratio + 0.002:
			var ghost := StyleBoxFlat.new()
			ghost.bg_color = Color(1, 0.9, 0.8, 0.55)
			ghost.set_corner_radius_all(int(r.size.y * 0.5))
			_canvas.draw_style_box(ghost, Rect2(r.position, Vector2(r.size.x * lag, r.size.y)))
	if ratio <= 0.0:
		return
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.set_corner_radius_all(int(r.size.y * 0.5))
	_canvas.draw_style_box(fill, Rect2(r.position, Vector2(maxf(r.size.x * ratio, r.size.y), r.size.y)))


## Small drawn icon for an item or profession, centred on [param c].
func _icon(kind: String, c: Vector2, s: float) -> void:
	var h := s * 0.5
	match kind:
		"food":
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.7, h * 0.8), Vector2(h * 1.4, h * 1.6)), Color("e8913a"))
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.7, h * 0.2), Vector2(h * 1.4, h * 0.4)), Color("f5e6c8"))
		"med":
			_canvas.draw_rect(Rect2(c - Vector2(h, h), Vector2(s, s)), Color("f4f4f0"))
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.7, h * 0.22), Vector2(h * 1.4, h * 0.44)), Color("d83030"))
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.22, h * 0.7), Vector2(h * 0.44, h * 1.4)), Color("d83030"))
		"antidote":
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.45, h * 0.6), Vector2(h * 0.9, h * 1.6)), Color("8ad040"))
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.3, h), Vector2(h * 0.6, h * 0.4)), Color("e8e8e0"))
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.45, h * 0.05), Vector2(h * 0.9, h * 0.3)), Color("f4f4f0"))
		"planks":
			for k in 3:
				var y := c.y - h * 0.8 + k * h * 0.6
				_canvas.draw_rect(Rect2(Vector2(c.x - h, y), Vector2(s, h * 0.45)), Color("b8844a").darkened(k * 0.12))
		"ammo":
			for k in 3:
				var x := c.x - h * 0.8 + k * h * 0.6
				_canvas.draw_rect(Rect2(Vector2(x, c.y - h * 0.3), Vector2(h * 0.4, h * 1.2)), Color("c9a23a"))
				_canvas.draw_circle(Vector2(x + h * 0.2, c.y - h * 0.3), h * 0.2, Color("e8c860"))
		"scrap":
			var pts := PackedVector2Array()
			for k in 6:
				pts.append(c + Vector2.from_angle(k * TAU / 6.0 + 0.3) * h * (0.75 + 0.25 * (k % 2)))
			_canvas.draw_colored_polygon(pts, Color("9aa0a8"))
			_canvas.draw_circle(c, h * 0.25, Color("5a5e62"))
		"cloth":
			_canvas.draw_rect(Rect2(c - Vector2(h, h * 0.8), Vector2(s, h * 1.6)), Color("8fc0e0"))
			_canvas.draw_line(c + Vector2(-h, h * 0.2), c + Vector2(h, -h * 0.4), Color("5a8ab0"), 2.0)
		"bolts":
			for k in 3:
				var x := c.x - h * 0.6 + k * h * 0.6
				_canvas.draw_line(Vector2(x, c.y + h), Vector2(x, c.y - h * 0.6), Color("c8a070"), 2.0)
				_canvas.draw_colored_polygon(PackedVector2Array([Vector2(x - h * 0.2, c.y - h * 0.5),
					Vector2(x + h * 0.2, c.y - h * 0.5), Vector2(x, c.y - h)]), Color("c0c4c8"))
		"parts":
			_canvas.draw_circle(c, h * 0.8, Color("b8a070"))
			for k in 8:
				var d := Vector2.from_angle(k * TAU / 8.0)
				_canvas.draw_line(c + d * h * 0.6, c + d * h * 1.05, Color("b8a070"), 3.0)
			_canvas.draw_circle(c, h * 0.3, Color(0.1, 0.1, 0.12))
		"fuel":
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.75, h * 0.6), Vector2(h * 1.5, h * 1.6)), Color("c83a2a"))
			_canvas.draw_rect(Rect2(c + Vector2(h * 0.15, -h), Vector2(h * 0.4, h * 0.45)), Color("e8c040"))
		"molotov":
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.45, h * 0.3), Vector2(h * 0.9, h * 1.3)), Color("6a9a4a"))
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.2, h * 0.8), Vector2(h * 0.4, h * 0.55)), Color("6a9a4a"))
			_canvas.draw_circle(c - Vector2(0, h * 0.95), h * 0.3, Color("ffb040"))
		"decoy":
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.35, h * 0.7), Vector2(h * 0.7, h * 1.6)), Color("d83a2a"))
			_canvas.draw_line(c - Vector2(0, h * 0.7), c + Vector2(h * 0.4, -h * 1.1), Color("e8e0c0"), 2.0)
			_canvas.draw_circle(c + Vector2(h * 0.45, -h * 1.1), h * 0.18, Color("ffe060"))
		"adrenaline":
			_canvas.draw_line(c + Vector2(-h, h), c + Vector2(h * 0.6, -h * 0.6), Color("e8e8e0"), h * 0.6)
			_canvas.draw_line(c + Vector2(-h * 0.5, h * 0.5), c + Vector2(h * 0.3, -h * 0.3), Color("e04a8a"), h * 0.35)
			_canvas.draw_line(c + Vector2(h * 0.6, -h * 0.6), c + Vector2(h, -h), Color("c0c4c8"), 1.5)
		"nurse":
			_canvas.draw_circle(c, h, Color("f4f4f0"))
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.6, h * 0.2), Vector2(h * 1.2, h * 0.4)), Color("d83030"))
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.2, h * 0.6), Vector2(h * 0.4, h * 1.2)), Color("d83030"))
		"courier":
			_canvas.draw_rect(Rect2(c - Vector2(h, h * 0.8), Vector2(s, h * 1.6)), Color("d8382c"))
			_canvas.draw_rect(Rect2(c - Vector2(h * 0.7, h * 0.15), Vector2(h * 1.4, h * 0.3)), Color("f4f4f0"))
		"carpenter":
			_canvas.draw_rect(Rect2(c + Vector2(-h * 0.15, -h * 0.4), Vector2(h * 0.3, h * 1.4)), Color("a07040"))
			_canvas.draw_rect(Rect2(c + Vector2(-h * 0.8, -h * 0.9), Vector2(h * 1.6, h * 0.55)), Color("9aa0a8"))
		"reservist":
			var star := PackedVector2Array()
			for k in 10:
				star.append(c + Vector2.from_angle(-PI / 2 + k * TAU / 10.0) * h * (1.0 if k % 2 == 0 else 0.45))
			_canvas.draw_colored_polygon(star, Color("8fae5a"))
		"sun":
			_canvas.draw_circle(c, h * 0.6, Color("ffc94a"))
			for k in 8:
				var d := Vector2.from_angle(k * TAU / 8.0)
				_canvas.draw_line(c + d * h * 0.8, c + d * h * 1.1, Color("ffc94a"), 2.0)
		"zombie":
			_canvas.draw_circle(c, h * 0.85, Color("6f8f5a"))
			_canvas.draw_circle(c + Vector2(-h * 0.32, -h * 0.1), h * 0.17, Color("ff4a3a"))
			_canvas.draw_circle(c + Vector2(h * 0.32, -h * 0.1), h * 0.17, Color("ff4a3a"))
			_canvas.draw_line(c + Vector2(-h * 0.35, h * 0.4), c + Vector2(h * 0.35, h * 0.35), Color("2a2a22"), 2.0)
		"moon":
			_canvas.draw_circle(c, h * 0.8, Color("c8d4ff"))
			_canvas.draw_circle(c + Vector2(h * 0.4, -h * 0.25), h * 0.65, Color(0.06, 0.07, 0.09))


## A key-cap badge (e.g. "E") with its label to the right. Returns the badge width.
func _key(pos: Vector2, key: String, size: int = 15) -> float:
	var w := maxf(size * 1.6, game.font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 12)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.92, 0.92, 0.88, 0.95)
	sb.set_corner_radius_all(4)
	sb.border_color = Color(0.5, 0.5, 0.48)
	sb.border_width_bottom = 3
	_canvas.draw_style_box(sb, Rect2(pos - Vector2(0, size + 4), Vector2(w, size + 10)))
	_canvas.draw_string(game.font, pos + Vector2(0, 1), key, HORIZONTAL_ALIGNMENT_CENTER, w, size, Color(0.1, 0.1, 0.12))
	return w


func _draw_hud() -> void:
	if game == null or game.font == null:
		return
	var vs := _canvas.get_viewport_rect().size
	_bench_rect = Rect2()
	_bench_rows.clear()
	_draw_clock(vs)
	var y := _draw_team()
	if game.settings.show_goals:
		y = _draw_now(Vector2(10, y + 8), vs)
		y = _draw_role(Vector2(10, y + 6))
		_draw_goals(Vector2(10, y + 6))
	elif not game.in_menu() and not game.ended:
		# Hidden: one quiet line saying how to bring them back.
		var kw := _key(Vector2(14, y + 22), game.key_label("toggle_goals"), 13)
		_text(Vector2(22 + kw, y + 22), "할 일 보기", 13, Color(1, 1, 1, 0.55))
	_draw_bottom_bar(vs)
	_draw_barricades(vs)  # First: the workbench list goes under it (_right_y).
	_draw_workbench(vs)
	_draw_crate_arrow(vs)
	var ev := game.event_marker()
	if ev != Vector2.INF:
		_draw_marker(vs, ev, game.event_marker_label(), Color("8fe0ff"))
	_draw_boss(vs)
	if game.horde_warn_at != Vector2.INF and game.horde_warn_left > 0.0:
		_draw_marker(vs, game.horde_warn_at, "무리가 온다", Color("ff5a4a"))
	if _alert_t > 0.0:
		_draw_alert(vs)
	_draw_prompt(vs)
	_draw_meet(vs)
	_draw_guide(vs)
	_draw_messages(vs)
	if game.ping_time_left > 0.0:
		var pk := game.call_info(game.ping_kind)
		var who := game.ping_by
		var mark := str(pk.get("text", "핑"))
		if who and is_instance_valid(who) and who != game.player and game.ping_kind in TeamCall.WITH_CALLER:
			mark = "%s: %s" % [who.display_name, mark]
		var heard := game.ping_heard & (1 << game.player.index) != 0
		if heard and not (game.ping_kind in TeamCall.WITH_CALLER and who == game.player):
			_draw_marker(vs, game.ping_pos, mark, Color(str(pk.get("color", "5fd0ff"))))
		if heard:
			_draw_order(vs, pk)
	if game.heal_time_left > 0.0 and game.heal_by and is_instance_valid(game.heal_by) and game.heal_by != game.player:
		var hk := game.call_info("heal")
		_draw_marker(vs, game.heal_by.plane_pos(), "%s: %s" % [game.heal_by.display_name, hk["text"]], Color(str(hk["color"])))
	_draw_role_sight(vs)
	_draw_mates(vs)
	_draw_stealth(vs)
	_draw_ping_wheel()
	if game.inventory_open and not game.in_menu() and not game.ended:
		if _inv == null:
			_inv = InventoryView.new(game)
		_inv.draw(self, vs)
	elif not game.in_menu():
		InventoryView.draw_offer(self, game, vs)
		if game.supplies.incoming.is_empty() and not game.ended:
			_draw_bot_ask(vs)
	if not game.inventory_open:
		_draw_crosshair()
	if _paused:
		_draw_pause(vs)
	elif _help_held and not _results and not game.ended:
		_draw_controls(vs, "조작 안내", "%s 떼면 닫힌다 · 키는 Esc 메뉴의 O(설정)에서 바꾼다" % game.key_label("help"))
	if _results:
		_draw_results(vs)
	if game.at_title:
		_draw_title(vs)
	elif game.codex_open:
		_draw_codex(vs)
	elif game.choosing_character:
		_draw_character_select(vs)
	elif game.choosing_team:
		_draw_team_select(vs)
	elif game.choosing_profession:
		_draw_profession_select(vs)
	elif game.naming_character:
		_draw_name_screen(vs)
	if game.in_menu() and not game.in_lobby and not game.codex_open:
		var kw := _key(Vector2(vs.x - 120, vs.y - 24), "O", 14)
		_text(Vector2(vs.x - 110 + kw, vs.y - 24), "설정", 15, Color(1, 1, 1, 0.75))


func _draw_clock(vs: Vector2) -> void:
	var c := game.cycle
	var mm := int(c.time_left) / 60
	var ss := int(c.time_left) % 60
	var night := c.phase == DayNightCycle.Phase.NIGHT
	var clock := ""
	var col := Color.WHITE
	var place := str(game.region.get("name", ""))
	if place != "":
		place += " · "
	if game.weather and game.weather.id != "clear":
		place = game.weather.label() + " · " + place
	if night:
		clock = place + "%d번째 밤 · 새벽까지 %d:%02d" % [c.night_index, mm, ss]
		col = Color("9db8ff")
	elif c.phase == DayNightCycle.Phase.DAY:
		clock = place + "%d일차 낮 · 해 지기까지 %d:%02d" % [c.night_index, mm, ss]
		col = Color("ff8a5c") if c.is_dusk() else Color.WHITE
	var r := Rect2(vs.x * 0.5 - 210, 8, 420, 58)
	_panel(r)
	_icon("moon" if night else "sun", r.position + Vector2(26, 24), 22)
	_text(r.position + Vector2(44, 31), clock, 21, col, 360, HORIZONTAL_ALIGNMENT_CENTER)
	if game.twist and game.twist.id != "":
		# This run's twist (이번 판 사정), under the clock.
		_text(Vector2(r.position.x, r.end.y + 18), "이번 판: " + game.twist.label(), 15, Color("ffd27a"), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	# Phase progress, with a pip for each night.
	var prog := clampf(c.phase_progress(), 0.0, 1.0)
	_bar(Rect2(r.position + Vector2(48, 41), Vector2(300, 6)), prog, Color("7d9cff") if night else (Color("ff8a5c") if c.is_dusk() else Color("f2d14b")))
	for k in c.nights_to_win:
		var done := k < c.night_index - 1
		var cur := k == c.night_index - 1
		var pc := r.position + Vector2(370 + k * 14, 44)
		_canvas.draw_circle(pc, 5, Color("9dff9d") if done else (Color("f2d14b") if cur else Color(1, 1, 1, 0.25)))


func _draw_team() -> float:
	var y := 10.0
	for s in game.survivors:
		var r := Rect2(10, y, 236, 50)
		_panel(r, s.vest_color)
		var ic := r.position + Vector2(24, 25)
		_canvas.draw_circle(ic, 15, s.vest_color.darkened(0.45))
		_icon(s.profession.id if s.profession.id != "" else "med", ic, 16)
		var tag := s.display_name
		if not s.is_bot:
			if s.level > 0:
				tag += " Lv%d" % s.level
			else:
				tag += (" Lv%d" % game.profile.level(game.balance.dict("progression"))) if game.profile else ""
			if s == game.player:
				tag += "" if s.display_name == "나" else " (나)"
		_text(r.position + Vector2(46, 19), tag, 15, s.vest_color.lightened(0.35))
		var far_cut := s != game.player and not game.coop.can_locate(game.player, s)
		if s.stats.is_dead:
			_text(r.position + Vector2(46, 19), "변이" if s.stats.turned else "사망", 14,
				Color("a8e040") if s.stats.turned else Color(0.7, 0.7, 0.7), 180, HORIZONTAL_ALIGNMENT_RIGHT)
		elif s.stats.is_downed:
			var blink := 0.6 + 0.4 * sin(_time * 8.0)
			var tag_down := "업혀 감" if s.carried_by else "쓰러짐!"
			if s.stats.bleed_seconds > 0.0:
				tag_down += " %d초" % int(ceil(s.stats.bleed_left))
			_text(r.position + Vector2(46, 19), tag_down, 14, Color(1, 0.4, 0.4, blink), 180, HORIZONTAL_ALIGNMENT_RIGHT)
		elif far_cut:
			_text(r.position + Vector2(46, 19), "무전 끊김", 12, Color(1, 0.6, 0.4, 0.8), 180, HORIZONTAL_ALIGNMENT_RIGHT)
		elif s.carrying:
			_text(r.position + Vector2(46, 19), "%s 업는 중" % s.carrying.display_name, 12, Color("7dff8a"), 180, HORIZONTAL_ALIGNMENT_RIGHT)
		elif not s.stats.infected and s.loadout.body == "":
			_text(r.position + Vector2(46, 19), s.profession.display_name() + (" · BOT" if s.is_bot else ""), 12,
				Color(1, 1, 1, 0.6), 180, HORIZONTAL_ALIGNMENT_RIGHT)
		var hp := s.stats.hp / s.stats.max_hp
		if s.stats.is_downed and not s.stats.is_dead and s.stats.bleed_seconds > 0.0:
			# Downed: the bar shows the bleed-out clock instead.
			hp = s.stats.bleed_ratio()
		_bar(Rect2(r.position + Vector2(46, 26), Vector2(180, 9)), hp,
			Color("d84a4a") if hp > 0.3 else Color(1, 0.25 + 0.2 * sin(_time * 10.0), 0.25), "hp%d" % s.index)
		_bar(Rect2(r.position + Vector2(46, 38), Vector2(180, 4)), s.stats.hunger / s.stats.max_hunger, Color("e0a040"))
		var st_col := Color("ff7a5a") if s.stamina.winded else Color("6ad8e8")
		_bar(Rect2(r.position + Vector2(46, 44), Vector2(180, 3)), s.stamina.ratio(), st_col)
		var tags: Array[String] = []
		if s.stats.infected:
			tags.append("감염 %d%%" % int(s.stats.turn_ratio() * 100.0) if s.stats.turn_seconds > 0.0 else "감염")
		if s.loadout.body != "":
			tags.append(s.loadout.display_name("body"))
		if not tags.is_empty() and not s.stats.is_downed:
			var tc := Color("a8e040") if s.stats.infected else Color(1, 1, 1, 0.7)
			_text(r.position + Vector2(46, 19), " · ".join(tags), 12, tc, 180, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 56
	return y


func _draw_bottom_bar(vs: Vector2) -> void:
	# My bag; inside a building the shared box's count shows beside it (+N),
	# since it can be used there too.
	var st := game.stash
	var me := game.player
	var inside := game.supplies.reaches_storage(me)
	var step := 60.0
	var r := Rect2(10, vs.y - 92, 30 + step * TeamStash.ITEMS.size(), 82)
	_panel(r)
	var bag_line := "가방 %.0f/%.0f" % [me.bag.weight(), me.bag.capacity]
	var tail := " · 초록 +N = 보관함 (건물 안이라 같이 쓴다)" if inside else " · 밖: 내 가방 것만 쓴다"
	var bx := r.end.x + 10
	_panel(Rect2(bx - 4, r.position.y, 300, 46))
	_text(Vector2(bx + 6, r.position.y + 18), bag_line + " · %s 가방 창" % game.key_label("inventory"), 13,
		Color("8fe0c0") if inside else Color(1, 1, 1, 0.85))
	_bar(Rect2(Vector2(bx + 6, r.position.y + 24), Vector2(280, 4)), me.bag.ratio(),
		Color("ff7a6a") if me.bag.ratio() > 0.9 else Color("8fe0c0"))
	_text(Vector2(bx + 6, r.position.y + 41), tail.trim_prefix(" · "), 11, Color(1, 1, 1, 0.6), 290)
	var x := r.position.x + 22
	for item: String in TeamStash.ITEMS:
		var n := me.bag.count(item)
		var extra := st.count(item) if inside else 0
		var faded := n + extra == 0 and item in ["bolts", "parts", "fuel", "molotov", "decoy", "adrenaline", "antidote"]
		_icon(item, Vector2(x, r.position.y + 22), 18)
		var low: bool = (item == "ammo" and n + extra <= 3) or (item == "food" and n + extra == 0) or (item == "planks" and n + extra == 0)
		_text(Vector2(x + 14, r.position.y + 29), str(n), 18,
			Color("ff7a6a") if low else (Color(1, 1, 1, 0.45) if faded else Color.WHITE))
		if extra > 0:
			var nw := game.font.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			_text(Vector2(x + 16 + nw, r.position.y + 29), "+%d" % extra, 12, Color("8fe0c0"))
		var name_x := x - 12
		var use_key: String = _ITEM_KEYS.get(item, "")
		if use_key != "":
			# Items with a use key wear it: "3 음식", "T 폭죽 미끼".
			name_x += _key(Vector2(x - 12, r.position.y + 47), game.key_label(use_key), 9) + 3
		_text(Vector2(name_x, r.position.y + 46), _BAR_NAMES.get(item, Game.ITEM_NAMES.get(item, item)), 10, Color(1, 1, 1, 0.5), step - 2 - (name_x - x + 12))
		x += step
	# Weapon slots.
	var p := game.player
	var lo := p.loadout
	var slots := [["melee", game.key_label("weapon_melee")], ["gun", game.key_label("weapon_gun")]]
	var sx := r.position.x + 14
	for sl in slots:
		var active: bool = p.weapon == sl[0]
		var sr := Rect2(sx, r.position.y + 54, 176, 22)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.95, 0.8, 0.3, 0.28) if active else Color(1, 1, 1, 0.06)
		sb.set_corner_radius_all(5)
		_canvas.draw_style_box(sb, sr)
		var label: String = "%s %s" % [sl[1], lo.graded_name(sl[0])]
		var ammo := lo.ammo_of(sl[0])
		if ammo != "":
			label += " (%d)" % game.supplies.have(p, ammo)
		var gcol := Color(lo.grade_color(lo.grade_of(sl[0])))
		_text(sr.position + Vector2(8, 16), label, 13, gcol if active else Color(gcol, 0.6), 168)
		var dur := lo.durability_ratio(sl[0])
		if lo.wear.has(sl[0]):
			# Durability: how many swings or shots are left before it breaks.
			_bar(Rect2(sr.position + Vector2(4, 19), Vector2(sr.size.x - 8, 3)), dur,
				Color("ff6a4a") if dur < 0.25 else Color(1, 1, 1, 0.7))
		sx += 184
	if lo.body != "":
		_text(Vector2(sx + 2, r.position.y + 70), lo.display_name("body"), 13, Color("c8d0a0"))
		sx += 70
	# The keys that matter right now (ControlsSheet.context_hints), then
	# "H 길게: 모든 조작" for the whole sheet.
	if _time >= _hints_at:
		_hints_at = _time + 0.25
		_hints = ControlsSheet.context_hints(_hint_facts(), game.balance.i("controls.hint_max", 3))
	var hx := sx + 4
	for h in _hints:
		var hw := _key(Vector2(hx, r.position.y + 72), game.key_label(h[0]), 11)
		_text(Vector2(hx + hw + 4, r.position.y + 71), h[1], 12, Color(1, 1, 1, 0.7))
		hx += hw + 12 + game.font.get_string_size(game.relabel(h[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	# Noise meter: fills with gunfire; full brings a horde.
	var ratio := game.noise.ratio()
	var nr := Rect2(r.position.x + 58, r.position.y - 20, 220, 10)
	_text(Vector2(r.position.x + 4, r.position.y - 10), "소음", 13, Color(1, 1, 1, 0.75) if ratio < 0.7 else Color("ff8a6a"))
	var ncol := Color("8fd07a").lerp(Color("ff5a3a"), ratio)
	if ratio > 0.8:
		ncol = ncol.lerp(Color.WHITE, 0.3 + 0.3 * sin(_time * 12.0))
	_bar(nr, ratio, ncol)
	# My radio (무전기) battery.
	var rb := game.player.radio.ratio()
	var rx := nr.end.x + 16
	_text(Vector2(rx, r.position.y - 10), "무전기", 13, Color(1, 1, 1, 0.75) if rb > 0.0 else Color("ff8a6a"))
	_bar(Rect2(rx + 46, r.position.y - 20, 90, 10), rb, Color("7ac8ff") if rb > 0.2 else Color("ff8a6a"))
	if rb <= 0.0:
		_text(Vector2(rx + 142, r.position.y - 10), "꺼짐: 멀리 있는 동료와 연락 불가", 12, Color("ff8a6a"))


## What is true for the player now, for [method ControlsSheet.context_hints].
func _hint_facts() -> Dictionary:
	var p := game.player
	var st := p.stats
	var night := game.is_night()
	var dusk := game.cycle.is_dusk()
	var sh := game.world.shelter_at(p.plane_pos())
	var can_power := false
	if sh and (night or dusk) and game.kit.has(sh.name, "generator"):
		can_power = game.kit.power_blocker(sh.name, game.supplies.have(p, "fuel"),
			game.balance.i("shelter_kit.generator.fuel", 1)) == ""
	return {
		"infected": st.infected, "has_antidote": game.supplies.have(p, "antidote") > 0,
		"low_hp": st.hp < st.max_hp * game.balance.f("controls.hint_low_hp", 0.5), "has_med": game.supplies.have(p, "med") > 0,
		"hungry": st.hunger < st.max_hunger * game.balance.f("controls.hint_hungry", 0.3), "has_food": game.supplies.have(p, "food") > 0,
		"can_power": can_power, "dusk": dusk, "night": night,
		"has_decoy": game.supplies.have(p, "decoy") > 0, "has_molotov": game.supplies.have(p, "molotov") > 0,
	}


func _draw_barricades(vs: Vector2) -> void:
	# The openings of the building the player is in (the safehouse otherwise).
	var sh := game.world.shelter_at(game.player.plane_pos())
	if game.posts.active() and game.posts.shelter and (sh == null or sh == game.posts.shelter):
		_draw_posts(vs)
		return
	if sh == null:
		sh = game.world.safehouse
	var bars := sh.barricades
	var furn := _furniture_line(sh)
	var extra := 18 if furn != "" else 0
	var r := Rect2(vs.x - 236, 10, 226, 58 + 22 * bars.size() + extra)
	_right_y = r.end.y
	_panel(r)
	_text(r.position + Vector2(12, 24), "바리케이드 · " + sh.name, 15, Color("f2d14b"))
	var plan := "밤 계획(%s): " % game.key_label("team_plan") + ("다 같이 내 건물로" if game.team_together else "동료는 " + game.world.safehouse.name)
	_text(r.position + Vector2(12, r.size.y - 10), plan, 12, Color(1, 1, 1, 0.6))
	if furn != "":
		var powered := game.kit.is_powered(sh.name)
		_text(r.position + Vector2(12, r.size.y - 28), furn, 12, Color("ffd27a") if powered else Color(0.75, 0.9, 1.0, 0.85))
	var by := r.position.y + 48
	for b in bars:
		var ratio := minf(b.state.hp / b.state.max_hp(), 1.0)
		var col := Color("c9903c") if ratio > 0.25 else Color("ff6040")
		# An open (unboarded) opening is only alarming at night.
		var open_col := Color(1, 0.45, 0.4) if game.cycle.phase == DayNightCycle.Phase.NIGHT else Color(1, 1, 1, 0.5)
		_text(Vector2(r.position.x + 12, by), b.label, 13, Color(1, 1, 1, 0.85) if b.state.is_intact() else open_col)
		_bar(Rect2(r.position.x + 82, by - 10, 104, 9), ratio, col, "bar_" + b.id)
		_text(Vector2(r.position.x + 190, by), _plank_text(b.state), 13, Color("ffd24a") if b.state.reinforced() else Color(1, 1, 1, 0.7))
		by += 22


## 밤 자리 panel (dusk and night): every post of the night shelter, who
## stands on it, and each opening's planks.
func _draw_posts(vs: Vector2) -> void:
	var board := game.posts.board
	var sh := game.posts.shelter
	var furn := _furniture_line(sh)
	var extra := 18 if furn != "" else 0
	var r := Rect2(vs.x - 296, 10, 286, 62 + 22 * board.posts.size() + extra)
	_right_y = r.end.y
	var night := game.is_night()
	_panel(r, Color("ff5a4a") if night and not board.empty_door_sides().is_empty() else Color(0, 0, 0, 0))
	_text(r.position + Vector2(12, 24), "밤 자리 · " + sh.name, 15, Color("f2d14b"))
	var held := board.holders.size()
	_text(r.position + Vector2(r.size.x - 74, 24), "%d/%d명" % [held, board.posts.size()], 13, Color(1, 1, 1, 0.7))
	_text(r.position + Vector2(12, r.size.y - 10), "자리 표시 위에 서면 맡음 · 봇은 휠 '기다려'로", 12, Color(1, 1, 1, 0.6))
	if furn != "":
		var powered := game.kit.is_powered(sh.name)
		_text(r.position + Vector2(12, r.size.y - 28), furn, 12, Color("ffd27a") if powered else Color(0.75, 0.9, 1.0, 0.85))
	var by := r.position.y + 48
	for p in board.posts:
		var id := str(p["id"])
		var seat := board.holder(id)
		var name := game.posts.short_name(id)
		var who := game.survivors[seat].display_name if seat >= 0 and seat < game.survivors.size() else "비었음"
		var who_col := Color("7dff8a") if seat >= 0 else (Color("ff6a5a") if night else Color("ffd24a"))
		_text(Vector2(r.position.x + 12, by), name, 13, Color(1, 1, 1, 0.85))
		if p["kind"] == "door":
			for b in sh.barricades:
				if NightPosts.door_id(b.id) == id:
					var ratio := minf(b.state.hp / b.state.max_hp(), 1.0)
					_bar(Rect2(r.position.x + 100, by - 10, 76, 9), ratio, Color("c9903c") if ratio > 0.25 else Color("ff6040"), "bar_" + b.id)
					_text(Vector2(r.position.x + 180, by), _plank_text(b.state), 13, Color("ffd24a") if b.state.reinforced() else Color(1, 1, 1, 0.7))
		elif p["kind"] == "power" and game.kit.is_powered(sh.name) and seat < 0 and game.posts.stall > 0.0:
			var lim := game.balance.f("night_posts.power.stall_seconds", 25.0)
			_bar(Rect2(r.position.x + 100, by - 10, 76, 9), 1.0 - game.posts.stall / lim, Color("ffb040"), "stall")
		_text(Vector2(r.position.x + 198, by), who, 13, who_col, 80)
		by += 22


## Plank count for a barricade row; "+" marks a 목수's 보강 past the cap.
func _plank_text(st: BarricadeState) -> String:
	return "%d+" % st.planks() if st.reinforced() else str(st.planks())


## "침대 · 발전기(켜짐)" for the furniture in [param sh]; carried pieces too.
func _furniture_line(sh: Shelter) -> String:
	var parts: Array[String] = []
	for piece in game.kit.pieces(sh.name):
		var n := game.recipes.display_name(piece)
		if piece == "generator":
			n += "(켜짐)" if game.kit.is_powered(sh.name) else "(%s로 켜기)" % game.key_label("power")
		parts.append(n)
	if not game.kit.pending.is_empty():
		parts.append("챙긴 가구 %d" % game.kit.pending.size())
	return "가구: " + " · ".join(parts) if not parts.is_empty() else ""


func _draw_prompt(vs: Vector2) -> void:
	var p := game.player
	if game.ended or game.in_menu():
		return
	if p.stats.is_dead:
		_text(Vector2(0, vs.y * 0.5 + 90), "변해 버렸다… 동료를 지켜보자" if p.stats.turned else "숨을 거뒀다. 동료를 지켜보자",
			20, Color(0.8, 0.8, 0.8), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if p.stats.is_downed:
		var bleed := ""
		if p.stats.bleed_seconds > 0.0:
			bleed = " (%d초)" % int(ceil(p.stats.bleed_left)) if game.coop.bleed_mul(p) > 0.0 else " (건물 안: 출혈 멈춤)"
		_text(Vector2(0, vs.y * 0.5 + 90), ("업혀 가는 중…" if p.carried_by else "쓰러졌다! 동료가 살리거나 업어 가기를 기다려라") + bleed,
			20, Color("ff6b6b"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		var why := str(game.down_report.get("cause", ""))
		if why != "":
			_text(Vector2(0, vs.y * 0.5 + 116), why, 16, Color(1, 1, 1, 0.8), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if p.is_grabbed():
		_draw_grab(vs)
		return
	var prompt := p.interact_label()
	var yk := game.key_label("coop")
	if p.carrying:
		prompt = "%s 업는 중 · %s 내려놓기 (무기·달리기 불가, 건물 안은 출혈 멈춤)" % [p.carrying.display_name, yk]
	elif p.boosting:
		prompt = "받쳐 주는 중 · 동료가 %s로 넘어간다 (움직이면 멈춤)" % yk
	elif p.want_climb:
		prompt = "받쳐 줄 동료를 기다리는 중 · %s 취소" % yk
	elif p.climb_t >= 0.0:
		prompt = "담을 넘는 중…"
	elif prompt == "" and game.coop.landing_for(p) != Vector2.INF:
		prompt = "%s: 담 넘기 · 받쳐 주기 (둘이 해야 한다)" % yk
	if prompt == "":
		return
	# "E 길게: …" → key badge + text.
	var text := prompt.trim_prefix("E 길게: ")
	var has_key := text != prompt
	var tw := game.font.get_string_size(game.relabel(text), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var total := tw + (40 if has_key else 0)
	var x := vs.x * 0.5 - total * 0.5
	var y := vs.y * 0.5 + 96
	_panel(Rect2(x - 14, y - 26, total + 28, 40 + (10 if p.interact_ratio() > 0.0 else 0)), Color(0, 0, 0, 0), 0.6)
	if has_key:
		_key(Vector2(x, y), game.key_label("interact"))
		x += 40
	_text(Vector2(x, y), text, 17, Color("f2d14b"))
	var ratio := p.interact_ratio()
	if ratio > 0.0:
		_bar(Rect2(vs.x * 0.5 - total * 0.5, y + 8, total, 6), ratio, Color("f2d14b"))


## Held by a zombie: a shaking "붙잡혔다!" with the struggle key and bar.
func _draw_grab(vs: Vector2) -> void:
	var p := game.player
	var prog := p.grab.progress if p.grab else maxf(p.net_grab, 0.0)
	var jit := Vector2(sin(_time * 53.0), cos(_time * 47.0)) * 3.0
	var y := vs.y * 0.5 + 92
	_panel(Rect2(vs.x * 0.5 - 170, y - 34, 340, 74), Color("ff4a3a"), 0.78)
	_text(Vector2(0, y) + jit, "붙잡혔다!", 26, Color("ff6a5a"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var key := game.key_label("roll")
	var line := "연타해서 뿌리치기 · 동료가 때려도 풀린다"
	var tw := game.font.get_string_size(game.relabel(line), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var x := vs.x * 0.5 - (tw + 40 + 6 * key.length()) * 0.5
	var kw := _key(Vector2(x, y + 24), key, 15)
	_text(Vector2(x + kw + 8, y + 24), line, 15, Color(1, 1, 1, 0.9))
	_bar(Rect2(vs.x * 0.5 - 150, y + 34, 300, 8), prog, Color("f2d14b"))


## First-run guide: the current step (key badge + what to do, n/N) and any
## one-shot tip, bottom centre above the item bar.
func _draw_guide(vs: Vector2) -> void:
	if game.ended or game.in_menu():
		return
	var y := vs.y - 118.0
	var g := game.guide
	# Steps are for the calm of day; at dusk and night "지금 할 일" leads.
	var calm := game.cycle.phase == DayNightCycle.Phase.DAY and not game.cycle.is_dusk()
	if g and not g.is_done() and calm:
		var st := g.current()
		var key := game.relabel(str(st.get("key", "")))
		var text := game.relabel(str(st.get("text", "")))
		var head := "처음 하는 사람을 위한 안내 %d/%d" % [g.index + 1, g.steps.size()]
		var kw := game.font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 22 if key != "" else 0.0
		var tw := game.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var w := maxf(kw + tw + 36, 340)
		var r := Rect2(vs.x * 0.5 - w * 0.5, y - 50, w, 58)
		_panel(r, Color("5fd0ff"), 0.7)
		_text(r.position + Vector2(16, 19), head, 12, Color("8fe0ff"))
		_text(r.position + Vector2(r.size.x - 104, 19), "%s 안내 끄기" % game.key_label("guide_skip"), 11, Color(1, 1, 1, 0.45))
		var x := r.position.x + 16
		if key != "":
			x += _key(Vector2(x, r.position.y + 44), key, 14) + 10
		_text(Vector2(x, r.position.y + 44), text, 16, Color.WHITE)
		y -= 66
	if game.tip_time > 0.0 and game.tip_text != "":
		var tip := game.relabel(game.tip_text)
		var a := clampf(game.tip_time, 0.0, 1.0)
		# Bottom left, above the noise bar: off the middle of the screen.
		var w := 360.0
		var lines := ceili(game.font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x / (w - 52)) + 0.0
		var h := 26.0 + lines * 19.0
		var r := Rect2(10, vs.y - 176 - h, w, h)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.09, 0.05, 0.75 * a)
		sb.set_corner_radius_all(8)
		sb.border_color = Color(0.95, 0.82, 0.3, 0.5 * a)
		sb.set_border_width_all(1)
		_canvas.draw_style_box(sb, r)
		_icon_tip(r.position + Vector2(20, 20), a)
		_canvas.draw_multiline_string_outline(game.font, r.position + Vector2(38, 24), tip,
			HORIZONTAL_ALIGNMENT_LEFT, w - 52, 14, -1, 4, Color(0, 0, 0, 0.7 * a))
		_canvas.draw_multiline_string(game.font, r.position + Vector2(38, 24), tip,
			HORIZONTAL_ALIGNMENT_LEFT, w - 52, 14, -1, Color(1, 0.95, 0.8, a))


func _icon_tip(c: Vector2, a: float) -> void:
	_canvas.draw_circle(c, 10, Color(0.95, 0.78, 0.25, a))
	_canvas.draw_string(game.font, c + Vector2(-10, 6), "!", HORIZONTAL_ALIGNMENT_CENTER, 20, 16, Color(0.1, 0.08, 0.02, a))


func _draw_messages(vs: Vector2) -> void:
	var my := vs.y - 108.0
	for k in range(_messages.size() - 1, -1, -1):
		var m := _messages[k]
		var a := clampf(float(m["t"]), 0.0, 1.0)
		var tw := game.font.get_string_size(m["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.07, 0.09, 0.55 * a)
		sb.set_corner_radius_all(6)
		_canvas.draw_style_box(sb, Rect2(vs.x - tw - 34, my - 18, tw + 22, 25))
		_text(Vector2(vs.x - tw - 23, my), m["text"], 15, Color(1, 1, 1, a))
		my -= 29


func _draw_crosshair() -> void:
	if game.ended or game.in_menu() or _paused or game.player.stats.is_downed:
		return
	var m := _canvas.get_local_mouse_position()
	var gun := game.player.weapon == "gun"
	var spread := 7.0 + (8.0 if gun and game.player.loadout.gun == "shotgun" else 0.0)
	var col := Color(1, 1, 1, 0.85)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_canvas.draw_line(m + d * spread, m + d * (spread + 7), Color(0, 0, 0, 0.6), 4.0)
		_canvas.draw_line(m + d * spread, m + d * (spread + 7), col, 2.0)
	_canvas.draw_circle(m, 1.6, col)
	if _marker_t > 0.0:
		var mc := Color("ffd24a") if _marker_kill else Color(1, 1, 1)
		var e := 6.0 + (1.0 - _marker_t / 0.16) * 4.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_canvas.draw_line(m + d * e, m + d * (e + 6), mc, 2.5)


func _draw_pause(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.6))
	_draw_controls(vs, "일시정지", "Esc 계속하기 · O 설정 (그래픽·소리·키 바꾸기)")


## The controls overview ([ControlsSheet]) in three columns with the
## player's own keys: on the pause screen and while H is held.
func _draw_controls(vs: Vector2, title: String, foot: String) -> void:
	var cols := [[0, 1], [2, 3], [4, 5, 6]]
	var col_w := minf(370.0, (vs.x - 80.0) / 3.0)
	var row_h := 25.0
	var head_h := 32.0
	var tallest := 0.0
	for c in cols:
		var h := 0.0
		for gi: int in c:
			h += head_h + (ControlsSheet.GROUPS[gi]["rows"] as Array).size() * row_h + 8.0
		tallest = maxf(tallest, h)
	var w := col_w * 3.0 + 48.0
	var r := Rect2(vs.x * 0.5 - w * 0.5, maxf(16.0, vs.y * 0.5 - (tallest + 120.0) * 0.5), w, tallest + 120.0)
	_panel(r, Color(0, 0, 0, 0), 0.92)
	_text(Vector2(r.position.x, r.position.y + 46), title, 32, Color.WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var label := func(a: String) -> String: return game.key_label(a)
	for ci in cols.size():
		var x: float = r.position.x + 24.0 + ci * col_w
		var y: float = r.position.y + 84.0
		for gi: int in cols[ci]:
			var g: Dictionary = ControlsSheet.GROUPS[gi]
			_text(Vector2(x, y + 4), str(g["title"]), 16, Color("f2d14b"))
			_canvas.draw_line(Vector2(x, y + 11), Vector2(x + col_w - 24, y + 11), Color(1, 1, 1, 0.12), 1.0)
			y += head_h
			for row in g["rows"]:
				var key := ControlsSheet.key_text(row[0], label)
				var kw := maxf(_key(Vector2(x, y), key, 12), 58.0)
				_text(Vector2(x + kw + 8, y), str(row[1]), 14, Color(1, 1, 1, 0.88), col_w - kw - 30)
				y += row_h
			y += 8.0
	_text(Vector2(r.position.x, r.end.y - 18), foot, 14, Color(1, 1, 1, 0.6), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_profession_select(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.78))
	var first := game.roster.characters.is_empty()
	_text(Vector2(0, vs.y * 0.18), "처음 오셨군요! 어떤 직업으로 살아남을까?" if first else "새 캐릭터: 어떤 직업으로 키울까?", 34, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var sub := "한 번 정하면 이 캐릭터의 직업은 바뀌지 않는다. 판을 거듭할수록 레벨이 올라 그 직업다워진다."
	_text(Vector2(0, vs.y * 0.18 + 36), sub, 16,
		Color(1, 1, 1, 0.75), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_card_rects.clear()
	var n := Profession.IDS.size()
	var w := minf(260.0, (vs.x - 80) / n - 16)
	var h := 400.0
	var x0 := vs.x * 0.5 - (w * n + 16 * (n - 1)) * 0.5
	var y0 := vs.y * 0.18 + 60
	var defs := game.balance.dict("professions")
	var mouse := _canvas.get_local_mouse_position()
	for i in n:
		var p := Profession.from_defs(defs, Profession.IDS[i])
		var r := Rect2(x0 + i * (w + 16), y0, w, h)
		_card_rects.append(r)
		var hover := r.has_point(mouse)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.13, 0.16, 0.96) if not hover else Color(0.2, 0.22, 0.28, 0.98)
		sb.set_corner_radius_all(12)
		sb.border_color = Color("f2d14b") if hover else Color(1, 1, 1, 0.1)
		sb.set_border_width_all(2)
		_canvas.draw_style_box(sb, r)
		_canvas.draw_circle(r.position + Vector2(w - 40, 40), 24, Color(1, 1, 1, 0.08))
		_icon(p.id, r.position + Vector2(w - 40, 40), 28)
		var kw := _key(r.position + Vector2(16, 48), str(i + 1), 16)
		_text(r.position + Vector2(24 + kw, 48), p.display_name(), 24, Color("f2d14b"))
		# What only this job does comes first, in gold: that is the job.
		var only := p.only_lines()
		var oy := 80.0
		if not only.is_empty():
			_text(r.position + Vector2(16, oy), "이 직업만", 13, Color("ffd24a"))
			oy += 20.0
			for line in only:
				_text(r.position + Vector2(16, oy), "★ " + line, 14, Color("ffe9a0"), w - 24)
				oy += 20.0
			oy += 8.0
		var lines := p.summary().split(", ")
		for k in lines.size():
			_text(r.position + Vector2(16, oy + k * 22), "· " + lines[k], 13, Color(1, 1, 1, 0.8), w - 24)
		var perks: Array = game.balance.dict("progression").get("perks", {}).get(p.id, [])
		var py := r.position.y + oy + 12 + lines.size() * 22
		_text(Vector2(r.position.x + 16, py), "레벨 보너스", 13, Color("9fe08a"))
		for k in perks.size():
			_text(Vector2(r.position.x + 16, py + 20 + k * 18), "Lv%d %s" % [int(perks[k].get("level", 0)), perks[k].get("text", "")],
				12, Color(1, 1, 1, 0.65), w - 24)
	_text(Vector2(0, y0 + h + 44), "숫자 1~4 또는 클릭으로 고르기" + (" · 잘 모르겠으면 1 간호사 (동료를 치료한다)" if first else ""),
		18, Color(1, 1, 1, 0.8), vs.x, HORIZONTAL_ALIGNMENT_CENTER)


## Start screen: how many survivors (1 = 솔로). More people, more zombies.
func _draw_team_select(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.8))
	_text(Vector2(0, vs.y * 0.16), "몇 명이서 버틸까?", 34, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(0, vs.y * 0.16 + 36), "사람이 많을수록 좀비도 많아지고 단단해진다. 빈자리는 동료 봇이 채운다.", 16,
		Color(1, 1, 1, 0.75), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_card_rects.clear()
	var defs := game.balance.dict("team_scaling")
	var titles := ["혼자 (솔로)", "둘이서", "셋이서", "넷이서"]
	var notes := [["봇 없이 나 혼자", "쓰러지면 살려줄 사람이 없다"], ["나 + 동료 봇 1명", ""],
		["나 + 동료 봇 2명", ""], ["나 + 동료 봇 3명", "좀비가 가장 많다"]]
	var n := 4
	var w := minf(250.0, (vs.x - 80) / n - 16)
	var h := 210.0
	var x0 := vs.x * 0.5 - (w * n + 16 * (n - 1)) * 0.5
	var y0 := vs.y * 0.16 + 70
	var mouse := _canvas.get_local_mouse_position()
	for i in n:
		var sc := TeamScaling.from_defs(defs, i + 1)
		if game.zombie_difficulty:
			game.zombie_difficulty.apply(sc)
		var r := Rect2(x0 + i * (w + 16), y0, w, h)
		_card_rects.append(r)
		var hover := r.has_point(mouse)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.13, 0.16, 0.96) if not hover else Color(0.2, 0.22, 0.28, 0.98)
		sb.set_corner_radius_all(12)
		sb.border_color = Color("f2d14b") if hover else Color(1, 1, 1, 0.1)
		sb.set_border_width_all(2)
		if i == 3:
			sb.border_color = Color("f2d14b") if hover else Color(0.62, 0.88, 0.54, 0.7)
		_canvas.draw_style_box(sb, r)
		if i == 3:
			_text(Vector2(r.position.x, r.end.y - 12), "추천 · Enter", 14, Color("9fe08a"), r.size.x - 14, HORIZONTAL_ALIGNMENT_RIGHT)
		for k in i + 1:
			var c := r.position + Vector2(w - 26 - k * 22, 34)
			_canvas.draw_circle(c + Vector2(0, -7), 6, Color(1, 1, 1, 0.8))
			_canvas.draw_rect(Rect2(c + Vector2(-7, 0), Vector2(14, 14)), Color(1, 1, 1, 0.8))
		var kw := _key(r.position + Vector2(16, 48), str(i + 1), 16)
		_text(r.position + Vector2(24 + kw, 48), titles[i], 22, Color("f2d14b"))
		_text(r.position + Vector2(16, 82), notes[i][0], 14, Color(1, 1, 1, 0.9), w - 28)
		_text(r.position + Vector2(16, 104), notes[i][1], 14, Color(1, 1, 1, 0.65), w - 28)
		var y := r.position.y + 136
		_text(Vector2(r.position.x + 16, y), "좀비 수 ×%.2f" % sc.zombie_mul, 15, Color(1, 0.75, 0.7))
		_text(Vector2(r.position.x + 16, y + 22), "좀비 체력 ×%.2f · 공격 ×%.2f" % [sc.hp_mul, sc.damage_mul], 14, Color(1, 0.75, 0.7, 0.85))
		if not sc.start_bonus.is_empty():
			var parts: Array[String] = []
			for item in sc.start_bonus:
				parts.append("%s %d" % [Game.ITEM_NAMES.get(item, item), int(sc.start_bonus[item])])
			_text(Vector2(r.position.x + 16, y + 44), "시작 보너스: " + ", ".join(parts), 13, Color("9fe08a"), w - 28)
	var mixes := {"balanced": "골고루 (직업 모두 한 명씩)", "same": "나와 같은 직업끼리", "random": "무작위"}
	var my := y0 + h + 40
	var who := "%s · %s Lv%d" % [game.profile.name, Profession.from_defs(game.balance.dict("professions"), game.profile.profession).display_name(),
		game.profile.level(game.balance.dict("progression"))] if game.profile else ""
	_text(Vector2(0, my), "내 캐릭터: " + who, 17, Color("f2d14b"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var mw := _key(Vector2(vs.x * 0.5 - 170, my + 34), "M", 15)
	_text(Vector2(vs.x * 0.5 - 160 + mw, my + 34), "동료 직업: " + str(mixes.get(game.team_mix, game.team_mix)), 17, Color.WHITE)
	var bk := game.bot_skill
	var skill_col := {"rookie": Color("ffb08a"), "normal": Color.WHITE, "veteran": Color("9fe08a")}
	var bw := _key(Vector2(vs.x * 0.5 - 170, my + 62), "B", 15)
	_text(Vector2(vs.x * 0.5 - 160 + bw, my + 62), "동료 봇 실력: " + bk.display_name, 17, skill_col.get(bk.id, Color.WHITE))
	_text(Vector2(0, my + 86), bk.line, 14, Color(1, 1, 1, 0.7), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var zd := game.zombie_difficulty
	if zd:
		var diff_col := {"easy": Color("9fe08a"), "normal": Color.WHITE, "hard": Color("ff8a7a")}
		var dw := _key(Vector2(vs.x * 0.5 - 170, my + 118), "D", 15)
		_text(Vector2(vs.x * 0.5 - 160 + dw, my + 118), "좀비 난이도: " + zd.display_name, 17, diff_col.get(zd.id, Color.WHITE))
		_text(Vector2(0, my + 142), zd.line, 14, Color(1, 1, 1, 0.7), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	my += 108
	_text(Vector2(0, my + 70), "Enter: 넷이서 바로 시작 · 숫자 1~4 또는 클릭으로 고르기", 18, Color(1, 1, 1, 0.8), vs.x, HORIZONTAL_ALIGNMENT_CENTER)


## A bot's ask (봇 제안) waiting on me: who asks, what, Y yes · N no.
func _draw_bot_ask(vs: Vector2) -> void:
	var a := game.voice.mine
	if a.is_empty() or float(a["t"]) <= 0.0:
		return
	var who: Survivor = game.survivors[clampi(int(a["from"]), 0, game.survivors.size() - 1)]
	var w := 460.0
	# Right side, under the barricade panel: the top centre belongs to the
	# day bar, disaster texts and "처음 보는 적".
	var r := Rect2(vs.x - w - 14, 212, w, 78)
	_panel(r, Color("ffe7a8"), 0.88)
	_text(r.position + Vector2(16, 26), "%s: “%s”" % [who.display_name, str(a["text"])], 17, Color("ffe7a8"), w - 70)
	_text(r.position + Vector2(16, 26), "%d초" % ceili(float(a["t"])), 13, Color(1, 1, 1, 0.6), w - 32, HORIZONTAL_ALIGNMENT_RIGHT)
	var kx := r.position.x + 16
	kx += _key(Vector2(kx, r.position.y + 60), game.key_label("trade_yes"), 13) + 6
	_text(Vector2(kx, r.position.y + 60), "좋아", 14, Color("9fe6a0"))
	kx += 50
	kx += _key(Vector2(kx, r.position.y + 60), game.key_label("trade_no"), 13) + 6
	_text(Vector2(kx, r.position.y + 60), "아니", 14, Color("ff9a8a"))


func _draw_workbench(vs: Vector2) -> void:
	var p := game.player
	if game.in_menu() or p.stats.is_downed or game.ended or game.inventory_open or game.supplies.near_bench(p, 3.2) == null:
		return
	var book := game.recipes
	var w := 380.0
	var g := game.guide
	if g and not g.is_done() and not game.bench_opened and str(g.current().get("id", "")) != "craft":
		# First run: a one-line sign instead of 21 recipes over the screen.
		var cr := Rect2(vs.x - 300 - 14, 150, 300, 36)
		_bench_rect = cr
		_panel(cr, Color("f2d14b"))
		var kw := _key(Vector2(cr.position.x + 12, cr.position.y + 24), game.key_label("craft_next"), 13)
		_text(Vector2(cr.position.x + 22 + kw, cr.position.y + 24), "작업대: 제작 목록 펼치기", 15, Color("f2d14b"))
		return
	# What can be made now comes first; blueprints not yet earned are only counted.
	var shown := game.bench_shown(p)
	var ready := game.bench_ready(p)
	var listed: Array[String] = ready.duplicate()
	for id in shown:
		if not ready.has(id):
			listed.append(id)
	var hidden := book.order.size() - shown.size()
	var rows := 10
	var x := vs.x - w - 14
	# Under the barricade / night-post panel and its hint line.
	var y := maxf(150.0, _right_y + 30.0)
	rows = clampi(int((vs.y - 230.0 - y - 190.0) / 24.0), 4, rows)  # Room for the messages below.
	var sel_i := maxi(listed.find(p.craft_choice), 0)
	var first := clampi(sel_i - rows / 2, 0, maxi(listed.size() - rows, 0))
	var window := listed.slice(first, first + rows)
	var heads := 0
	if window.any(func(id: String) -> bool: return ready.has(id)) or ready.is_empty():
		heads += 1
	if window.any(func(id: String) -> bool: return not ready.has(id)):
		heads += 1
	_bench_rect = Rect2(x, y, w, 50 + 24 * window.size() + 20 * heads + (20 if hidden > 0 else 0) + 76)
	_bench_rows.clear()
	_panel(_bench_rect, Color("f2d14b"))
	_text(Vector2(x + 12, y + 26), "작업대 · %s/%s 또는 클릭으로 고르기 · %s 길게 만들기" % [game.key_label("craft_next"), game.key_label("craft_prev"), game.key_label("interact")], 14, Color("f2d14b"))
	var cy := y + 50
	if ready.is_empty():
		_text(Vector2(x + 10, cy), "— 지금 만들 수 있는 것 없음 · 재료를 보관함에 모으자", 12, Color(1, 0.75, 0.6, 0.9))
		cy += 20
	var last_head := ""
	for id: String in window:
		var head := "ready" if ready.has(id) else "short"
		if head != last_head:
			last_head = head
			if head == "ready":
				_text(Vector2(x + 10, cy), "— 지금 만들 수 있음 (%d)" % ready.size(), 12, Color(0.6, 1.0, 0.65, 0.9))
			else:
				_text(Vector2(x + 10, cy), "— 재료 부족 (%d)" % (listed.size() - ready.size()), 12, Color(0.6, 0.85, 1.0, 0.75))
			cy += 20
		var ok := head == "ready"
		var sel := id == p.craft_choice
		var col := Color(1, 1, 1, 0.95) if ok else Color(1, 1, 1, 0.42)
		var row := Rect2(x + 4, cy - 17, w - 8, 23)
		_bench_rows.append([row, id])
		if sel:
			_canvas.draw_rect(row, Color(0.95, 0.8, 0.3, 0.25))
		_text(Vector2(x + 12, cy), ("▶ " if sel else "   ") + book.display_name(id), 15, col)
		var right := ""
		if ok:
			var cost := book.cost(id)
			var parts: Array[String] = []
			for item in cost:
				parts.append("%s %d" % [Game.ITEM_NAMES.get(item, item), int(cost[item])])
			right = ", ".join(parts)
		else:
			var miss := book.missing(game.supplies.pool(p), id)
			var parts: Array[String] = []
			for item in miss:
				parts.append("%s %d" % [Game.ITEM_NAMES.get(item, item), int(miss[item])])
			right = ("%s 더" % ", ".join(parts)) if not parts.is_empty() else game.craft_blocker(p, id)
		_text(Vector2(x + 12, cy), right, 13, col if ok else Color(1, 0.7, 0.6, 0.6), w - 24, HORIZONTAL_ALIGNMENT_RIGHT)
		cy += 24
	if hidden > 0:
		_text(Vector2(x + 10, cy), "설계도로 여는 것 %d개 더 (지역 클리어·거인·헬기 보급)" % hidden, 12, Color(1, 0.6, 0.5, 0.6))
		cy += 20
	# What the selected recipe does.
	var r := book.get_recipe(p.craft_choice)
	var lines: Array = [str(r.get("desc", "")), ""]
	var wid := str(r.get("weapon", ""))
	if wid != "":
		lines = _weapon_lines(wid)
	var why := game.craft_blocker(p, p.craft_choice)
	_canvas.draw_line(Vector2(x + 10, cy - 8), Vector2(x + w - 10, cy - 8), Color(1, 1, 1, 0.15))
	_text(Vector2(x + 12, cy + 10), game.relabel(str(lines[0])), 13, Color(1, 1, 1, 0.9), w - 24)
	_text(Vector2(x + 12, cy + 28), game.relabel(str(lines[1])), 13, Color(1, 1, 1, 0.7), w - 24)
	if why == "설계도 필요":
		why = "설계도 필요: 지역 클리어·거인·헬기 보급에서 얻는다"
	if why != "":
		_text(Vector2(x + 12, cy + 46), why, 13, Color("ff9a8a"), w - 24)
	else:
		_text(Vector2(x + 12, cy + 46), "%s 길게 %.1f초" % [game.key_label("interact"), p._craft_seconds()], 13, Color(0.6, 1.0, 0.65, 0.85), w - 24)


## True when the mouse is over the open workbench list (clicks pick, not swing).
func mouse_on_bench() -> bool:
	return not _bench_rows.is_empty() and _bench_rect.has_point(_canvas.get_local_mouse_position())


## Recipe id of the workbench row under [param at] ("" when none).
func bench_row_at(at: Vector2) -> String:
	for r in _bench_rows:
		if (r[0] as Rect2).has_point(at):
			return str(r[1])
	return ""


## Two-line summary of weapon or armour [param id] for the workbench:
## name, damage and loudness, then what it is good at.
func _weapon_lines(id: String) -> Array:
	var d := game.balance.dict("weapons." + id)
	if d.is_empty():
		d = game.balance.dict("armor." + id)
		return [str(d.get("name", id)) + " (몸에 입는다)", str(d.get("desc", ""))]
	var noise := float(d.get("noise", 0.0))
	var loud := "조용함" if noise < 0.5 else ("시끄러움" if noise < 3.0 else "아주 시끄러움")
	var dmg := int(float(d.get("damage", 0)) * maxi(int(d.get("pellets", 1)), 1))
	return ["%s · 한 번에 피해 %d · %s" % [d.get("name", id), dmg, loud], str(d.get("desc", ""))]


## "지금 할 일": the one thing to do now, under the team list. At dusk and
## night, when the player is outside, an arrow points at the shelter.
func _draw_now(at: Vector2, vs: Vector2) -> float:
	if game.in_menu() or game.ended:
		return at.y
	var f := now_facts()
	var task := NowTask.pick(f, game.balance.dict("now_task"))
	var text := game.relabel(str(task.get("text", "")))
	if text == "" or str(task.get("key", "")) == "downed":
		return at.y
	if str(task.get("kind", "")) == "shelter":
		var sh: Shelter = f["_shelter"]
		_draw_marker(vs, sh.rect.get_center(), "은신처 · " + sh.name, Color("9fe08a"))
	var urgent := str(task.get("key", "")) in ["mate_downed", "infected", "infected_antidote", "dusk_go", "night_out"]
	var accent := Color("ff8a5c") if urgent else Color("9fe08a")
	var w := 300.0
	var lines := ceili(game.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x / (w - 24))
	var h := 30.0 + 20.0 * lines
	_panel(Rect2(at, Vector2(w, h)), accent, 0.78)
	var blink := 0.75 + 0.25 * sin(_time * 6.0) if urgent else 1.0
	_text(at + Vector2(12, 18), "▶ 지금 할 일", 12, Color(accent.r, accent.g, accent.b, blink))
	_text(at + Vector2(w - 92, 18), "%s 숨기기" % game.key_label("toggle_goals"), 11, Color(1, 1, 1, 0.4), 82, HORIZONTAL_ALIGNMENT_RIGHT)
	_canvas.draw_multiline_string_outline(game.font, at + Vector2(12, 39), text, HORIZONTAL_ALIGNMENT_LEFT, w - 24, 16, -1, 4, Color(0, 0, 0, 0.6))
	_canvas.draw_multiline_string(game.font, at + Vector2(12, 39), text, HORIZONTAL_ALIGNMENT_LEFT, w - 24, 16, -1, Color.WHITE)
	return at.y + h


## What [NowTask] looks at, from the player's side of the game.
func now_facts() -> Dictionary:
	var p := game.player
	var c := game.cycle
	var phase := "night" if c.phase == DayNightCycle.Phase.NIGHT else ("dusk" if c.is_dusk() else "day")
	var here := game.world.shelter_at(p.plane_pos())
	# With "다 같이 내 건물로" (G) the team comes to whatever building I am in.
	var sh: Shelter = here if here and (phase == "night" or game.team_together) else game.night_shelter_for(p)
	var bare := ""
	var weakest := ""
	var low := INF
	for b in sh.barricades:
		if b.state.planks() == 0 and bare == "":
			bare = b.label
		if b.state.can_repair() and b.state.hp < low:
			low = b.state.hp
			weakest = b.label
	var mate := ""
	for s in game.survivors:
		if s != p and s.stats.is_downed and not s.stats.is_dead and s.carried_by == null and s.self_revive_in <= 0.0:
			mate = s.display_name
			break
	var goal := ""
	if game.goals:
		for g in game.goals.goals:
			if not g["done"]:
				goal = str(g.get("text", ""))
				var count := int(g.get("count", 1))
				if count > 1 and g["kind"] != "board":
					goal += " (%d/%d)" % [int(g["progress"]), count]
				break
	return {"me_downed": p.stats.is_downed, "mate_downed": mate, "infected": p.stats.infected,
		"antidote": game.supplies.have(p, "antidote"), "starving": p.stats.hunger < p.stats.max_hunger * 0.2,
		"food": game.supplies.have(p, "food"), "phase": phase, "in_shelter": here != null and here == sh,
		"shelter": sh.name, "bare": bare, "planks": game.supplies.have(p, "planks"), "weakest": weakest,
		"goal": goal, "calm": ceili(game.night_calm_left()), "_shelter": sh}


## "★ 내 역할": the job-shaped thing to do now ([RoleDuty]), under 지금 할 일.
func _draw_role(at: Vector2) -> float:
	if game.in_menu() or game.ended or game.player.stats.is_downed:
		return at.y
	var p := game.player
	var task := RoleDuty.pick(p.profession.id, role_facts(), game.balance.dict("role_duty"))
	var text := game.relabel(str(task.get("text", "")))
	if text == "":
		return at.y
	var w := 300.0
	var lines := ceili(game.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x / (w - 24))
	var h := 28.0 + 19.0 * lines
	var gold := Color("ffd24a")
	_panel(Rect2(at, Vector2(w, h)), gold, 0.7)
	_text(at + Vector2(12, 17), "★ 내 역할 · %s" % p.profession.display_name(), 12, gold)
	_canvas.draw_multiline_string_outline(game.font, at + Vector2(12, 37), text, HORIZONTAL_ALIGNMENT_LEFT, w - 24, 15, -1, 4, Color(0, 0, 0, 0.6))
	_canvas.draw_multiline_string(game.font, at + Vector2(12, 37), text, HORIZONTAL_ALIGNMENT_LEFT, w - 24, 15, -1, Color("fff3c8"))
	return at.y + h


## What [RoleDuty] looks at, for the player's own job.
func role_facts() -> Dictionary:
	var p := game.player
	var job := p.profession
	var f := {}
	match job.id:
		"nurse":
			var hurt: Array = []
			for o in _hurt_mates(job.bonus("sight_hurt")):
				hurt.append({"name": o.display_name, "hp": o.stats.hp / maxf(o.stats.max_hp, 1.0), "infected": o.stats.infected})
			f = {"hurt": hurt, "med": game.supplies.have(p, "med"), "first_aid_ready": p.first_aid_left <= 0.0}
		"courier":
			var groups := _loot_groups(job.bonus("sight_loot"))
			var short := ""
			for item in ["med", "ammo", "planks", "food"]:
				var n := game.stash.count(item)
				for s in game.survivors:
					n += s.bag.count(item)
				if n == 0:
					short = str(Game.ITEM_NAMES.get(item, item))
					break
			f = {"team_short": short}
			if not groups.is_empty():
				f["loot_place"] = groups[0]["name"]
				f["loot_count"] = groups[0]["count"]
		"carpenter":
			var nf := now_facts()
			var sh: Shelter = nf["_shelter"]
			var extra := RoleDuty.extra_planks(job)
			var weak: Barricade = null
			var more := ""
			for b in sh.barricades:
				if b.state.can_repair() and (weak == null or b.state.hp < weak.state.hp):
					weak = b
				elif more == "" and b.state.can_repair(extra):
					more = b.label
			f = {"planks": game.supplies.have(p, "planks"), "phase": nf["phase"], "can_reinforce": more}
			if weak:
				f["weak"] = weak.label
				f["weak_planks"] = weak.state.planks()
		"reservist":
			var near := game.balance.f("roles.threat_radius", 6.0)
			var best := ""
			var most := 0
			for s in game.survivors:
				if s == p or s.stats.is_dead:
					continue
				var c := 0
				for z in game.zombies:
					if z.plane_pos().distance_to(s.plane_pos()) <= near:
						c += 1
				if c > most:
					most = c
					best = s.display_name
			f = {"ammo": game.supplies.have(p, "ammo"), "ammo_low": int(game.balance.f("roles.ammo_low", 6.0))}
			if most >= int(game.balance.f("roles.threat_min", 2.0)):
				f["threat_mate"] = best
				f["threat_count"] = most
	return f


## Teammates a 간호사 would go to, within [param radius] m (worst first not
## guaranteed).
func _hurt_mates(radius: float) -> Array[Survivor]:
	var out: Array[Survivor] = []
	var p := game.player
	var below := p.profession.mul("treat_below")
	for o in game.survivors:
		if o == p or o.stats.is_dead or o.stats.is_downed:
			continue
		if o.plane_pos().distance_to(p.plane_pos()) > radius:
			continue
		if RoleDuty.needs_care(o.stats.hp, o.stats.max_hp, o.stats.infected, p.cures_with_med(), below):
			out.append(o)
	return out


## Places with loot left within [param radius] m for a 배달기사: one entry per
## building (or per spot outside), nearest first: {name, count, at}.
func _loot_groups(radius: float) -> Array:
	var me := game.player.plane_pos()
	var by := {}
	for spot in game.world.loot_spots:
		if not is_instance_valid(spot) or not spot.has_loot():
			continue
		var at := spot.plane_pos()
		var d := at.distance_to(me)
		if d > radius:
			continue
		var sh := game.world.shelter_at(at)
		var key := sh.name if sh else spot.label
		if not by.has(key):
			by[key] = {"name": key, "count": 0, "at": sh.rect.get_center() if sh else at, "d": d}
		by[key]["count"] += 1
		by[key]["d"] = minf(float(by[key]["d"]), d)
	var out: Array = by.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) < float(b["d"]))
	return out


## What only my job sees ([RoleDuty]): hurt teammates for a 간호사, places
## with loot for a 배달기사, every opening's planks for a 목수, zombies behind
## walls and in the dark for a 예비군.
func _draw_role_sight(vs: Vector2) -> void:
	var p := game.player
	if game.in_menu() or game.ended or p.stats.is_downed:
		return
	var job := p.profession
	var cam := game.camera
	match job.id:
		"nurse":
			for o in _hurt_mates(job.bonus("sight_hurt")):
				var tag := "감염" if o.stats.infected else "%d%%" % int(round(o.stats.hp / maxf(o.stats.max_hp, 1.0) * 100.0))
				var col := Color("ff7ab8") if o.stats.infected else Color("ff5a5a")
				var wp := World.to3(o.plane_pos(), 2.6)
				var sp := cam.unproject_position(wp)
				# Off screen the teammate arrow ([method _draw_mates]) says it.
				if not cam.is_position_behind(wp) and Rect2(Vector2.ZERO, vs).has_point(sp):
					_cross(sp + Vector2(0, -6), 9.0, col)
					_text(sp + Vector2(-50, 22), "%s %s" % [o.display_name, tag], 13, col, 100, HORIZONTAL_ALIGNMENT_CENTER)
		"courier":
			var groups := _loot_groups(job.bonus("sight_loot"))
			for k in mini(groups.size(), int(game.balance.f("roles.loot_marks", 4.0))):
				var g: Dictionary = groups[k]
				var wp := World.to3(g["at"], 3.2)
				var sp := cam.unproject_position(wp)
				var col := Color("ffd24a")
				if not cam.is_position_behind(wp) and Rect2(Vector2.ZERO, vs).has_point(sp):
					_canvas.draw_circle(sp, 7.0, Color(0, 0, 0, 0.5))
					_canvas.draw_circle(sp, 5.0, col)
					_text(sp + Vector2(-70, -12), "물자 %d · %s" % [int(g["count"]), g["name"]], 13, col, 140, HORIZONTAL_ALIGNMENT_CENTER)
				elif k == 0:
					# Off screen: only the nearest gets an edge arrow (no clutter).
					_draw_marker(vs, g["at"], "물자 %d" % int(g["count"]), Color(col, 0.85))
		"carpenter":
			var sh: Shelter = now_facts()["_shelter"]
			if sh.rect.get_center().distance_to(p.plane_pos()) > game.balance.f("roles.plank_sight", 26.0):
				return
			for b in sh.barricades:
				var wp := World.to3(b.center(), 2.0)
				var sp := cam.unproject_position(wp)
				if cam.is_position_behind(wp) or not Rect2(Vector2.ZERO, vs).has_point(sp):
					continue
				var n := b.state.planks()
				var col := Color("ffd24a") if b.state.reinforced() else (Color("ff6040") if n == 0 else (Color("ffb060") if b.state.can_repair() else Color("9fe08a")))
				var t := "%s %s/%d" % [b.label, _plank_text(b.state), b.state.max_planks]
				_canvas.draw_rect(Rect2(sp + Vector2(-46, -14), Vector2(92, 20)), Color(0, 0, 0, 0.55))
				_text(sp + Vector2(-46, 1), t, 13, col, 92, HORIZONTAL_ALIGNMENT_CENTER)
		"reservist":
			var r := job.bonus("sight_zombies")
			var me := p.plane_pos()
			for z in game.zombies:
				if not is_instance_valid(z) or z.plane_pos().distance_to(me) > r:
					continue
				var wp := World.to3(z.plane_pos(), 1.0)
				var sp := cam.unproject_position(wp)
				if cam.is_position_behind(wp) or not Rect2(Vector2.ZERO, vs).has_point(sp):
					continue
				var a := 0.55 + 0.3 * sin(_time * 5.0)
				_canvas.draw_arc(sp, 11.0, 0, TAU, 16, Color(1, 0.25, 0.2, a), 2.0)
				_canvas.draw_circle(sp, 3.5, Color(1, 0.3, 0.25, a))


## A plus sign (적십자) centred on [param c].
func _cross(c: Vector2, r: float, col: Color) -> void:
	_canvas.draw_circle(c, r + 4.0, Color(1, 1, 1, 0.85))
	_canvas.draw_rect(Rect2(c + Vector2(-r * 0.32, -r * 0.85), Vector2(r * 0.64, r * 1.7)), col)
	_canvas.draw_rect(Rect2(c + Vector2(-r * 0.85, -r * 0.32), Vector2(r * 1.7, r * 0.64)), col)


## The results screen's "직업 활약" cell: the job's own count, in its words.
func role_result(s: Survivor) -> String:
	match s.profession.id:
		"nurse": return "치료 %d" % s.stats.role_done
		"courier": return "물자 %d" % s.stats.items_found
		"carpenter": return "판자 %d" % s.stats.role_done
		"reservist": return "사격 처치 %d" % s.stats.role_done
	return "-"


## "처음 보는 적" card: name, what it does, how to deal with it. Right
## edge under the barricade panel, so the middle of the screen (the player
## and what is coming at them) stays clear.
func _draw_meet(vs: Vector2) -> void:
	if game.meet_time <= 0.0 or game.meet_card.is_empty() or game.in_menu() or game.ended:
		return
	var c := game.meet_card
	var a := clampf(game.meet_time, 0.0, 1.0)
	var slide := clampf((game.balance.f("tutorial.meet_seconds", 6.0) - game.meet_time) / 0.25, 0.0, 1.0)
	var w := 300.0
	var tw := w - 62
	var desc := game.relabel(str(c.get("desc", "")))
	var tip := game.relabel("대처: ") + game.relabel(str(c.get("tip", "")))
	var dl := maxi(ceili(game.font.get_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / tw), 1)
	var tl := maxi(ceili(game.font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / tw), 1)
	var h := 36.0 + 17.0 * (dl + tl)
	var x := lerpf(vs.x + 10, vs.x - w - 10, ease(slide, 0.4))
	var top := _right_y + 8
	if _bench_rect.has_area():
		if _bench_rect.size.y < 80:
			top = maxf(top, _bench_rect.end.y + 8)  # Under the one-line workbench sign.
		else:
			x -= _bench_rect.size.x + 4  # Beside the open recipe list.
	var r := Rect2(x, top, w, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.05, 0.05, 0.8 * a)
	sb.set_corner_radius_all(8)
	sb.border_color = Color(1, 0.42, 0.35, 0.7 * a)
	sb.set_border_width_all(1)
	_canvas.draw_style_box(sb, r)
	_icon("zombie", r.position + Vector2(25, 30), 18)
	_text(r.position + Vector2(48, 19), "처음 보는 적", 11, Color(1, 0.55, 0.5, a))
	_text(r.position + Vector2(130, 19), str(c.get("title", "")), 15, Color(1, 0.9, 0.85, a), w - 140)
	var y := r.position.y + 36
	for pair in [[desc, Color(1, 1, 1, 0.85 * a), dl], [tip, Color(0.7, 1, 0.65, a), tl]]:
		_canvas.draw_multiline_string_outline(game.font, Vector2(r.position.x + 48, y), pair[0],
			HORIZONTAL_ALIGNMENT_LEFT, tw, 13, -1, 4, Color(0, 0, 0, 0.7 * a))
		_canvas.draw_multiline_string(game.font, Vector2(r.position.x + 48, y), pair[0],
			HORIZONTAL_ALIGNMENT_LEFT, tw, 13, -1, pair[1])
		y += 17.0 * int(pair[2])


func _draw_goals(at: Vector2) -> void:
	if game.goals == null or game.cycle.phase != DayNightCycle.Phase.DAY:
		return
	var list := game.goals.goals
	_panel(Rect2(at, Vector2(300, 30 + 22 * list.size())))
	_text(at + Vector2(10, 21), "오늘의 목표 (%d/%d)" % [game.goals.done_count(), list.size()], 16, Color("f2d14b"))
	var gy := at.y + 44
	for g in list:
		var done: bool = g["done"]
		var count := int(g.get("count", 1))
		var prog := "" if done or count <= 1 or g["kind"] == "board" else " %d/%d" % [int(g["progress"]), count]
		_text(Vector2(at.x + 10, gy), ("✔ " if done else "□ ") + str(g.get("text", "")) + prog, 14,
			Color(0.6, 1.0, 0.6, 0.9) if done else Color(1, 1, 1, 0.9), 280)
		gy += 22


func _draw_crate_arrow(vs: Vector2) -> void:
	var c := game.crate
	if c == null or not is_instance_valid(c) or not c.has_loot():
		return
	_draw_marker(vs, c.plane_pos(), "보급 상자", Color("ff8a70"))


## Night "내 소음" meter over the player's head (outdoors only): fills while
## moving (slowly when walking), drains when still, red "들킴!" once spotted.
func _draw_stealth(_vs: Vector2) -> void:
	var p := game.player
	if not game.is_night() or p.stats.is_downed or game.ended or game.in_menu():
		return
	if game.world.shelter_at(p.plane_pos()) != null:
		return
	var sp := game.camera.unproject_position(p.global_position)
	var st := p.stealth
	var r := Rect2(sp + Vector2(-48, 44), Vector2(96, 10))
	var col := Color("7dff8a") if st.level < 0.5 else (Color("ffd24a") if st.level < 0.85 else Color("ff4a3a"))
	if st.spotted:
		col = Color("ff4a3a") if int(Time.get_ticks_msec() / 180) % 2 == 0 else Color("ffb0a0")
	_bar(r, st.level, col)
	var tag := "들킴!" if st.spotted else ("걷는 중" if p.walking else ("내 소음" if st.level > 0.02 else "숨음"))
	_text(r.position + Vector2(0, 28), tag, 14, col, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var lt := "손전등 켬 [%s]" % game.key_label("flashlight") if p.flashlight_on else "손전등 끔 [%s]" % game.key_label("flashlight")
	_text(r.position + Vector2(-40, 46), lt, 13, Color(1, 0.93, 0.7, 0.85) if p.flashlight_on else Color(0.7, 0.8, 1.0, 0.75), r.size.x + 80, HORIZONTAL_ALIGNMENT_CENTER)


## The call wheel while the middle mouse button (or Z) is held: eight calls
## around where it opened ([TeamCall]), the one under the mouse lit.
func _draw_ping_wheel() -> void:
	if not game.ping_wheel_open:
		return
	var c := game.ping_wheel_center
	var n := TeamCall.WHEEL.size()
	_canvas.draw_circle(c, 150, Color(0.04, 0.05, 0.08, 0.78))
	_canvas.draw_arc(c, 150, 0, TAU, 64, Color(1, 1, 1, 0.25), 2.0)
	_canvas.draw_circle(c, 22, Color(1, 1, 1, 0.12))
	for k in n:
		# Slice borders.
		var edge := TeamCall.wheel_dir(k).rotated(PI / n)
		_canvas.draw_line(c + edge * 26.0, c + edge * 146.0, Color(1, 1, 1, 0.08), 1.5)
	for k in n:
		var id: String = TeamCall.WHEEL[k]
		var pk := game.call_info(id)
		var col := Color(str(pk["color"]))
		var lit: bool = game.ping_wheel_choice == id
		var at: Vector2 = c + TeamCall.wheel_dir(k) * 96.0
		if lit:
			_canvas.draw_circle(at, 40, Color(col, 0.3))
		_canvas.draw_circle(at + Vector2(0, -12), 5, col)
		_text(at + Vector2(-70, 12), str(pk["text"]), 17 if lit else 15, col if lit else Color(col, 0.8), 140, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c + Vector2(-120, 176), "놓으면 부르기 · 가운데: 취소", 13, Color(1, 1, 1, 0.6), 240, HORIZONTAL_ALIGNMENT_CENTER)


## The team call bots are following now, above the bottom bar: what and
## how long.
func _draw_order(vs: Vector2, pk: Dictionary) -> void:
	if game.in_menu():
		return
	var who := game.ping_by
	var by := who.display_name if who and is_instance_valid(who) else ""
	var t := "동료 명령: %s%s  %d초 · 취소는 휠에서 '각자 움직여'" % ["%s → " % by if by != "" else "", pk.get("text", ""), int(ceil(game.ping_time_left))]
	var w := game.font.get_string_size(game.relabel(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24
	var y := vs.y - 150.0
	_canvas.draw_rect(Rect2(vs.x * 0.5 - w * 0.5, y - 18, w, 24), Color(0.03, 0.04, 0.06, 0.7))
	_text(Vector2(0, y), t, 14, Color(str(pk.get("color", "ffffff"))), vs.x, HORIZONTAL_ALIGNMENT_CENTER)


## Teammates off screen: an arrow at the edge, only for those I can hear
## or reach by radio. Downed ones blink with their bleed-out time.
func _draw_mates(vs: Vector2) -> void:
	var cam := game.camera
	var p := game.player
	var hurt := _hurt_mates(p.profession.bonus("sight_hurt")) if RoleDuty.treats_anyone(p.profession) else ([] as Array[Survivor])
	for s in game.survivors:
		# A 간호사 always finds a hurt teammate in range, radio or not.
		if s == p or s.stats.is_dead or not (game.coop.can_locate(p, s) or hurt.has(s)):
			continue
		var wp := World.to3(s.plane_pos(), 1.0)
		var sp := cam.unproject_position(wp)
		if not cam.is_position_behind(wp) and Rect2(Vector2(40, 40), vs - Vector2(80, 80)).has_point(sp):
			continue
		if s.stats.is_downed:
			var col := Color(1, 0.35, 0.35, 0.6 + 0.4 * sin(_time * 8.0))
			_draw_marker(vs, s.plane_pos(), "%s 쓰러짐 %d초" % [s.display_name, int(ceil(s.stats.bleed_left))], col)
		elif hurt.has(s):
			var tag := "감염" if s.stats.infected else "%d%%" % int(round(s.stats.hp / maxf(s.stats.max_hp, 1.0) * 100.0))
			_draw_marker(vs, s.plane_pos(), "+ %s %s" % [s.display_name, tag], Color("ff7ab8") if s.stats.infected else Color("ff5a5a"))
		else:
			_draw_marker(vs, s.plane_pos(), s.display_name, Color(s.vest_color.lightened(0.3), 0.75))


## Distance label over plane point [param at], or an arrow at the screen edge
## pointing to it when it is off screen.
func _draw_marker(vs: Vector2, at: Vector2, label: String, col: Color) -> void:
	var cam := game.camera
	var world_pos := World.to3(at, 1.0)
	var sp := cam.unproject_position(world_pos)
	var on_screen := not cam.is_position_behind(world_pos) and Rect2(Vector2(40, 40), vs - Vector2(80, 80)).has_point(sp)
	var d := game.player.plane_pos().distance_to(at)
	if on_screen:
		_text(sp + Vector2(-60, -40), "%s %dm" % [label, int(d)], 15, col, 120, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var center := vs * 0.5
	var dir := (sp - center).normalized()
	var edge := center + dir * minf(vs.x * 0.45, vs.y * 0.42) / maxf(absf(dir.x) * 0.9, absf(dir.y)) * 0.9
	edge = edge.clamp(Vector2(50, 50), vs - Vector2(50, 50))
	var a := dir.angle()
	var pts := PackedVector2Array([edge + Vector2.from_angle(a) * 18, edge + Vector2.from_angle(a + 2.5) * 14, edge + Vector2.from_angle(a - 2.5) * 14])
	_canvas.draw_colored_polygon(pts, col)
	_text(edge + Vector2(-60, 34), "%s %dm" % [label, int(d)], 14, col, 120, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_alert(vs: Vector2) -> void:
	# Phone-notification style: slides down in its first 0.3 s, fades at the end.
	var a := clampf(_alert_t, 0.0, 1.0)
	var slide := clampf((7.0 - _alert_t) / 0.3, 0.0, 1.0)
	var w := minf(720.0, vs.x - 40)
	# Long lines (English runs longer than Korean) wrap onto more lines.
	var lines := maxi(ceili(game.font.get_string_size(_alert_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x / (w - 74)), 1)
	var r := Rect2(Vector2(vs.x * 0.5 - w * 0.5, lerpf(20.0, 76.0, ease(slide, 0.4))), Vector2(w, 62 + 19 * (lines - 1)))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.13, 0.15, 0.94 * a)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0, 0, 0, 0.4 * a)
	sb.shadow_size = 8
	_canvas.draw_style_box(sb, r)
	var ic := r.position + Vector2(28, 31)
	_canvas.draw_circle(ic, 15, Color(0.85, 0.2, 0.2, a))
	_text(ic + Vector2(-4, 7), "!", 20, Color(1, 1, 1, a))
	_text(r.position + Vector2(54, 22), "긴급재난문자", 13, Color(1, 0.5, 0.45, a))
	_text(r.position + Vector2(r.size.x - 70, 22), "지금", 12, Color(1, 1, 1, 0.5 * a))
	if lines == 1:
		_text(r.position + Vector2(54, 46), _alert_text, 15, Color(1, 1, 1, a), w - 70)
	else:
		_canvas.draw_multiline_string_outline(game.font, r.position + Vector2(54, 46), _alert_text,
			HORIZONTAL_ALIGNMENT_LEFT, w - 70, 15, -1, 4, Color(0, 0, 0, 0.8 * a))
		_canvas.draw_multiline_string(game.font, r.position + Vector2(54, 46), _alert_text,
			HORIZONTAL_ALIGNMENT_LEFT, w - 70, 15, -1, Color(1, 1, 1, a))


func _draw_results(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.72))
	var j := game.journey
	var more := game.won and not j.is_last()
	var why: Dictionary = game.down_report if not game.won else {}
	var why_h := 70.0 if not why.is_empty() else 0.0
	var r := Rect2(vs.x * 0.5 - 380, vs.y * 0.08, 760, 250 + 52 * game.survivors.size() + 60 + why_h)
	_panel(r, Color(0, 0, 0, 0), 0.92)
	var place := str(game.region.get("name", ""))
	var title := ""
	if more:
		title = "%s의 세 밤을 버텼다! 남쪽으로 간다" % place
	elif game.won:
		title = "피난선에 올랐다! 한반도 탈출 성공"
	else:
		title = "%s에서 전원 쓰러짐… 여정 끝" % place
	_text(Vector2(r.position.x, r.position.y + 50), title, 30, Color("9dff9d") if game.won else Color("ff6b6b"), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var nights := game.cycle.night_index - (0 if game.won else 1)
	_text(Vector2(r.position.x, r.position.y + 80), "버틴 밤 %d / %d · 거인 처치 %d" % [clampi(nights, 0, game.cycle.nights_to_win), game.cycle.nights_to_win, game.boss_kills],
		16, Color(1, 1, 1, 0.7), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_journey_strip(Rect2(r.position.x + 60, r.position.y + 96, r.size.x - 120, 40))
	var cols := [["처치", 330], ["부활", 400], ["구출", 470], ["파밍", 540], ["제작", 610], ["직업 활약", 665]]
	var y := r.position.y + 170
	for c in cols:
		_text(Vector2(r.position.x + float(c[1]), y), c[0], 15, Color(1, 1, 1, 0.6))
	# MVP: most kills + 3×revives + 3×rescues + items found + 2×crafted + 2×job work.
	var best: Survivor = null
	var best_score := -1
	for s in game.survivors:
		var score := s.stats.kills + s.stats.revives_given * 3 + s.stats.rescues * 3 + s.stats.items_found + s.stats.items_crafted * 2 + s.stats.role_done * 2
		if score > best_score:
			best_score = score
			best = s
	for s in game.survivors:
		y += 52
		var row := Rect2(r.position.x + 24, y - 32, r.size.x - 48, 44)
		_panel(row, s.vest_color, 0.5)
		_canvas.draw_circle(row.position + Vector2(30, 22), 15, s.vest_color.darkened(0.45))
		_icon(s.profession.id, row.position + Vector2(30, 22), 16)
		_text(row.position + Vector2(54, 28), "%s · %s%s" % [s.display_name, s.profession.display_name(), " BOT" if s.is_bot else ""],
			18, s.vest_color.lightened(0.35))
		if s == best:
			_text(row.position + Vector2(250, 28), "★ MVP", 15, Color("ffd24a"))
		var vals := [s.stats.kills, s.stats.revives_given, s.stats.rescues, s.stats.items_found, s.stats.items_crafted]
		for k in vals.size():
			_text(Vector2(r.position.x + float(cols[k][1]), y), str(vals[k]), 20)
		_text(Vector2(r.position.x + float(cols[5][1]), y), role_result(s), 16, Color("ffd24a"))
	# What the character learned.
	var xr := game.xp_report
	if not xr.is_empty() and game.profile:
		var xy := y + 40
		var line := "%s 경험치 +%d → Lv%d" % [game.profile.name, int(xr["xp"]), int(xr["level"])]
		if int(xr["levels"]) > 0:
			line += "  ▲ 레벨 업!"
		if not game.won:
			line += "  (죽어도 배운 건 남는다)"
		_text(Vector2(r.position.x + 40, xy), line, 17, Color("9fe08a") if int(xr["levels"]) > 0 else Color.WHITE)
		_bar(Rect2(r.position.x + 40, xy + 10, r.size.x - 80, 6), float(xr["progress"]), Color("9fe08a"))
		var perks: Array = xr.get("perks", [])
		var news: Array[String] = []
		if not perks.is_empty():
			news.append("새 보너스: " + ", ".join(perks))
		if not game.new_blueprints.is_empty():
			var names: Array[String] = []
			for id in game.new_blueprints:
				names.append(game.recipes.display_name(id))
			news.append("새 설계도: " + ", ".join(names))
		if not game.new_achievements.is_empty():
			news.append("업적: " + ", ".join(game.new_achievements))
		if not news.is_empty():
			_text(Vector2(r.position.x + 40, xy + 34), " · ".join(news), 15, Color("ffd24a"), r.size.x - 80)
	if not why.is_empty():
		var wr := Rect2(r.position.x + 30, r.end.y - 52 - why_h, r.size.x - 60, why_h - 8)
		_panel(wr, Color("ff6b6b"), 0.55)
		_text(wr.position + Vector2(16, 24), "왜 쓰러졌나", 13, Color("ff9a8a"))
		_text(wr.position + Vector2(104, 24), str(why.get("cause", "")), 17, Color.WHITE, wr.size.x - 120)
		_text(wr.position + Vector2(16, 50), "다음엔", 13, Color("9fe08a"))
		_text(wr.position + Vector2(104, 50), str(why.get("tip", "")), 15, Color(0.85, 1, 0.8), wr.size.x - 120)
	var ky := r.end.y - 22
	if more:
		var nx := str(j.next_region().get("name", ""))
		var kw := _key(Vector2(vs.x * 0.5 - 230, ky), "Enter", 16)
		_text(Vector2(vs.x * 0.5 - 230 + kw + 10, ky), "%s(으)로 이동" % nx, 18, Color("9dff9d"))
		var kw2 := _key(Vector2(vs.x * 0.5 + 60, ky), "R", 16)
		_text(Vector2(vs.x * 0.5 + 60 + kw2 + 10, ky), "처음부터", 18)
	else:
		var kw := _key(Vector2(vs.x * 0.5 - 60, ky), "R", 16)
		_text(Vector2(vs.x * 0.5 - 60 + kw + 10, ky), "다시 하기", 18)


## The road south: a dot per region, done ones green, the current one gold.
func _draw_journey_strip(r: Rect2) -> void:
	var regs := game.journey.regions
	if regs.size() < 2:
		return
	var step := r.size.x / (regs.size() - 1)
	var cy := r.position.y + 12
	_canvas.draw_line(Vector2(r.position.x, cy), Vector2(r.end.x, cy), Color(1, 1, 1, 0.25), 3)
	for k in regs.size():
		var c := Vector2(r.position.x + step * k, cy)
		var done := k < game.journey.index or (k == game.journey.index and game.won)
		var cur := k == game.journey.index
		_canvas.draw_circle(c, 9 if cur else 7, Color("9dff9d") if done else (Color("f2d14b") if cur else Color(1, 1, 1, 0.3)))
		_text(c + Vector2(-60, 30), str(regs[k].get("name", "")), 14, Color.WHITE if cur else Color(1, 1, 1, 0.6), 120, HORIZONTAL_ALIGNMENT_CENTER)


## Boss panel under the clock: name, health, who it hunts, and who is next.
func _draw_boss(vs: Vector2) -> void:
	var b := game.boss
	if b == null or not is_instance_valid(b) or game.in_menu():
		return
	var r := Rect2(vs.x * 0.5 - 230, 72, 460, 62)
	_panel(r, Color("d83a2a"))
	_text(r.position + Vector2(14, 22), str(game.balance.get_value("boss.name", "거인")) + (" (분노)" if b.raged else ""), 17,
		Color("ff6b5a"))
	_bar(Rect2(r.position + Vector2(110, 11), Vector2(334, 12)), b.hp / b.max_hp, Color("d83a2a"), "boss")
	var t := b.target_survivor()
	var line := "표적: " + ("없음" if t == null else ("나!" if t == game.player else t.display_name))
	_text(r.position + Vector2(14, 48), line, 16, Color("ff8a7a") if t == game.player else Color.WHITE)
	var n := b.next_survivor()
	if n and n != t:
		var blink := 0.6 + 0.4 * sin(_time * 9.0)
		var who := "나!" if n == game.player else n.display_name
		_text(r.position + Vector2(170, 48), "%d초 뒤 → %s" % [ceili(b.aggro.time_left), who], 16, Color(1, 0.82, 0.25, blink))
	elif t:
		_text(r.position + Vector2(170, 48), "등 뒤를 쳐라 · 원이 보이면 굴러라", 14, Color(1, 1, 1, 0.6))


## Start screen: pick a raised character, or make a new one.
static var _logo: Texture2D
static var _title_bg: Texture2D

## Title screen: the key art, the logo, one line on the game and "press any
## key".
func _draw_title(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.02, 0.03, 1.0))
	if _title_bg == null and ResourceLoader.exists("res://assets/brand/title_bg.jpg"):
		_title_bg = load("res://assets/brand/title_bg.jpg")
	if _title_bg:
		# The key art (a staged in-game night), slowly drifting closer.
		var zoom := 1.04 + 0.03 * sin(_time * 0.12)
		var tw := _title_bg.get_width()
		var th := _title_bg.get_height()
		var cover := maxf(vs.x / tw, vs.y / th) * zoom
		var sz := Vector2(tw, th) * cover
		_canvas.draw_texture_rect(_title_bg, Rect2((vs - sz) * 0.5 + Vector2(0, sz.y * 0.03), sz), false)
	# Darker at the top and bottom so the logo and the prompt stand out.
	var stops := [[0.0, 0.8], [0.55, 0.12], [1.0, 0.75]]
	for i in stops.size() - 1:
		var y0: float = vs.y * stops[i][0]
		var y1: float = vs.y * stops[i + 1][0]
		var c0 := Color(0, 0, 0, stops[i][1])
		var c1 := Color(0, 0, 0, stops[i + 1][1])
		_canvas.draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(vs.x, y0), Vector2(vs.x, y1), Vector2(0, y1)]),
			PackedColorArray([c0, c0, c1, c1]))
	if _logo == null and ResourceLoader.exists("res://assets/brand/logo.png"):
		_logo = load("res://assets/brand/logo.png")
	var below := vs.y * 0.36
	if _logo:
		var w := minf(vs.x * 0.62, 900.0)
		var h := w * _logo.get_height() / _logo.get_width()
		var r := Rect2(Vector2((vs.x - w) * 0.5, vs.y * 0.34 - h * 0.5), Vector2(w, h))
		_canvas.draw_texture_rect(_logo, r, false)
		below = r.end.y
	else:
		_text(Vector2(0, vs.y * 0.34), "남쪽으로", 72, Color("ece7db"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(0, below + 44), "서울에서 부산항까지. 넷이 함께여야 살아남는다.", 20, Color(1, 1, 1, 0.82), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var pulse := 0.55 + 0.45 * sin(_time * 3.2)
	_text(Vector2(0, vs.y * 0.78), "아무 키나 눌러 시작", 24, Color(0.95, 0.82, 0.3, pulse), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(24, vs.y - 24), "최대 4인 협동 생존 · 빈자리는 동료 봇", 15, Color(1, 1, 1, 0.55))


func _draw_character_select(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.82))
	_text(Vector2(0, vs.y * 0.16), "내 캐릭터", 34, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(0, vs.y * 0.16 + 36), "키우는 캐릭터로 나간다. 직업은 만들 때 정하고, 판마다 경험치를 쌓아 레벨이 오른다.", 16,
		Color(1, 1, 1, 0.75), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_card_rects.clear()
	var roster := game.roster
	var prog := game.balance.dict("progression")
	var defs := game.balance.dict("professions")
	var n := roster.characters.size() + (1 if roster.has_room() else 0)
	var w := minf(230.0, (vs.x - 80) / maxi(n, 1) - 16)
	var h := 230.0
	var x0 := vs.x * 0.5 - (w * n + 16 * (n - 1)) * 0.5
	var y0 := vs.y * 0.16 + 70
	var mouse := _canvas.get_local_mouse_position()
	for i in n:
		var r := Rect2(x0 + i * (w + 16), y0, w, h)
		_card_rects.append(r)
		var hover := r.has_point(mouse)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.13, 0.16, 0.96) if not hover else Color(0.2, 0.22, 0.28, 0.98)
		sb.set_corner_radius_all(12)
		sb.border_color = Color("f2d14b") if hover else Color(1, 1, 1, 0.1)
		sb.set_border_width_all(2)
		_canvas.draw_style_box(sb, r)
		var kw := _key(r.position + Vector2(16, 44), str(i + 1), 16)
		if i >= roster.characters.size():
			_text(r.position + Vector2(24 + kw, 44), "새 캐릭터", 22, Color("9fe08a"))
			_text(r.position + Vector2(16, 90), "직업을 골라 새로 키운다", 14, Color(1, 1, 1, 0.8), w - 24)
			_text(r.position + Vector2(16, 112), "(최대 %d명)" % roster.max_slots, 13, Color(1, 1, 1, 0.5), w - 24)
			_canvas.draw_circle(r.get_center() + Vector2(0, 40), 26, Color(1, 1, 1, 0.08))
			_text(r.get_center() + Vector2(-12, 54), "+", 40, Color("9fe08a"))
			continue
		var c := roster.characters[i]
		var p := Profession.from_defs(defs, c.profession)
		_canvas.draw_circle(r.position + Vector2(w - 36, 36), 22, Color(1, 1, 1, 0.08))
		_icon(c.profession, r.position + Vector2(w - 36, 36), 24)
		_text(r.position + Vector2(24 + kw, 44), c.name, 22, Color("f2d14b"), w - 90)
		var lv := c.level(prog)
		_text(r.position + Vector2(16, 80), "%s · %s · Lv%d" % [p.display_name(), "여자" if c.is_female() else "남자", lv], 17, Color.WHITE, w - 24)
		_bar(Rect2(r.position + Vector2(16, 90), Vector2(w - 32, 6)), c.level_progress(prog), Color("9fe08a"))
		_text(r.position + Vector2(16, 118), "경험치 %d" % c.xp, 13, Color(1, 1, 1, 0.7))
		var far := str(game.journey.regions[clampi(c.best_region - 1, 0, game.journey.regions.size() - 1)].get("name", "")) if c.best_region > 0 else "-"
		_text(r.position + Vector2(16, 140), "최고 도달: %s · 거인 %d" % [far, c.bosses], 13, Color(1, 1, 1, 0.7), w - 24)
		_text(r.position + Vector2(16, 162), "판 %d · 쓰러짐 %d · 설계도 %d/%d" % [c.runs, c.deaths, c.blueprints.size(), game.recipes.blueprint_ids().size()],
			13, Color(1, 1, 1, 0.7), w - 24)
		var perks := c.perks(prog)
		if not perks.is_empty():
			_text(r.position + Vector2(16, 186), "보너스: " + str(perks[-1].get("text", "")) + (" 외 %d" % (perks.size() - 1) if perks.size() > 1 else ""),
				12, Color("9fe08a"), w - 24)
		if hover:
			_text(r.position + Vector2(16, h - 12), "R: 이름·성별 바꾸기 · Delete: 지우기", 12, Color(1, 0.6, 0.5, 0.85), w - 24)
	var tip := "Enter: 지난 캐릭터로 바로 · 숫자 또는 클릭으로 고르기 · 카드 위에서 Delete: 지우기 · C: 도감·기록·업적"
	if roster.characters.is_empty():
		tip = "처음이라면 '새 캐릭터'로 직업을 골라 시작하자"
	_text(Vector2(0, y0 + h + 44), tip, 18, Color(1, 1, 1, 0.8), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(0, y0 + h + 74), "온라인이 생기면 이 캐릭터를 데리고 다른 사람들과 만난다 (지금은 이 컴퓨터에 저장)", 14,
		Color(1, 1, 1, 0.5), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	if confirm_delete >= 0 and confirm_delete < roster.characters.size():
		_draw_confirm_delete(vs)


## Keys and clicks while "정말 지울까?" is up: Y or the red button deletes,
## N, Esc or the other button keeps the character.
func _confirm_input(event: InputEvent) -> void:
	var yes := false
	var no := false
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		yes = k == KEY_Y
		no = k in [KEY_N, KEY_ESCAPE, KEY_BACKSPACE, KEY_DELETE]
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var at := (event as InputEventMouseButton).position
		yes = _confirm_yes.has_point(at)
		no = _confirm_no.has_point(at)
	if yes:
		var i := confirm_delete
		confirm_delete = -1
		_card_rects.clear()
		game.delete_character(i)
	elif no:
		confirm_delete = -1
		game.sfx.play_ui("click")


## "정말 지울까?" box over the character list.
func _draw_confirm_delete(vs: Vector2) -> void:
	var c := game.roster.characters[confirm_delete]
	var prog := game.balance.dict("progression")
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.6))
	var r := Rect2(vs.x * 0.5 - 260, vs.y * 0.5 - 110, 520, 220)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.1, 0.12, 0.98)
	sb.set_corner_radius_all(14)
	sb.border_color = Color("ff6b6b")
	sb.set_border_width_all(2)
	_canvas.draw_style_box(sb, r)
	_text(Vector2(r.position.x, r.position.y + 50), "%s을(를) 정말 지울까?" % c.name, 26, Color.WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(r.position.x, r.position.y + 86), "Lv%d · 경험치 %d · 설계도 %d개가 모두 사라지고 되돌릴 수 없다" % [c.level(prog), c.xp, c.blueprints.size()],
		15, Color(1, 0.75, 0.7), r.size.x - 30, HORIZONTAL_ALIGNMENT_CENTER)
	_confirm_yes = Rect2(r.position + Vector2(40, 130), Vector2(205, 52))
	_confirm_no = Rect2(r.position + Vector2(r.size.x - 245, 130), Vector2(205, 52))
	var mouse := _canvas.get_local_mouse_position()
	for b in [[_confirm_yes, "Y  지우기", Color(0.55, 0.16, 0.14)], [_confirm_no, "N  그대로 두기", Color(0.2, 0.22, 0.27)]]:
		var bs := StyleBoxFlat.new()
		var rect: Rect2 = b[0]
		bs.bg_color = (b[2] as Color).lightened(0.15) if rect.has_point(mouse) else b[2]
		bs.set_corner_radius_all(10)
		_canvas.draw_style_box(bs, rect)
		_text(Vector2(rect.position.x, rect.position.y + 34), str(b[1]), 19, Color.WHITE, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## Name screen: after picking a new character's job (or R on a saved one).
## The text box itself is [member _name_edit].
func _draw_name_screen(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.84))
	var renaming := game.renaming >= 0
	var title := "이 캐릭터의 새 이름·성별" if renaming else "이 생존자의 이름과 성별은?"
	_text(Vector2(0, vs.y * 0.16), title, 34, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var job := game.naming_job
	if renaming and game.renaming < game.roster.characters.size():
		job = game.roster.characters[game.renaming].profession
	var p := Profession.from_defs(game.balance.dict("professions"), job)
	_canvas.draw_circle(Vector2(vs.x * 0.5, vs.y * 0.16 + 46), 22, Color(1, 1, 1, 0.08))
	_icon(job, Vector2(vs.x * 0.5, vs.y * 0.16 + 46), 24)
	_text(Vector2(0, vs.y * 0.16 + 96), p.display_name() + " · 같이 플레이하는 친구들에게도 이 이름으로 보인다", 16,
		Color(1, 1, 1, 0.75), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var hi := int(game.balance.dict("character_name").get("max_length", 8))
	var n := _name_edit.text.length() if _name_edit else 0
	_text(Vector2(vs.x * 0.5 + 190, vs.y * 0.42 + 36), "%d/%d" % [n, hi], 14,
		Color(1, 1, 1, 0.5) if n < hi else Color("f2d14b"))
	if game.name_problem != "":
		_text(Vector2(0, vs.y * 0.42 + 150), game.name_problem, 18, Color("ff8a7a"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(0, vs.y * 0.42 + 186), "한글·영어·숫자 %d글자까지 · Tab: 성별 바꾸기 · Enter: 정하기 · Esc: 뒤로" % hi, 15,
		Color(1, 1, 1, 0.6), vs.x, HORIZONTAL_ALIGNMENT_CENTER)


## Codex screen (C on the character menu): zombie codex for everyone, then
## the chosen character's records and achievements.
func _draw_codex(vs: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.03, 0.05, 0.94))
	_text(Vector2(0, 58), "도감 · 기록 · 업적", 32, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var bal := game.balance
	var roster := game.roster
	var top := 86.0
	var bottom := vs.y - 60.0
	var gap := 18.0
	var col_w := (vs.x - 80.0 - gap * 2.0) / 3.0
	# 1. Zombie codex.
	var r1 := Rect2(40, top, col_w, bottom - top)
	_panel(r1, Color("8fbf6a"), 0.85)
	_text(r1.position + Vector2(20, 34), "좀비 도감", 21, Color("b8e08a"))
	var kinds: Array = bal.get_value("codex.zombies", [])
	var known := 0
	for e in kinds:
		known += 1 if int(roster.codex.get(str(e.get("type", "")), 0)) > 0 else 0
	_text(r1.position + Vector2(20, 34), "%d / %d 종" % [known, kinds.size()], 15, Color(1, 1, 1, 0.6), r1.size.x - 40, HORIZONTAL_ALIGNMENT_RIGHT)
	var row_h := minf((r1.size.y - 56.0) / maxf(kinds.size(), 1), 118.0)
	for i in kinds.size():
		var e: Dictionary = kinds[i]
		var t := str(e.get("type", ""))
		var n := int(roster.codex.get(t, 0))
		var y := r1.position.y + 52 + i * row_h
		var col := Color(str(bal.get_value("boss.color" if t == "boss" else "zombies.%s.color" % t, "6f8f66")))
		var c := Vector2(r1.position.x + 42, y + 30)
		_canvas.draw_circle(c, 22, col if n > 0 else Color(0.2, 0.22, 0.25))
		_text(c + Vector2(-20, 8), "?" if n == 0 else "", 22, Color(1, 1, 1, 0.5), 40, HORIZONTAL_ALIGNMENT_CENTER)
		var tx := r1.position.x + 78
		var w := r1.size.x - 98
		if n == 0:
			_text(Vector2(tx, y + 26), "???", 19, Color(1, 1, 1, 0.45))
			_text(Vector2(tx, y + 50), "아직 잡아 본 적 없는 좀비", 13, Color(1, 1, 1, 0.35), w)
			continue
		_text(Vector2(tx, y + 24), str(e.get("name", t)), 19, Color.WHITE)
		_text(Vector2(tx, y + 24), "잡은 수 %d" % n, 14, Color("ffd24a"), w, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(tx, y + 46), str(e.get("desc", "")), 13, Color(1, 1, 1, 0.75), w)
		_text(Vector2(tx, y + 66), "공략: " + str(e.get("tip", "")), 13, Color("9fe08a"), w)
	# 2. Records of the chosen character.
	var r2 := Rect2(40 + col_w + gap, top, col_w, bottom - top)
	_panel(r2, Color("5fd0ff"), 0.85)
	_text(r2.position + Vector2(20, 34), "기록", 21, Color("8fe0ff"))
	var prog := bal.dict("progression")
	if roster.characters.is_empty():
		_text(r2.position + Vector2(20, 80), "아직 캐릭터가 없다", 16, Color(1, 1, 1, 0.6))
	else:
		codex_char = clampi(codex_char, 0, roster.characters.size() - 1)
		var ch := roster.characters[codex_char]
		var tot := ch.totals(prog)
		var p := Profession.from_defs(bal.dict("professions"), ch.profession)
		_icon(ch.profession, r2.position + Vector2(40, 78), 26)
		_text(r2.position + Vector2(66, 72), ch.name, 22, Color("f2d14b"))
		_text(r2.position + Vector2(66, 94), "%s · Lv%d" % [p.display_name(), ch.level(prog)], 15, Color(1, 1, 1, 0.8))
		if roster.characters.size() > 1:
			_text(r2.position + Vector2(20, 72), "1~%d 바꾸기" % roster.characters.size(), 13, Color(1, 1, 1, 0.5), r2.size.x - 40, HORIZONTAL_ALIGNMENT_RIGHT)
		var far := "-"
		if ch.best_region > 0:
			far = str(game.journey.regions[clampi(ch.best_region - 1, 0, game.journey.regions.size() - 1)].get("name", ""))
		var rows := [
			["좀비 처치", tot.get("kills", 0)], ["버틴 밤", tot.get("nights", 0)],
			["한 여정 최다 밤", tot.get("best_run_nights", 0)], ["최고 도달", far],
			["거인 처치", ch.bosses], ["구출한 생존자", tot.get("rescues", 0)],
			["살린 동료", tot.get("revives", 0)], ["만든 물건", tot.get("crafted", 0)],
			["보낸 핑", tot.get("pings", 0)], ["안 들킨 밤 (그림자)", tot.get("ghost_nights", 0)],
			["최상 무기 획득", tot.get("best_weapons", 0)], ["판 · 쓰러짐", "%d · %d" % [ch.runs, ch.deaths]],
		]
		for k in rows.size():
			var y := r2.position.y + 134 + k * 30
			if k % 2 == 0:
				_canvas.draw_rect(Rect2(r2.position.x + 12, y - 21, r2.size.x - 24, 30), Color(1, 1, 1, 0.03))
			_text(Vector2(r2.position.x + 24, y), str(rows[k][0]), 15, Color(1, 1, 1, 0.75))
			_text(Vector2(r2.position.x + 24, y), str(rows[k][1]), 17, Color.WHITE, r2.size.x - 48, HORIZONTAL_ALIGNMENT_RIGHT)
		var ky := r2.position.y + 134 + rows.size() * 30 + 10
		_text(Vector2(r2.position.x + 24, ky), "종류별 처치", 14, Color("8fe0ff"))
		var parts: Array[String] = []
		for e in kinds:
			var t := str(e.get("type", ""))
			parts.append("%s %d" % [str(e.get("name", t)).replace(" 좀비", ""), int(tot.get("kills_" + t, 0))])
		_text(Vector2(r2.position.x + 24, ky + 24), " · ".join(parts), 13, Color(1, 1, 1, 0.7), r2.size.x - 48)
		# 3. Achievements.
		var r3 := Rect2(40 + (col_w + gap) * 2.0, top, col_w, bottom - top)
		_panel(r3, Color("ffd24a"), 0.85)
		var defs: Array = bal.get_value("achievements", [])
		_text(r3.position + Vector2(20, 34), "업적", 21, Color("ffd24a"))
		_text(r3.position + Vector2(20, 34), "%d / %d" % [ch.achievements.size(), defs.size()], 15, Color(1, 1, 1, 0.6), r3.size.x - 40, HORIZONTAL_ALIGNMENT_RIGHT)
		var cw := (r3.size.x - 40) * 0.5 - 6
		var chh := minf((r3.size.y - 56.0) / ceilf(defs.size() / 2.0), 74.0)
		for i in defs.size():
			var d: Dictionary = defs[i]
			var got := ch.achievements.has(str(d.get("id", "")))
			var cell := Rect2(r3.position.x + 20 + (i % 2) * (cw + 12), r3.position.y + 50 + (i / 2) * chh, cw, chh - 8)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.32, 0.26, 0.08, 0.9) if got else Color(1, 1, 1, 0.04)
			sb.set_corner_radius_all(6)
			sb.border_color = Color("ffd24a") if got else Color(1, 1, 1, 0.08)
			sb.set_border_width_all(1)
			_canvas.draw_style_box(sb, cell)
			_text(cell.position + Vector2(10, 21), ("★ " if got else "") + str(d.get("name", "")), 15, Color("ffd24a") if got else Color(1, 1, 1, 0.8), cw - 16)
			_text(cell.position + Vector2(10, 39), str(d.get("desc", "")), 11, Color(1, 1, 1, 0.65), cw - 16)
			if not got:
				_bar(Rect2(cell.position + Vector2(10, cell.size.y - 9), Vector2(cw - 20, 4)), Achievements.progress(d, tot), Color("ffd24a"))
	_text(Vector2(0, vs.y - 24), "C 또는 Esc: 닫기", 15, Color(1, 1, 1, 0.6), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
