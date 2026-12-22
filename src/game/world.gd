class_name World
extends Node3D
## The one-block Seoul map in low-poly 3D: roads, solid buildings, the
## safehouse and the enterable buildings ([Shelter]s) with their boardable
## openings, street lamps and props.
##
## Built at runtime from res://assets/data/map_block.json (metres). Gameplay
## runs on the ground plane: a plane point is a Vector2 (x, z), converted with
## [method to3] / [method to2]. The routing helpers (how to get in or out of
## any shelter) work on plane points, since the map has no navmesh yet.

const MAP_PATH := "res://assets/data/map_block.json"
const LAYER_WALL := 1
const LAYER_SURVIVOR := 2
const LAYER_ZOMBIE := 4
const LAYER_BARRICADE := 8
## Shut steel shutters of locked buildings ([ShutterGate]): block everyone.
const LAYER_GATE := 16

## How each enterable building's sign burns ([NeonPattern] mode) and whether
## it lights the street.
const SHELTER_NEON := {"mart": ["chase", true], "hospital": ["steady", true], "police": ["steady", false],
	"fire": ["buzz", false], "garage": ["half", false], "office": ["buzz", false], "warehouse": ["dead", false]}

var size := Vector2(75, 50)
var safehouse_rect := Rect2()
var safehouse_name := ""
var wall_thickness := 0.5
## The safehouse's openings (day goals, traps and the HUD use these).
var barricades: Array[Barricade] = []
var loot_spots: Array[LootSpot] = []
## Steel shutters over the doorways of locked buildings (잠긴 건물,
## [ShutterGate]). Which buildings are locked comes from the build rng
## ("coop.locked_ratio"), so a friend's copy of the map matches.
var gates: Array[ShutterGate] = []
## Every shelter; [member safehouse] is the first.
var shelters: Array[Shelter] = []
var safehouse: Shelter
var building_rects: Array[Rect2] = []
## Map buildings (not blocks or shelters): {"rect", "kind", "name", "height"}.
var buildings: Array[Dictionary] = []
## Street lamp plane positions; [Game] hangs a light on each.
var streetlights: Array[Vector2] = []
## Plane position of the safehouse workbench (작업대).
var workbench_pos := Vector2.ZERO
var _font: Font
## Window panes that glow warm at night (some residents are still hiding).
var _night_windows: Array[MeshInstance3D] = []
var _deco_rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
## Matte materials that turn glossy in the rain ([method set_wet]).
var _wettable: Array[StandardMaterial3D] = []
static var _grime: NoiseTexture2D
## Map look: "city" (서울 블록), "highway", "subway" or "port". See [WorldDecor].
var theme := "city"
## True for an underground map (no rain, no sky).
var indoor := false
## "입구" tags over every doorway (see [method _build_entrance]).
var entrance_tags: Array[Label3D] = []
var _entrance_mat: StandardMaterial3D
var _decor: WorldDecor
## Signs that light up at night; null without visuals.
var neon: NeonSigns
## Searches added to every loot spot this run ([RunTwist] "loot_delta",
## carried in the map by [MapShuffle]).
var loot_delta := 0


