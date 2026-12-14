class_name Zombie
extends CharacterBody2D
## A zombie of one of four types (normal, runner, brute, screamer).
##
## States (re-evaluated every [constant THINK_INTERVAL] seconds):
## [br]- WANDER: no survivor in sight → stroll to a random point.
## [br]- CHASE: walk toward the target survivor, routing through a safehouse
##   opening when the target is inside.
## [br]- BREACH: the opening on the route is boarded → hit the planks.
## [br]Transitions: WANDER→CHASE on sight/noise/scream or at night;
## CHASE→BREACH at a boarded opening; BREACH→CHASE when it breaks;
## CHASE→WANDER when the target is lost in daylight.
## Type stats come from game_balance.json "zombies".

signal died(zombie: Zombie)

enum State { WANDER, CHASE, BREACH }

const THINK_INTERVAL := 0.3

var type := "normal"
var radius := 11.0
var hp := 60.0
var max_hp := 60.0
var speed := 55.0
var damage := 8.0
var barricade_damage := 6.0
var attack_cooldown := 1.0
var sight := 260.0
var body_color := Color("6f8f66")
## At night every zombie hunts the nearest survivor regardless of sight.
var aggressive := false
var state := State.WANDER
var target: Survivor = null
var game: Game

var _data: Dictionary
var _think := 0.0
var _attack_cd := 0.0
var _wander_to := Vector2.ZERO
var _via: Barricade = null
var _breach: Barricade = null
var _sidestep := 0.0
var _sidestep_sign := 1.0
var _scream_cd := 0.0
var _scream_fx := 0.0
var _hit_flash := 0.0
var _knock := Vector2.ZERO
var _groan_cd := 0.0
var _shirt := Color.GRAY
var _wobble := 0.0


## Configures the zombie from its [param p_type] block in the balance file.
func setup(p_game: Game, p_type: String) -> void:
	game = p_game
	type = p_type
	_data = game.balance.dict("zombies." + type)
	max_hp = float(_data.get("hp", 60.0))
	hp = max_hp
	speed = float(_data.get("speed", 55.0))
	damage = float(_data.get("damage", 8.0))
	barricade_damage = float(_data.get("barricade_damage", 6.0))
	attack_cooldown = float(_data.get("attack_cooldown", 1.0))
	sight = float(_data.get("sight", 260.0))
	radius = float(_data.get("radius", 11.0))
	body_color = Color(_data.get("color", "6f8f66"))
	_scream_cd = float(_data.get("scream_cooldown", 0.0)) * 0.5
	collision_layer = World.LAYER_ZOMBIE
	collision_mask = World.LAYER_WALL | World.LAYER_BARRICADE | World.LAYER_ZOMBIE
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	add_child(shape)
	_think = game.rng.randf() * THINK_INTERVAL
	_sidestep_sign = 1.0 if game.rng.randf() < 0.5 else -1.0
	_groan_cd = game.rng.randf_range(1.0, 8.0)
	_wobble = game.rng.randf() * TAU
	var shirts := [Color("4a4f55"), Color("5a5048"), Color("4f5547"), Color("615a52"), Color("3e4144"), Color("6b6258")]
	_shirt = shirts[game.rng.randi_range(0, shirts.size() - 1)].darkened(0.25)


## Applies [param amount] damage pushed along [param dir]. Returns true on kill.
func take_hit(amount: float, dir: Vector2) -> bool:
	if hp <= 0.0:
		return false
	game.sfx.play("hit", global_position, -2.0)
	hp -= amount
	_hit_flash = 0.12
	game.fx.blood(global_position, dir, 6)
	_knock = dir * (120.0 if type != "brute" else 30.0)
	if state == State.WANDER:
		state = State.CHASE
	if hp <= 0.0:
		game.fx.corpse(global_position, rotation, radius, body_color)
		game.fx.blood(global_position, dir, 12)
		game.sfx.play("kill", global_position, 0.0)
		game.shake_at(global_position, 0.12)
		died.emit(self)
		queue_free()
		return true
	return false


## Makes the zombie hunt [param s] (noise, scream).
func alert(s: Survivor) -> void:
	if s and not s.stats.is_downed:
		target = s
		state = State.CHASE


