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


## Applies [param amount] damage pushed along [param dir]. Returns true on kill.
func take_hit(amount: float, dir: Vector2) -> bool:
	if hp <= 0.0:
		return false
	hp -= amount
	_hit_flash = 0.12
	_knock = dir * (120.0 if type != "brute" else 30.0)
	if state == State.WANDER:
		state = State.CHASE
	if hp <= 0.0:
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
					if not _breach.state.is_intact():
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
				else:
					dir = global_position.direction_to(goal)
				if type == "screamer" and _scream_cd <= 0.0 and dist <= sight:
					_scream_cd = float(_data.get("scream_cooldown", 9.0))
					_scream_fx = 0.6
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
	var r := radius
	# Arms reaching forward.
	draw_line(Vector2(0, -r * 0.6), Vector2(r * 1.5, -r * 0.5), c.darkened(0.2), 4.0)
	draw_line(Vector2(0, r * 0.6), Vector2(r * 1.5, r * 0.5), c.darkened(0.2), 4.0)
	draw_circle(Vector2.ZERO, r + 1.5, Color("1e241c"))
	draw_circle(Vector2.ZERO, r, c)
	draw_circle(Vector2(r * 0.25, 0), r * 0.55, c.lightened(0.15))
	match type:
		"runner":
			draw_line(Vector2(-r, -r * 0.6), Vector2(-r * 1.6, -r), c, 3.0)
		"brute":
			draw_rect(Rect2(-r * 0.6, -r * 0.9, r * 0.5, r * 1.8), c.darkened(0.3))
		"screamer":
			draw_circle(Vector2(r * 0.6, 0), r * 0.3, Color("2a0e12"))
			if _scream_fx > 0.0:
				var k := 1.0 - _scream_fx / 0.6
				draw_arc(Vector2.ZERO, 30 + 200 * k, 0, TAU, 48, Color(0.9, 0.5, 0.9, 1.0 - k), 3.0)
	draw_circle(Vector2(r * 0.55, -r * 0.3), 1.8, Color("e8e05a"))
	draw_circle(Vector2(r * 0.55, r * 0.3), 1.8, Color("e8e05a"))
	if hp < max_hp:
		draw_set_transform(Vector2.ZERO, -rotation)
		draw_rect(Rect2(-r, -r - 8, 2 * r, 3), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-r, -r - 8, 2 * r * hp / max_hp, 3), Color("d84a4a"))
		draw_set_transform(Vector2.ZERO)
