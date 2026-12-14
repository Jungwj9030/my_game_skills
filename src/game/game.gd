class_name Game
extends Node2D
## Root of one run of "서울, 세 번의 밤": owns the clock, the team stash, the
## survivors and zombies, and decides win (survive night 3) and loss (all four
## survivors downed). Design: design/game-brief.md.
##
## Command-line options (after `--`):
## [br]`--autoplay`  the player's survivor is driven by a bot (for demos/smoke runs)
## [br]`--night=N`   start at night N with every opening half boarded (testing)
## [br]`--seed=N`    fixed random seed
## [br]`--timescale=X`  run X times faster (smoke runs)
## [br]`--shots=DIR --shot-every=S`  save a PNG of the screen every S game seconds
## [br]`--quit-at=S`  print a run summary and quit after S game seconds

signal ended_run(won: bool)

const VEST_COLORS := [Color("d9443c"), Color("3d7bd9"), Color("e6c23a"), Color("43b05c")]
const NAMES := ["나", "민준", "서연", "지훈"]

var balance: Balance
var cycle: DayNightCycle
var stash: TeamStash
var world: World
var survivors: Array[Survivor] = []
var zombies: Array[Zombie] = []
var rng := RandomNumberGenerator.new()
var font: Font
var ended := false
var won := false
var ping_pos := Vector2.ZERO
var ping_time_left := 0.0
var player: Survivor

var _wave: WavePlan
var _night_elapsed := 0.0
var _zombie_layer: Node2D
var _camera: Camera2D
var _modulate: CanvasModulate
var _safehouse_light: PointLight2D
var _hud: Hud
var _autoplay := false
var _ping_marker: Node2D
var _args := {}
var _run_time := 0.0
var _next_shot := 0.0


func _ready() -> void:
	InputSetup.ensure_actions()
	font = load("res://assets/fonts/NanumSquareRoundB.ttf")
	balance = Balance.load_file()
	var args := _parse_args()
	_args = args
	if args.has("timescale"):
		Engine.time_scale = float(args["timescale"])
	rng.seed = int(args.get("seed", Time.get_ticks_usec()))
	_autoplay = args.has("autoplay")
	cycle = DayNightCycle.from_balance(balance)
	stash = TeamStash.from_balance(balance)
	world = World.new()
	add_child(world)
	world.build(World.load_map(), balance, rng, font)
	_zombie_layer = Node2D.new()
	add_child(_zombie_layer)
	_spawn_survivors()
	_setup_view()
	cycle.phase_changed.connect(_on_phase_changed)
	cycle.dusk_started.connect(func(_n: int) -> void: toast("해가 진다! 안전가옥으로 돌아가 창문을 막아라"))
	cycle.run_won.connect(func() -> void: _end(true))
	if args.has("night"):
		var n := clampi(int(args["night"]), 1, cycle.nights_to_win)
		cycle.night_index = n
		for b in world.barricades:
			b.state.add_plank()
			b.state.add_plank()
		cycle.skip_phase()
	else:
		_spawn_day_zombies()
		toast("1일차 낮. 해 지기 전에 물자를 모아라 (E 길게: 뒤지기)")


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out


func _spawn_survivors() -> void:
	var center := world.safehouse_rect.get_center()
	var offsets := [Vector2(-40, -20), Vector2(40, -20), Vector2(-40, 30), Vector2(40, 30)]
	for k in 4:
		var s := Survivor.new()
		var bot := k != 0 or _autoplay
		s.setup(self, k, NAMES[k], VEST_COLORS[k], k != 0)
		s.controller = BotBrain.new(rng) if bot else PlayerController.new()
		s.position = center + offsets[k]
		s.went_down.connect(_on_survivor_down)
		add_child(s)
		survivors.append(s)
	player = survivors[0]


