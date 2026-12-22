class_name NeonSigns
extends Node3D
## The neon signs (네온 간판) of a map: glowing tubes or bulbs round a dark
## board, Hangul letters that light up, and for some a pool of coloured light
## on the street. They come on one by one at sunset and burn by
## [NeonPattern]: some blink, some stutter, some have a dead letter.
##
## [World] owns one and [KoreaProps] adds signs to it while building. Boards
## and posts are plain scenery (merged by [StaticBatcher]); only the parts
## that change brightness live here. Every sign faces the camera (south), so
## mirroring a map never shows one from behind. Look only: zombies do not
## care about it.
## Usage: `w.neon.add("노래방", Vector3(x, y, z), Vector2(0.8, 2.4), Color.RED,
## {"mode": "blink", "vertical": true})`, then [method update] every frame.

## Render layer of the inflated signs: their own street light skips it, or it
## would bleach the tube it stands in front of.
const AIR_LAYER := 1 << 17

## Signs in the order they were added: {"mode", "phase", "col", "tubes",
## "bulbs", "labels", "weak", "light", "halo", "last"},
## "ink" = painted letters on a lit body instead of glowing ones.
var signs: Array[Dictionary] = []
var defs: Dictionary = {}
var _w: World
var _lights := 0
var _lights_on := true
static var _halo_tex: GradientTexture2D


func _init(world: World = null, p_defs: Dictionary = {}) -> void:
	_w = world
	defs = p_defs


## A neon version of paint colour [param c]: same hue, full strength. Greys
## and blacks become the icy blue of a bare tube.
static func hue(c: Color) -> Color:
	if c.s < 0.25:
		return Color("4fd8ff")
	return Color.from_hsv(c.h, clampf(c.s, 0.78, 0.92), 1.0)


## Adds a sign reading [param text] with its board centred on [param pos],
## [param sz] wide and high. [param opts]: "mode" ([constant
## NeonPattern.MODES]), "vertical" (letters stacked), "px" letter size,
## "light" (throws coloured light), "board" (false = no backing board).
func add(text: String, pos: Vector3, sz: Vector2, col: Color, opts: Dictionary = {}) -> void:
	var mode := str(opts.get("mode", "steady"))
	var s := _new_sign(mode, col, pos)
	if bool(opts.get("board", true)):
		_w.box(Vector3(sz.x, sz.y, 0.14), pos, col.darkened(0.62), 0.5)
	if mode == "chase":
		s["bulbs"] = [_tube_mat(col), _tube_mat(col.lerp(Color("ffd890"), 0.7))]
		_bulb_border(pos, sz, s["bulbs"])
	else:
		_mesh_of(_border(sz, 0.055), pos + Vector3(0, 0, 0.09), _add_tube(s, col))
	_letters(s, text, pos + Vector3(0, 0, 0.12), opts)
	_add_halo(s, pos + Vector3(0, 0, 0.075), sz + Vector2(1.5, 1.5))
	if bool(opts.get("light", false)):
		_add_light(s, pos + Vector3(0, -minf(sz.y * 0.25, 0.6), 1.1))


## Adds bare glowing boxes ([param boxes]: [size, position] pairs) as one
## sign, e.g. a church's red cross.
func add_shape(boxes: Array, col: Color, opts: Dictionary = {}) -> void:
	var centre: Vector3 = boxes[0][1]
	var s := _new_sign(str(opts.get("mode", "steady")), col, centre)
	var st := SurfaceTool.new()
	for b in boxes:
		_append_box(st, b[0], (b[1] as Vector3) - centre)
	_mesh_of(st.commit(), centre, _add_tube(s, col))
	_add_halo(s, centre + Vector3(0, 0, 0.12), Vector2(2.6, 3.2))
	if bool(opts.get("light", false)):
		_add_light(s, centre + Vector3(0, 0, 1.0))


## Adds an 에어간판: a fat inflated tube standing on the pavement at
## [param base], lit from inside, its name running down it.
func add_air(text: String, base: Vector3, h: float, col: Color, opts: Dictionary = {}) -> void:
	var s := _new_sign(str(opts.get("mode", "steady")), col, base)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.3
	cm.bottom_radius = 0.34
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	var m := _add_tube(s, col, 0.7)
	s["ink"] = true
	_mesh_of(cm, base + Vector3(0, h * 0.5 + 0.15, 0), m)
	(get_child(get_child_count() - 1) as MeshInstance3D).layers = AIR_LAYER
	opts["vertical"] = true
	_letters(s, text, base + Vector3(0, h * 0.5 + 0.2, 0.36), opts)
	_add_halo(s, base + Vector3(0, h * 0.5 + 0.15, -0.35), Vector2(1.9, h + 1.3))
	if bool(opts.get("light", false)):
		_add_light(s, base + Vector3(0, h * 0.5, 0.9))