## Plane point (x, z) → world position at height [param y].
static func to3(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


## World position → plane point (x, z).
static func to2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## Loads and parses the map file.
static func load_map(path: String = MAP_PATH) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func _rect(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


## Builds the map from [param map] (parsed map_block.json) and [param balance].
## [param visuals] false skips meshes (tests).
func build(map: Dictionary, balance: Balance, rng: RandomNumberGenerator, font: Font, visuals: bool = true) -> void:
	_font = font
	_deco_rng.seed = 7
	theme = str(map.get("theme", "city"))
	loot_delta = int(map.get("loot_delta", 0))
	indoor = bool(map.get("indoor", false))
	_decor = WorldDecor.new(self)
	if visuals:
		neon = NeonSigns.new(self, balance.dict("neon"))
		add_child(neon)
	var s: Array = map.get("size", [75, 50])
	size = Vector2(s[0], s[1])
	var sh: Dictionary = map.get("safehouse", {})
	safehouse_rect = _rect(sh.get("rect", [0, 0, 10, 10]))
	safehouse_name = sh.get("name", "")
	wall_thickness = float(sh.get("wall", 0.5))
	_add_bounds()
	if visuals:
		if theme == "city":
			_build_ground(map.get("roads", {}))
		else:
			_decor.ground(theme)
			for d in map.get("decor", []):
				_decor.build(d)
	safehouse = _build_shelter(sh, true, balance, rng, visuals)
	barricades = safehouse.barricades
	var wb: Array = sh.get("workbench", [])
	workbench_pos = Vector2(wb[0], wb[1]) if wb.size() == 2 else safehouse_rect.get_center()
	safehouse.bench_pos = workbench_pos
	safehouse.box_pos = _box_beside(safehouse, workbench_pos)
	if visuals:
		_build_workbench(workbench_pos)
		_build_box(safehouse.box_pos)
	for b in map.get("buildings", []):
		_build_building(b, balance, rng, visuals)
	for d in map.get("shelters", []):
		_build_shelter(d, false, balance, rng, visuals)
	for bl in map.get("blocks", []):
		_build_block(bl, visuals)
	for l in map.get("streetlights", []):
		streetlights.append(Vector2(l[0], l[1]))
		if visuals:
			if theme == "subway":
				_decor.ceiling_light(streetlights.back())
			else:
				_build_lamp(streetlights.back())
	for p in map.get("props", []):
		KoreaProps.block(self, p)
	if visuals:
		for p in map.get("props", []):
			_build_prop(p)
		if theme == "city":
			_build_street_details(map.get("roads", {}))
		_build_scatter()


## A solid piece of the map that is not a building (guardrail, median
## barrier, subway pillar, fence, the sea): collider, no loot.
func _build_block(b: Dictionary, visuals: bool) -> void:
	var r := _rect(b.get("rect", [0, 0, 1, 1]))
	var h := float(b.get("height", 1.0))
	building_rects.append(r)
	_collider(r, maxf(h, 2.0), LAYER_WALL)
	if visuals:
		_decor.block(str(b.get("kind", "")), r, h)


# --- Geometry helpers -------------------------------------------------------

## Shared flat-shaded material for [param col] (cached).
func mat(col: Color, rough: float = 0.9, emission: Color = Color.BLACK, metal: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s" % [col.to_html(), rough, emission.to_html(), metal]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.5
	elif rough >= 0.45:
		# Matte surfaces get a soft world-space grime so walls, roads and
		# props are not one flat colour. Glass and gloss stay clean.
		m.albedo_texture = grime_texture()
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(0.22, 0.22, 0.22)
		if rough >= 0.85:
			m.set_meta("dry", rough)
			_wettable.append(m)
	_mats[key] = m
	return m


## Material for moving models (people, zombies): the grime is fixed to the
## model so it does not swim as they walk. Cached like [method mat].
func actor_mat(col: Color, rough: float = 0.85) -> StandardMaterial3D:
	var key := "actor|%s|%s" % [col.to_html(), rough]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if rough >= 0.45:
		m.albedo_texture = grime_texture()
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(1.6, 1.6, 1.6)
	_mats[key] = m
	return m


## Shared tileable grime (light speckle and stains, 0.83–1.0 brightness).
static func grime_texture() -> NoiseTexture2D:
	if _grime:
		return _grime
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	# Finer and fainter than before: large dark clouds read as a dirty
	# overlay on the screen rather than as wear on the surface.
	n.frequency = 0.018
	n.fractal_octaves = 5
	n.fractal_gain = 0.55
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.84, 0.83, 0.81))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	ramp.add_point(0.45, Color(0.955, 0.955, 0.95))
	_grime = NoiseTexture2D.new()
	_grime.width = 256
	_grime.height = 256
	_grime.seamless = true
	_grime.noise = n
	_grime.color_ramp = ramp
	_grime.generate_mipmaps = true
	return _grime


## Like [method actor_mat] but white, taking its colour from the mesh's
## vertex colours (bodies merged by [method Humanoid.bake]). Cached.
func actor_vc_mat(rough: float = 0.85) -> StandardMaterial3D:
	var key := "actor_vc|%s" % rough
	if _mats.has(key):
		return _mats[key]
	var m := actor_mat(Color.WHITE, rough).duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	_mats[key] = m
	return m


## Rain makes the street glossy: 0 = dry, 1 = soaked. Slow fade is the
## caller's job.
func set_wet(amount: float) -> void:
	for m in _wettable:
		m.roughness = lerpf(float(m.get_meta("dry", 0.9)), 0.35, amount)


## Adds a box of [param sz] centred on [param pos]. Returns the mesh.
func box(sz: Vector3, pos: Vector3, col: Color, rough: float = 0.9, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat(col, rough)
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _collider(r: Rect2, height: float, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(r.size.x, height, r.size.y)
	shape.shape = bs
	body.position = to3(r.get_center(), height * 0.5)
	body.add_child(shape)
	add_child(body)
	return body


func _wall(r: Rect2, height: float, col: Color, visuals: bool) -> void:
	_collider(r, maxf(height, 2.0), LAYER_WALL)
	if visuals:
		box(Vector3(r.size.x, height, r.size.y), to3(r.get_center(), height * 0.5), col)


func _label(text: String, pos: Vector3, px: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = px
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_size = 8
	l.outline_modulate = Color(0, 0, 0, 0.6)
	l.position = pos
	add_child(l)
	return l


## A shop or place sign: always in Hangul (it is part of the place). When
## the game is in another language a smaller translated line hangs under it.
func sign_label(text: String, pos: Vector3, px: int, col: Color, billboard: bool = false) -> Label3D:
	var l := _label(text, pos, px, col)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var en := Lang.t(text)
	if en != text and Lang.has_korean(text):
		var sub := Label3D.new()
		sub.text = en
		sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		sub.font = _font
		sub.font_size = maxi(int(px * 0.42), 18)
		sub.pixel_size = 0.01
		sub.modulate = Color(col, col.a * 0.9)
		sub.outline_size = 6
		sub.outline_modulate = Color(0, 0, 0, 0.6)
		sub.billboard = l.billboard
		sub.position = Vector3(0, -px * 0.0075, 0.01)
		l.add_child(sub)
	return l


# --- Map pieces -------------------------------------------------------------

func _add_bounds() -> void:
	var t := 2.0
	_collider(Rect2(-t, -t, size.x + 2 * t, t), 3.0, LAYER_WALL)
	_collider(Rect2(-t, size.y, size.x + 2 * t, t), 3.0, LAYER_WALL)
	_collider(Rect2(-t, 0, t, size.y), 3.0, LAYER_WALL)
	_collider(Rect2(size.x, 0, t, size.y), 3.0, LAYER_WALL)


func _build_ground(roads: Dictionary) -> void:
	# Big apron past the edges so the camera never sees the void.
	box(Vector3(size.x + 60, 0.2, size.y + 60), Vector3(size.x * 0.5, -0.1, size.y * 0.5), Color("55585b"))
	var w := float(roads.get("width", 3.4))
	var asphalt := Color("2f3134")
	for z in roads.get("horizontal_z", []):
		box(Vector3(size.x + 60, 0.04, w + 0.5), Vector3(size.x * 0.5, 0.0, z), Color("8b8b86"))
		box(Vector3(size.x + 60, 0.05, w), Vector3(size.x * 0.5, 0.01, z), asphalt, 0.6)
		var x := -20.0
		while x < size.x + 20:
			box(Vector3(1.2, 0.06, 0.12), Vector3(x, 0.02, z), Color("d8d8cc"))
			x += 2.5
	for x in roads.get("vertical_x", []):
		box(Vector3(w + 0.5, 0.04, size.y + 60), Vector3(x, 0.0, size.y * 0.5), Color("8b8b86"))
		box(Vector3(w, 0.05, size.y + 60), Vector3(x, 0.012, size.y * 0.5), asphalt, 0.6)
		var z2 := -20.0
		while z2 < size.y + 20:
			box(Vector3(0.12, 0.06, 1.2), Vector3(x, 0.022, z2), Color("e0c040"))
			z2 += 2.5
	for zc in roads.get("horizontal_z", []):
		for xc in roads.get("vertical_x", []):
			box(Vector3(w, 0.07, w), Vector3(xc, 0.015, zc), asphalt, 0.6)
	# Crosswalk in front of the safehouse door.
	var door_x := safehouse_rect.get_center().x
	var cross_z: float = roads.get("horizontal_z", [31.0]).back()
	for k in 6:
		box(Vector3(0.32, 0.07, w * 0.9), Vector3(door_x - 1.6 + k * 0.6, 0.025, cross_z), Color("e8e8e0"))
	# Puddles: glossy, they catch the street lamps at night.
	for p in [Vector2(9, 22), Vector2(66, 26), Vector2(45, 45), Vector2(22, 47), Vector2(53, 19)]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.9
		cm.bottom_radius = 0.9
		cm.height = 0.02
		mi.mesh = cm
		mi.material_override = mat(Color("3c434c"), 0.05, Color.BLACK, 0.3)
		mi.position = to3(p, 0.03)
		mi.scale = Vector3(1.6, 1, 1)
		add_child(mi)


func _build_shelter(d: Dictionary, is_safehouse: bool, balance: Balance, rng: RandomNumberGenerator,
		visuals: bool) -> Shelter:
	var sh := Shelter.new()
	sh.is_safehouse = is_safehouse
	sh.name = str(d.get("name", ""))
	sh.kind = "safehouse" if is_safehouse else str(d.get("kind", "mart"))
	sh.rect = _rect(d.get("rect", [0, 0, 10, 10]))
	sh.wall = float(d.get("wall", 0.5))
	sh.zombie_outfit = str(d.get("zombie_outfit", ""))
	sh.stash = bool(d.get("stash", false))
	shelters.append(sh)
	var r := sh.rect
	var height := float(d.get("height", 1.3))
	sh.height = height
	var wall_col := Color(str(d.get("color", "6a5f52")))
	if visuals:
		var floor_col := Color(str(d.get("floor", "8e8676")))
		box(Vector3(r.size.x, 0.1, r.size.y), to3(r.get_center(), 0.05), floor_col)
		for i in int(r.size.x):
			for j in int(r.size.y):
				if (i + j) % 2 == 0:
					box(Vector3(1, 0.02, 1), to3(r.position + Vector2(i + 0.5, j + 0.5), 0.11), floor_col.lightened(0.08))
		# Sign on two posts behind the north wall.
		var sign_z := r.position.y - 0.4
		var sign_col := Color(str(d.get("sign_color", "2b4a8a")))
		box(Vector3(0.15, 2.4, 0.15), to3(Vector2(r.get_center().x - r.size.x * 0.2, sign_z), 1.2), Color("444444"))
		box(Vector3(0.15, 2.4, 0.15), to3(Vector2(r.get_center().x + r.size.x * 0.2, sign_z), 1.2), Color("444444"))
		if not is_safehouse:
			# Lit by the city's last power; the hideout keeps its sign dark.
			var how: Array = SHELTER_NEON.get(sh.kind, ["steady", false])
			neon.add(sh.name, to3(Vector2(r.get_center().x, sign_z), 2.3), Vector2(r.size.x * 0.5, 0.95),
				NeonSigns.hue(sign_col), {"mode": how[0], "light": how[1], "px": 72})
		else:
			box(Vector3(r.size.x * 0.5, 0.9, 0.12), to3(Vector2(r.get_center().x, sign_z), 2.3), sign_col)
		if _font and is_safehouse:
			sign_label(sh.name, to3(Vector2(r.get_center().x, sign_z + 0.08), 2.3), 72, Color("f0e6c8"))
		if not is_safehouse:
			var first := get_child_count()
			_build_interior(sh)
			_fit_interior(sh, d, first)
	var gaps := {"north": [], "south": [], "west": [], "east": []}
	for o in d.get("openings", []):
		var side: String = o.get("side", "south")
		var center := (r.size.x if side in ["north", "south"] else r.size.y) * float(o.get("offset", 0.5))
		var half := float(o.get("width", 2.0)) * 0.5
		gaps[side].append(Vector2(center - half, center + half))
		var b := Barricade.new()
		add_child(b)
		b.setup(o.get("id", side), o.get("label", side), _side_segment(r, sh.wall, side, center - half, center + half),
			_side_normal(side), BarricadeState.new(balance.f("barricade.hp_per_plank", 60.0), balance.i("barricade.max_planks", 4)),
			self, visuals)
		sh.barricades.append(b)
		if visuals:
			_build_entrance(b, height, balance, "입구" if not is_safehouse else ("정문" if b.id == "door" else ""))
	for side in gaps:
		var length := r.size.x if side in ["north", "south"] else r.size.y
		var cursor := 0.0
		var list: Array = gaps[side]
		list.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		for g in list:
			if g.x > cursor:
				_wall(_side_segment(r, sh.wall, side, cursor, g.x), height, wall_col, visuals)
			cursor = g.y
		if cursor < length:
			_wall(_side_segment(r, sh.wall, side, cursor, length), height, wall_col, visuals)
	if not is_safehouse:
		var rr: Array = balance.get_value("loot.interior_searches", [3, 3])
		var coop := balance.dict("coop")
		var locked: bool = rng.randf() < float(coop.get("locked_ratio", 0.0)) and not sh.barricades.is_empty()
		if locked:
			for b in sh.barricades:
				var gate := ShutterGate.new()
				gate.setup(b, sh, coop)
				add_child(gate)
				gates.append(gate)
		for sd in d.get("spots", []):
			var a: Array = sd.get("pos", [1, 1])
			var spot := LootSpot.new()
			var n := rng.randi_range(int(rr[0]), int(rr[1]))
			var rolls := balance.i("loot.rolls_per_search", 2)
			if locked:
				# Nobody has been in since the outbreak: more, and more per search.
				n += int(coop.get("locked_extra_searches", 2))
				rolls += int(coop.get("locked_extra_rolls", 1))
			# How picked-over this building is this run ([MapShuffle]).
			n += int(d.get("loot_bonus", 0)) + loot_delta
			if sh.stash:
				n += balance.i("map_shuffle.stash.searches", 3)
				rolls += balance.i("map_shuffle.stash.rolls", 1)
			n = maxi(n, 1)
			spot.setup(str(sd.get("label", "?")), sh.kind, LootTable.new(balance.dict("loot.tables." + sh.kind), rng), n, rolls)
			add_child(spot)
			spot.position = to3(r.position + Vector2(float(a[0]), float(a[1])))
			loot_spots.append(spot)
			sh.loot_spots.append(spot)
		# Every building gets a storage box (보관함) and a workbench (작업대).
		sh.bench_pos = _quiet_corner(sh)
		sh.box_pos = _box_beside(sh, sh.bench_pos)
		if visuals:
			_build_workbench(sh.bench_pos)
			_build_box(sh.box_pos)
	return sh


## Marks opening [param b] as a way in (입구): a glowing chevron on the
## pavement outside pointing in, and a [param text] tag above the doorway that
## shows through the roof ([InteriorCover]), so every enterable building
## says where its door is, day or night.
func _build_entrance(b: Barricade, wall_h: float, balance: Balance, text: String) -> void:
	var col := Color(str(balance.get_value("interior.entrance_color", "7dff8a")))
	if _entrance_mat == null:
		_entrance_mat = StandardMaterial3D.new()
		_entrance_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_entrance_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_entrance_mat.albedo_color = Color(col, 0.55)
	var inward := -b.normal
	var wide := b.rect.size.x if absf(b.normal.y) > 0.5 else b.rect.size.y
	var at := b.center() + b.normal * 1.25
	for k in 2:
		var tip := at + inward * (0.35 + k * 0.45)
		for side in [-1.0, 1.0]:
			var arm := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.12, 0.02, minf(wide * 0.38, 0.75))
			arm.mesh = bm
			arm.material_override = _entrance_mat
			arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Each arm leans back from the tip, making a ">" that points in.
			var dir := inward.rotated(side * 2.4)
			arm.position = to3(tip + dir * bm.size.z * 0.5, 0.04)
			arm.rotation.y = atan2(dir.x, dir.y)
			add_child(arm)
	if text == "":
		return
	var tag := _label(text, to3(b.center() + b.normal * 0.2, wall_h + 0.55), 56, col)
	tag.outline_size = 14
	tag.outline_modulate = Color(0.02, 0.06, 0.02, 0.85)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.render_priority = 2
	entrance_tags.append(tag)


## Furniture that tells each building apart at a glance (visual only, no
## collision, so it never traps a walker).
func _build_interior(sh: Shelter) -> void:
	var r := sh.rect
	var o := r.position
	if sh.kind in ["garage", "warehouse", "office"]:
		_decor.interior(sh)
		return
	match sh.kind:
		"mart":
			for k in 3:
				var x := o.x + 2.0 + k * 2.4
				box(Vector3(0.7, 1.2, 4.0), to3(Vector2(x, o.y + 4.0), 0.6), Color("c8c4b8"))
				for lvl in 3:
					for c in 5:
						var col: Color = [Color("e8913a"), Color("d84a4a"), Color("f2d14b"), Color("4aa0d8"), Color("6ab04a")][(c + lvl + k) % 5]
						box(Vector3(0.75, 0.22, 0.5), to3(Vector2(x, o.y + 2.4 + c * 0.8), 0.3 + lvl * 0.38), col)
			box(Vector3(3.5, 1.6, 0.7), to3(Vector2(o.x + 9.5, o.y + 0.9), 0.8), Color("dfe8ec"), 0.2)
			box(Vector3(3.3, 1.3, 0.05), to3(Vector2(o.x + 9.5, o.y + 1.26), 0.85), Color("9ad0e8"), 0.1)
			box(Vector3(1.6, 0.9, 0.7), to3(Vector2(o.x + 6.0, o.y + 7.0), 0.45), Color("6b6156"))
			for k in 3:
				box(Vector3(0.8, 0.8, 0.8), to3(Vector2(o.x + 9.0 + k * 0.9, o.y + 7.0), 0.4), Color("a07a4a"))
		"hospital":
			for k in 3:
				var bp := Vector2(o.x + 9.0 + k * 1.2, o.y + 3.0)
				box(Vector3(0.9, 0.5, 2.0), to3(bp, 0.4), Color("f4f4f0"))
				box(Vector3(0.9, 0.15, 0.5), to3(bp + Vector2(0, -0.7), 0.72), Color("bfe0f0"))
			box(Vector3(2.4, 1.8, 0.5), to3(Vector2(o.x + 2.0, o.y + 0.85), 0.9), Color("d8dde0"))
			for k in 4:
				box(Vector3(0.4, 0.25, 0.05), to3(Vector2(o.x + 1.2 + k * 0.55, o.y + 1.12), 1.1), Color("f4f4f0"))
				box(Vector3(0.18, 0.06, 0.06), to3(Vector2(o.x + 1.2 + k * 0.55, o.y + 1.15), 1.1), Color("d83030"))
			box(Vector3(1.8, 0.9, 0.8), to3(Vector2(o.x + 6.5, o.y + 5.7), 0.45), Color("9ab0b8"))
		"police":
			for k in 5:
				box(Vector3(0.6, 1.8, 0.5), to3(Vector2(o.x + 5.5 + k * 0.65, o.y + 0.8), 0.9), Color("5a6a7a"), 0.5)
			box(Vector3(2.4, 1.6, 0.6), to3(Vector2(o.x + 2.2, o.y + 0.8), 0.8), Color("3a3c40"), 0.4)
			for k in 4:
				box(Vector3(0.08, 0.9, 0.08), to3(Vector2(o.x + 1.4 + k * 0.5, o.y + 1.15), 1.0), Color("1e1e1e"), 0.3)
			box(Vector3(2.0, 0.8, 1.0), to3(Vector2(o.x + 9.5, o.y + 4.0), 0.4), Color("6b5a48"))
			# Holding cell bars.
			for k in 8:
				box(Vector3(0.06, 1.4, 0.06), to3(Vector2(o.x + 0.8 + k * 0.4, o.y + 4.6), 0.7), Color("8a8f98"), 0.3)
		"fire":
			var tp := Vector2(o.x + 6.0, o.y + 3.2)
			box(Vector3(5.0, 1.3, 2.0), to3(tp, 0.95), Color("c8281e"), 0.4)
			box(Vector3(1.6, 1.0, 1.9), to3(tp + Vector2(-2.0, 0), 2.0), Color("c8281e"), 0.4)
			box(Vector3(0.05, 0.6, 1.7), to3(tp + Vector2(-2.82, 0), 2.0), Color("27313c"), 0.2)
			box(Vector3(3.0, 0.1, 0.3), to3(tp + Vector2(0.8, 0), 1.75), Color("c0c0c0"), 0.3)
			box(Vector3(5.05, 0.12, 2.05), to3(tp, 0.65), Color("f2e04a"))
			for dx in [-1.6, 1.6]:
				for dz in [-1.0, 1.0]:
					box(Vector3(0.7, 0.7, 0.25), to3(tp + Vector2(dx, dz), 0.35), Color("151515"))
			for k in 4:
				box(Vector3(0.5, 1.6, 0.4), to3(Vector2(o.x + 11.0 + k * 0.6, o.y + 0.7), 0.8), Color("7a6040"))
				box(Vector3(0.45, 0.5, 0.3), to3(Vector2(o.x + 11.0 + k * 0.6, o.y + 0.8), 1.3), Color("c8a050"))


## Fits the furniture [method _build_interior] just added (children from
## index [param first]) to a building that moved into another slot this run
## ([MapShuffle]): squeezed into a smaller slot than it was laid out for
## ("design" size), and mirrored with the map ("flip_x" / "flip_z").
func _fit_interior(sh: Shelter, d: Dictionary, first: int) -> void:
	var r := sh.rect
	var design: Array = d.get("design", [r.size.x, r.size.y])
	var fx := minf(1.0, r.size.x / maxf(float(design[0]), 0.1))
	var fz := minf(1.0, r.size.y / maxf(float(design[1]), 0.1))
	var flip_x := bool(d.get("flip_x", false))
	var flip_z := bool(d.get("flip_z", false))
	if fx >= 1.0 and fz >= 1.0 and not flip_x and not flip_z:
		return
	for i in range(first, get_child_count()):
		var n := get_child(i) as Node3D
		if n == null:
			continue
		var lx := (n.position.x - r.position.x) * fx
		var lz := (n.position.z - r.position.y) * fz
		if flip_x:
			lx = r.size.x - lx
		if flip_z:
			lz = r.size.y - lz
		n.position = Vector3(r.position.x + lx, n.position.y, r.position.y + lz)
		n.scale = Vector3(n.scale.x * fx, n.scale.y, n.scale.z * fz)


func _build_workbench(p: Vector2) -> void:
	box(Vector3(1.6, 0.08, 0.8), to3(p, 0.85), Color("8a6a40"))
	for dx in [-0.7, 0.7]:
		for dz in [-0.32, 0.32]:
			box(Vector3(0.08, 0.85, 0.08), to3(p + Vector2(dx, dz), 0.42), Color("5a4630"))
	box(Vector3(0.5, 0.12, 0.25), to3(p + Vector2(-0.3, 0), 0.95), Color("b03a2e"))
	box(Vector3(0.06, 0.06, 0.4), to3(p + Vector2(0.35, 0.05), 0.92), Color("9aa0a8"), 0.3)
	box(Vector3(0.3, 0.2, 0.3), to3(p + Vector2(0.5, -0.15), 0.99), Color("6a6f78"), 0.4)
	if _font:
		_label("작업대", to3(p, 1.6), 40, Color("f2d14b"))


## How far plane point [param p] is from the busy parts of [param sh] (its
## doorways and search spots); larger is quieter.
func _quietness(sh: Shelter, p: Vector2) -> float:
	var q := INF
	for b in sh.barricades:
		q = minf(q, p.distance_to(b.center()))
	for spot in sh.loot_spots:
		q = minf(q, p.distance_to(spot.plane_pos()) + 0.5)
	return q


## A spot along the inside walls of [param sh] away from its doors and
## search spots, for the workbench.
func _quiet_corner(sh: Shelter) -> Vector2:
	var inner := sh.rect.grow(-(sh.wall + 0.9))
	if inner.size.x < 1.0 or inner.size.y < 1.0:
		return sh.rect.get_center()
	var e := inner.end
	var o := inner.position
	var c := inner.get_center()
	var best := c
	var best_q := -1.0
	for p in [o, Vector2(e.x, o.y), Vector2(o.x, e.y), e, Vector2(c.x, o.y), Vector2(c.x, e.y), Vector2(o.x, c.y), Vector2(e.x, c.y)]:
		var q := _quietness(sh, p)
		if q > best_q:
			best_q = q
			best = p
	return best


## The storage box goes right next to the workbench at [param bench].
func _box_beside(sh: Shelter, bench: Vector2) -> Vector2:
	var inner := sh.rect.grow(-(sh.wall + 0.5))
	var best := bench + Vector2(0, 1.2)
	var best_q := -1.0
	for off in [Vector2(1.6, 0), Vector2(-1.6, 0), Vector2(0, 1.2), Vector2(0, -1.2)]:
		var p: Vector2 = bench + off
		if not inner.has_point(p):
			continue
		var q := _quietness(sh, p)
		if q > best_q:
			best_q = q
			best = p
	return best


## A metal storage box (보관함) at plane point [param p]: what is put in it
## is shared by the whole team (every building's box reaches the same store).
func _build_box(p: Vector2) -> void:
	box(Vector3(1.0, 0.55, 0.6), to3(p, 0.3), Color("3f5a48"), 0.6)
	box(Vector3(1.04, 0.08, 0.64), to3(p, 0.6), Color("2e4234"), 0.5)
	box(Vector3(0.9, 0.06, 0.04), to3(p + Vector2(0, 0.31), 0.42), Color("c8a040"), 0.4)
	box(Vector3(0.16, 0.12, 0.05), to3(p + Vector2(0, 0.31), 0.5), Color("d8d0b0"), 0.3)
	if _font:
		_label("보관함", to3(p, 1.3), 40, Color("8fe0c0"))


func _side_segment(r: Rect2, w: float, side: String, from: float, to: float) -> Rect2:
	match side:
		"north": return Rect2(r.position.x + from, r.position.y, to - from, w)
		"south": return Rect2(r.position.x + from, r.end.y - w, to - from, w)
		"west": return Rect2(r.position.x, r.position.y + from, w, to - from)
		_: return Rect2(r.end.x - w, r.position.y + from, w, to - from)


func _side_normal(side: String) -> Vector2:
	match side:
		"north": return Vector2.UP
		"south": return Vector2.DOWN
		"west": return Vector2.LEFT
		_: return Vector2.RIGHT


func _build_building(b: Dictionary, balance: Balance, rng: RandomNumberGenerator, visuals: bool) -> void:
	var r := _rect(b.get("rect", [0, 0, 5, 5]))
	var h := float(b.get("height", 3.0))
	var kind: String = b.get("kind", "convenience")
	building_rects.append(r)
	buildings.append({"rect": r, "kind": kind, "name": str(b.get("name", "")), "height": h})
	_collider(r, maxf(h, 2.0), LAYER_WALL)
	if visuals:
		_draw_building(r, h, b)
	if not bool(b.get("loot", true)):
		return
	var n := _side_normal(b.get("loot_side", "south"))
	var face := r.get_center() + Vector2(n.x * r.size.x * 0.5, n.y * r.size.y * 0.5)
	var spot := LootSpot.new()
	spot.setup(b.get("name", "?"), kind, LootTable.new(balance.dict("loot.tables." + kind), rng),
		maxi(balance.i("loot.searches_per_spot", 3) + loot_delta, 1), balance.i("loot.rolls_per_search", 2))
	add_child(spot)
	spot.position = to3(face + n * 0.9)
	loot_spots.append(spot)


func _draw_building(r: Rect2, h: float, b: Dictionary) -> void:
	var kind: String = b.get("kind", "")
	if WorldDecor.draws(kind):
		_decor.building(kind, r, h, b)
		return
	if KoreaProps.draws(kind):
		KoreaProps.building(self, r, h, b)
		return
	var base := Color(b.get("color", "cccccc"))
	var sign_col := Color(b.get("sign_color", "333333"))
	if kind == "car":
		_draw_car(r, h, b, base)
		return
	box(Vector3(r.size.x, h, r.size.y), to3(r.get_center(), h * 0.5), base)
	box(Vector3(r.size.x + 0.2, 0.25, r.size.y + 0.2), to3(r.get_center(), h + 0.1), base.darkened(0.25))
	box(Vector3(1.2, 0.8, 1.0), to3(r.position + Vector2(1.5, 1.5), h + 0.4), Color("9aa3ad"))
	box(Vector3(0.8, 0.6, 0.8), to3(r.end - Vector2(1.5, 2.0), h + 0.3), Color("b0b6bd"))
	var fz := r.end.y + 0.03
	# Darker plinth along the base.
	box(Vector3(r.size.x + 0.06, 0.35, r.size.y + 0.06), to3(r.get_center(), 0.175), base.darkened(0.35))
	var shop := kind == "convenience" or kind == "pharmacy"
	if shop:
		# Ground-floor shop window and glass door instead of small windows.
		mat_box(Vector3(r.size.x * 0.82, 1.5, 0.06), Vector3(r.get_center().x, 1.1, fz), mat(Color("6f8fa6"), 0.05, Color.BLACK, 0.4))
		box(Vector3(r.size.x * 0.82 + 0.2, 0.12, 0.12), Vector3(r.get_center().x, 1.9, fz + 0.02), Color("3a3c40"))
		box(Vector3(1.1, 1.9, 0.08), Vector3(r.get_center().x + r.size.x * 0.25, 0.95, fz + 0.03), Color("88a4b8"), 0.05)
		box(Vector3(0.06, 1.9, 0.1), Vector3(r.get_center().x + r.size.x * 0.25, 0.95, fz + 0.06), Color("3a3c40"))
		# Posters taped inside the glass.
		box(Vector3(0.5, 0.7, 0.02), Vector3(r.position.x + r.size.x * 0.22, 1.2, fz + 0.04), Color("f2e0a0"))
		box(Vector3(0.5, 0.7, 0.02), Vector3(r.position.x + r.size.x * 0.36, 1.1, fz + 0.04), Color("e0f0f0"))
	else:
		box(Vector3(0.12, 0.4, r.size.y + 0.2), to3(Vector2(r.position.x + 0.3, r.get_center().y), h + 0.35), Color("6a6e72"))
		# Rooftop water tank (옥상 물탱크).
		var tank := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.7
		tm.bottom_radius = 0.7
		tm.height = 1.2
		tm.radial_segments = 10
		tank.mesh = tm
		tank.material_override = mat(Color("3a7ab8"), 0.5)
		tank.position = to3(r.end - Vector2(1.6, 1.4), h + 0.85)
		add_child(tank)
		box(Vector3(1.6, 0.25, 1.6), to3(r.end - Vector2(1.6, 1.4), h + 0.3), Color("5a5e62"))
	var wx := r.position.x + 0.9
	while wx < r.end.x - 0.6 and not shop:
		var y := 1.0
		while y < h - 1.0:
			var pane := box(Vector3(0.9, 0.7, 0.06), Vector3(wx, y, fz), Color("2c3a48"), 0.2)
			box(Vector3(1.0, 0.08, 0.12), Vector3(wx, y - 0.4, fz + 0.03), base.darkened(0.15))
			if _deco_rng.randf() < 0.3:
				_night_windows.append(pane)
			if kind == "apartment" and _deco_rng.randf() < 0.35:
				# Outdoor air-conditioner unit under the window.
				box(Vector3(0.6, 0.45, 0.3), Vector3(wx + 0.1, y - 0.7, fz + 0.18), Color("e8e8e2"), 0.6)
				box(Vector3(0.36, 0.36, 0.02), Vector3(wx + 0.1, y - 0.7, fz + 0.34), Color("9a9a96"), 0.6)
			y += 1.6
		wx += 1.6
	if shop:
		neon.add(str(b.get("name", "")), Vector3(r.get_center().x, h - 0.45, fz + 0.04), Vector2(r.size.x * 0.9, 0.75),
			NeonSigns.hue(sign_col), {"mode": str(b.get("neon", "steady")), "light": true, "px": 56})
	else:
		box(Vector3(r.size.x * 0.9, 0.7, 0.12), Vector3(r.get_center().x, h - 0.45, fz + 0.04), sign_col, 0.5)
	if _font and not shop:
		sign_label(str(b.get("name", "")), Vector3(r.get_center().x, h - 0.45, fz + 0.12), 56, Color.WHITE)
	if kind == "apartment":
		KoreaProps.apartment(self, r, h, b)
	match kind:
		"convenience":
			for k in 8:
				var col := Color("2fa84f") if k % 2 == 0 else Color("f2f2f2")
				box(Vector3(r.size.x / 8.0, 0.08, 0.9), Vector3(r.position.x + (k + 0.5) * r.size.x / 8.0, 2.0, fz + 0.45), col)
		"pharmacy":
			var cx := r.end.x - 0.8
			var red := mat(Color("e03c46"), 0.5, Color("e03c46"))
			box(Vector3(0.8, 0.25, 0.1), Vector3(cx, h - 1.4, fz + 0.1), Color("e03c46")).material_override = red
			box(Vector3(0.25, 0.8, 0.1), Vector3(cx, h - 1.4, fz + 0.1), Color("e03c46")).material_override = red


## An abandoned car or bus: body with a lower skirt, glass cabin, real
## wheels, lights, a little rust and dust. Long side along the rect's long axis.
func _draw_car(r: Rect2, h: float, b: Dictionary, base: Color) -> void:
	var c := r.get_center()
	var along_x := r.size.x >= r.size.y
	var ln := r.size.x if along_x else r.size.y
	var wd := r.size.y if along_x else r.size.x
	var fwd := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var side := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var is_bus: bool = b.get("name", "") == "마을버스" or bool(b.get("bus", false))
	var body_h := h * 0.5
	var lift := 0.28
	var centre := to3(c)
	var paint := mat(base, 0.45, Color.BLACK, 0.25)
	var sz := func(l: float, hh: float, w: float) -> Vector3:
		return Vector3(l, hh, w) if along_x else Vector3(w, hh, l)
	mat_box(sz.call(ln, body_h, wd), centre + Vector3(0, lift + body_h * 0.5, 0), paint)
	box(sz.call(ln + 0.04, 0.16, wd + 0.04), centre + Vector3(0, lift + 0.05, 0), Color("1d1e20"), 0.8)
	# Glass cabin (a bus is glass almost end to end).
	var cab_l := ln * (0.9 if is_bus else 0.52)
	var cab_h := h - body_h - 0.05
	var cab_off := 0.0 if is_bus else -ln * 0.06
	var glass := mat(Color("1b2630"), 0.08, Color.BLACK, 0.5)
	mat_box(sz.call(cab_l, cab_h, wd * 0.86), centre + fwd * cab_off + Vector3(0, lift + body_h + cab_h * 0.5, 0), glass)
	mat_box(sz.call(cab_l * 0.96, 0.08, wd * 0.9), centre + fwd * cab_off + Vector3(0, lift + body_h + cab_h + 0.04, 0), paint)
	# Pillars between the windows.
	var pillars := 5 if is_bus else 3
	for k in pillars:
		var t := -0.5 + float(k) / float(pillars - 1)
		box(sz.call(0.09, cab_h, wd * 0.88), centre + fwd * (cab_off + t * cab_l * 0.98) + Vector3(0, lift + body_h + cab_h * 0.5, 0), base.darkened(0.2), 0.5)
	# Wheels.
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.34
	wheel.bottom_radius = 0.34
	wheel.height = 0.24
	wheel.radial_segments = 10
	var tyre := mat(Color("141416"), 0.95)
	for dl in [-0.32, 0.32]:
		for ds in [-0.5, 0.5]:
			var wm := MeshInstance3D.new()
			wm.mesh = wheel
			wm.material_override = tyre
			wm.position = centre + fwd * (ln * dl) + side * (wd * ds) + Vector3(0, 0.34, 0)
			wm.rotation = Vector3(PI * 0.5, 0, 0) if along_x else Vector3(0, 0, PI * 0.5)
			add_child(wm)
	# Head and tail lights, number plate.
	var head := mat(Color("e8e4d0"), 0.2, Color("4a4430"))
	var tail := mat(Color("a01818"), 0.3, Color("300404"))
	for ds in [-0.34, 0.34]:
		mat_box(sz.call(0.06, 0.14, 0.3), centre + fwd * (ln * 0.5) + side * (wd * ds) + Vector3(0, lift + body_h * 0.7, 0), head)
		mat_box(sz.call(0.06, 0.14, 0.26), centre - fwd * (ln * 0.5) + side * (wd * ds) + Vector3(0, lift + body_h * 0.7, 0), tail)
	box(sz.call(0.05, 0.12, 0.45), centre + fwd * (ln * 0.5 + 0.01) + Vector3(0, lift + 0.3, 0), Color("e8e8e0"), 0.5)
	# Rust patches and a coat of dust on the roof: left here a long time.
	for k in 2:
		var rp := centre + fwd * (ln * _deco_rng.randf_range(-0.35, 0.35)) + side * (wd * 0.5 + 0.01) * (1.0 if k == 0 else -1.0)
		box(sz.call(_deco_rng.randf_range(0.3, 0.7), 0.25, 0.02), rp + Vector3(0, lift + body_h * 0.35, 0), Color("6a3a1e"))
	if _font and is_bus:
		var lp := Vector2(c.x, r.end.y + 0.02) if along_x else Vector2(r.end.x + 0.02, c.y)
		var lbl := sign_label(str(b.get("text", "마을버스 02")), to3(lp, lift + body_h * 0.6), 40, Color.WHITE)
		if not along_x:
			lbl.rotation.y = PI * 0.5


## The window panes that light up at night (kept out of [StaticBatcher]).
func night_windows() -> Array:
	return _night_windows


## Turns the lit windows on or off (night).
func set_night_lights(on: bool) -> void:
	var lit := mat(Color("ffcf7a"), 0.3, Color("ffb050"))
	var dark := mat(Color("2c3a48"), 0.2)
	for w in _night_windows:
		w.material_override = lit if on else dark


func _blocked_for_deco(p: Vector2, margin: float) -> bool:
	for sh in shelters:
		if sh.rect.grow(margin).has_point(p):
			return true
	for r in building_rects:
		if r.grow(margin).has_point(p):
			return true
	return false


func _build_street_details(roads: Dictionary) -> void:
	var w := float(roads.get("width", 3.4))
	var hz: Array = roads.get("horizontal_z", [])
	var vx: Array = roads.get("vertical_x", [])
	var walk := Color("8e8c86")
	var curb := Color("b4b2aa")
	# Raised sidewalks with a pale curb along every road, cut where a cross
	# road passes so the asphalt stays continuous.
	for z in hz:
		for seg in _segments(-30.0, size.x + 30.0, vx, w * 0.5 + 0.1):
			var cx := (seg.x + seg.y) * 0.5
			var ln := seg.y - seg.x
			for side in [-1, 1]:
				box(Vector3(ln, 0.1, 1.6), Vector3(cx, 0.05, float(z) + side * (w * 0.5 + 0.95)), walk)
				box(Vector3(ln, 0.14, 0.18), Vector3(cx, 0.07, float(z) + side * (w * 0.5 + 0.12)), curb)
	for x in vx:
		for seg in _segments(-30.0, size.y + 30.0, hz, w * 0.5 + 0.1):
			var cz := (seg.x + seg.y) * 0.5
			var ln := seg.y - seg.x
			for side in [-1, 1]:
				box(Vector3(1.6, 0.1, ln), Vector3(float(x) + side * (w * 0.5 + 0.95), 0.05, cz), walk)
				box(Vector3(0.18, 0.14, ln), Vector3(float(x) + side * (w * 0.5 + 0.12), 0.07, cz), curb)
	# Utility poles (전봇대) with sagging wires along the horizontal roads.
	for z in hz:
		var pz: float = float(z) - (w * 0.5 + 1.3)
		var prev := Vector2.INF
		var x := 4.0
		while x < size.x:
			var near_cross := false
			for vxx in vx:
				near_cross = near_cross or absf(x - float(vxx)) < w
			var p := Vector2(x, pz)
			if not near_cross and not _blocked_for_deco(p, 0.5):
				_build_pole(p)
				if prev != Vector2.INF:
					for k in 2:
						var y := 5.0 - k * 0.35
						var mid := (prev + p) * 0.5
						var seg_len := prev.distance_to(p)
						box(Vector3(seg_len, 0.03, 0.03), to3(mid, y - 0.25), Color("151515"))
				prev = p
			else:
				prev = Vector2.INF
			x += 11.0
	# Street trees along the vertical roads.
	for xv in vx:
		for side in [-1, 1]:
			var tx: float = float(xv) + side * (w * 0.5 + 1.1)
			var z2 := 3.0
			while z2 < size.y - 2.0:
				var near := false
				for hzz in hz:
					near = near or absf(z2 - float(hzz)) < w
				var tp := Vector2(tx, z2 + _deco_rng.randf_range(-0.6, 0.6))
				if not near and not _blocked_for_deco(tp, 0.8):
					_build_tree(tp)
				z2 += 7.5
	# Litter: trash bags by the shops and paper on the street.
	for r in building_rects:
		if r.size.y < 3.0:
			continue
		for k in 3:
			var bp := Vector2(r.position.x + _deco_rng.randf_range(0.5, 2.0) + k * 0.5, r.end.y + 0.5)
			var sm := SphereMesh.new()
			sm.radius = 0.3
			sm.height = 0.5
			sm.radial_segments = 6
			sm.rings = 3
			var mi := MeshInstance3D.new()
			mi.mesh = sm
			mi.material_override = mat(Color("1a1a1c"), 0.25)
			mi.position = to3(bp, 0.22)
			add_child(mi)
	for k in 60:
		var pp := Vector2(_deco_rng.randf_range(0, size.x), _deco_rng.randf_range(0, size.y))
		if _blocked_for_deco(pp, 0.2):
			continue
		var paper := box(Vector3(0.22, 0.01, 0.3), to3(pp, 0.11), Color("d8d4c8").darkened(_deco_rng.randf() * 0.3))
		paper.rotation.y = _deco_rng.randf() * TAU


## Small ground clutter, drawn as a few MultiMeshes (cheap however many):
## weeds along walls, cracks and patched asphalt, broken bricks and glass.
func _build_scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var outdoor := not indoor
	# Weeds hugging the bottom of walls (abandoned for weeks).
	var weeds: Array[Transform3D] = []
	var weed_cols: Array[Color] = []
	if outdoor:
		for r in building_rects:
			if r.size.x < 2.0 or r.size.y < 2.0:
				continue
			var per := int((r.size.x + r.size.y) * 0.7)
			for k in per:
				var e := _edge_point(r, rng)
				if _blocked_for_deco(e, 0.05):
					continue
				var sc := rng.randf_range(0.6, 1.4)
				weeds.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.7, 1.5), sc)), to3(e, 0.0)))
				weed_cols.append(Color("4f6a32").lerp(Color("8a8a4a"), rng.randf()))
	var tuft := CylinderMesh.new()
	tuft.top_radius = 0.0
	tuft.bottom_radius = 0.16
	tuft.height = 0.34
	tuft.radial_segments = 4
	tuft.rings = 0
	_multi(tuft, weeds, weed_cols, 0.95)
	# Cracks, patches and stains on the ground.
	var flats: Array[Transform3D] = []
	var flat_cols: Array[Color] = []
	for k in int(size.x * size.y / 28.0):
		var p := Vector2(rng.randf_range(0, size.x), rng.randf_range(0, size.y))
		if _blocked_for_deco(p, 0.3):
			continue
		var roll := rng.randf()
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		if roll < 0.5:
			b = b.scaled(Vector3(rng.randf_range(0.8, 2.4), 1, rng.randf_range(0.03, 0.07)))
			flat_cols.append(Color(0.05, 0.05, 0.06, 0.8))
		elif roll < 0.75:
			b = b.scaled(Vector3(rng.randf_range(1.0, 2.6), 1, rng.randf_range(0.8, 1.8)))
			flat_cols.append(Color(0.0, 0.0, 0.0, 0.16) if rng.randf() < 0.6 else Color(1.0, 1.0, 1.0, 0.07))
		else:
			var r2 := rng.randf_range(0.4, 1.1)
			b = b.scaled(Vector3(r2 * 1.4, 1, r2))
			flat_cols.append(Color(0.04, 0.04, 0.05, 0.3))
		flats.append(Transform3D(b, to3(p, 0.075 + k * 0.00001)))
	var quad := PlaneMesh.new()
	quad.size = Vector2(1, 1)
	_multi(quad, flats, flat_cols, 0.95, true)
	# Rubble: bricks, concrete chunks, a glint of broken glass.
	var bits: Array[Transform3D] = []
	var bit_cols: Array[Color] = []
	for k in int(size.x * size.y / 30.0):
		var p := Vector2(rng.randf_range(0, size.x), rng.randf_range(0, size.y))
		if _blocked_for_deco(p, 0.2):
			continue
		var sc := rng.randf_range(0.6, 1.6)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))).scaled(Vector3(sc, sc * 0.6, sc * 0.8))
		bits.append(Transform3D(b, to3(p, 0.1)))
		var pick := rng.randf()
		bit_cols.append(Color("6a4a3e") if pick < 0.3 else (Color("7e7c78") if pick < 0.92 else Color("8aa0aa")))
	var chunk := BoxMesh.new()
	chunk.size = Vector3(0.16, 0.1, 0.12)
	_multi(chunk, bits, bit_cols, 0.8)


