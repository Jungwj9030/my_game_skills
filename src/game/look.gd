class_name Look
extends Node3D
## How the map is lit and graded: sky light, sun and moon, fog (with
## volumetric night mist on Forward+), the colour grade, drifting ash and the
## smoke columns of a burning city. Look only — nothing here affects play.
##
## [Game] calls [method setup] once and [method update] every frame with how
## far into night it is. On the Compatibility renderer (opengl3) the
## Forward+-only parts (SSAO, volumetric fog) are simply ignored by Godot.
## The graphics level ([GameSettings] preset; `--gfx=low` forces "low") turns
## the costly parts off on slow PCs, live via [method apply_preset].
## Usage: `look.setup(world, preset)`, `look.update(k, dusk, fog_mul, focus)`.

## Day → dusk → night palette (sRGB). "amb" = sky-light energy.
## Overcast and ashen: a city that burned for weeks, not a sunny street —
## but a real overcast: cool sky light from above, warm-grey bounce from the
## ground, a pale warm sun breaking through, not one flat green-grey.
const DAY := {"top": Color("6c7b8c"), "horizon": Color("a8a69c"), "ground": Color("5a5148"),
	"sun": Color("f2dcbc"), "fog": Color("8a8d8c"), "bg": Color("8a8d8c")}
const DUSK := {"top": Color("4a4a72"), "horizon": Color("e08a56"), "ground": Color("3a2c26"),
	"sun": Color("ff8040"), "fog": Color("a07060"), "bg": Color("b07a5a")}
const NIGHT := {"top": Color("142036"), "horizon": Color("1e2a3e"), "ground": Color("08090b"),
	"sun": Color("7088c0"), "fog": Color("0b111b"), "bg": Color("05070c")}

## Lightning just struck (Game plays the thunder).
signal flashed

var env: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var low := false
## The graphics preset in use ([constant GameSettings.PRESETS]).
var preset: Dictionary = GameSettings.PRESETS["high"]
var _world: World
var _smoke_nodes: Array[Node3D] = []
var _sky_mat: ProceduralSkyMaterial
var _sky_k := -1.0
var _ash: CPUParticles3D
var _ash_mat: StandardMaterial3D
var _fires: Array[OmniLight3D] = []
var _t := 0.0
## Set by [Game]: rain outdoors tonight, so lightning may flash.
var storm := false
## Set by [Game]: 0 … 1, how close hunting zombies are (darkens the edges).
var threat := 0.0
## Set by [Game]: 0 … 1, the local player's fear ([FearMeter]): colour drains
## and contrast hardens as it rises.
var fear := 0.0
## Set by [Game] from "lighting": sky light at full night, and what sunset adds.
var night_ambient := 0.26
var dusk_ambient := 0.1
var _bolt := 0.0
var _bolt_in := 9.0
var _rng := RandomNumberGenerator.new()


## Builds the environment, lights and ambience for [param world].
## [param p_preset] (see [constant GameSettings.PRESETS]) decides SSAO,
## night mist, glow, moon shadows and smoke columns.
func setup(world: World, p_preset: Dictionary) -> void:
	_world = world
	preset = p_preset
	low = not bool(preset.get("mist", true))
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = DAY["bg"]
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.use_debanding = false
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	# Light from the sky above and the ground below instead of one flat
	# colour: tops of things read brighter than their sides, undersides dark.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.tonemap_agx_contrast = 1.35
	env.fog_enabled = true
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	env.ssao_enabled = bool(preset.get("ssao", true))
	# Soft contact darkening where walls meet the ground and in corners; a
	# heavy setting draws dark halos round everything, which reads as fake.
	env.ssao_radius = 1.1
	env.ssao_intensity = 1.7
	env.ssao_power = 1.25
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.15
	# Light bouncing off the street and walls (warm road onto a wall's foot,
	# a red sign tinting the pavement), "high" only.
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.7
	env.ssil_normal_rejection = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 0.85
	env.set("glow_levels/1", 0.4)
	env.set("glow_levels/3", 0.6)
	env.set("glow_levels/5", 0.3)
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = Color("6e7890")
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_gi_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.0
	env.adjustment_color_correction = _grade_lut()
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	# Overcast light: soft-edged shadows that still anchor things to the ground.
	sun.shadow_blur = 2.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.light_angular_distance = 0.8
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = NIGHT["sun"]
	# Low moon behind the scene (the camera looks north): people and zombies
	# get a cold rim on top and throw long shadows toward the viewer, so they
	# read as silhouettes against the street.
	moon.rotation_degrees = Vector3(-34, 168, 0)
	moon.shadow_blur = 1.6
	moon.directional_shadow_max_distance = 50.0
	moon.light_volumetric_fog_energy = 0.4
	add_child(moon)
	if not world.indoor:
		_build_ash()
		if bool(preset.get("smoke", true)):
			_build_smoke(world)
	apply_preset(preset)
	_apply_sky(0.0, 0.0)


