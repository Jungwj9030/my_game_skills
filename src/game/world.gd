class_name World
extends Node2D
## The one-block Seoul map: roads, buildings, the safehouse and its openings.
##
## Built at runtime from res://assets/data/map_block.json. Also answers the
## simple routing questions the AI needs (how to get in or out of the
## safehouse), since the map has no navigation mesh yet.

const MAP_PATH := "res://assets/data/map_block.json"
const LAYER_WALL := 1
const LAYER_SURVIVOR := 2
const LAYER_ZOMBIE := 4
const LAYER_BARRICADE := 8

var size := Vector2(2400, 1600)
var safehouse_rect := Rect2()
var safehouse_name := ""
var wall_thickness := 16.0
var barricades: Array[Barricade] = []
var loot_spots: Array[LootSpot] = []
var building_rects: Array[Rect2] = []
var _buildings: Array[Dictionary] = []
## Street lamp positions; [Game] hangs a light on each.
var streetlights: Array[Vector2] = []
var _props: Array[Dictionary] = []
var _font: Font


## Builds the map from [param map] (parsed map_block.json) and [param balance].
func build(map: Dictionary, balance: Balance, rng: RandomNumberGenerator, font: Font) -> void:
	_font = font
	var s: Array = map.get("size", [2400, 1600])
	size = Vector2(s[0], s[1])
	_add_bounds()
	var sh: Dictionary = map.get("safehouse", {})
	safehouse_rect = _rect(sh.get("rect", [0, 0, 100, 100]))
	safehouse_name = sh.get("name", "")
	wall_thickness = float(sh.get("wall", 16))
	_build_safehouse(sh.get("openings", []), balance)
	for b in map.get("buildings", []):
		_build_building(b, balance, rng)
	for l in map.get("streetlights", []):
		streetlights.append(Vector2(l[0], l[1]))
	_props.assign(map.get("props", []))
	queue_redraw()