## Per frame. [param lamps] 0 … 1 = how far the street lamps have come on,
## [param power] = what the grid still gives (0 in a blackout), [param night]
## 0 day … 1 night, [param t] = seconds.
func update(lamps: float, power: float, night: float, t: float) -> void:
	for s in signs:
		var phase: float = s["phase"]
		# Not all at once: each sign comes on at its own point of the sunset.
		var on := clampf(power, 0.0, 1.0) if lamps > 0.35 + 0.5 * phase else 0.0
		var lit := on * NeonPattern.level(s["mode"], t, phase, defs)
		var weak := on * NeonPattern.letter(t, phase, defs)
		var b0 := on * NeonPattern.bulbs(0, t, phase, defs)
		var now := [lit, weak if s["weak"] else 0.0, b0 if s["bulbs"].size() else 0.0, snappedf(night, 0.05)]
		if now == s["last"]:
			continue
		s["last"] = now
		_apply(s, lit, weak, b0, on * NeonPattern.bulbs(1, t, phase, defs), night)


## Whether signs throw light on the street (off on the "low" graphics level;
## the signs themselves still glow).
func set_lights(on: bool) -> void:
	_lights_on = on
	for s in signs:
		if s["light"]:
			(s["light"] as OmniLight3D).visible = on


func _apply(s: Dictionary, lit: float, weak: float, b0: float, b1: float, night: float) -> void:
	var glow := float(defs.get("glow", 2.6))
	for m in s["tubes"]:
		(m as StandardMaterial3D).emission_energy_multiplier = glow * lit * float((m as Material).get_meta("k", 1.0))
	for i in s["bulbs"].size():
		(s["bulbs"][i] as StandardMaterial3D).emission_energy_multiplier = glow * [b0, b1][i]
	var col: Color = s["col"]
	# Letters ignore scene light, so an unlit one must be dimmed by hand.
	if s["halo"]:
		var h := s["halo"] as MeshInstance3D
		h.visible = lit > 0.0
		(h.material_override as StandardMaterial3D).albedo_color = col * (float(defs.get("halo", 0.5)) * lit)
	var off := col.lerp(Color("d8d8d4"), 0.75) * lerpf(0.85, 0.26, night)
	var hot := col.lerp(Color.WHITE, 1.0 if s["ink"] else 0.6) * float(defs.get("letter", 1.35))
	for l in s["labels"]:
		var k := weak if l == s["weak"] else lit
		(l as Label3D).modulate = Color(off.lerp(hot, k), 1.0)
		(l as Label3D).outline_modulate = Color((col * 0.12).lerp(col * (0.25 if s["ink"] else 1.0), k), 0.75)
	if s["light"]:
		var o := s["light"] as OmniLight3D
		o.light_energy = float(defs.get("light_energy", 2.2)) * lit
		o.visible = _lights_on and lit > 0.0


func _new_sign(mode: String, col: Color, pos: Vector3) -> Dictionary:
	# The phase comes from the place, so every player's map blinks alike.
	var phase := fposmod(sin(pos.x * 3.17 + pos.z * 7.31 + pos.y * 1.7) * 951.13, 1.0)
	var s := {"mode": mode, "phase": phase, "col": col, "tubes": [], "bulbs": [], "labels": [],
		"weak": null, "light": null, "halo": null, "ink": false, "last": []}
	signs.append(s)
	return s


func _tube_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.lerp(Color("c8c8c8"), 0.35)
	m.roughness = 0.35
	m.emission_enabled = true
	# The film grade pales bright colours, so the tube starts out purer.
	m.emission = Color.from_hsv(col.h, minf(col.s * 1.25, 1.0), col.v)
	m.emission_energy_multiplier = 0.0
	return m


## [param k] scales the glow (a big lit surface needs less than a thin tube).
func _add_tube(s: Dictionary, col: Color, k: float = 1.0) -> StandardMaterial3D:
	var m := _tube_mat(col)
	m.set_meta("k", k)
	s["tubes"].append(m)
	return m


func _add_light(s: Dictionary, pos: Vector3) -> void:
	if _lights >= int(defs.get("max_lights", 8)):
		return
	_lights += 1
	var o := OmniLight3D.new()
	o.light_color = s["col"]
	o.omni_range = float(defs.get("light_range", 6.0))
	o.omni_attenuation = 1.2
	o.light_cull_mask &= ~AIR_LAYER
	o.light_volumetric_fog_energy = 1.4
	o.light_energy = 0.0
	o.visible = false
	o.position = pos
	add_child(o)
	s["light"] = o