func _setup_view() -> void:
	_camera = Camera2D.new()
	_camera.position = player.position
	_camera.position_smoothing_enabled = true
	_camera.limit_left = -200
	_camera.limit_top = -200
	_camera.limit_right = int(world.size.x) + 200
	_camera.limit_bottom = int(world.size.y) + 200
	add_child(_camera)
	_modulate = CanvasModulate.new()
	add_child(_modulate)
	_safehouse_light = PointLight2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 512
	gt.height = 512
	_safehouse_light.texture = gt
	_safehouse_light.texture_scale = 1.0
	_safehouse_light.color = Color("d8f0ff")
	_safehouse_light.position = world.safehouse_rect.get_center()
	add_child(_safehouse_light)
	_ping_marker = Node2D.new()
	_ping_marker.z_index = 5
	_ping_marker.draw.connect(_draw_ping)
	add_child(_ping_marker)
	_hud = Hud.new()
	_hud.game = self
	add_child(_hud)


func _process(delta: float) -> void:
	_run_time += delta
	if _args.has("shots") and _run_time >= _next_shot:
		_next_shot += float(_args.get("shot-every", 30.0))
		var img := get_viewport().get_texture().get_image()
		if img:
			img.save_png("%s/shot_%04d.png" % [_args["shots"], int(_run_time)])
	if _args.has("quit-at") and _run_time >= float(_args["quit-at"]):
		print(run_summary())
		get_tree().quit()


## One-line state summary for smoke runs.
func run_summary() -> String:
	var downed := 0
	for s in survivors:
		if s.stats.is_downed:
			downed += 1
	var bars: Array[String] = []
	for b in world.barricades:
		bars.append("%s=%d" % [b.id, int(b.state.hp)])
	return "RUN t=%.0f phase=%s night=%d ended=%s won=%s downed=%d zombies=%d stash=%s barricades=%s" % [
		_run_time, DayNightCycle.Phase.keys()[cycle.phase], cycle.night_index, ended, won, downed, zombies.size(),
		stash.counts, ", ".join(bars)]


func _physics_process(delta: float) -> void:
	if ended:
		return
	cycle.advance(delta)
	ping_time_left = maxf(ping_time_left - delta, 0.0)
	if cycle.phase == DayNightCycle.Phase.NIGHT and _wave:
		_night_elapsed += delta
		for e in _wave.pop_due(_night_elapsed):
			_spawn_zombie(e["type"], world.random_edge_point(rng), true)
	_update_lighting()
	_update_camera(delta)
	_ping_marker.queue_redraw()


