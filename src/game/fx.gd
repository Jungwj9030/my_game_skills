class_name Fx
extends Node3D
## Hit feel in 3D: screen shake, hit-stop, camera punch, weapon slash
## trails, impact flashes, blood spray (droplets and chunks) and ground
## stains and streaks, corpses (the zombie's own model falling in one of a
## few ways, limbs going slack), muzzle flashes, bullet tracers, wood
## splinters and the screamer's shock ring.
##
## Particles and stains are MultiMesh instances in fixed-size ring buffers, so
## nothing is allocated per hit.
## Usage: `game.fx.blood(pos, dir, 8)`, `game.fx.shake(0.3)`, `game.fx.hitstop(0.05)`.

const MAX_PARTICLES := 400
const MAX_STAINS := 300
const MAX_CORPSES := 50
const CORPSE_SECONDS := 25.0
const SLASHES := 8
const FLASHES := 8
## Arc segments of a slash trail.
const SLASH_SEGS := 14
const TRACERS := 16
const NUMBERS := 24
## Soft glowing fire puffs (화염방사기, 화염병, 불타는 좀비) and the smoke they leave.
const MAX_FIRE := 420
const MAX_SMOKE := 140

var trauma := 0.0
## Screen-shake strength from the settings (0 off … 1 full).
var shake_mul := 1.0
## Engine.time_scale outside hit-stop (smoke runs speed the game up).
var base_time_scale := 1.0
## Online host: called as relay(method, args) for every effect friends should
## also see (see [NetSync]). Empty offline.
var relay: Callable
## How far (m) a body is thrown per unit of blow force over 0.6
## ("combat.kill_fly"; the game sets it).
var kill_fly := 0.7
var _hitstop := 0.0
var _rng := RandomNumberGenerator.new()

var _pmm: MultiMesh
var _p_pos: PackedVector3Array
var _p_vel: PackedVector3Array
var _p_life: PackedFloat32Array
var _p_next := 0
var _smm: MultiMesh
var _s_next := 0
var _corpses: Array[Dictionary] = []
var _tracers: Array[MeshInstance3D] = []
var _tracer_life: PackedFloat32Array
var _t_next := 0
var _flash: OmniLight3D
var _flash_life := 0.0
var _rings: Array[Dictionary] = []
## Directional camera kick (screen metres), e.g. against a gunshot.
var _kick := Vector2.ZERO
var _numbers: Array[Label3D] = []
var _number_life: PackedFloat32Array
var _number_vel: PackedVector3Array
var _n_next := 0
var _p_size: PackedFloat32Array
var _punch := 0.0
var _slashes: Array[MeshInstance3D] = []
var _slash_life: PackedFloat32Array
var _slash_next := 0
var _flashes: Array[MeshInstance3D] = []
var _flash_q_life: PackedFloat32Array
var _flash_q_size: PackedFloat32Array
var _fq_next := 0
var _fire: Puffs
var _smoke: Puffs
## A warm light over the latest flamethrower jet, flickering while it sprays.
var _fire_light: OmniLight3D
var _fire_light_life := 0.0
## Fire left on the ground: {"p": Vector3, "r", "t", "puff"}.
var _ground_fires: Array[Dictionary] = []


## A ring buffer of camera-facing soft puffs (one MultiMesh). Each puff flies
## with drag and buoyancy (it rises, like hot gas, instead of falling like
## water) and grows; its colour comes from [member ramp] by age.
class Puffs:
	var mm: MultiMesh
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var life := PackedFloat32Array()
	var total := PackedFloat32Array()
	var size0 := PackedFloat32Array()
	var size1 := PackedFloat32Array()
	var next := 0
	var count := 0
	## Per second, the share of speed kept is exp(-drag).
	var drag := 3.0
	## Upward acceleration, m/s².
	var lift := 3.0
	## Colours from birth (0) to death (1), evenly spaced.
	var ramp: Array[Color] = []

	func _init(n: int, shader: Shader, additive: bool) -> void:
		count = n
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		mm.mesh = q
		mm.instance_count = n
		pos.resize(n)
		vel.resize(n)
		life.resize(n)
		total.resize(n)
		size0.resize(n)
		size1.resize(n)
		for k in n:
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("additive", additive)
		if RenderingServer.get_current_rendering_method() != "gl_compatibility":
			m.set_shader_parameter("linear_tint", true)
			m.set_shader_parameter("boost", 1.15 if additive else 1.0)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Far bigger than any one puff: the bounds never cull a jet on screen.
		mi.custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 200, 4000))
		node = mi

	var node: MultiMeshInstance3D

	func emit(p: Vector3, v: Vector3, seconds: float, s0: float, s1: float) -> void:
		var k := next
		next = (next + 1) % count
		pos[k] = p
		vel[k] = v
		life[k] = seconds
		total[k] = seconds
		size0[k] = s0
		size1[k] = s1

	func color_at(t: float) -> Color:
		var f := clampf(t, 0.0, 1.0) * (ramp.size() - 1)
		var i := mini(int(f), ramp.size() - 2)
		return ramp[i].lerp(ramp[i + 1], f - i)

	func tick(delta: float) -> void:
		var keep := exp(-drag * delta)
		for k in count:
			if life[k] <= 0.0:
				continue
			life[k] -= delta
			if life[k] <= 0.0:
				mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
				continue
			var v := vel[k] * keep + Vector3(0, lift * delta, 0)
			var p := pos[k] + v * delta
			if p.y < 0.08:
				# Fire hitting the ground spreads out along it.
				p.y = 0.08
				v.y = absf(v.y) * 0.3
			vel[k] = v
			pos[k] = p
			var t := 1.0 - life[k] / total[k]
			var s := lerpf(size0[k], size1[k], sqrt(t))
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(s, s, s)), p))
			mm.set_instance_color(k, color_at(t))


