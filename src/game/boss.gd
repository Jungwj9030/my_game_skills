class_name Boss
extends Zombie
## The boss zombie 거인: a huge mutant that comes on a region's last night.
##
## It hunts one survivor at a time ([BossAggro]): the target has a red arrow
## over their head, and a few seconds before it switches, the next target gets
## a yellow one and the HUD names them, so the team can plan who holds it.
## Its front is armoured (bone plates, less damage) and its back has a glowing
## weak spot (more damage, less aggro): one survivor keeps it busy while the
## others strike from behind.
## Moves: a ground slam (red circle, then a big hit: roll out of it) when the
## target is close, a charge (red lane) when the target is far, a roar that
## calls zombies, and a rage below "rage_at" HP.
## Numbers come from "boss" in game_balance.json.

const RED := Color(1.0, 0.18, 0.12)
const AMBER := Color(1.0, 0.8, 0.2)

var aggro: BossAggro
var raged := false
## "", "slam", "charge_windup" or "charge".
var mode := ""
## Plane point the slam lands on.
var slam_at := Vector2.ZERO
var charge_dir := Vector2.ZERO

var _b: Dictionary
var _mode_t := 0.0
var _slam_cd := 2.0
var _charge_cd := 3.0
var _summon_t := 0.0
var _base_speed := 2.0
var _charge_hit: Array[Survivor] = []
var _disc: MeshInstance3D
var _disc_mat: StandardMaterial3D
var _lane: MeshInstance3D
var _marker: MeshInstance3D
var _next_marker: MeshInstance3D
var _weak: MeshInstance3D


## Configures the boss. Call before adding to the tree.
func setup_boss(p_game: Game) -> void:
	setup(p_game, "boss", "construction")
	_b = game.balance.dict("boss")
	aggressive = true
	target_locked = true
	aggro = BossAggro.from_defs(_b)
	_base_speed = speed
	_summon_t = float(_b.get("summon_seconds", 20.0))
	_dress_boss()
	_disc = _ground_mesh()
	_lane = _ground_mesh()
	(_lane.mesh as BoxMesh).size = Vector3(1.6, 0.04, 1.0)
	_marker = _arrow(RED)
	_next_marker = _arrow(AMBER)


func _ground_mesh() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(1, 0.04, 1)
	mi.mesh = m
	if _disc_mat == null:
		_disc_mat = StandardMaterial3D.new()
		_disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_disc_mat.albedo_color = Color(RED, 0.4)
	mi.material_override = _disc_mat
	mi.visible = false
	mi.top_level = true
	add_child(mi)
	return mi