func _draw_ping() -> void:
	if ping_time_left <= 0.0:
		return
	var pulse := fmod(ping_time_left, 1.0)
	_ping_marker.draw_arc(ping_pos, 12 + 18 * (1.0 - pulse), 0, TAU, 32, Color(0.4, 0.9, 1.0, pulse), 3.0)
	_ping_marker.draw_circle(ping_pos, 5, Color(0.4, 0.9, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not ended:
		get_tree().paused = not get_tree().paused
		_hud.set_paused(get_tree().paused)
	elif event.is_action_pressed("restart") and ended:
		get_tree().paused = false
		get_tree().reload_current_scene()
	elif event.is_action_pressed("debug_skip") and not ended:
		cycle.skip_phase()


func _update_lighting() -> void:
	var day_col := Color(1, 1, 1)
	var dusk_col := Color(1.0, 0.72, 0.55)
	var night_col := Color(0.16, 0.2, 0.36)
	var col := day_col
	var lights_on := false
	if cycle.phase == DayNightCycle.Phase.NIGHT:
		col = night_col
		lights_on = true
	elif cycle.is_dusk():
		var k := 1.0 - cycle.time_left / cycle.dusk_warning_seconds
		col = day_col.lerp(dusk_col, clampf(k * 2.0, 0.0, 1.0)).lerp(night_col, clampf(k * 2.0 - 1.0, 0.0, 1.0))
		lights_on = k > 0.5
	_modulate.color = col
	_safehouse_light.energy = 0.8 if lights_on else 0.0
	for s in survivors:
		s.set_flashlight(lights_on and not s.stats.is_downed)


func _update_camera(_delta: float) -> void:
	var view := get_viewport_rect().size
	var box := Rect2(player.global_position, Vector2.ZERO)
	for s in survivors:
		box = box.expand(s.global_position)
	box = box.grow(160)
	var fit := minf(view.x / box.size.x, view.y / box.size.y)
	var z := clampf(fit, 0.55, 1.0)
	_camera.zoom = _camera.zoom.lerp(Vector2(z, z), 0.05)
	_camera.position = box.get_center() if fit >= 0.55 else player.global_position


func _on_phase_changed(phase: DayNightCycle.Phase, night_index: int) -> void:
	if phase == DayNightCycle.Phase.NIGHT:
		var nights: Array = balance.get_value("nights", [])
		var counts: Dictionary = nights[mini(night_index - 1, nights.size() - 1)] if not nights.is_empty() else {}
		_wave = WavePlan.build(counts, cycle.night_seconds, balance.f("night_spawn_fraction", 0.75))
		_night_elapsed = 0.0
		for z in zombies:
			z.aggressive = true
		toast("%d번째 밤이 왔다. 새벽까지 버텨라!" % night_index)
	elif phase == DayNightCycle.Phase.DAY:
		_wave = null
		for z in zombies:
			z.aggressive = false
		for s in survivors:
			if s.stats.is_downed:
				s.stats.add_revive(s.stats.revive_seconds)
		for spot in world.loot_spots:
			spot.restock(balance.i("loot.restock_per_day", 2))
		toast("%d일차 아침. 살아남았다! 건물에 물자가 다시 생겼다" % night_index)
		_spawn_day_zombies()


func _spawn_day_zombies() -> void:
	var counts: Array = balance.get_value("day_zombies", [6])
	var n := int(counts[mini(cycle.night_index - 1, counts.size() - 1)])
	for _i in n:
		_spawn_zombie("normal", world.random_open_point(rng, 420.0), false)


func _spawn_zombie(type: String, pos: Vector2, aggressive: bool) -> Zombie:
	var z := Zombie.new()
	z.setup(self, type)
	z.position = pos
	z.aggressive = aggressive
	z.died.connect(_on_zombie_died)
	_zombie_layer.add_child(z)
	zombies.append(z)
	return z


func _on_zombie_died(z: Zombie) -> void:
	zombies.erase(z)


func _on_survivor_down(s: Survivor) -> void:
	toast("%s 쓰러짐! 가까이 가서 E 길게 눌러 살려라" % s.display_name)
	for o in survivors:
		if not o.stats.is_downed:
			return
	_end(false)


## Called by a screamer: nearby zombies hunt its target, and more arrive.
func on_scream(z: Zombie) -> void:
	var r := float(balance.dict("zombies.screamer").get("scream_radius", 500.0))
	for o in zombies:
		if o != z and o.global_position.distance_to(z.global_position) <= r:
			o.alert(z.target)
	var extra := int(balance.dict("zombies.screamer").get("scream_spawn", 2))
	for _i in extra:
		var p := world.random_edge_point(rng)
		_spawn_zombie("normal", p, true).alert(z.target)
	toast("비명 좀비가 소리를 질렀다! 좀비가 몰려온다")


## A gunshot: zombies within earshot come to the shooter.
func make_noise(pos: Vector2) -> void:
	var shooter: Survivor = null
	for s in survivors:
		if s.global_position.distance_to(pos) < 1.0:
			shooter = s
	if shooter == null:
		return
	for z in zombies:
		if z.state == Zombie.State.WANDER and z.global_position.distance_to(pos) <= z.sight * 1.6:
			z.alert(shooter)


## Sets a ping (Q) that bots walk to for a while.
func set_ping(pos: Vector2) -> void:
	ping_pos = pos
	ping_time_left = balance.f("bots.ping_follow_seconds", 12.0)
	toast("동료들에게 핑: 여기로!")


## Shows a short message in the HUD log.
func toast(msg: String) -> void:
	if _hud:
		_hud.push_message(msg)


## Formats a list of found items in Korean ("음식 2, 판자 1").
static func items_text(items: Array[String]) -> String:
	if items.is_empty():
		return "아무것도 없음"
	var names := {"food": "음식", "med": "약", "planks": "판자", "ammo": "탄약"}
	var counts := {}
	for it in items:
		counts[it] = int(counts.get(it, 0)) + 1
	var parts: Array[String] = []
	for k in counts:
		parts.append("%s %d" % [names.get(k, k), counts[k]])
	return ", ".join(parts)


func _end(p_won: bool) -> void:
	if ended:
		return
	ended = true
	won = p_won
	_hud.show_results(p_won)
	ended_run.emit(p_won)