## Camera-facing soft round blob coloured by the instance colour.
## Flame is opaque at its middle and slightly over-bright (the glow pass blooms
## it), so a thick jet stays orange in daylight instead of washing out white.
const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform bool additive = true;
uniform bool linear_tint = false;
uniform float boost = 1.0;
varying vec4 tint;
varying float seed;

void vertex() {
	// Instance colours are written in sRGB; Forward+ does its light maths in
	// linear (Compatibility looks right as written).
	tint = linear_tint ? vec4(pow(COLOR.rgb, vec3(2.2)) * boost, COLOR.a) : COLOR;
	float sc = length(MODEL_MATRIX[0].xyz);
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	seed = fract(MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.61 + float(INSTANCE_ID) * 0.173);
	float a = seed * 6.2831;
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	VERTEX = centre + vec3(r * VERTEX.xy * sc, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	// A softly ragged edge so puffs read as licks of flame, not discs.
	float ang = atan(c.y, c.x);
	float edge = 0.88 + 0.12 * sin(ang * 5.0 + seed * 40.0) * sin(ang * 3.0 - seed * 17.0);
	float d = length(c) / edge;
	float a = clamp(1.0 - d, 0.0, 1.0);
	a = a * a * (3.0 - 2.0 * a);
	if (additive) {
		// Fire: an opaque, saturated body (overlapping puffs settle on the
		// flame colour instead of piling up to white) a touch brighter than
		// 1 so the glow pass blooms it; the thin rim fades out.
		ALBEDO = tint.rgb * (0.95 + 0.3 * a);
		ALPHA = clamp(a * 1.3, 0.0, 1.0) * tint.a;
	} else {
		ALBEDO = tint.rgb;
		ALPHA = a * tint.a;
	}
}
"""

func _ready() -> void:
	_rng.seed = 3
	# Flying droplets / splinters.
	_pmm = MultiMesh.new()
	_pmm.transform_format = MultiMesh.TRANSFORM_3D
	_pmm.use_colors = true
	var pm := BoxMesh.new()
	pm.size = Vector3(0.05, 0.05, 0.05)
	_pmm.mesh = pm
	_pmm.instance_count = MAX_PARTICLES
	_pmm.visible_instance_count = MAX_PARTICLES
	var pmi := MultiMeshInstance3D.new()
	pmi.multimesh = _pmm
	pmi.material_override = _vertex_color_mat(false)
	add_child(pmi)
	_p_pos.resize(MAX_PARTICLES)
	_p_vel.resize(MAX_PARTICLES)
	_p_life.resize(MAX_PARTICLES)
	_p_size.resize(MAX_PARTICLES)
	for k in MAX_PARTICLES:
		_pmm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	# Ground stains.
	_smm = MultiMesh.new()
	_smm.transform_format = MultiMesh.TRANSFORM_3D
	_smm.use_colors = true
	var sm := CylinderMesh.new()
	sm.top_radius = 0.5
	sm.bottom_radius = 0.5
	sm.height = 0.01
	sm.radial_segments = 10
	_smm.mesh = sm
	_smm.instance_count = MAX_STAINS
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = _smm
	smi.material_override = _vertex_color_mat(false, 0.25)
	add_child(smi)
	for k in MAX_STAINS:
		_smm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	# Bullet tracers.
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.albedo_color = Color(1.0, 0.95, 0.6)
	for k in TRACERS:
		var t := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.04, 0.04, 1.0)
		t.mesh = bm
		t.material_override = tmat
		t.visible = false
		add_child(t)
		_tracers.append(t)
	_tracer_life.resize(TRACERS)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.8, 0.45)
	_flash.omni_range = 6.0
	_flash.light_energy = 0.0
	add_child(_flash)
	_build_fire()
	# Weapon slash trails: one arc mesh each, rebuilt when used.
	_slash_life.resize(SLASHES)
	for k in SLASHES:
		var mi := MeshInstance3D.new()
		mi.mesh = ArrayMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_slashes.append(mi)
	# Impact flashes: a bright star that pops where a blow lands.
	_flash_q_life.resize(FLASHES)
	_flash_q_size.resize(FLASHES)
	var star := _star_mesh()
	for k in FLASHES:
		var q := MeshInstance3D.new()
		q.mesh = star
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.no_depth_test = true
		qm.albedo_color = Color(1.0, 0.92, 0.75)
		q.material_override = qm
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.visible = false
		add_child(q)
		_flashes.append(q)


## A flat four-pointed star (impact flash), facing the camera by billboard.
static func _star_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var pts := 8
	for k in pts:
		var a0 := TAU * k / pts
		var a1 := TAU * (k + 1) / pts
		var r0 := 0.5 if k % 2 == 0 else 0.16
		var r1 := 0.16 if k % 2 == 0 else 0.5
		verts.append(Vector3.ZERO)
		verts.append(Vector3(cos(a0) * r0, sin(a0) * r0, 0))
		verts.append(Vector3(cos(a1) * r1, sin(a1) * r1, 0))
		cols.append(Color(1, 1, 1, 1))
		cols.append(Color(1, 0.8, 0.5, 0.0))
		cols.append(Color(1, 0.8, 0.5, 0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _vertex_color_mat(unshaded: bool, rough: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## Adds screen-shake trauma (clamped to 1; 0.3 is a solid hit).
func shake(amount: float) -> void:
	trauma = clampf(trauma + amount * shake_mul, 0.0, 1.0)


## Freezes the game for [param seconds] of real time.
func hitstop(seconds: float) -> void:
	_hitstop = maxf(_hitstop, seconds)


## Kicks the camera against plane direction [param dir] by [param amount]
## metres (recoil); it springs back within a few frames.
func kick(dir: Vector2, amount: float) -> void:
	# Screen x follows world x; world +z (plane y) is screen-down, so moving the
	# camera back along -dir raises it by dir.y on screen.
	_kick += Vector2(-dir.x, dir.y).normalized() * amount * shake_mul


## Darts the camera in by [param amount] (0.03 = 3 % closer); it eases
## back within a few frames. Works online too (unlike hit-stop).
func punch(amount: float) -> void:
	_punch = clampf(maxf(_punch, amount * shake_mul), 0.0, 0.12)


## How much closer the camera is right now (0..0.12).
func punch_amount() -> float:
	return _punch


## A weapon trail: a fading arc of [param reach] metres in front of
## [param origin] along plane [param dir] over [param arc] radians.
## [param side] +1 sweeps right to left, -1 left to right. [param style]
## "thrust" draws a narrow streak, "overhead" a vertical-ish fan.
func slash(origin: Vector3, dir: Vector3, reach: float, arc: float, side: float, style: String,
		tired: bool = false) -> void:
	if relay.is_valid():
		relay.call("slash", [origin, dir, reach, arc, side, style, tired])
	var k := _slash_next
	_slash_next = (_slash_next + 1) % SLASHES
	var mi := _slashes[k]
	var yaw := atan2(dir.x, dir.z)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var bright := 0.55 if tired else 1.0
	var a := clampf(arc, 0.35, 2.6)
	if style == "thrust":
		a = 0.12
	var inner := reach * (0.35 if style != "thrust" else 0.2)
	var outer := reach + 0.15
	for i in SLASH_SEGS:
		var u0 := float(i) / SLASH_SEGS
		var u1 := float(i + 1) / SLASH_SEGS
		# Sweep from one side to the other; the leading edge (u = 1) is brightest.
		var t0 := lerpf(a * 0.5, -a * 0.5, u0) * side
		var t1 := lerpf(a * 0.5, -a * 0.5, u1) * side
		var tilt0 := (u0 - 0.5) * (0.55 if style == "overhead" else 0.25)
		var tilt1 := (u1 - 0.5) * (0.55 if style == "overhead" else 0.25)
		var p0i := Vector3(sin(t0) * inner, -tilt0 * inner, cos(t0) * inner)
		var p0o := Vector3(sin(t0) * outer, -tilt0 * outer, cos(t0) * outer)
		var p1i := Vector3(sin(t1) * inner, -tilt1 * inner, cos(t1) * inner)
		var p1o := Vector3(sin(t1) * outer, -tilt1 * outer, cos(t1) * outer)
		var c0 := Color(1.0, 0.97, 0.9, pow(u0, 1.4) * 0.6 * bright)
		var c1 := Color(1.0, 0.97, 0.9, pow(u1, 1.4) * 0.6 * bright)
		var ci0 := Color(c0, 0.0)
		var ci1 := Color(c1, 0.0)
		verts.append_array([p0i, p0o, p1o, p0i, p1o, p1i])
		cols.append_array([ci0, c0, c1, ci0, c1, ci1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	var am := mi.mesh as ArrayMesh
	am.clear_surfaces()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.position = origin
	mi.rotation = Vector3(0, yaw, 0)
	mi.scale = Vector3.ONE
	(mi.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, 1)
	mi.visible = true
	_slash_life[k] = 0.16


## Where a blow lands: a bright star, a burst of blood droplets and heavier
## chunks thrown along plane [param dir], and a streak on the ground.
## [param force] 1 is an ordinary blow; heavy weapons and kills are bigger.
func impact(pos: Vector3, dir: Vector3, force: float, col: Color = Color("7a1010")) -> void:
	if relay.is_valid():
		relay.call("impact", [pos, dir, force, col])
	var q := _fq_next
	_fq_next = (_fq_next + 1) % FLASHES
	_flashes[q].global_position = pos + Vector3(0, 0.05, 0)
	_flashes[q].visible = true
	_flash_q_life[q] = 0.09
	_flash_q_size[q] = 0.45 + 0.25 * force
	_flashes[q].scale = Vector3.ONE * _flash_q_size[q] * 0.5
	var flat := Vector2(dir.x, dir.z).normalized()
	var n := int(6 + 5 * force)
	for k in n:
		var d := flat.rotated(_rng.randf_range(-0.55, 0.55)) * _rng.randf_range(2.0, 4.5 + 2.0 * force)
		_emit(pos, Vector3(d.x, _rng.randf_range(0.8, 3.2), d.y), _rng.randf_range(0.5, 1.0), col, _rng.randf_range(0.8, 1.6))
	for k in int(1 + force):
		var d := flat.rotated(_rng.randf_range(-0.4, 0.4)) * _rng.randf_range(1.5, 3.0)
		_emit(pos, Vector3(d.x, _rng.randf_range(1.5, 3.5), d.y), _rng.randf_range(0.7, 1.1), col.darkened(0.3), _rng.randf_range(2.2, 3.2))
	streak(Vector3(pos.x, 0, pos.z) + Vector3(flat.x, 0, flat.y) * 0.5, Vector3(flat.x, 0, flat.y), 0.5 + 0.35 * force, col.darkened(0.45))


## A splash on the ground stretched along [param dir] ([param length] metres).
func streak(pos: Vector3, dir: Vector3, length: float, col: Color) -> void:
	var k := _s_next
	_s_next = (_s_next + 1) % MAX_STAINS
	var yaw := atan2(dir.x, dir.z)
	var w := _rng.randf_range(0.14, 0.24)
	var b := Basis(Vector3.UP, yaw).scaled(Vector3(w * 2.0, 1.0, length * 2.0))
	_smm.set_instance_transform(k, Transform3D(b, Vector3(pos.x, 0.04 + k * 0.00002, pos.z)))
	_smm.set_instance_color(k, Color(col, _rng.randf_range(0.75, 0.95)))


## Current camera offset (metres) from shake and kick.
func shake_offset() -> Vector2:
	var s := trauma * trauma * 0.6
	return Vector2(_rng.randf_range(-s, s), _rng.randf_range(-s, s)) + _kick


## Pops a floating damage number above [param pos]. [param big] marks a kill.
func damage_number(pos: Vector3, amount: float, big: bool = false, text: String = "") -> void:
	if _numbers.is_empty():
		var font: Font = get_parent().get("font") if get_parent() else null
		_number_life.resize(NUMBERS)
		_number_vel.resize(NUMBERS)
		for k in NUMBERS:
			var l := Label3D.new()
			l.font = font
			l.font_size = 44
			l.pixel_size = 0.008
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.outline_size = 10
			l.outline_modulate = Color(0, 0, 0, 0.85)
			l.visible = false
			add_child(l)
			_numbers.append(l)
	var k := _n_next
	_n_next = (_n_next + 1) % NUMBERS
	var l := _numbers[k]
	l.text = text if text != "" else str(int(round(amount)))
	l.modulate = Color("ffd24a") if big else (Color("8fe0ff") if text != "" else Color(1, 1, 1))
	l.font_size = 56 if big else 40
	l.global_position = pos + Vector3(_rng.randf_range(-0.25, 0.25), 0, 0)
	l.visible = true
	_number_life[k] = 0.7
	_number_vel[k] = Vector3(_rng.randf_range(-0.6, 0.6), 2.6, 0)


func _emit(pos: Vector3, vel: Vector3, life: float, col: Color, size: float = 1.0) -> void:
	var k := _p_next
	_p_next = (_p_next + 1) % MAX_PARTICLES
	_p_size[k] = size
	_p_pos[k] = pos
	_p_vel[k] = vel
	_p_life[k] = life
	_pmm.set_instance_color(k, col)


## Sprays [param count] blood droplets from [param pos] along [param dir].
func blood(pos: Vector3, dir: Vector3, count: int, col: Color = Color("7a1010")) -> void:
	if relay.is_valid():
		relay.call("blood", [pos, dir, count, col])
	var flat := Vector2(dir.x, dir.z).normalized()
	for k in count:
		var d := flat.rotated(_rng.randf_range(-0.8, 0.8)) * _rng.randf_range(1.5, 5.0)
		_emit(pos, Vector3(d.x, _rng.randf_range(0.5, 3.0), d.y), _rng.randf_range(0.6, 1.2), col)
	stain(Vector3(pos.x, 0, pos.z) + Vector3(flat.x, 0, flat.y) * _rng.randf_range(0.2, 0.7), _rng.randf_range(0.12, 0.25), col.darkened(0.45))


## Wood splinters (barricade hits).
func splinters(pos: Vector3, count: int) -> void:
	if relay.is_valid():
		relay.call("splinters", [pos, count])
	for k in count:
		var a := _rng.randf() * TAU
		_emit(pos, Vector3(cos(a) * 2.5, _rng.randf_range(1.0, 3.5), sin(a) * 2.5), _rng.randf_range(0.5, 0.9), Color("a0703c"))


func _build_fire() -> void:
	var sh := Shader.new()
	sh.code = PUFF_SHADER
	_fire = Puffs.new(MAX_FIRE, sh, true)
	_fire.drag = 3.2
	_fire.lift = 4.5
	# White-hot at the nozzle, yellow, orange, deep red, then gone.
	_fire.ramp = [Color(1.0, 0.78, 0.3, 1.0), Color(1.0, 0.45, 0.06, 0.95), Color(0.9, 0.22, 0.02, 0.8),
		Color(0.5, 0.08, 0.01, 0.5), Color(0.15, 0.03, 0.01, 0.0)]
	(_fire.node.material_override as ShaderMaterial).render_priority = 1
	add_child(_fire.node)
	var sh2 := Shader.new()
	sh2.code = PUFF_SHADER.replace("render_mode unshaded,", "render_mode unshaded, blend_mix,")
	_smoke = Puffs.new(MAX_SMOKE, sh2, false)
	_smoke.drag = 1.6
	_smoke.lift = 1.6
	_smoke.ramp = [Color(0.16, 0.13, 0.11, 0.0), Color(0.14, 0.12, 0.11, 0.5), Color(0.2, 0.19, 0.18, 0.3), Color(0.25, 0.25, 0.25, 0.0)]
	add_child(_smoke.node)
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.55, 0.2)
	_fire_light.omni_range = 7.0
	_fire_light.light_energy = 0.0
	_fire_light.shadow_enabled = false
	add_child(_fire_light)


## A lick of flame rising from [param pos] with velocity [param vel]
## (화염병 불길, 불타는 좀비). Shown on every player's screen.
func flame(pos: Vector3, vel: Vector3) -> void:
	if relay.is_valid():
		relay.call("flame", [pos, vel])
	flame_local(pos, vel, 1.0)


## [method flame] on this screen only, [param size] times bigger (a burning
## zombie draws its own fire on every screen from the synced state).
func flame_local(pos: Vector3, vel: Vector3, size: float = 1.0) -> void:
	for k in 3:
		var j := Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.0, 0.6), _rng.randf_range(-0.4, 0.4))
		_fire.emit(pos + j * 0.3, vel * 0.5 + j, _rng.randf_range(0.35, 0.6), 0.25 * size, _rng.randf_range(0.5, 0.8) * size)
	if _rng.randf() < 0.35:
		_smoke.emit(pos + Vector3(0, 0.4, 0), Vector3(0, 1.2, 0), _rng.randf_range(0.9, 1.4), 0.3 * size, 1.0 * size)


## A gout of fire along plane [param dir] from [param pos] reaching about
## [param reach] metres (화염방사기, one burst per shot). The puffs shoot out
## fast, slow down by drag, swell, curl upward and turn from white-yellow to
## red and smoke, so the bursts of a held trigger merge into one roaring
## stream that licks up where it ends.
func flame_jet(pos: Vector3, dir: Vector3, reach: float) -> void:
	if relay.is_valid():
		relay.call("flame_jet", [pos, dir, reach])
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	if flat == Vector3.ZERO:
		flat = Vector3.FORWARD
	# Drag 3.2 over a ~0.5 s life carries a puff about 0.25 × its speed.
	var speed := reach * 3.9
	for k in 16:
		var spread := _rng.randf_range(-0.22, 0.22) * (0.4 + 0.6 * _rng.randf())
		var d := flat.rotated(Vector3.UP, spread)
		var v := d * speed * _rng.randf_range(0.85, 1.1) + Vector3(0, _rng.randf_range(-0.4, 0.6), 0)
		# Spread the burst over the 0.1 s between shots, so no gaps show.
		var head := _rng.randf() * 0.09
		var life := _rng.randf_range(0.42, 0.6)
		_fire.emit(pos + v * head * 0.6, v * exp(-_fire.drag * head), life, _rng.randf_range(0.15, 0.25),
			_rng.randf_range(1.2, 1.9) * clampf(reach / 5.0, 0.6, 1.4))
	# Slower puffs fill the stream between the nozzle and the far end.
	for k in 6:
		var v3 := flat.rotated(Vector3.UP, _rng.randf_range(-0.12, 0.12)) * speed * _rng.randf_range(0.35, 0.6)
		_fire.emit(pos + v3 * _rng.randf() * 0.05, v3, _rng.randf_range(0.3, 0.45), 0.2, _rng.randf_range(0.6, 0.9))
	# A tight bright core right out of the nozzle.
	for k in 4:
		var v2 := flat.rotated(Vector3.UP, _rng.randf_range(-0.06, 0.06)) * speed * 0.7
		_fire.emit(pos + v2 * _rng.randf() * 0.03, v2, _rng.randf_range(0.12, 0.2), 0.1, 0.35)
	# Black smoke rolling off the far end.
	for k in 2:
		var at := pos + flat * reach * _rng.randf_range(0.6, 1.0) + Vector3(0, 0.4, 0)
		_smoke.emit(at, flat * 1.5 + Vector3(0, _rng.randf_range(1.0, 2.0), 0), _rng.randf_range(1.0, 1.6),
			0.4, _rng.randf_range(1.4, 2.2))
	if _rng.randf() < 0.3:
		stain(Vector3(pos.x, 0, pos.z) + flat * reach * _rng.randf_range(0.5, 1.0), _rng.randf_range(0.25, 0.45), Color("1c1612"))
	_fire_light.global_position = pos + flat * reach * 0.45 + Vector3(0, 0.6, 0)
	_fire_light.light_energy = _rng.randf_range(4.0, 6.0)
	_fire_light_life = 0.14


## Fire burning on the ground at [param pos] (radius [param r]) for
## [param seconds] (화염방사기 leftovers): low licking flames and a scorch mark.
func ground_fire(pos: Vector3, r: float, seconds: float) -> void:
	if relay.is_valid():
		relay.call("ground_fire", [pos, r, seconds])
	for g in _ground_fires:
		if (g["p"] as Vector3).distance_to(pos) < r * 0.6:
			g["t"] = maxf(float(g["t"]), seconds)
			return
	if _ground_fires.size() >= 32:
		_ground_fires.pop_front()
	_ground_fires.append({"p": Vector3(pos.x, 0.1, pos.z), "r": r, "t": seconds, "puff": 0.0})
	stain(Vector3(pos.x, 0, pos.z), r * 0.8, Color("181210"))


func _tick_ground_fires(delta: float) -> void:
	for g in _ground_fires:
		g["t"] = float(g["t"]) - delta
		g["puff"] = float(g["puff"]) - delta
		if float(g["puff"]) > 0.0:
			continue
		g["puff"] = 0.06
		# Dies down over its last second.
		var k := clampf(float(g["t"]), 0.25, 1.0)
		var r := float(g["r"])
		var off := Vector3(_rng.randf_range(-r, r), 0.0, _rng.randf_range(-r, r)) * 0.8
		_fire.emit(g["p"] + off, Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(1.2, 2.2), _rng.randf_range(-0.3, 0.3)),
			_rng.randf_range(0.35, 0.6), 0.25 * k, _rng.randf_range(0.6, 0.95) * k)
		if _rng.randf() < 0.2:
			_smoke.emit(g["p"] + off + Vector3(0, 0.6, 0), Vector3(0, 1.4, 0), _rng.randf_range(1.0, 1.5), 0.3, 1.1 * k)
	_ground_fires = _ground_fires.filter(func(g: Dictionary) -> bool: return float(g["t"]) > 0.0)


## Firework sparks (폭죽 미끼).
func sparks(pos: Vector3) -> void:
	if relay.is_valid():
		relay.call("sparks", [pos])
	for k in 10:
		var a := _rng.randf() * TAU
		var col := [Color("ff5050"), Color("ffe060"), Color("60c0ff")][k % 3] as Color
		_emit(pos, Vector3(cos(a) * 2.0, _rng.randf_range(2.0, 5.0), sin(a) * 2.0), _rng.randf_range(0.4, 0.8), col)


## Green sparkles rising around a healed survivor at [param pos].
func heal_glow(pos: Vector3) -> void:
	if relay.is_valid():
		relay.call("heal_glow", [pos])
	for k in 12:
		var a := _rng.randf() * TAU
		_emit(pos + Vector3(cos(a) * 0.4, 0.4, sin(a) * 0.4), Vector3(cos(a) * 0.3, _rng.randf_range(1.5, 3.0), sin(a) * 0.3),
			_rng.randf_range(0.6, 1.0), Color("7cf07c"))


## Leaves a flat stain of radius [param r] on the ground at [param pos].
func stain(pos: Vector3, r: float, col: Color) -> void:
	var k := _s_next
	_s_next = (_s_next + 1) % MAX_STAINS
	var sx := r * _rng.randf_range(0.7, 1.4) * 2.0
	var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(sx, 1.0, r * 2.0))
	_smm.set_instance_transform(k, Transform3D(b, Vector3(pos.x, 0.04 + k * 0.00002, pos.z)))
	_smm.set_instance_color(k, Color(col, _rng.randf_range(0.7, 0.95)))


var _charred: StandardMaterial3D


## Soot black laid over a body that burned to death.
func _char_mat() -> StandardMaterial3D:
	if _charred == null:
		_charred = StandardMaterial3D.new()
		_charred.albedo_color = Color(0.05, 0.04, 0.035, 0.82)
		_charred.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_charred.roughness = 1.0
	return _charred


## Keeps zombie [param z]'s model lying on the ground, knocked along [param dir].
func corpse(z: Zombie, dir: Vector3) -> void:
	var rig: Node3D = z.get("_rig")
	if rig == null:
		return
	var at := z.global_position
	# Burned to death: the body lies charred and smouldering.
	var charred := float(z.get("burning")) > 0.0 if z.get("burning") != null else false
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _char_mat() if charred else null
	if charred:
		for k in 3:
			flame_local(at + Vector3(0, 0.3 + 0.25 * k, 0), Vector3(0, 1.5, 0), 1.2)
	var start_yaw := rig.rotation.y
	var start_scale := rig.scale
	rig.reparent(self, false)
	rig.position = at
	rig.scale = Vector3(start_scale.x, start_scale.x, start_scale.x) if start_scale.x > 0.0 else Vector3.ONE
	# The length of dir is the blow's force (1 = ordinary); heavier blows
	# throw the body further.
	var force := clampf(dir.length(), 0.3, 3.0)
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	if flat == Vector3.ZERO:
		flat = Vector3.BACK
	# How it falls is picked from the zombie's id so every player's screen
	# shows the same fall: 0 backwards, 1 crumpling to the knees then forward,
	# 2 twisting sideways. Big blows always throw it backwards.
	var nid := int(z.get("net_id")) if z.get("net_id") != null else -1
	if nid < 0:
		nid = int(z.get_instance_id() % 100003)
	var style := 0 if force >= 1.8 else absi(nid * 7 + 3) % 3
	var c := {"node": rig, "t": CORPSE_SECONDS, "fall": 0.0, "from": at, "dir": flat, "style": style,
		"force": force, "yaw0": start_yaw, "landed": false, "joints": []}
	c["len"] = [0.5, 0.75, 0.6][style] + 0.05 * force
	c["slide"] = (0.35 + kill_fly * (force - 0.6)) if style != 1 else 0.15
	c["yaw1"] = atan2(flat.x, flat.z) + PI if style != 1 else atan2(flat.x, flat.z)
	if style == 2:
		c["yaw1"] = float(c["yaw1"]) + (0.9 if nid % 2 == 0 else -0.9)
	if rig is Humanoid:
		var h := rig as Humanoid
		# Each joint eases from where it was to a slack pose (see _process).
		var slack := [
			[h.arm_l, Vector3(-2.6, 0, -0.5)], [h.arm_r, Vector3(-2.4, 0, 0.6)],
			[h.fore_l, Vector3(-0.3, 0, 0)], [h.fore_r, Vector3(-0.6, 0, 0)],
			[h.spine, Vector3(-0.2, 0, 0)], [h.head, Vector3(-0.4, 0.5, 0)],
			[h.leg_l, Vector3(-0.3, 0, -0.1)], [h.leg_r, Vector3(0.1, 0, 0.15)],
			[h.shin_l, Vector3(0.5, 0, 0)], [h.shin_r, Vector3(0.1, 0, 0)]]
		if style == 1:
			slack = [
				[h.arm_l, Vector3(-0.4, 0, -0.9)], [h.arm_r, Vector3(-2.9, 0.3, 0.3)],
				[h.fore_l, Vector3(-0.9, 0, 0)], [h.fore_r, Vector3(-0.2, 0, 0)],
				[h.spine, Vector3(0.3, 0.2, 0)], [h.head, Vector3(0.3, -0.7, 0)],
				[h.leg_l, Vector3(-0.9, 0, 0)], [h.leg_r, Vector3(-0.2, 0, 0.2)],
				[h.shin_l, Vector3(1.6, 0, 0)], [h.shin_r, Vector3(0.9, 0, 0)]]
		elif style == 2:
			slack = [
				[h.arm_l, Vector3(-1.6, 0, -1.2)], [h.arm_r, Vector3(-0.3, 0, 0.9)],
				[h.fore_l, Vector3(-1.1, 0, 0)], [h.fore_r, Vector3(-0.2, 0, 0)],
				[h.spine, Vector3(0.1, -0.5, 0.2)], [h.head, Vector3(-0.2, 0.9, 0.3)],
				[h.leg_l, Vector3(-0.6, 0, -0.3)], [h.leg_r, Vector3(0.3, 0, 0.2)],
				[h.shin_l, Vector3(1.1, 0, 0)], [h.shin_r, Vector3(0.4, 0, 0)]]
		for j in slack:
			var node := j[0] as Node3D
			(c["joints"] as Array).append([node, node.rotation, j[1]])
	_corpses.append(c)
	if _corpses.size() > MAX_CORPSES:
		var old: Dictionary = _corpses.pop_front()
		(old["node"] as Node).queue_free()
	for k in 3:
		stain(at + Vector3(_rng.randf_range(-0.5, 0.5), 0, _rng.randf_range(-0.5, 0.5)), _rng.randf_range(0.2, 0.35), Color("3a0808"))


## Moves corpse [param c] along its fall at progress [param k] (0..1).
func _pose_corpse(c: Dictionary, k: float) -> void:
	var n := c["node"] as Node3D
	var style := int(c["style"])
	var from := c["from"] as Vector3
	var dir := c["dir"] as Vector3
	var slide := float(c["slide"])
	var yaw := lerp_angle(float(c["yaw0"]), float(c["yaw1"]), clampf(k * 2.5, 0.0, 1.0))
	var limp := clampf(k * 1.6, 0.0, 1.0)
	for j: Array in c["joints"]:
		(j[0] as Node3D).rotation = (j[1] as Vector3).lerp(j[2] as Vector3, ease(limp, 0.5))
	var bounce := sin(clampf((k - 0.82) / 0.18, 0.0, 1.0) * PI) * 0.09
	match style:
		1:
			# Knees give first (the body sinks), then it pitches forward.
			var sink := clampf(k / 0.45, 0.0, 1.0)
			var tip := clampf((k - 0.35) / 0.65, 0.0, 1.0)
			tip = tip * tip
			n.rotation = Vector3((PI / 2 * 0.97) * tip - bounce, yaw, 0)
			n.position = from + dir * slide * k + Vector3(0, -0.45 * ease(sink, 0.6) * (1.0 - tip) + 0.12 * tip, 0)
		2:
			# Spins off the blow and topples sideways.
			var tip2 := k * k
			n.rotation = Vector3(-0.3 * tip2, yaw, (PI / 2 * 0.95) * tip2 - bounce)
			n.position = from + dir * slide * ease(k, 0.5) + Vector3(0, 0.14 * tip2, 0)
		_:
			# Thrown backwards, feet leaving the ground on a big blow.
			var tip3 := k * k
			var lift := sin(k * PI) * 0.12 * maxf(float(c["force"]) - 1.0, 0.0)
			n.rotation = Vector3(-(PI / 2 * 0.98) * tip3 + bounce, yaw, 0)
			n.position = from + dir * slide * ease(k, 0.45) + Vector3(0, 0.15 * tip3 + lift, 0)


## Bright flash at a gun muzzle.
func muzzle(pos: Vector3, _dir: Vector3) -> void:
	if relay.is_valid():
		relay.call("muzzle", [pos, _dir])
	_flash.global_position = pos
	_flash.light_energy = 6.0
	_flash_life = 0.06
	for k in 4:
		_emit(pos, Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0, 1), _rng.randf_range(-1, 1)), 0.08, Color(1, 0.85, 0.4))


## A bullet tracer from [param from] to [param to].
func tracer(from: Vector3, to: Vector3) -> void:
	if relay.is_valid():
		relay.call("tracer", [from, to])
	var t := _tracers[_t_next]
	_tracer_life[_t_next] = 0.06
	_t_next = (_t_next + 1) % TRACERS
	var len := from.distance_to(to)
	if len < 0.05:
		return
	t.visible = true
	t.global_position = (from + to) * 0.5
	t.look_at_from_position(t.global_position, to, Vector3.UP)
	t.scale = Vector3(1, 1, len)


## Expanding shock ring for a screamer.
func scream_ring(pos: Vector3) -> void:
	if relay.is_valid():
		relay.call("scream_ring", [pos])
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.95, 0.5, 0.95, 0.8)
	mi.material_override = m
	add_child(mi)
	mi.global_position = pos + Vector3(0, 0.3, 0)
	_rings.append({"node": mi, "mat": m, "t": 0.0})


func _process(delta: float) -> void:
	# Real-time delta, so hit-stop and fast-forward don't distort effects.
	var real := delta / maxf(Engine.time_scale, 0.001)
	if _hitstop > 0.0:
		_hitstop -= real
		Engine.time_scale = 0.05 * base_time_scale if _hitstop > 0.0 else base_time_scale
	trauma = maxf(trauma - delta * 1.8, 0.0)
	for k in MAX_PARTICLES:
		if _p_life[k] <= 0.0:
			continue
		_p_life[k] -= delta
		var v := _p_vel[k] + Vector3(0, -12.0 * delta, 0)
		var p := _p_pos[k] + v * delta
		if p.y <= 0.03:
			p.y = 0.03
			v = Vector3.ZERO
		_p_vel[k] = v
		_p_pos[k] = p
		var s := _p_size[k] if _p_life[k] > 0.0 else 0.0
		if p.y <= 0.03 and s > 0.0:
			# Landed drops flatten into little splats.
			_pmm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(s * 1.6, 0.25, s * 1.6)), p))
			continue
		_pmm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * s), p))
	_tick_ground_fires(delta)
	_fire.tick(delta)
	_smoke.tick(delta)
	if _fire_light_life > 0.0:
		_fire_light_life -= delta
		_fire_light.light_energy = maxf(_fire_light.light_energy - delta * 30.0, 0.0) if _fire_light_life <= 0.07 else _fire_light.light_energy
		if _fire_light_life <= 0.0:
			_fire_light.light_energy = 0.0
	for k in TRACERS:
		if _tracer_life[k] > 0.0:
			_tracer_life[k] -= delta
			if _tracer_life[k] <= 0.0:
				_tracers[k].visible = false
	if _flash_life > 0.0:
		_flash_life -= delta
		if _flash_life <= 0.0:
			_flash.light_energy = 0.0
	_kick = _kick.lerp(Vector2.ZERO, clampf(delta * 14.0, 0.0, 1.0))
	_punch = move_toward(_punch, 0.0, real * 0.5)
	for k in SLASHES:
		if _slash_life[k] > 0.0:
			_slash_life[k] -= real
			var m := _slashes[k].material_override as StandardMaterial3D
			m.albedo_color.a = clampf(_slash_life[k] / 0.16, 0.0, 1.0)
			_slashes[k].scale = Vector3.ONE * (1.0 + (0.16 - _slash_life[k]) * 0.4)
			if _slash_life[k] <= 0.0:
				_slashes[k].visible = false
	for k in FLASHES:
		if _flash_q_life[k] > 0.0:
			_flash_q_life[k] -= real
			var g := 1.0 - _flash_q_life[k] / 0.09
			_flashes[k].scale = Vector3.ONE * _flash_q_size[k] * (0.5 + g)
			(_flashes[k].material_override as StandardMaterial3D).albedo_color.a = 1.0 - g
			if _flash_q_life[k] <= 0.0:
				_flashes[k].visible = false
	for k in _numbers.size():
		if _number_life[k] > 0.0:
			_number_life[k] -= delta
			_number_vel[k].y -= 5.0 * delta
			_numbers[k].global_position += _number_vel[k] * delta
			_numbers[k].modulate.a = clampf(_number_life[k] / 0.3, 0.0, 1.0)
			if _number_life[k] <= 0.0:
				_numbers[k].visible = false
	for c in _corpses:
		c["t"] = float(c["t"]) - delta
		var fall := float(c["fall"])
		var flen := float(c["len"])
		if fall < flen:
			fall = minf(fall + delta, flen)
			c["fall"] = fall
			_pose_corpse(c, fall / flen)
			if not bool(c["landed"]) and fall / flen >= 0.8:
				c["landed"] = true
				var at := (c["node"] as Node3D).position
				# Local only: every player's game drops its own copy of the body.
				var sx: Variant = get_parent().get("sfx") if get_parent() else null
				if sx:
					(sx as Sfx).play_local("bodyfall", at, -4.0)
				stain(at + (c["dir"] as Vector3) * 0.6, 0.45, Color("3a0808"))
				for k in 4:
					var a := _rng.randf() * TAU
					_emit(at + Vector3(0, 0.1, 0), Vector3(cos(a) * 1.2, _rng.randf_range(0.3, 0.9), sin(a) * 1.2), 0.5, Color("6a6458"), 1.5)
		if float(c["t"]) < 2.0:
			(c["node"] as Node3D).position.y = 0.15 - (2.0 - float(c["t"])) * 0.3
	while not _corpses.is_empty() and float(_corpses[0]["t"]) <= 0.0:
		(_corpses.pop_front()["node"] as Node).queue_free()
	for r in _rings:
		r["t"] = float(r["t"]) + delta
		var k2 := float(r["t"]) / 0.7
		(r["node"] as Node3D).scale = Vector3.ONE * (1.0 + k2 * 12.0)
		(r["mat"] as StandardMaterial3D).albedo_color.a = maxf(0.8 * (1.0 - k2), 0.0)
	while not _rings.is_empty() and float(_rings[0]["t"]) >= 0.7:
		(_rings.pop_front()["node"] as Node).queue_free()