static func _rect(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


## Loads and parses the map file.
static func load_map(path: String = MAP_PATH) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _add_wall(r: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = LAYER_WALL
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = r.size
	shape.shape = rs
	body.position = r.get_center()
	body.add_child(shape)
	add_child(body)


func _add_bounds() -> void:
	var t := 64.0
	_add_wall(Rect2(-t, -t, size.x + 2 * t, t))
	_add_wall(Rect2(-t, size.y, size.x + 2 * t, t))
	_add_wall(Rect2(-t, 0, t, size.y))
	_add_wall(Rect2(size.x, 0, t, size.y))


func _build_safehouse(openings: Array, balance: Balance) -> void:
	var r := safehouse_rect
	var w := wall_thickness
	# Each side: list of [start, end] gaps along that side.
	var gaps := {"north": [], "south": [], "west": [], "east": []}
	for o in openings:
		var side: String = o.get("side", "south")
		var length := r.size.x if side in ["north", "south"] else r.size.y
		var center := length * float(o.get("offset", 0.5))
		var half := float(o.get("width", 60)) * 0.5
		gaps[side].append(Vector2(center - half, center + half))
		var b := Barricade.new()
		b.setup(o.get("id", side), o.get("label", side), _opening_rect(side, center, half * 2.0), _side_normal(side),
			BarricadeState.new(balance.f("barricade.hp_per_plank", 60.0), balance.i("barricade.max_planks", 4)))
		add_child(b)
		barricades.append(b)
	for side in gaps:
		var length := r.size.x if side in ["north", "south"] else r.size.y
		var cursor := 0.0
		var list: Array = gaps[side]
		list.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		for g in list:
			if g.x > cursor:
				_add_wall(_side_segment(side, cursor, g.x))
			cursor = g.y
		if cursor < length:
			_add_wall(_side_segment(side, cursor, length))


func _side_segment(side: String, from: float, to: float) -> Rect2:
	var r := safehouse_rect
	var w := wall_thickness
	match side:
		"north": return Rect2(r.position.x + from, r.position.y, to - from, w)
		"south": return Rect2(r.position.x + from, r.end.y - w, to - from, w)
		"west": return Rect2(r.position.x, r.position.y + from, w, to - from)
		_: return Rect2(r.end.x - w, r.position.y + from, w, to - from)


func _opening_rect(side: String, center: float, width: float) -> Rect2:
	return _side_segment(side, center - width * 0.5, center + width * 0.5)


func _side_normal(side: String) -> Vector2:
	match side:
		"north": return Vector2.UP
		"south": return Vector2.DOWN
		"west": return Vector2.LEFT
		_: return Vector2.RIGHT


func _build_building(b: Dictionary, balance: Balance, rng: RandomNumberGenerator) -> void:
	var r := _rect(b.get("rect", [0, 0, 50, 50]))
	_add_wall(r)
	building_rects.append(r)
	_buildings.append(b)
	var side: String = b.get("loot_side", "south")
	var n := _side_normal(side)
	var face := r.get_center() + Vector2(n.x * r.size.x * 0.5, n.y * r.size.y * 0.5)
	var spot := LootSpot.new()
	var kind: String = b.get("kind", "convenience")
	var weights := balance.dict("loot.tables." + kind)
	spot.setup(b.get("name", "?"), LootTable.new(weights, rng), balance.i("loot.searches_per_spot", 3),
		balance.i("loot.rolls_per_search", 2))
	spot.position = face + n * 26.0
	add_child(spot)
	loot_spots.append(spot)


## True when [param p] is inside the safehouse walls.
func is_inside(p: Vector2) -> bool:
	return safehouse_rect.grow(-wall_thickness * 0.5).has_point(p)


## Nearest barricade (opening) to [param p].
func nearest_barricade(p: Vector2) -> Barricade:
	var best: Barricade = null
	var best_d := INF
	for b in barricades:
		var d := p.distance_squared_to(b.center())
		if d < best_d:
			best_d = d
			best = b
	return best


## Next point to walk toward when going from [param from] to [param to].
## Routes through the nearest opening when crossing the safehouse wall.
## [param via] forces a specific opening.
func next_waypoint(from: Vector2, to: Vector2, via: Barricade = null) -> Vector2:
	var in_from := is_inside(from)
	var in_to := is_inside(to)
	if in_from == in_to:
		return to
	var b := via if via != null else nearest_barricade(from)
	var entry := b.inner_point() if in_from else b.outer_point()
	var exit := b.outer_point() if in_from else b.inner_point()
	# Lined up with the gap: walk straight through. Otherwise line up first.
	var rel := from - b.center()
	var lateral := absf(rel.dot(b.normal.orthogonal()))
	var half := (b.rect.size.x if absf(b.normal.y) > 0.5 else b.rect.size.y) * 0.5
	if lateral <= half - 8.0:
		return exit
	return entry


## A random point outside every building, at least [param min_dist] from
## the safehouse.
func random_open_point(rng: RandomNumberGenerator, min_dist: float) -> Vector2:
	for _i in 40:
		var p := Vector2(rng.randf_range(60, size.x - 60), rng.randf_range(60, size.y - 60))
		if p.distance_to(safehouse_rect.get_center()) < min_dist:
			continue
		if _blocked(p):
			continue
		return p
	return Vector2(60, 60)


## A point just inside a map edge: [param side] 0 north, 1 south, 2 west,
## 3 east, or -1 for any.
func random_edge_point(rng: RandomNumberGenerator, side: int = -1) -> Vector2:
	for _i in 20:
		var p: Vector2
		match side if side >= 0 else rng.randi_range(0, 3):
			0: p = Vector2(rng.randf_range(40, size.x - 40), 30)
			1: p = Vector2(rng.randf_range(40, size.x - 40), size.y - 30)
			2: p = Vector2(30, rng.randf_range(40, size.y - 40))
			_: p = Vector2(size.x - 30, rng.randf_range(40, size.y - 40))
		if not _blocked(p):
			return p
	return Vector2(30, 30)


func _blocked(p: Vector2) -> bool:
	if safehouse_rect.grow(30).has_point(p):
		return true
	for r in building_rects:
		if r.grow(30).has_point(p):
			return true
	return false


func _draw() -> void:
	_draw_ground()
	for i in building_rects.size():
		_draw_building(building_rects[i], _buildings[i])
	_draw_safehouse()
	for p in _props:
		_draw_prop(p)
	for l in streetlights:
		draw_circle(l + Vector2(4, 4), 6, Color(0, 0, 0, 0.3))
		draw_circle(l, 5, Color("2c2f33"))
		draw_line(l, l + Vector2(0, -26), Color("2c2f33"), 3.0)
		draw_circle(l + Vector2(0, -26), 6, Color("ffd890"))


func _draw_ground() -> void:
	# Wet asphalt, sidewalks with curb lines, lane markings.
	draw_rect(Rect2(Vector2.ZERO, size), Color("55585c"))
	var tile := 48.0
	var x := 0.0
	while x < size.x:
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0, 0, 0, 0.06), 1.0)
		x += tile
	var y := 0.0
	while y < size.y:
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0, 0, 0, 0.06), 1.0)
		y += tile
	for ry in [580.0, 990.0]:
		draw_rect(Rect2(0, ry - 46, size.x, 92), Color("8a8a86"))
		draw_rect(Rect2(0, ry - 40, size.x, 80), Color("35373b"))
		var lx := 0.0
		while lx < size.x:
			draw_rect(Rect2(lx, ry - 2, 40, 4), Color("d8d8d0"))
			lx += 80.0
	for rx in [880.0, 1560.0]:
		draw_rect(Rect2(rx - 46, 0, 92, size.y), Color("8a8a86"))
		draw_rect(Rect2(rx - 40, 0, 80, size.y), Color("35373b"))
		var ly := 0.0
		while ly < size.y:
			draw_rect(Rect2(rx - 2, ly, 4, 40), Color("e0c040"))
			ly += 80.0
	# Intersections repaint asphalt over the lane lines.
	for ry in [580.0, 990.0]:
		for rx in [880.0, 1560.0]:
			draw_rect(Rect2(rx - 40, ry - 40, 80, 80), Color("35373b"))
	for k in 6:
		draw_rect(Rect2(1150 + k * 18, 950, 10, 80), Color("cfcfc4"))
	# Puddles reflecting the sky.
	for p in [Vector2(300, 700), Vector2(2100, 820), Vector2(1450, 1450), Vector2(700, 1500), Vector2(1700, 600)]:
		draw_set_transform(p, 0.3, Vector2(1.6, 1.0))
		draw_circle(Vector2.ZERO, 30, Color(0.38, 0.44, 0.52, 0.55))
		draw_circle(Vector2(-6, -4), 16, Color(0.5, 0.56, 0.64, 0.35))
	draw_set_transform(Vector2.ZERO)


