class_name SettingsMenu
extends CanvasLayer
## The settings screen (설정): graphics, sound and keys in three tabs. Every
## change applies at once and is saved when the screen closes. Opened with O
## from the pause screen and the start screens, and with Esc online (where
## the game does not pause).
##
## Usage: `var m := SettingsMenu.new(); m.setup(game); add_child(m); m.open()`.
## Emits [signal changed] after each change and [signal closed] on close.

signal changed
signal closed

const ACCENT := Color("f2d14b")
const PANEL := Color(0.09, 0.1, 0.12, 0.97)

var game: Game
var settings: GameSettings
var _root: Control
var _tabs: TabContainer
var _key_buttons: Dictionary = {}
## Action waiting for a key press ("" when none).
var _capturing := ""
var _note: Label
var _vol_labels: Dictionary = {}


## Gives the menu its game (font, sounds, settings).
func setup(p_game: Game) -> void:
	game = p_game
	settings = game.settings


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


## True while the screen is up.
func is_open() -> bool:
	return visible


## Shows the screen on tab [param tab] (0 graphics, 1 sound, 2 keys).
func open(tab: int = -1) -> void:
	visible = true
	if tab >= 0:
		_tabs.current_tab = tab
	_refresh_keys()
	_note.text = ""
	# The goals panel may have been switched in game (M) since the menu was built.
	if _goals_row:
		for k in _goals_row.get_child_count():
			(_goals_row.get_child(k) as BaseButton).set_pressed_no_signal(k == (0 if settings.show_goals else 1))


## Hides the screen and saves.
func close() -> void:
	if not visible:
		return
	_capturing = ""
	visible = false
	settings.save_file()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if _capturing != "":
			if k == KEY_ESCAPE:
				_note.text = "바꾸기를 취소했다"
			else:
				_bind(_capturing, k)
			_capturing = ""
			_refresh_keys()
		elif k == KEY_ESCAPE or k == KEY_O:
			close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()


func _bind(action: String, key: int) -> void:
	var swapped := settings.set_key(action, key)
	if swapped == "!":
		_note.text = "%s 키는 쓸 수 없다 (메뉴용)" % SettingsApply.key_name(key)
		return
	_note.text = "%s → %s" % [_label_of(action), SettingsApply.key_name(key)]
	if swapped != "":
		_note.text += " · %s은(는) %s(으)로 바뀜" % [_label_of(swapped), SettingsApply.key_name(settings.key_for(swapped))]
	_changed()


func _label_of(action: String) -> String:
	for row in GameSettings.REBINDABLE:
		if row[0] == action:
			return row[1]
	return action


func _changed() -> void:
	changed.emit()


# --- Building ----------------------------------------------------------------

func _theme() -> Theme:
	var t := Theme.new()
	if game and game.font:
		t.default_font = game.font
	t.default_font_size = 17
	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL
	panel.set_corner_radius_all(14)
	panel.border_color = Color(1, 1, 1, 0.12)
	panel.set_border_width_all(2)
	panel.set_content_margin_all(18)
	t.set_stylebox("panel", "PanelContainer", panel)
	var tab_panel := StyleBoxFlat.new()
	tab_panel.bg_color = Color(1, 1, 1, 0.03)
	tab_panel.set_corner_radius_all(8)
	tab_panel.set_content_margin_all(16)
	t.set_stylebox("panel", "TabContainer", tab_panel)
	for state in ["tab_selected", "tab_unselected", "tab_hovered"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.1) if state == "tab_selected" else Color(1, 1, 1, 0.02)
		sb.border_color = ACCENT
		sb.border_width_bottom = 3 if state == "tab_selected" else 0
		sb.set_content_margin_all(10)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		t.set_stylebox(state, "TabBar", sb)
	t.set_color("font_selected_color", "TabBar", ACCENT)
	t.set_color("font_unselected_color", "TabBar", Color(1, 1, 1, 0.7))
	t.set_color("font_hovered_color", "TabBar", Color.WHITE)
	for state in ["normal", "hover", "pressed", "focus"]:
		var b := StyleBoxFlat.new()
		b.bg_color = Color(0.92, 0.92, 0.88, 0.95) if state != "hover" else Color(1, 0.95, 0.7)
		if state == "focus":
			b.bg_color = Color(0, 0, 0, 0)
			b.border_color = ACCENT
			b.set_border_width_all(2)
		b.set_corner_radius_all(6)
		b.border_width_bottom = maxi(b.border_width_bottom, 3)
		if state != "focus":
			b.border_color = Color(0.5, 0.5, 0.48)
		b.set_content_margin_all(6)
		b.content_margin_left = 14
		b.content_margin_right = 14
		t.set_stylebox(state, "Button", b)
	t.set_color("font_color", "Button", Color(0.1, 0.1, 0.12))
	t.set_color("font_hover_color", "Button", Color(0.1, 0.1, 0.12))
	t.set_color("font_pressed_color", "Button", Color(0.1, 0.1, 0.12))
	t.set_color("font_focus_color", "Button", Color(0.1, 0.1, 0.12))
	t.set_color("font_color", "Label", Color(1, 1, 1, 0.9))
	var grab := StyleBoxFlat.new()
	grab.bg_color = ACCENT
	grab.set_corner_radius_all(4)
	grab.content_margin_top = 4
	grab.content_margin_bottom = 4
	t.set_stylebox("grabber_area", "HSlider", grab)
	t.set_stylebox("grabber_area_highlight", "HSlider", grab)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.15)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	return t