func _arrow(col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.32
	cm.bottom_radius = 0.0
	cm.height = 0.55
	cm.radial_segments = 4
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.no_depth_test = true
	mi.material_override = m
	mi.visible = false
	mi.top_level = true
	add_child(mi)
	return mi


## Bone plates on the chest and a glowing sac on the back (the weak spot).
func _dress_boss() -> void:
	# One sickly grey-green hide (torn clothes long gone), a little uneven.
	var hide := Color(str(_b.get("color", "4a5a44")))
	for k in _body.meshes.size():
		_body.meshes[k].material_override = game.world.actor_mat(hide.lightened(0.06 * (k % 3)), 0.9)
	var bone := Color("d8d0b8")
	for k in 3:
		_body.box(_body.spine, Vector3(0.44 - k * 0.06, 0.1, 0.06), Vector3(0, 0.12 + k * 0.14, 0.16), bone)
	_body.box(_body.head, Vector3(0.3, 0.08, 0.1), Vector3(0, 0.2, 0.12), bone)
	for sx in [-1.0, 1.0]:
		_body.box(_body.arm_l if sx < 0 else _body.arm_r, Vector3(0.2, 0.3, 0.2), Vector3(0, -0.12, 0), bone.darkened(0.15))
	_weak = _body.box(_body.spine, Vector3(0.34, 0.3, 0.12), Vector3(0, 0.3, -0.19), Color("c02818"))
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("ff3a20")
	wm.emission_enabled = true
	wm.emission = Color("ff3a20")
	wm.emission_energy_multiplier = 1.6
	_weak.material_override = wm


## Plane facing (unit vector the boss looks along).
func facing() -> Vector2:
	return Vector2(sin(_facing), cos(_facing))


## True when a hit travelling along [param dir] lands on the back.
func is_from_behind(dir: Vector2) -> bool:
	var half := deg_to_rad(float(_b.get("back_arc_degrees", 120.0))) * 0.5
	return dir.length() > 0.0 and absf(dir.angle_to(facing())) <= half


## True when plane point [param p] is about to be hit by a slam or charge.
func threatens(p: Vector2) -> bool:
	match mode:
		"slam":
			return p.distance_to(slam_at) <= float(_b.get("slam_radius", 3.0)) + 0.4
		"charge_windup", "charge":
			var me := plane_pos()
			var end := me + charge_dir * float(_b.get("charge_speed", 10.0)) * float(_b.get("charge_seconds", 1.0))
			return Geometry2D.get_closest_point_to_segment(p, me, end).distance_to(p) <= radius + 1.0
	return false


## The survivor currently hunted, or null.
func target_survivor() -> Survivor:
	return _slot(aggro.target)


## The announced next target, or null.
func next_survivor() -> Survivor:
	return _slot(aggro.next_target)


func _slot(i: int) -> Survivor:
	for s in game.survivors:
		if s.index == i:
			return s
	return null


func lure(_p: Vector2, _seconds: float) -> void:
	pass  # Fireworks do not fool it.


func take_hit(amount: float, dir: Vector2, by: Survivor = null, force: float = 1.0) -> bool:
	var behind := is_from_behind(dir)
	var mul := float(_b.get("back_damage", 2.0)) if behind else float(_b.get("front_damage", 0.6))
	if by:
		mul *= 1.0 + by.profession.bonus("boss_damage")
		aggro.on_hit(by.index, amount * mul, behind)
	last_hit_mul = mul
	if behind and by and not by.is_bot:
		game.fx.sparks(global_position + Vector3(0, 2.2, 0) - World.to3(facing()) * 0.5)
	return super.take_hit(amount * mul, dir, by, force)


func _physics_process(delta: float) -> void:
	if game == null or game.ended:
		return
	if game.net_puppet:
		_net_boss_tick()
		net_tick(delta)
		return
	_tick_aggro(delta)
	_slam_cd = maxf(_slam_cd - delta, 0.0)
	_charge_cd = maxf(_charge_cd - delta, 0.0)
	_summon_t -= delta
	if _summon_t <= 0.0:
		_summon_t = float(_b.get("summon_seconds", 20.0))
		game.on_boss_roar(self)
	if not raged and hp < max_hp * float(_b.get("rage_at", 0.4)):
		raged = true
		_base_speed *= float(_b.get("rage_speed", 1.3))
		game.on_boss_rage(self)
	_update_markers()
	var me := plane_pos()
	match mode:
		"slam":
			_mode_t -= delta
			_show_disc(slam_at, float(_b.get("slam_radius", 3.0)), 1.0 - _mode_t / _windup("slam_windup"))
			_face(me.direction_to(slam_at))
			_lunge = 0.25 if _mode_t < 0.2 else 0.0
			if _mode_t <= 0.0:
				_do_slam()
			speed = 0.0
			_attack_cd = maxf(_attack_cd, 0.3)
		"charge_windup":
			_mode_t -= delta
			_show_lane(1.0 - _mode_t / _windup("charge_windup"))
			_face(charge_dir)
			speed = 0.0
			_attack_cd = maxf(_attack_cd, 0.3)
			if _mode_t <= 0.0:
				mode = "charge"
				_mode_t = float(_b.get("charge_seconds", 1.0))
				_charge_hit.clear()
				game.sfx.play("scream", global_position, 4.0, 0.1)
		"charge":
			_charge(delta)
			return
		_:
			speed = _base_speed
			_disc.visible = false
			_lane.visible = false
			var t := target_survivor()
			if t and not t.stats.is_downed and state == State.CHASE:
				var d := me.distance_to(t.plane_pos())
				var same := game.world.shelter_at(me) == game.world.shelter_at(t.plane_pos())
				if d <= float(_b.get("slam_range", 3.5)) and _slam_cd <= 0.0:
					_start_slam(t)
				elif same and d >= float(_b.get("charge_min_distance", 8.0)) and _charge_cd <= 0.0 \
						and game.world.shelter_at(me) == null and _clear_line(me, t.plane_pos()):
					mode = "charge_windup"
					_mode_t = _windup("charge_windup")
					charge_dir = me.direction_to(t.plane_pos())
					_charge_cd = float(_b.get("charge_cooldown", 7.0)) * (float(_b.get("rage_cooldown", 0.7)) if raged else 1.0)
					game.sfx.play("groan2", global_position, 8.0, 0.05)
	super._physics_process(delta)


func _windup(key: String) -> float:
	return maxf(float(_b.get(key, 1.0)) * (0.85 if raged else 1.0), 0.2)


func _tick_aggro(delta: float) -> void:
	var standing: Array = []
	for s in game.survivors:
		if not s.stats.is_downed:
			standing.append(s.index)
	if aggro.target == -1 and not standing.is_empty():
		var best := INF
		for s in game.survivors:
			var d := s.plane_pos().distance_to(plane_pos())
			if not s.stats.is_downed and d < best:
				best = d
				aggro.start(s.index)
	match aggro.tick(delta, standing):
		"warn":
			game.on_boss_warn(self, next_survivor())
		"switch":
			game.on_boss_target(self, target_survivor())
	target = target_survivor()
	if target and target.stats.is_downed:
		target = null
	if target:
		state = State.CHASE if state == State.WANDER else state


func _start_slam(t: Survivor) -> void:
	mode = "slam"
	_mode_t = _windup("slam_windup")
	var me := plane_pos()
	slam_at = me + (t.plane_pos() - me).limit_length(float(_b.get("slam_range", 3.5)) * 0.8)
	_slam_cd = float(_b.get("slam_cooldown", 4.5)) * (float(_b.get("rage_cooldown", 0.7)) if raged else 1.0)
	game.sfx.play("groan", global_position, 8.0, 0.05)


func _do_slam() -> void:
	mode = ""
	_disc.visible = false
	var r := float(_b.get("slam_radius", 3.0))
	var dmg := float(_b.get("slam_damage", 45.0)) * game.scaling.damage_mul
	for s in game.survivors:
		if not s.stats.is_downed and s.plane_pos().distance_to(slam_at) <= r:
			s.take_zombie_hit(dmg, slam_at.direction_to(s.plane_pos()), "boss")
	var p := World.to3(slam_at, 0.2)
	game.fx.scream_ring(p)
	game.fx.splinters(p, 14)
	game.sfx.play("break", p, 6.0, 0.1)
	game.shake_at(p, 0.55)


func _charge(delta: float) -> void:
	_mode_t -= delta
	_lane.visible = false
	var v := charge_dir * float(_b.get("charge_speed", 10.0))
	velocity = Vector3(v.x, 0, v.y)
	move_and_slide()
	global_position.y = 0.0
	_wobble += delta * 12.0
	_lunge = 0.25
	var me := plane_pos()
	for s in game.survivors:
		if not s.stats.is_downed and not _charge_hit.has(s) and s.plane_pos().distance_to(me) <= radius + 0.7:
			_charge_hit.append(s)
			s.take_zombie_hit(float(_b.get("charge_damage", 40.0)) * game.scaling.damage_mul, charge_dir, "boss")
			game.shake_at(s.global_position, 0.35)
	var blocked := get_slide_collision_count() > 0 and get_real_velocity().length() < 2.0
	if _mode_t <= 0.0 or blocked:
		mode = ""
		if blocked:
			game.sfx.play("thud", global_position, 6.0)
			game.shake_at(global_position, 0.3)
			_stagger = 1.0
	_update_markers()
	_animate()


func _clear_line(a: Vector2, b: Vector2) -> bool:
	var q := PhysicsRayQueryParameters3D.create(World.to3(a, 1.0), World.to3(b, 1.0), World.LAYER_WALL | World.LAYER_BARRICADE)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _show_disc(at: Vector2, r: float, k: float) -> void:
	_disc.visible = true
	_disc.global_position = World.to3(at, 0.06)
	_disc.scale = Vector3(r * 2.0, 1, r * 2.0) * (0.3 + 0.7 * clampf(k, 0.0, 1.0))
	_disc.rotation.y = 0.0
	_disc_mat.albedo_color = Color(RED, 0.25 + 0.35 * clampf(k, 0.0, 1.0))


func _show_lane(k: float) -> void:
	var length := float(_b.get("charge_speed", 10.0)) * float(_b.get("charge_seconds", 1.0))
	_lane.visible = true
	var mid := plane_pos() + charge_dir * length * 0.5
	_lane.global_position = World.to3(mid, 0.06)
	_lane.rotation = Vector3(0, atan2(charge_dir.x, charge_dir.y), 0)
	_lane.scale = Vector3(1, 1, length)
	_disc_mat.albedo_color = Color(RED, 0.25 + 0.35 * clampf(k, 0.0, 1.0))


func _update_markers() -> void:
	var bob := 0.15 * sin(Time.get_ticks_msec() * 0.008)
	var t := target_survivor()
	_marker.visible = t != null and not t.stats.is_downed
	if _marker.visible:
		_marker.global_position = t.global_position + Vector3(0, 2.9 + bob, 0)
	var n := next_survivor()
	_next_marker.visible = n != null and n != t and not n.stats.is_downed
	if _next_marker.visible:
		_next_marker.global_position = n.global_position + Vector3(0, 3.0 - bob, 0)


# --- Online (see NetSync) ----------------------------------------------------

const _MODES := ["", "slam", "charge_windup", "charge"]
var _net_k := 0.0


## Host: boss-only state (attack telegraphs, aggro) for a snapshot.
func net_boss_state() -> Array:
	var k := 0.0
	if mode == "slam":
		k = 1.0 - _mode_t / _windup("slam_windup")
	elif mode == "charge_windup":
		k = 1.0 - _mode_t / _windup("charge_windup")
	return [_MODES.find(mode), snappedf(k, 0.01), slam_at.x, slam_at.y, charge_dir.x, charge_dir.y,
		aggro.target, aggro.next_target, snappedf(aggro.time_left, 0.1), raged]


## Friend: takes [method net_boss_state].
func net_boss_apply(d: Array) -> void:
	mode = _MODES[clampi(int(d[0]), 0, _MODES.size() - 1)]
	_net_k = float(d[1])
	slam_at = Vector2(float(d[2]), float(d[3]))
	charge_dir = Vector2(float(d[4]), float(d[5]))
	aggro.target = int(d[6])
	aggro.next_target = int(d[7])
	aggro.time_left = float(d[8])
	raged = bool(d[9])


func _net_boss_tick() -> void:
	_update_markers()
	_disc.visible = false
	_lane.visible = false
	if mode == "slam":
		_show_disc(slam_at, float(_b.get("slam_radius", 3.0)), _net_k)
	elif mode == "charge_windup":
		_show_lane(_net_k)