## The soft coloured bloom in the air round a lit sign, drawn as one additive
## quad so it is there on every graphics level.
func _add_halo(s: Dictionary, pos: Vector3, sz: Vector2) -> void:
	if _halo_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color.BLACK)
		g.add_point(0.45, Color(0.42, 0.42, 0.42))
		g.add_point(0.75, Color(0.1, 0.1, 0.1))
		_halo_tex = GradientTexture2D.new()
		_halo_tex.gradient = g
		_halo_tex.fill = GradientTexture2D.FILL_RADIAL
		_halo_tex.fill_from = Vector2(0.5, 0.5)
		_halo_tex.fill_to = Vector2(1.0, 0.5)
		_halo_tex.width = 64
		_halo_tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _halo_tex
	m.disable_fog = true
	var q := QuadMesh.new()
	q.size = sz
	_mesh_of(q, pos, m)
	s["halo"] = get_child(get_child_count() - 1)
	(s["halo"] as MeshInstance3D).visible = false


func _letters(s: Dictionary, text: String, pos: Vector3, opts: Dictionary) -> void:
	if _w._font == null or text == "":
		return
	var px := int(opts.get("px", 46))
	var vertical := bool(opts.get("vertical", false))
	var step := px * 0.0112
	if not vertical and s["mode"] != "half":
		_keep(s, _w.sign_label(text, pos, px, Color.WHITE))
		return
	# One label per letter: stacked, or in a row with one that fails.
	var n := text.length()
	var bad := int(float(s["phase"]) * n) % n if s["mode"] == "half" else -1
	for i in n:
		var at := (n - 1) * 0.5 - i
		var l := _w._label(text[i], pos + (Vector3(0, at * step, 0) if vertical else Vector3(-at * step, 0, 0)), px, Color.WHITE)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_keep(s, l)
		if i == bad:
			s["weak"] = l
	var en := Lang.t(text)
	if en != text:
		var below := (n * 0.5 * step if vertical else step * 0.5) + 0.2
		var sub := _w._label(en, pos + Vector3(0, -below, 0.02), maxi(int(px * 0.42), 18), Color.WHITE)
		sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_keep(s, sub)


## Takes label [param l] (and its translated line) under this node.
func _keep(s: Dictionary, l: Label3D) -> void:
	_w.remove_child(l)
	add_child(l)
	s["labels"].append(l)
	for c in l.get_children():
		s["labels"].append(c)
	for k in s["labels"]:
		# Over the halo, or it washes the letters out.
		(k as Label3D).outline_render_priority = 1
		(k as Label3D).render_priority = 2


func _mesh_of(mesh: Mesh, pos: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	add_child(mi)


static func _append_box(st: SurfaceTool, sz: Vector3, at: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = sz
	st.append_from(bm, 0, Transform3D(Basis.IDENTITY, at))


## A rectangle of tube [param t] thick just inside a board of [param sz].
static func _border(sz: Vector2, t: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	var hx := sz.x * 0.5 - t
	var hy := sz.y * 0.5 - t
	for k in [-1.0, 1.0]:
		_append_box(st, Vector3(hx * 2.0 + t, t, t), Vector3(0, hy * k, 0))
		_append_box(st, Vector3(t, hy * 2.0 + t, t), Vector3(hx * k, 0, 0))
	return st.commit()


## Bulbs round a board of [param sz], every other one in the second material.
func _bulb_border(pos: Vector3, sz: Vector2, mats: Array) -> void:
	var sts := [SurfaceTool.new(), SurfaceTool.new()]
	var hx := sz.x * 0.5 - 0.06
	var hy := sz.y * 0.5 - 0.06
	var around := (hx + hy) * 4.0
	var n := maxi(int(around / 0.26 / 2.0) * 2, 8)
	for i in n:
		var d := around * i / n
		var p := Vector2(-hx + d, hy)
		if d > hx * 4.0 + hy * 2.0:
			p = Vector2(-hx, -hy + d - hx * 4.0 - hy * 2.0)
		elif d > hx * 2.0 + hy * 2.0:
			p = Vector2(hx - (d - hx * 2.0 - hy * 2.0), -hy)
		elif d > hx * 2.0:
			p = Vector2(hx, hy - (d - hx * 2.0))
		_append_box(sts[i % 2], Vector3(0.11, 0.11, 0.09), Vector3(p.x, p.y, 0))
	for g in 2:
		_mesh_of(sts[g].commit(), pos + Vector3(0, 0, 0.1), mats[g])