func _physics_process(delta: float) -> void:
	if game == null or game.ended:
		return
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_hit_flash = maxf(_hit_flash - delta, 0.0)
	_scream_fx = maxf(_scream_fx - delta, 0.0)
	_scream_cd = maxf(_scream_cd - delta, 0.0)
	_sidestep = maxf(_sidestep - delta, 0.0)
	_wobble += delta * speed * 0.08
	_groan_cd -= delta
	if _groan_cd <= 0.0:
		_groan_cd = game.rng.randf_range(5.0, 12.0)
		game.sfx.play("groan" if game.rng.randf() < 0.5 else "groan2", global_position,
			-6.0 if type != "brute" else 0.0, 0.2)
	_think -= delta
	if _think <= 0.0:
		_think = THINK_INTERVAL
		_decide()
	var goal := _goal_point()
	var dir := Vector2.ZERO
	match state:
		State.BREACH:
			if _breach and _breach.state.is_intact():
				if global_position.distance_to(_breach.outer_point()) > radius + 20.0:
					dir = global_position.direction_to(_breach.outer_point())
				elif _attack_cd <= 0.0:
					_attack_cd = attack_cooldown
					_breach.state.damage(barricade_damage)
					game.sfx.play("thud", _breach.center(), -4.0 if type != "brute" else 2.0)
					game.fx.splinters(_breach.center(), 3 if type != "brute" else 9)
					if type == "brute":
						game.shake_at(_breach.center(), 0.15)
					if not _breach.state.is_intact():
						game.sfx.play("break", _breach.center(), 4.0)
						game.shake_at(_breach.center(), 0.4)
						game.toast("%s이(가) 뚫렸다!" % _breach.label)
			else:
				state = State.CHASE
		State.CHASE:
			if target:
				var dist := global_position.distance_to(target.global_position)
				if dist <= radius + 16.0 and not target.stats.is_downed:
					if _attack_cd <= 0.0:
						_attack_cd = attack_cooldown
						target.stats.take_damage(damage)
						game.on_survivor_hit(target, global_position.direction_to(target.global_position))
				else:
					dir = global_position.direction_to(goal)
				if type == "screamer" and _scream_cd <= 0.0 and dist <= sight:
					_scream_cd = float(_data.get("scream_cooldown", 9.0))
					_scream_fx = 0.6
					game.sfx.play("scream", global_position, 4.0)
					game.on_scream(self)
		State.WANDER:
			if global_position.distance_to(_wander_to) < 20.0 or _wander_to == Vector2.ZERO:
				_wander_to = game.world.random_open_point(game.rng, 0.0)
			dir = global_position.direction_to(_wander_to)
	var move_speed := speed if state != State.WANDER else speed * 0.5
	if _sidestep > 0.0:
		dir = (dir + dir.orthogonal() * _sidestep_sign * 1.5).normalized()
	velocity = dir * move_speed + _knock
	_knock = _knock.move_toward(Vector2.ZERO, 600.0 * delta)
	move_and_slide()
	if dir != Vector2.ZERO and get_slide_collision_count() > 0 and get_real_velocity().length() < move_speed * 0.35:
		_sidestep = 0.6
	if dir != Vector2.ZERO:
		rotation = lerp_angle(rotation, dir.angle(), 0.2)
	queue_redraw()


func _decide() -> void:
	if target and target.stats.is_downed:
		target = null
	var nearest: Survivor = null
	var best := INF
	for s in game.survivors:
		if s.stats.is_downed:
			continue
		var d := global_position.distance_to(s.global_position)
		if d < best:
			best = d
			nearest = s
	if nearest and (aggressive or best <= sight or state != State.WANDER):
		if target == null or best < global_position.distance_to(target.global_position) - 40.0:
			target = nearest
	if target == null:
		state = State.WANDER
		return
	if not aggressive and state == State.CHASE and global_position.distance_to(target.global_position) > sight * 2.5:
		target = null
		state = State.WANDER
		return
	if state == State.WANDER:
		state = State.CHASE
	# Crossing the safehouse wall? Pick the nearest opening and breach it if boarded.
	var inside_t := game.world.is_inside(target.global_position)
	var inside_me := game.world.is_inside(global_position)
	if inside_t != inside_me:
		if _via == null or not inside_me:
			_via = game.world.nearest_barricade(global_position)
		if not inside_me and _via.state.is_intact() and global_position.distance_to(_via.outer_point()) < radius + 60.0:
			state = State.BREACH
			_breach = _via
		elif state == State.BREACH and not _via.state.is_intact():
			state = State.CHASE
	else:
		_via = null
		if state == State.BREACH:
			state = State.CHASE


