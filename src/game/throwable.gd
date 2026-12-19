class_name Throwable
extends Node3D
## A thrown 화염병 (molotov) or 폭죽 미끼 (decoy).
##
## It flies in an arc to its landing point, then:
## [br]- molotov: a fire patch burns for "seconds". Zombies inside take
##   "zombie_dps", survivors inside take "survivor_dps" (our own fire hurts
##   us too, so throw it outside the barricade).
## [br]- decoy: crackles for "seconds"; every zombie within "lure_radius"
##   walks to it instead of the survivors (a horde can be pulled off a wall).
## Numbers come from "throwables" in game_balance.json.

var kind := "decoy"
var _game: Game
var _data: Dictionary
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _flight := 0.5
var _t := 0.0
var _left := 0.0
var _landed := false
var _pulse := 0.0
var _body: MeshInstance3D
var _light: OmniLight3D
var _fire: MeshInstance3D
var _fire_mat: StandardMaterial3D


## Throws [param p_kind] from plane point [param from] to plane point [param to].
func setup(game: Game, p_kind: String, from: Vector2, to: Vector2) -> void:
	_game = game
	kind = p_kind
	_data = game.balance.dict("throwables." + kind)
	_flight = game.balance.f("throwables.flight_seconds", 0.55)
	_from = World.to3(from, 1.4)
	_to = World.to3(to, 0.05)
	_left = float(_data.get("seconds", 6.0)) * (game.fire_mul() if kind == "molotov" else 1.0)
	position = _from
	var col := Color("6a9a4a") if kind == "molotov" else Color("d83a2a")
	_body = game.world.box(Vector3(0.14, 0.3, 0.14), Vector3.ZERO, col, 0.4, self)
	_light = OmniLight3D.new()
	_light.light_color = Color("ff9a3a") if kind == "molotov" else Color("ff5050")
	_light.light_energy = 0.0
	_light.omni_range = 6.0
	_light.position.y = 0.6
	add_child(_light)


func _physics_process(delta: float) -> void:
	if _game == null or _game.ended:
		return
	if not _landed:
		_t += delta
		var k := clampf(_t / _flight, 0.0, 1.0)
		position = _from.lerp(_to, k) + Vector3(0, sin(k * PI) * 2.2, 0)
		_body.rotation.x += delta * 14.0
		if k >= 1.0:
			_land()
		return
	_left -= delta
	_pulse -= delta
	if kind == "molotov":
		_burn(delta)
	elif _pulse <= 0.0:
		_pulse = 0.5
		_lure()
	if _left <= 0.0:
		queue_free()


func _land() -> void:
	_landed = true
	position = _to
	_body.rotation = Vector3.ZERO
	var p := World.to2(_to)
	if kind == "molotov":
		_body.visible = false
		if not _game.net_puppet:
			_game.sfx.play("glass", global_position, 2.0)
			_game.sfx.play("fire", global_position, 0.0)
		_fire = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var r := float(_data.get("radius", 2.4))
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = 0.06
		_fire.mesh = cm
		_fire_mat = StandardMaterial3D.new()
		_fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fire_mat.albedo_color = Color(1.0, 0.45, 0.1, 0.55)
		_fire.material_override = _fire_mat
		_fire.position.y = 0.04
		add_child(_fire)
		_light.light_energy = 3.0
	else:
		if not _game.net_puppet:
			_game.sfx.play("pop", global_position, 0.0)
		_light.light_energy = 2.0
	if _game.net_puppet:
		return  # A friend's copy only shows it; the host's does the rest.
	_game.make_noise(p, float(_data.get("noise_radius", 0.0)), float(_data.get("noise", 0.0)), null)


func _burn(delta: float) -> void:
	var r := float(_data.get("radius", 2.4))
	var p := World.to2(global_position)
	var flicker := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.03)
	_light.light_energy = 3.0 * flicker * clampf(_left, 0.0, 1.0)
	_fire_mat.albedo_color.a = 0.55 * flicker * clampf(_left, 0.0, 1.0)
	if _game.net_puppet:
		return
	if _pulse <= 0.0:
		_pulse = 0.08
		var d := Vector2.from_angle(_game.rng.randf() * TAU) * _game.rng.randf() * r
		_game.fx.flame(World.to3(p + d, 0.2), Vector3(0, 2.5, 0))
	for z: Zombie in _game.zombies.duplicate():
		if z.plane_pos().distance_to(p) <= r + z.radius:
			z.burn(float(_data.get("zombie_dps", 30.0)) * delta, float(_data.get("ignite_seconds", 0.0)) * _game.fire_mul())
	for s in _game.survivors:
		if not s.stats.is_downed and s.plane_pos().distance_to(p) <= r:
			s.take_fire(float(_data.get("survivor_dps", 8.0)) * delta)


func _lure() -> void:
	var p := World.to2(global_position)
	_light.light_energy = 2.5 if _light.light_energy < 1.0 else 0.4
	if _game.net_puppet:
		return
	_game.sfx.play("pop", global_position, -6.0, 0.3)
	_game.fx.sparks(global_position + Vector3(0, 0.3, 0))
	var r := float(_data.get("lure_radius", 20.0))
	for z in _game.zombies:
		if z.plane_pos().distance_to(p) <= r:
			z.lure(p, 1.2)
