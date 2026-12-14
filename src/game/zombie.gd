class_name Zombie
extends CharacterBody3D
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
## Type stats come from game_balance.json "zombies" (metres).

signal died(zombie: Zombie)

enum State { WANDER, CHASE, BREACH }

const THINK_INTERVAL := 0.3

var type := "normal"
var radius := 0.34
var hp := 60.0
var max_hp := 60.0
var speed := 1.7
var damage := 8.0
var barricade_damage := 6.0
var attack_cooldown := 1.0
var sight := 8.0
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
var _hit_flash := 0.0
var _knock := Vector2.ZERO
var _groan_cd := 0.0
var _wobble := 0.0
var _lunge := 0.0
var _facing := 0.0
var _slow_time := 0.0
var _slow_mul := 1.0

var _rig: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _parts: Array[MeshInstance3D] = []
var _flash_mat: StandardMaterial3D
var _hp_bar: MeshInstance3D


## Configures the zombie from its [param p_type] block in the balance file.
func setup(p_game: Game, p_type: String) -> void:
	game = p_game
	type = p_type
	_data = game.balance.dict("zombies." + type)
	max_hp = float(_data.get("hp", 60.0))
	hp = max_hp
	speed = float(_data.get("speed", 1.7))
	damage = float(_data.get("damage", 8.0))
	barricade_damage = float(_data.get("barricade_damage", 6.0))
	attack_cooldown = float(_data.get("attack_cooldown", 1.0))
	sight = float(_data.get("sight", 8.0))
	radius = float(_data.get("radius", 0.34))
	body_color = Color(str(_data.get("color", "6f8f66")))
	_scream_cd = float(_data.get("scream_cooldown", 0.0)) * 0.5
	collision_layer = World.LAYER_ZOMBIE
	collision_mask = World.LAYER_WALL | World.LAYER_BARRICADE | World.LAYER_ZOMBIE
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = maxf(1.7 * _scale(), radius * 2.0 + 0.1)
	shape.shape = cap
	shape.position.y = cap.height * 0.5
	add_child(shape)
	_think = game.rng.randf() * THINK_INTERVAL
	_sidestep_sign = 1.0 if game.rng.randf() < 0.5 else -1.0
	_groan_cd = game.rng.randf_range(1.0, 8.0)
	_wobble = game.rng.randf() * TAU
	_build_model()


func _scale() -> float:
	match type:
		"brute": return 1.35
		"runner": return 0.95
	return 1.0


func _part(parent: Node3D, sz: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := game.world.box(sz, pos, col, 0.85, parent)
	_parts.append(mi)
	return mi


func _build_model() -> void:
	var shirts := [Color("4a4f55"), Color("5a5048"), Color("4f5547"), Color("615a52"), Color("3e4144"), Color("6b6258")]
	var shirt: Color = shirts[game.rng.randi_range(0, shirts.size() - 1)]
	if type == "screamer":
		shirt = Color("6a4a6e")
	var skin := body_color
	var s := _scale()
	_rig = Node3D.new()
	_rig.scale = Vector3(s, s, s)
	add_child(_rig)
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.12, 0.8, 0)
	_rig.add_child(_leg_l)
	_part(_leg_l, Vector3(0.16, 0.8, 0.18), Vector3(0, -0.4, 0), Color("2c2a28"))
	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.12, 0.8, 0)
	_rig.add_child(_leg_r)
	_part(_leg_r, Vector3(0.16, 0.8, 0.18), Vector3(0, -0.4, 0), Color("2c2a28"))
	var torso := Node3D.new()
	torso.position = Vector3(0, 0.85, 0)
	torso.rotation.x = 0.25 if type != "runner" else 0.5
	_rig.add_child(torso)
	_part(torso, Vector3(0.5 if type != "brute" else 0.7, 0.62, 0.32), Vector3(0, 0.3, 0), shirt)
	_part(torso, Vector3(0.18, 0.2, 0.05), Vector3(-0.1, 0.25, 0.17), Color("5a1010"))
	var head := _part(torso, Vector3(0.3, 0.3, 0.3), Vector3(0.03, 0.78, 0.06), skin)
	head.rotation.z = 0.25
	_part(torso, Vector3(0.05, 0.05, 0.02), Vector3(-0.04, 0.82, 0.22), Color("f0e85a"))
	_part(torso, Vector3(0.05, 0.05, 0.02), Vector3(0.1, 0.82, 0.22), Color("f0e85a"))
	if type == "screamer":
		_part(torso, Vector3(0.12, 0.12, 0.02), Vector3(0.03, 0.7, 0.22), Color("1a0508"))
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.31 if type != "brute" else -0.42, 0.55, 0)
	torso.add_child(_arm_l)
	_part(_arm_l, Vector3(0.13, 0.6, 0.13), Vector3(0, -0.3, 0), skin)
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.31 if type != "brute" else 0.42, 0.55, 0)
	torso.add_child(_arm_r)
	_part(_arm_r, Vector3(0.13, 0.6, 0.13), Vector3(0, -0.3, 0), skin)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color.WHITE
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color.WHITE
	_hp_bar = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.06, 0.06)
	_hp_bar.mesh = bm
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.albedo_color = Color("d84a4a")
	hm.no_depth_test = true
	_hp_bar.material_override = hm
	_hp_bar.position.y = 2.1 * s
	_hp_bar.visible = false
	add_child(_hp_bar)