func _goal_point() -> Vector2:
	if target == null:
		return _wander_to
	return game.world.next_waypoint(global_position, target.global_position, _via)


func _draw() -> void:
	var c := body_color if _hit_flash <= 0.0 else Color.WHITE
	var shirt := _shirt if _hit_flash <= 0.0 else Color.WHITE
	var r := radius
	var sway := sin(_wobble) * 0.25
	# Shadow (unrotated offset).
	draw_set_transform(Vector2(3, 5).rotated(-rotation), 0.0, Vector2.ONE)
	draw_circle(Vector2.ZERO, r * 1.1, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO, sway * 0.4, Vector2.ONE)
	# Arms reaching forward, swaying out of step.
	var reach := r * (1.5 + 0.25 * sin(_wobble * 1.3))
	draw_line(Vector2(0, -r * 0.7), Vector2(reach, -r * 0.55 + sway * 6), c.darkened(0.15), 4.5)
	draw_line(Vector2(0, r * 0.7), Vector2(r * (1.5 + 0.25 * cos(_wobble * 1.3)), r * 0.55 - sway * 6), c.darkened(0.15), 4.5)
	draw_circle(Vector2(reach, -r * 0.55 + sway * 6), 2.8, c)
	# Torso (ragged shirt) and shoulders.
	draw_set_transform(Vector2.ZERO, sway * 0.4, Vector2(0.85, 1.25))
	draw_circle(Vector2.ZERO, r + 1.5, Color("141a12"))
	draw_circle(Vector2.ZERO, r, shirt)
	draw_set_transform(Vector2.ZERO, sway * 0.4, Vector2.ONE)
	draw_circle(Vector2(-r * 0.3, r * 0.4), r * 0.3, Color(0.3, 0.05, 0.05, 0.7))
	# Head.
	draw_circle(Vector2(r * 0.35, 0), r * 0.62, Color("141a12"))
	draw_circle(Vector2(r * 0.35, 0), r * 0.55, c)
	match type:
		"runner":
			draw_line(Vector2(-r, -r * 0.6), Vector2(-r * 1.7, -r * 1.0), shirt, 3.0)
			draw_line(Vector2(-r, r * 0.6), Vector2(-r * 1.7, r * 1.0), shirt, 3.0)
		"brute":
			draw_rect(Rect2(-r * 0.7, -r * 1.0, r * 0.5, r * 2.0), shirt.darkened(0.3))
			draw_circle(Vector2(-r * 0.1, -r * 0.95), r * 0.35, c.darkened(0.1))
			draw_circle(Vector2(-r * 0.1, r * 0.95), r * 0.35, c.darkened(0.1))
		"screamer":
			draw_circle(Vector2(r * 0.7, 0), r * 0.25, Color("2a0e12"))
			if _scream_fx > 0.0:
				var k := 1.0 - _scream_fx / 0.6
				for ring in 3:
					var rk := fmod(k + ring * 0.33, 1.0)
					draw_arc(Vector2.ZERO, 30 + 220 * rk, 0, TAU, 48, Color(0.95, 0.5, 0.95, (1.0 - rk) * 0.8), 3.0)
	draw_circle(Vector2(r * 0.6, -r * 0.25), 1.9, Color("f0e85a"))
	draw_circle(Vector2(r * 0.6, r * 0.25), 1.9, Color("f0e85a"))
	if hp < max_hp:
		draw_set_transform(Vector2.ZERO, -rotation)
		draw_rect(Rect2(-r, -r - 10, 2 * r, 3), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-r, -r - 10, 2 * r * hp / max_hp, 3), Color("d84a4a"))
	draw_set_transform(Vector2.ZERO)