func _edge_point(r: Rect2, rng: RandomNumberGenerator) -> Vector2:
	var t := rng.randf()
	var o := 0.12
	match rng.randi_range(0, 3):
		0:
			return Vector2(lerpf(r.position.x, r.end.x, t), r.position.y - o)
		1:
			return Vector2(lerpf(r.position.x, r.end.x, t), r.end.y + o)
		2:
			return Vector2(r.position.x - o, lerpf(r.position.y, r.end.y, t))
		_:
			return Vector2(r.end.x + o, lerpf(r.position.y, r.end.y, t))


func _multi(mesh: Mesh, xforms: Array[Transform3D], cols: Array[Color], rough: float, alpha: bool = false) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Splits [param from]..[param to] into pieces that skip each cut
## (centre ± [param half]). Returns (start, end) pairs.
## A box of [param sz] at [param pos] with material [param m] (glass, metal).
func mat_box(sz: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := box(sz, pos, Color.WHITE)
	mi.material_override = m
	return mi


func _segments(from: float, to: float, cuts: Array, half: float) -> Array[Vector2]:
	var sorted := cuts.duplicate()
	sorted.sort()
	var out: Array[Vector2] = []
	var cursor := from
	for c in sorted:
		var a := float(c) - half
		if a > cursor:
			out.append(Vector2(cursor, a))
		cursor = maxf(cursor, float(c) + half)
	if to > cursor:
		out.append(Vector2(cursor, to))
	return out


func _build_pole(p: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.1
	cm.bottom_radius = 0.14
	cm.height = 6.0
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = mat(Color("8a8880"))
	mi.position = to3(p, 3.0)
	add_child(mi)
	box(Vector3(1.4, 0.1, 0.1), to3(p, 5.2), Color("5a5850"))
	box(Vector3(0.3, 0.4, 0.3), to3(p + Vector2(0.25, 0), 4.4), Color("6a6e72"))
	box(Vector3(0.25, 1.2, 0.03), to3(p + Vector2(0, 0.14), 2.0), Color("e8d24a"))


func _build_tree(p: Vector2) -> void:
	var trunk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.08
	cm.bottom_radius = 0.13
	cm.height = 2.2
	cm.radial_segments = 6
	trunk.mesh = cm
	trunk.material_override = mat(Color("4a3a2a"))
	trunk.position = to3(p, 1.1)
	add_child(trunk)
	var greens := [Color("3f5a34"), Color("4a6a3a"), Color("566b3c")]
	for k in 2:
		var crown := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.95 - k * 0.25
		sm.height = 1.5 - k * 0.4
		sm.radial_segments = 7
		sm.rings = 4
		crown.mesh = sm
		crown.material_override = mat(greens[_deco_rng.randi_range(0, greens.size() - 1)])
		crown.position = to3(p + Vector2(_deco_rng.randf_range(-0.2, 0.2), _deco_rng.randf_range(-0.2, 0.2)), 2.5 + k * 0.6)
		add_child(crown)
	box(Vector3(1.0, 0.12, 1.0), to3(p, 0.1), Color("5a4a3a"))


func _build_lamp(p: Vector2) -> void:
	box(Vector3(0.14, 3.6, 0.14), to3(p, 1.8), Color("2c2f33"))
	box(Vector3(0.9, 0.1, 0.14), to3(p + Vector2(0.35, 0), 3.6), Color("2c2f33"))
	box(Vector3(0.4, 0.15, 0.3), to3(p + Vector2(0.7, 0), 3.52), Color("ffe0a0")).material_override = \
		mat(Color("ffe0a0"), 0.5, Color("ffb35c"))


func _build_prop(p: Dictionary) -> void:
	var a: Array = p.get("pos", [0, 0])
	var pos := Vector2(a[0], a[1])
	match p.get("kind", ""):
		"trash":
			box(Vector3(0.7, 0.6, 0.6), to3(pos, 0.3), Color("26262a"), 0.4)
			box(Vector3(0.5, 0.45, 0.5), to3(pos + Vector2(0.5, 0.2), 0.22), Color("34343a"), 0.4)
		"cone":
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.03
			cm.bottom_radius = 0.2
			cm.height = 0.6
			mi.mesh = cm
			mi.material_override = mat(Color("e8742a"), 0.6)
			mi.position = to3(pos, 0.3)
			add_child(mi)
		"manhole":
			box(Vector3(0.9, 0.02, 0.9), to3(pos, 0.03), Color("26272a"), 0.5)
		"crack":
			box(Vector3(1.4, 0.02, 0.06), to3(pos, 0.03), Color("1e1e1e"))
		"bike":
			box(Vector3(1.4, 0.5, 0.1), to3(pos, 0.45), Color("c03030"), 0.5)
		"crate":
			box(Vector3(0.9, 0.9, 0.9), to3(pos, 0.45), Color("8a6a40"))
		"counter":
			box(Vector3(3.8, 1.0, 0.8), to3(pos, 0.5), Color("6b6156"))
		var other:
			if KoreaProps.has(str(other)):
				KoreaProps.build(self, p)


# --- Queries (plane coordinates) -------------------------------------------

## True when [param p] is inside the safehouse walls.
func is_inside(p: Vector2) -> bool:
	return safehouse.has_point(p)


## Shelter whose walls contain [param p], or null when outdoors.
func shelter_at(p: Vector2) -> Shelter:
	for sh in shelters:
		if sh.has_point(p):
			return sh
	return null


## Shelter that owns opening [param b] (null if none).
func shelter_of(b: Barricade) -> Shelter:
	for sh in shelters:
		if sh.owns(b):
			return sh
	return null


## Every opening of every shelter.
func all_barricades() -> Array[Barricade]:
	var out: Array[Barricade] = []
	for sh in shelters:
		out.append_array(sh.barricades)
	return out


## Nearest safehouse opening to [param p].
func nearest_barricade(p: Vector2) -> Barricade:
	return safehouse.nearest_barricade(p)


## Next plane point to walk toward when going from [param from] to
## [param to]. Leaving a shelter goes out through its nearest opening;
## entering one goes in through its nearest opening. [param via] forces a
## specific opening of the shelter being left or entered.
func next_waypoint(from: Vector2, to: Vector2, via: Barricade = null) -> Vector2:
	var sf := shelter_at(from)
	var st := shelter_at(to)
	if sf == null:
		# Standing in (or just outside) a wall gap of a shelter we are not
		# going into: step clear of it first, or the wall's end snags us.
		for sh in shelters:
			if sh != st and sh.rect.grow(0.6).has_point(from):
				var gap := sh.nearest_barricade(from)
				if from.distance_to(gap.center()) < 1.6 and from.distance_to(gap.outer_point()) > 0.3:
					return gap.outer_point()
	if sf == st:
		return to
	var leaving := sf != null
	var sh := sf if leaving else st
	var b := via if sh.owns(via) else sh.nearest_barricade(from)
	var entry := b.inner_point() if leaving else b.outer_point()
	var exit := b.outer_point() if leaving else b.inner_point()
	# Lined up with the gap: walk straight through. Otherwise line up first.
	var rel := from - b.center()
	var lateral := absf(rel.dot(b.normal.orthogonal()))
	var half := (b.rect.size.x if absf(b.normal.y) > 0.5 else b.rect.size.y) * 0.5
	if lateral <= half - 0.25 and absf(rel.dot(b.normal)) < 2.5:
		# Once through (on the far side of the opening) head for the target.
		var past := rel.dot(b.normal)
		if (leaving and past > 0.6) or (not leaving and past < -0.6):
			return to
		return exit
	return entry


## True when the straight walk [param from]→[param to] passes through
## [param r] (sampled every half metre).
static func segment_hits_rect(from: Vector2, to: Vector2, r: Rect2) -> bool:
	var n := maxi(int(from.distance_to(to) / 0.5), 1)
	for k in n + 1:
		if r.has_point(from.lerp(to, float(k) / n)):
			return true
	return false


## Walking around solid blocks: when the straight line from [param from] to
## [param to] would hit a building or a shelter's walls, returns the corner
## of that block to head for first; otherwise [param to]. Shelters that
## contain either end are skipped (their openings are handled by
## [method next_waypoint]).
func detour(from: Vector2, to: Vector2) -> Vector2:
	var blocks: Array[Rect2] = building_rects.duplicate()
	for sh in shelters:
		if not sh.rect.grow(0.6).has_point(from) and not sh.rect.grow(0.6).has_point(to):
			blocks.append(sh.rect)
	var best_hit := INF
	var hit_rect := Rect2()
	var core := Rect2()
	for r in blocks:
		var g := r.grow(0.5)
		# Only skip a block we are actually inside; brushing against a thin
		# guardrail (inside its margin) must still route around it.
		if r.grow(0.05).has_point(from):
			continue
		if segment_hits_rect(from, to, g):
			var d := from.distance_to(g.get_center()) if not g.has_point(from) else 0.0
			if d < best_hit:
				best_hit = d
				hit_rect = g
				core = r.grow(0.2)
	if best_hit == INF:
		return to
	var big := hit_rect.grow(0.9)
	var corners := [big.position, Vector2(big.end.x, big.position.y), big.end, Vector2(big.position.x, big.end.y)]
	var best := to
	var best_cost := INF
	for c: Vector2 in corners:
		# Skip the corner we are standing on (else we would aim at ourselves).
		if from.distance_to(c) < 0.6 or segment_hits_rect(from, c, core):
			continue
		var cost := from.distance_to(c) + c.distance_to(to)
		# A corner that still has the block between it and the target is a
		# dead end unless nothing better exists.
		if segment_hits_rect(c, to, core):
			cost += 1000.0
		if cost < best_cost:
			best_cost = cost
			best = c
	return best


## Roof height of building [param r] (its collider is as tall as the building).
func roof_height(r: Rect2) -> float:
	for c in get_children():
		if c is StaticBody3D and absf(c.position.x - r.get_center().x) < 0.01 \
				and absf(c.position.z - r.get_center().y) < 0.01:
			return c.position.y * 2.0
	return 6.0


## A random open plane point at least [param min_dist] from the safehouse.
func random_open_point(rng: RandomNumberGenerator, min_dist: float) -> Vector2:
	for _i in 40:
		var p := Vector2(rng.randf_range(2, size.x - 2), rng.randf_range(2, size.y - 2))
		if p.distance_to(safehouse_rect.get_center()) < min_dist:
			continue
		if is_blocked(p):
			continue
		return p
	return Vector2(2, 2)


## A plane point just inside a map edge: [param side] 0 north, 1 south,
## 2 west, 3 east, or -1 for any.
func random_edge_point(rng: RandomNumberGenerator, side: int = -1) -> Vector2:
	for _i in 20:
		var p: Vector2
		match side if side >= 0 else rng.randi_range(0, 3):
			0: p = Vector2(rng.randf_range(1.5, size.x - 1.5), 1.0)
			1: p = Vector2(rng.randf_range(1.5, size.x - 1.5), size.y - 1.0)
			2: p = Vector2(1.0, rng.randf_range(1.5, size.y - 1.5))
			_: p = Vector2(size.x - 1.0, rng.randf_range(1.5, size.y - 1.5))
		if not is_blocked(p):
			return p
	return Vector2(1, 1)


## True when [param p] is inside (or right next to) a building or a shelter.
func is_blocked(p: Vector2) -> bool:
	for sh in shelters:
		if sh.rect.grow(1.0).has_point(p):
			return true
	for r in building_rects:
		if r.grow(1.0).has_point(p):
			return true
	return false