## Plane position (x, z).
func plane_pos() -> Vector2:
	return World.to2(global_position)


## Applies [param amount] damage pushed along plane [param dir]. Returns true on kill.
func take_hit(amount: float, dir: Vector2) -> bool:
	if hp <= 0.0:
		return false
	game.sfx.play("hit", global_position, -2.0)
	hp -= amount
	_hit_flash = 0.1
	var chest := global_position + Vector3(0, 1.1 * _scale(), 0)
	game.fx.blood(chest, World.to3(dir), 8)
	_knock = dir * (4.0 if type != "brute" else 1.0)
	if state == State.WANDER:
		state = State.CHASE
	if hp <= 0.0:
		game.fx.corpse(self, World.to3(dir))
		game.fx.blood(chest, World.to3(dir), 16)
		game.sfx.play("kill", global_position, 0.0)
		game.shake_at(global_position, 0.12)
		died.emit(self)
		queue_free()
		return true
	return false


## Slows movement to [param mul] of normal for [param seconds] (traps).
func slow(mul: float, seconds: float) -> void:
	_slow_mul = clampf(mul, 0.0, 1.0)
	_slow_time = maxf(_slow_time, seconds)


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
	_scream_cd = maxf(_scream_cd - delta, 0.0)
	_sidestep = maxf(_sidestep - delta, 0.0)
	_lunge = maxf(_lunge - delta, 0.0)
	_slow_time = maxf(_slow_time - delta, 0.0)
	_wobble += delta * speed * 2.5
	_groan_cd -= delta
	if _groan_cd <= 0.0:
		_groan_cd = game.rng.randf_range(5.0, 12.0)
		game.sfx.play("groan" if game.rng.randf() < 0.5 else "groan2", global_position,
			-4.0 if type != "brute" else 2.0, 0.2)
	_think -= delta
	if _think <= 0.0:
		_think = THINK_INTERVAL
		_decide()
	var me := plane_pos()
	var dir := Vector2.ZERO
	match state:
		State.BREACH:
			if _breach and _breach.state.is_intact():
				if me.distance_to(_breach.outer_point()) > radius + 0.6:
					dir = me.direction_to(_breach.outer_point())
				elif _attack_cd <= 0.0:
					_attack_cd = attack_cooldown
					_lunge = 0.25
					_face(me.direction_to(_breach.center()))
					_breach.state.damage(barricade_damage)
					var bpos := World.to3(_breach.center(), 0.8)
					game.sfx.play("thud", bpos, -4.0 if type != "brute" else 2.0)
					game.fx.splinters(bpos, 3 if type != "brute" else 9)
					if type == "brute":
						game.shake_at(bpos, 0.15)
					if not _breach.state.is_intact():
						game.sfx.play("break", bpos, 4.0)
						game.shake_at(bpos, 0.4)
						game.toast("%s이(가) 뚫렸다!" % _breach.label)
			else:
				state = State.CHASE
		State.CHASE:
			if target:
				var dist := me.distance_to(target.plane_pos())
				if dist <= radius + 0.55 and not target.stats.is_downed:
					_face(me.direction_to(target.plane_pos()))
					if _attack_cd <= 0.0:
						_attack_cd = attack_cooldown
						_lunge = 0.25
						target.stats.take_damage(damage)
						game.on_survivor_hit(target, me.direction_to(target.plane_pos()))
				else:
					dir = me.direction_to(_goal_point())
				if type == "screamer" and _scream_cd <= 0.0 and dist <= sight:
					_scream_cd = float(_data.get("scream_cooldown", 9.0))
					game.sfx.play("scream", global_position, 4.0)
					game.fx.scream_ring(global_position)
					game.on_scream(self)
		State.WANDER:
			if me.distance_to(_wander_to) < 0.8 or _wander_to == Vector2.ZERO:
				_wander_to = game.world.random_open_point(game.rng, 0.0)
			dir = me.direction_to(_wander_to)
	var move_speed := speed if state != State.WANDER else speed * 0.5
	if _slow_time > 0.0:
		move_speed *= _slow_mul
	if _sidestep > 0.0:
		dir = (dir + dir.orthogonal() * _sidestep_sign * 1.5).normalized()
	var v := dir * move_speed + _knock
	velocity = Vector3(v.x, 0.0, v.y)
	_knock = _knock.move_toward(Vector2.ZERO, 20.0 * delta)
	move_and_slide()
	global_position.y = 0.0
	if dir != Vector2.ZERO and get_slide_collision_count() > 0 and get_real_velocity().length() < move_speed * 0.35:
		_sidestep = 0.6
	if dir != Vector2.ZERO:
		_face(dir)
	_animate()