## Switches the graphics parts of [param p] on or off while playing.
func apply_preset(p: Dictionary) -> void:
	preset = p
	low = not bool(p.get("mist", true))
	env.ssao_enabled = bool(p.get("ssao", true))
	env.ssil_enabled = bool(p.get("bounce", false))
	var contact := bool(p.get("contact_shadows", false))
	sun.shadow_contact_shadows_allow = contact
	moon.shadow_contact_shadows_allow = contact
	env.glow_enabled = bool(p.get("glow", true))
	if _ash:
		_ash.amount = 220 if not low else 90
	var smoke := bool(p.get("smoke", true))
	if smoke and _smoke_nodes.is_empty() and _world and not _world.indoor:
		_build_smoke(_world)
	for n in _smoke_nodes:
		n.visible = smoke


## Per frame: [param k] 0 = day … 1 = night, [param dusk] peaks mid-sunset,
## [param fog_mul] from region and weather, [param focus] = camera target.
func update(k: float, dusk: float, fog_mul: float, indoor: bool, focus: Vector3, delta: float) -> void:
	_t += delta
	var pal := _palette(k, dusk)
	# A lower sun throws longer shadows, so buildings and people stand on
	# the street instead of floating on it.
	sun.rotation_degrees = Vector3(lerpf(-44.0, -12.0, k), -35.0, 0)
	sun.light_color = pal["sun"] if k < 0.9 else DAY["sun"]
	sun.light_energy = lerpf(1.35, 0.0, k) + dusk * 0.35
	sun.shadow_enabled = sun.light_energy > 0.05
	moon.light_energy = lerpf(0.0, 0.42, k)
	moon.shadow_enabled = k > 0.6 and bool(preset.get("moon_shadows", true))
	# Night is dark where no lamp reaches: low sky light, so flashlights,
	# street lamps and fires carry the scene.
	env.ambient_light_energy = lerpf(0.46, night_ambient, k) + dusk_ambient * dusk
	env.background_color = pal["bg"]
	env.fog_light_color = pal["fog"]
	var haze := Look.haze(fog_mul)
	env.fog_density = lerpf(0.0038, 0.014, k) * haze
	# Night mist that lamp and flashlight beams show up in (Forward+ only).
	var mist := clampf((k - 0.4) / 0.6, 0.0, 1.0) * clampf(haze, 0.6, 1.1)
	env.volumetric_fog_enabled = mist > 0.01 and not low
	env.volumetric_fog_density = 0.012 * mist
	var desat := 1.0 - 0.35 * fear
	env.adjustment_saturation = lerpf(0.9, 0.62, k) * desat
	env.adjustment_contrast = lerpf(1.04, 1.12, k) + 0.08 * fear
	env.tonemap_exposure = lerpf(1.08, 1.18, k)
	Humanoid.set_eye_glow(clampf((k - 0.3) / 0.5, 0.0, 1.0))
	_lightning(k, delta)
	if indoor:
		sun.light_energy *= 0.35
		env.ambient_light_energy *= 0.7
	if absf(k - _sky_k) > 0.02 or (dusk > 0.0 and absf(k - _sky_k) > 0.01):
		_apply_sky(k, dusk)
	if _ash:
		_ash.global_position = focus + Vector3(0, 9, 1)
		_ash_mat.albedo_color = Color("b0aca4").lerp(Color("39404c"), k)
	for i in _fires.size():
		var f := _fires[i]
		f.light_energy = (1.2 + 0.6 * k) * (0.75 + 0.25 * sin(_t * 11.0 + i * 2.1) * sin(_t * 7.3 + i))


