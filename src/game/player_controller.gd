class_name PlayerController
extends RefCounted
## Turns keyboard and mouse input into survivor intent. Held input is
## written on the survivor; one-off actions go through [method Game.do_action]
## (sent to the host when playing online as a friend).
##
## WASD move · Shift run · Ctrl walk quietly · Space dodge roll · mouse aim · left click attack · hold E interact ·
## 1/2 weapon · F eat · H med · R antidote · Q ping · Tab/C next and X previous
## workbench recipe · T throw a 폭죽 미끼 · V throw a 화염병 (at the mouse).


## Seconds the wheel button must be held before the ping wheel opens.
const WHEEL_HOLD := 0.2

var _wheel_held := -1.0


## Called by [Survivor] every physics frame.
func update(s: Survivor, _delta: float) -> void:
	if s.game.settings_open:
		# The settings menu is up (online it does not pause): hands off.
		s.move_dir = Vector2.ZERO
		s.want_attack = false
		s.want_interact = false
		s.want_sprint = false
		s.want_walk = false
		return
	s.move_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var mouse := s.game.mouse_plane_point()
	if mouse.distance_to(s.plane_pos()) > 0.15:
		s.aim_dir = s.plane_pos().direction_to(mouse)
	s.want_attack = Input.is_action_pressed("attack")
	s.want_interact = Input.is_action_pressed("interact")
	s.want_sprint = Input.is_action_pressed("sprint")
	s.want_walk = Input.is_action_pressed("walk")
	var g := s.game
	if Input.is_action_just_pressed("roll"):
		g.do_action(s, "roll")
	if Input.is_action_just_pressed("weapon_melee"):
		g.do_action(s, "weapon", ["melee"])
	if Input.is_action_just_pressed("weapon_gun"):
		g.do_action(s, "weapon", ["gun"])
	if Input.is_action_just_pressed("eat"):
		g.do_action(s, "eat")
	if Input.is_action_just_pressed("use_med"):
		g.do_action(s, "med")
	if Input.is_action_just_pressed("use_antidote") and not g.ended:
		g.do_action(s, "antidote")
	var step := 0
	if Input.is_action_just_pressed("craft_next"):
		step = -1 if Input.is_key_pressed(KEY_SHIFT) else 1
	if Input.is_action_just_pressed("craft_prev"):
		step = -1
	if step != 0:
		g.bench_opened = true
		var order := g.recipes.order
		if not order.is_empty():
			g.do_action(s, "craft", [order[posmod(order.find(s.craft_choice) + step, order.size())]])
			g.sfx.play_ui("click")
	for kind in ["decoy", "molotov"]:
		if Input.is_action_just_pressed("throw_" + kind) and not g.ended:
			g.do_action(s, "throw", [kind, mouse])
	if Input.is_action_just_pressed("ping"):
		g.do_action(s, "ping", [mouse, "auto"])
	_update_wheel(s, mouse, _delta)


## Middle mouse: a quick click pings what is under the cursor (위험 near a
## zombie, 여기 탄약 near supplies, else 여기로 모여); holding it opens a
## wheel (위 탄약 · 오른쪽 위험 · 아래 도와줘 · 왼쪽 모여) and releasing
## toward an option sends it to the spot where the wheel opened.
func _update_wheel(s: Survivor, mouse: Vector2, delta: float) -> void:
	var g := s.game
	var screen := g.get_viewport().get_mouse_position()
	if Input.is_action_just_pressed("ping_wheel"):
		_wheel_held = 0.0
		g.ping_wheel_center = screen
		g.ping_wheel_world = mouse
	if _wheel_held < 0.0:
		return
	if Input.is_action_pressed("ping_wheel"):
		_wheel_held += delta / maxf(Engine.time_scale, 0.01)
		g.ping_wheel_open = _wheel_held >= WHEEL_HOLD
		if g.ping_wheel_open:
			g.ping_wheel_choice = Game.wheel_choice(screen - g.ping_wheel_center)
		return
	# Released.
	if _wheel_held < WHEEL_HOLD:
		g.do_action(s, "ping", [g.ping_wheel_world, "auto"])
	elif g.ping_wheel_choice != "":
		g.do_action(s, "ping", [g.ping_wheel_world, g.ping_wheel_choice])
	_wheel_held = -1.0
	g.ping_wheel_open = false
	g.ping_wheel_choice = ""