func _face(d: Vector2) -> void:
	_facing = lerp_angle(_facing, atan2(d.x, d.y), 0.2)


func _animate() -> void:
	_rig.rotation.y = _facing
	var sway := sin(_wobble) * 0.15
	_rig.rotation.z = sway
	var stride := sin(_wobble) * 0.5
	_leg_l.rotation.x = stride
	_leg_r.rotation.x = -stride
	var reach := -PI / 2 + 0.2 + (0.6 * _lunge / 0.25)
	_arm_l.rotation.x = reach + sin(_wobble * 1.3) * 0.25
	_arm_r.rotation.x = reach + cos(_wobble * 1.3) * 0.25
	var flash := _hit_flash > 0.0
	for p in _parts:
		p.material_overlay = _flash_mat if flash else null
	_hp_bar.visible = hp < max_hp
	if _hp_bar.visible:
		_hp_bar.scale.x = maxf(hp / max_hp, 0.02)


func _decide() -> void:
	if target and target.stats.is_downed:
		target = null
	var me := plane_pos()
	var nearest: Survivor = null
	var best := INF
	for s in game.survivors:
		if s.stats.is_downed:
			continue
		var d := me.distance_to(s.plane_pos())
		if d < best:
			best = d
			nearest = s
	if nearest and (aggressive or best <= sight or state != State.WANDER):
		if target == null or best < me.distance_to(target.plane_pos()) - 1.2:
			target = nearest
	if target == null:
		state = State.WANDER
		return
	if not aggressive and state == State.CHASE and me.distance_to(target.plane_pos()) > sight * 2.5:
		target = null
		state = State.WANDER
		return
	if state == State.WANDER:
		state = State.CHASE
	var inside_t := game.world.is_inside(target.plane_pos())
	var inside_me := game.world.is_inside(me)
	if inside_t != inside_me:
		if _via == null or not inside_me:
			_via = game.world.nearest_barricade(me)
		if not inside_me and _via.state.is_intact() and me.distance_to(_via.outer_point()) < radius + 2.0:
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
	return game.world.next_waypoint(plane_pos(), target.plane_pos(), _via)