func _draw_prop(p: Dictionary) -> void:
	var a: Array = p.get("pos", [0, 0])
	var pos := Vector2(a[0], a[1])
	match p.get("kind", ""):
		"trash":
			draw_circle(pos + Vector2(3, 4), 12, Color(0, 0, 0, 0.3))
			draw_circle(pos, 11, Color("2a2a2e"))
			draw_circle(pos + Vector2(12, 4), 9, Color("38383e"))
			draw_circle(pos + Vector2(-3, -3), 4, Color(1, 1, 1, 0.12))
		"cone":
			draw_circle(pos, 8, Color("e8742a"))
			draw_circle(pos, 4, Color("f2f2f2"))
		"manhole":
			draw_circle(pos, 16, Color("2e2f31"))
			draw_arc(pos, 12, 0, TAU, 20, Color("4a4b4e"), 2.0)
		"crack":
			draw_polyline(PackedVector2Array([pos, pos + Vector2(20, 8), pos + Vector2(34, 2), pos + Vector2(50, 14)]), Color(0, 0, 0, 0.35), 2.0)
		"bike":
			draw_arc(pos, 9, 0, TAU, 16, Color("1e1e1e"), 2.5)
			draw_arc(pos + Vector2(26, 0), 9, 0, TAU, 16, Color("1e1e1e"), 2.5)
			draw_line(pos, pos + Vector2(14, -10), Color("c03030"), 3.0)
			draw_line(pos + Vector2(14, -10), pos + Vector2(26, 0), Color("c03030"), 3.0)
		"crate":
			draw_rect(Rect2(pos - Vector2(14, 14), Vector2(28, 28)), Color("8a6a40"))
			draw_rect(Rect2(pos - Vector2(14, 14), Vector2(28, 28)), Color("5a4428"), false, 2.0)
			draw_line(pos - Vector2(14, 14), pos + Vector2(14, 14), Color("5a4428"), 2.0)
		"counter":
			draw_rect(Rect2(pos - Vector2(60, 12), Vector2(120, 24)), Color("6b6156"))
			draw_rect(Rect2(pos - Vector2(56, 9), Vector2(30, 18)), Color("c9c2b4"))