## How strongly lamps and flashlights shine (0 off … 1 full) at [param k]
## (0 = day … 1 = night): they come on at [param from], while the sun still
## fades, and reach full at [param full], so sunset has no dark gap.
static func lamp_level(k: float, from: float, full: float) -> float:
	if k < from:
		return 0.0
	return clampf(lerpf(0.4, 1.0, (k - from) / maxf(full - from, 0.001)), 0.0, 1.0)


## Visible haze for a region × weather fog multiplier: thick fog stays thick,
## but stacking (foggy region on a foggy day) no longer washes out the map.
static func haze(fog_mul: float) -> float:
	if fog_mul <= 1.0:
		return fog_mul
	return minf(1.0 + (fog_mul - 1.0) * 0.55, 2.6)


## Rainy nights: now and then a double flash lights the whole street for a
## blink — every zombie out there shows as a black shape for a moment.
func _lightning(k: float, delta: float) -> void:
	if _bolt > 0.0:
		_bolt = maxf(_bolt - delta, 0.0)
		var on := _bolt > 0.32 or (_bolt > 0.12 and _bolt < 0.2)
		sun.light_color = Color("c8d8ff")
		sun.rotation_degrees = Vector3(-70, 150, 0)
		sun.light_energy = 4.0 if on else 0.0
		sun.shadow_enabled = on
		env.ambient_light_energy += 1.2 if on else 0.0
		return
	if not storm or k < 0.8:
		return
	_bolt_in -= delta
	if _bolt_in <= 0.0:
		_bolt_in = _rng.randf_range(9.0, 22.0)
		_bolt = 0.42
		flashed.emit()


func _palette(k: float, dusk: float) -> Dictionary:
	var out := {}
	for key in DAY:
		var c: Color = (DAY[key] as Color).lerp(DUSK[key], dusk)
		out[key] = c.lerp(NIGHT[key], k * k)
	return out


func _apply_sky(k: float, dusk: float) -> void:
	_sky_k = k
	var pal := _palette(k, dusk)
	_sky_mat.sky_top_color = pal["top"]
	_sky_mat.sky_horizon_color = pal["horizon"]
	_sky_mat.ground_horizon_color = (pal["horizon"] as Color).darkened(0.35)
	_sky_mat.ground_bottom_color = pal["ground"]


## Gentle film split-tone: cool slate shadows, neutral mids, slightly warm
## faded highlights. Close to neutral on purpose: a strong green cast made
## skin, wood and brick all the same sickly grey.
func _grade_lut() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(0.012, 0.018, 0.026))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(0.98, 0.96, 0.92))
	g.add_point(0.25, Color(0.215, 0.235, 0.245))
	g.add_point(0.6, Color(0.6, 0.6, 0.585))
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t


## Flecks of ash drifting down around the camera.
func _build_ash() -> void:
	_ash = CPUParticles3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.06, 0.06)
	_ash.mesh = qm
	_ash_mat = StandardMaterial3D.new()
	_ash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_ash_mat.albedo_color = Color("b0aca4")
	_ash.material_override = _ash_mat
	_ash.amount = 220 if not low else 90
	_ash.lifetime = 7.0
	_ash.preprocess = 7.0
	_ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ash.emission_box_extents = Vector3(22, 3, 16)
	_ash.direction = Vector3(0.3, -1, 0.1)
	_ash.spread = 25.0
	_ash.gravity = Vector3(0.25, -0.35, 0)
	_ash.initial_velocity_min = 0.6
	_ash.initial_velocity_max = 1.4
	_ash.angular_velocity_min = -90.0
	_ash.angular_velocity_max = 90.0
	_ash.scale_amount_min = 0.5
	_ash.scale_amount_max = 1.4
	_ash.local_coords = false
	add_child(_ash)