var _goals_row: Control


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = _theme()
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 560)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Label.new()
	title.text = "설정"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "닫기 (Esc)"
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_tabs)
	_tabs.add_child(_graphics_tab())
	_tabs.add_child(_sound_tab())
	_tabs.add_child(_keys_tab())
	_note = Label.new()
	_note.add_theme_color_override("font_color", ACCENT)
	_note.add_theme_font_size_override("font_size", 15)
	col.add_child(_note)


func _grid(tab_name: String) -> GridContainer:
	var g := GridContainer.new()
	g.name = tab_name
	g.columns = 2
	g.add_theme_constant_override("h_separation", 28)
	g.add_theme_constant_override("v_separation", 14)
	return g


func _row_label(g: Control, text: String, hint: String = "") -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.custom_minimum_size.x = 250
	var l := Label.new()
	l.text = text
	box.add_child(l)
	if hint != "":
		var h := Label.new()
		h.text = hint
		h.add_theme_font_size_override("font_size", 12)
		h.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
		box.add_child(h)
	g.add_child(box)


## A row of buttons where one is chosen; [param on_pick] gets the index.
func _choice(g: Control, labels: Array, current: int, on_pick: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for i in labels.size():
		var b := Button.new()
		b.text = str(labels[i])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == current
		b.focus_mode = Control.FOCUS_NONE
		var sel := StyleBoxFlat.new()
		sel.bg_color = ACCENT
		sel.set_corner_radius_all(6)
		sel.border_width_bottom = 3
		sel.border_color = Color("a88a20")
		sel.set_content_margin_all(6)
		sel.content_margin_left = 14
		sel.content_margin_right = 14
		b.add_theme_stylebox_override("pressed", sel)
		var idx := i
		b.pressed.connect(func() -> void:
			on_pick.call(idx)
			if game:
				game.sfx.play_ui("click")
			_changed())
		row.add_child(b)
	g.add_child(row)


func _toggle(g: Control, on: bool, on_set: Callable) -> void:
	_choice(g, ["켜기", "끄기"], 0 if on else 1, func(i: int) -> void: on_set.call(i == 0))


func _graphics_tab() -> Control:
	var g := _grid("그래픽")
	_row_label(g, "언어 · Language", "글자가 바로 바뀐다 · Text changes right away")
	var ln: Array = []
	for code in Lang.LANGS:
		ln.append(Lang.LANG_NAMES[code])
	_choice(g, ln, Lang.LANGS.find(Lang.locale), func(i: int) -> void:
		settings.language = Lang.LANGS[i]
		Lang.use(settings.language))
	_row_label(g, "그래픽 품질", "낮음: 그림자·안개·연기를 줄여 느린 PC에서 부드럽게")
	var qn: Array = []
	for q in GameSettings.QUALITIES:
		qn.append(GameSettings.QUALITY_NAMES[q])
	_choice(g, qn, GameSettings.QUALITIES.find(settings.quality), func(i: int) -> void: settings.quality = GameSettings.QUALITIES[i])
	_row_label(g, "3D 해상도", "낮추면 빨라지고 조금 흐려진다 (글씨는 그대로)")
	var rs: Array = []
	for v in GameSettings.RENDER_SCALES:
		rs.append("%d%%" % roundi(v * 100))
	_choice(g, rs, _nearest(GameSettings.RENDER_SCALES, settings.render_scale), func(i: int) -> void: settings.render_scale = GameSettings.RENDER_SCALES[i])
	_row_label(g, "프레임 제한")
	var fl: Array = []
	for v in GameSettings.FPS_CAPS:
		fl.append("없음" if v == 0 else str(v))
	_choice(g, fl, maxi(GameSettings.FPS_CAPS.find(settings.fps_limit), 0), func(i: int) -> void: settings.fps_limit = GameSettings.FPS_CAPS[i])
	_row_label(g, "수직 동기화", "화면 찢어짐 방지")
	_toggle(g, settings.vsync, func(on: bool) -> void: settings.vsync = on)
	_row_label(g, "전체 화면")
	_toggle(g, settings.fullscreen, func(on: bool) -> void: settings.fullscreen = on)
	_row_label(g, "목표 창", "왼쪽 '지금 할 일'·'오늘의 목표' (게임 중 %s로도 켜고 끔)" % OS.get_keycode_string(settings.key_for("toggle_goals")))
	_toggle(g, settings.show_goals, func(on: bool) -> void: settings.show_goals = on)
	_goals_row = g.get_child(g.get_child_count() - 1)
	_row_label(g, "화면 흔들림", "맞거나 터질 때 화면이 흔들리는 정도")
	_slider(g, "shake", settings.shake, func(v: float) -> void: settings.shake = v)
	return g


static func _nearest(list: Array, v: float) -> int:
	var best := 0
	for i in list.size():
		if absf(float(list[i]) - v) < absf(float(list[best]) - v):
			best = i
	return best


func _slider(g: Control, id: String, value: float, on_set: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 5
	s.value = roundi(value * 100)
	s.custom_minimum_size = Vector2(300, 24)
	s.focus_mode = Control.FOCUS_NONE
	var l := Label.new()
	l.text = "%d%%" % roundi(value * 100)
	l.custom_minimum_size.x = 54
	_vol_labels[id] = l
	s.value_changed.connect(func(v: float) -> void:
		on_set.call(v / 100.0)
		l.text = "%d%%" % roundi(v)
		_changed())
	s.drag_ended.connect(func(_c: bool) -> void:
		if game:
			game.sfx.play_ui("pickup" if id != "music" else "dawn", -4.0))
	row.add_child(s)
	row.add_child(l)
	g.add_child(row)


func _sound_tab() -> Control:
	var g := _grid("소리")
	_row_label(g, "전체 소리")
	_slider(g, "master", settings.master, func(v: float) -> void: settings.master = v)
	_row_label(g, "음악", "낮·밤 배경음, 거인 등장 음악")
	_slider(g, "music", settings.music, func(v: float) -> void: settings.music = v)
	_row_label(g, "효과음", "총소리, 좀비, 빗소리, 경고음")
	_slider(g, "sfx", settings.sfx, func(v: float) -> void: settings.sfx = v)
	return g


func _keys_tab() -> Control:
	var outer := VBoxContainer.new()
	outer.name = "키"
	outer.add_theme_constant_override("separation", 10)
	var hint := Label.new()
	hint.text = "바꿀 칸을 클릭하고 새 키를 누르세요. 이미 쓰는 키면 서로 바뀝니다. (Esc: 취소)"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	outer.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 8)
	scroll.add_child(g)
	for row in GameSettings.REBINDABLE:
		var l := Label.new()
		l.text = row[1]
		l.custom_minimum_size.x = 170
		g.add_child(l)
		var b := Button.new()
		b.custom_minimum_size.x = 120
		b.focus_mode = Control.FOCUS_NONE
		var action: String = row[0]
		b.pressed.connect(func() -> void:
			_capturing = action
			_note.text = "'%s'에 쓸 키를 누르세요 (Esc: 취소)" % row[1]
			_refresh_keys())
		g.add_child(b)
		_key_buttons[action] = b
	var foot := HBoxContainer.new()
	var fixed := Label.new()
	fixed.text = "고정: 클릭 공격 · 휠 클릭 핑(길게: 부르기) · Esc 메뉴 · Enter 다음 · F1 안내 끄기 · 결과 화면 R 다시"
	fixed.add_theme_font_size_override("font_size", 13)
	fixed.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	fixed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fixed)
	var reset := Button.new()
	reset.text = "키 기본값으로"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void:
		settings.reset_keys()
		_note.text = "모든 키를 처음대로 돌렸다"
		_refresh_keys()
		_changed())
	foot.add_child(reset)
	outer.add_child(foot)
	return outer


func _refresh_keys() -> void:
	for action in _key_buttons:
		var b: Button = _key_buttons[action]
		if action == _capturing:
			b.text = "키를 누르세요…"
			continue
		var txt := SettingsApply.key_name(settings.key_for(action))
		var extra := settings.extra_keys(action)
		if not extra.is_empty():
			var names: Array[String] = []
			for k in extra:
				names.append(SettingsApply.key_name(k))
			txt += "  (" + ", ".join(names) + ")"
		b.text = txt