func _draw_building(r: Rect2, b: Dictionary) -> void:
	var kind: String = b.get("kind", "")
	var base := Color(b.get("color", "cccccc"))
	# Drop shadow, wall face (south side), roof.
	draw_rect(Rect2(r.position + Vector2(10, 12), r.size), Color(0, 0, 0, 0.35))
	draw_rect(r, base.darkened(0.25))
	var roof := Rect2(r.position, Vector2(r.size.x, r.size.y - (14.0 if kind != "car" else 0.0)))
	draw_rect(roof, base)
	draw_rect(roof.grow(-6), base.lightened(0.06))
	draw_rect(r, Color(0, 0, 0, 0.45), false, 3.0)
	match kind:
		"apartment":
			for wx in range(int(r.position.x) + 20, int(r.end.x) - 20, 40):
				draw_rect(Rect2(wx, r.end.y - 12, 22, 9), Color("3d4650"))
			draw_rect(Rect2(r.end.x - 70, r.position.y + 50, 44, 44), Color("9aa3ad"))
			draw_circle(Vector2(r.end.x - 48, r.position.y + 72), 18, Color("b8c0c8"))
			for k in 3:
				draw_rect(Rect2(r.position.x + 24 + k * 50, r.end.y - 70, 34, 24), Color("a8adb3"))
				draw_circle(Vector2(r.position.x + 41 + k * 50, r.end.y - 58), 8, Color("70767c"))
			var num: String = b.get("name", "").get_slice(" ", 1)
			if _font and num != "":
				draw_string(_font, Vector2(r.position.x + 20, r.position.y + 110), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(0, 0, 0, 0.18))
		"convenience":
			for k in 10:
				var c := Color("2fa84f") if k % 2 == 0 else Color("f2f2f2")
				draw_rect(Rect2(r.position.x + k * r.size.x / 10.0, r.end.y - 14, r.size.x / 10.0, 14), c)
			draw_rect(Rect2(r.position.x + 30, r.position.y + 60, 60, 40), Color("9aa3ad"))
		"pharmacy":
			var c := Vector2(r.end.x - 34, r.position.y + 70)
			draw_circle(c, 22, Color(0.9, 0.2, 0.25, 0.25))
			draw_rect(Rect2(c.x - 14, c.y - 5, 28, 10), Color("e03c46"))
			draw_rect(Rect2(c.x - 5, c.y - 14, 10, 28), Color("e03c46"))
		"car":
			draw_rect(Rect2(r.position.x + r.size.x * 0.22, r.position.y + 6, r.size.x * 0.22, r.size.y - 12), Color("2a3440"))
			draw_rect(Rect2(r.position.x + r.size.x * 0.7, r.position.y + 6, r.size.x * 0.14, r.size.y - 12), Color("2a3440"))
	if kind != "car":
		draw_rect(Rect2(r.position.x + 10, r.position.y + 8, r.size.x - 20, 26), Color(b.get("sign_color", "333333")))
		draw_rect(Rect2(r.position.x + 10, r.position.y + 8, r.size.x - 20, 26), Color(1, 1, 1, 0.25), false, 1.5)
	if _font:
		var label: String = b.get("name", "")
		var fs := 20 if kind != "car" else 14
		var ty := r.position.y + 28 if kind != "car" else r.get_center().y + 6
		draw_string(_font, Vector2(r.position.x, ty), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs,
			Color.WHITE if kind != "car" else Color("f2f2f2"))


func _draw_safehouse() -> void:
	var sr := safehouse_rect
	draw_rect(Rect2(sr.position + Vector2(10, 12), sr.size), Color(0, 0, 0, 0.3))
	draw_rect(sr, Color("8d8778"))
	for x in range(int(sr.position.x), int(sr.end.x), 30):
		for y in range(int(sr.position.y), int(sr.end.y), 30):
			if (x / 30 + y / 30) % 2 == 0:
				draw_rect(Rect2(x, y, 30, 30), Color(1, 1, 1, 0.04))
	var w := wall_thickness
	var walls := [Rect2(sr.position, Vector2(sr.size.x, w)), Rect2(Vector2(sr.position.x, sr.end.y - w), Vector2(sr.size.x, w)),
		Rect2(sr.position, Vector2(w, sr.size.y)), Rect2(Vector2(sr.end.x - w, sr.position.y), Vector2(w, sr.size.y))]
	for wr in walls:
		draw_rect(wr, Color("5b5348"))
		draw_rect(wr, Color(0, 0, 0, 0.3), false, 1.0)
	for b in barricades:
		draw_rect(b.rect, Color("8d8778"))
		draw_rect(b.rect.grow(-2), Color(0.55, 0.75, 0.85, 0.25))
	if _font:
		draw_rect(Rect2(sr.position.x + 80, sr.position.y - 34, sr.size.x - 160, 28), Color("2b4a8a"))
		draw_string(_font, Vector2(sr.position.x, sr.position.y - 13), safehouse_name,
			HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 20, Color("f0e6c8"))
		draw_string(_font, Vector2(sr.position.x, sr.end.y + 24), "안전가옥", HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 14, Color(1, 1, 1, 0.5))