## Two or three rooftop fires with dark smoke columns (a burning city).
func _build_smoke(world: World) -> void:
	var picks: Array[Rect2] = []
	for r in world.building_rects:
		if r.get_area() >= 6.0 and not world.is_inside(r.get_center()):
			picks.append(r)
	if picks.is_empty():
		return
	# Nearest to the safehouse first, so the fires are part of the view.
	var home := world.safehouse_rect.get_center()
	picks.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.get_center().distance_to(home) < b.get_center().distance_to(home))
	picks.resize(mini(picks.size(), 5))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.vertex_color_is_srgb = true
	smoke_mat.roughness = 1.0
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var tex := GradientTexture2D.new()
	var tg := Gradient.new()
	tg.set_color(0, Color(1, 1, 1, 1))
	tg.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = tg
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	smoke_mat.albedo_texture = tex
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire_mat.vertex_color_use_as_albedo = true
	fire_mat.vertex_color_is_srgb = true
	fire_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fire_mat.albedo_texture = tex
	var count := mini(3, picks.size())
	for i in count:
		var r: Rect2 = picks.pop_at(rng.randi_range(0, picks.size() - 1))
		var h := world.roof_height(r)
		var at := World.to3(r.get_center() + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)), h)
		var smoke := CPUParticles3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(2.2, 2.2)
		smoke.mesh = qm
		smoke.material_override = smoke_mat
		smoke.amount = 40
		smoke.lifetime = 11.0
		smoke.preprocess = 11.0
		smoke.direction = Vector3(0.25, 1, 0.1)
		smoke.spread = 10.0
		smoke.gravity = Vector3(0.45, 0.35, 0.1)
		smoke.initial_velocity_min = 1.2
		smoke.initial_velocity_max = 1.8
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		smoke.emission_sphere_radius = 0.6
		smoke.angle_min = 0.0
		smoke.angle_max = 360.0
		smoke.scale_amount_min = 1.0
		smoke.scale_amount_max = 1.6
		var sc := Curve.new()
		sc.add_point(Vector2(0, 0.5))
		sc.add_point(Vector2(1, 4.0))
		smoke.scale_amount_curve = sc
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.16, 0.14, 0.13, 0.0))
		ramp.set_color(1, Color(0.32, 0.32, 0.33, 0.0))
		ramp.add_point(0.06, Color(0.12, 0.11, 0.1, 0.92))
		ramp.add_point(0.6, Color(0.24, 0.24, 0.25, 0.6))
		smoke.color_ramp = ramp
		smoke.local_coords = false
		smoke.position = at
		add_child(smoke)
		_smoke_nodes.append(smoke)
		var fire := CPUParticles3D.new()
		var fq := QuadMesh.new()
		fq.size = Vector2(1.2, 1.2)
		fire.mesh = fq
		fire.material_override = fire_mat
		fire.amount = 26
		fire.lifetime = 0.7
		fire.direction = Vector3.UP
		fire.spread = 15.0
		fire.gravity = Vector3(0, 1.5, 0)
		fire.initial_velocity_min = 0.8
		fire.initial_velocity_max = 1.6
		fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		fire.emission_box_extents = Vector3(0.9, 0.1, 0.9)
		var fr := Gradient.new()
		fr.set_color(0, Color(1.0, 0.75, 0.3, 0.9))
		fr.set_color(1, Color(0.8, 0.15, 0.02, 0.0))
		fire.color_ramp = fr
		fire.scale_amount_min = 0.7
		fire.scale_amount_max = 1.3
		fire.position = at + Vector3(0, 0.2, 0)
		add_child(fire)
		_smoke_nodes.append(fire)
		var light := OmniLight3D.new()
		light.light_color = Color("ff7a30")
		light.omni_range = 7.0
		light.position = at + Vector3(0, 1.2, 0)
		add_child(light)
		_smoke_nodes.append(light)
		_fires.append(light)
