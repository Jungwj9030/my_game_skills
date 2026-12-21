class_name PlayerController
extends RefCounted
## Turns keyboard and mouse input into survivor intent. Held input is
## written on the survivor; one-off actions go through [method Game.do_action]
## (sent to the host when playing online as a friend).
##
## Default keys ([InputSetup], all rebindable; the full sheet is
## [ControlsSheet], shown while H is held):
## WASD move · Shift run · Ctrl walk quietly · Space dodge roll · mouse aim · left click attack ·
## hold E interact · R carry a downed teammate / boost over a wall · Q ping (hold: call wheel) ·
## F flashlight · 1/2 weapon · 3 eat · 4 med · 5 antidote · T throw a 폭죽 미끼 · V throw a 화염병 (at the mouse) ·
## Tab (or I) bag, box and trades ([InventoryView]) · C next and X previous workbench recipe
## (only what can be made now, when there is any) or click one in the list.


## Seconds the wheel button must be held before the ping wheel opens.
const WHEEL_HOLD := 0.2

var _wheel_held := -1.0
## Was the player at a workbench last frame (to pick a makeable recipe on arrival).
var _at_bench := false
var _wheel_action := "ping_wheel"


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
	var g0 := s.game
	if Input.is_action_just_pressed("inventory") and not g0.ended:
		g0.inventory_open = not g0.inventory_open
		g0.sfx.play_ui("click")
	# With the bag open the mouse works the screen: no swinging, no searching.
	# Over the open workbench list a click picks a recipe instead of swinging.
	var on_bench := g0.mouse_on_bench()
	if on_bench and Input.is_action_just_pressed("attack"):
		var id := g0.bench_row_at_mouse()
		if id != "" and id != s.craft_choice:
			g0.bench_opened = true
			g0.do_action(s, "craft", [id])
			g0.sfx.play_ui("click")
	s.want_attack = Input.is_action_pressed("attack") and not g0.inventory_open and not on_bench
	s.want_interact = Input.is_action_pressed("interact") and not g0.inventory_open
	s.want_sprint = Input.is_action_pressed("sprint")
	s.want_walk = Input.is_action_pressed("walk")
	var g := s.game
	# With the bag open the number keys pick a teammate there instead.
	var hands := not g0.inventory_open
	if Input.is_action_just_pressed("roll"):
		g.do_action(s, "roll")
	if hands and Input.is_action_just_pressed("weapon_melee"):
		g.do_action(s, "weapon", ["melee"])
	if hands and Input.is_action_just_pressed("weapon_gun"):
		g.do_action(s, "weapon", ["gun"])
	if hands and Input.is_action_just_pressed("eat"):
		g.do_action(s, "eat")
	if hands and Input.is_action_just_pressed("use_med"):
		g.do_action(s, "med")
	if hands and Input.is_action_just_pressed("use_antidote") and not g.ended:
		g.do_action(s, "antidote")
	# Walking up to the workbench: if the last pick cannot be made now, start on
	# something that can, so E works straight away.
	var at_bench := g.supplies.near_bench(s, 3.2) != null
	if at_bench and not _at_bench:
		var ready := g.bench_ready(s)
		if not ready.is_empty() and not ready.has(s.craft_choice):
			g.do_action(s, "craft", [ready[0]])
	_at_bench = at_bench
	var step := 0
	if Input.is_action_just_pressed("craft_next"):
		step = -1 if Input.is_key_pressed(KEY_SHIFT) else 1
	if Input.is_action_just_pressed("craft_prev"):
		step = -1
	if step != 0:
		g.bench_opened = true
		var next := RecipeBook.step_choice(s.craft_choice, step, g.bench_shown(s), g.bench_ready(s))
		if next != "":
			g.do_action(s, "craft", [next])
			g.sfx.play_ui("click")
	for kind in ["decoy", "molotov"]:
		if Input.is_action_just_pressed("throw_" + kind) and not g.ended:
			g.do_action(s, "throw", [kind, mouse])
	if Input.is_action_just_pressed("flashlight"):
		g.do_action(s, "flashlight")
	if Input.is_action_just_pressed("coop") and not g.ended:
		g.do_action(s, "coop")
	_update_wheel(s, mouse, _delta)


## Middle mouse or Q (ping): a quick press pings what is under the cursor (위험!
## near a zombie, 여기 물자 있어! near supplies, else 저쪽으로 가자!);
## holding it opens the call wheel ([TeamCall]: 이리 와줘 · 치료해줘 · 위험 ·
## 물자 · 기다려 · 따라와 · 저쪽으로 가자 · 각자 움직여, clockwise from the
## top) and releasing toward an option calls it at the spot where the wheel
## opened.
func _update_wheel(s: Survivor, mouse: Vector2, delta: float) -> void:
	var g := s.game
	var screen := g.get_viewport().get_mouse_position()
	if _wheel_held < 0.0 and (Input.is_action_just_pressed("ping_wheel") or Input.is_action_just_pressed("ping")):
		_wheel_held = 0.0
		_wheel_action = "ping_wheel" if Input.is_action_just_pressed("ping_wheel") else "ping"
		g.ping_wheel_center = screen
		g.ping_wheel_world = mouse
	if _wheel_held < 0.0:
		return
	if Input.is_action_pressed(_wheel_action):
		_wheel_held += delta / maxf(Engine.time_scale, 0.01)
		g.ping_wheel_open = _wheel_held >= WHEEL_HOLD
		if g.ping_wheel_open:
			g.ping_wheel_choice = TeamCall.wheel_choice(screen - g.ping_wheel_center)
		return
	# Released.
	if _wheel_held < WHEEL_HOLD:
		g.do_action(s, "ping", [g.ping_wheel_world, "auto"])
	elif g.ping_wheel_choice != "":
		g.do_action(s, "ping", [g.ping_wheel_world, g.ping_wheel_choice])
	_wheel_held = -1.0
	g.ping_wheel_open = false
	g.ping_wheel_choice = ""
