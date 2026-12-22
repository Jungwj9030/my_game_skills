class_name KoreaProps
extends RefCounted
## The things that make a street read as Korea at a glance: a 근린상가 with
## its wall of stacked signs and a red neon cross on the roof, plastic
## tables under a parasol outside the 편의점, a bus stop, a subway entrance,
## the green 민방위 대피소 sign, recycling bins, a 의류수거함, a 포장마차,
## a delivery scooter, street banners, "살려주세요" sheets hung from
## apartment windows and SOS painted on roofs.
##
## Every piece is a map "props" entry: {"kind", "pos": [x, z], ...} with an
## optional "facing" ("south" default = its front looks down the screen,
## "north", "east", "west"). [constant FOOTPRINTS] gives the ground each
## kind takes (metres, before facing) so a map generator can find room;
## only those with "solid" block walking. Buildings of kind "sangga" and the
## extras on every "apartment" (big 동 number, balconies) come from
## [method building]. Visual only apart from the solid ones' colliders.
##
## Usage (from [World]):
## [codeblock]
## if KoreaProps.has(kind): KoreaProps.build(world, prop_dict)
## [/codeblock]

## Ground size (width x, depth z) of each prop facing south, and whether it
## blocks walking.
const FOOTPRINTS := {
	"parasol_table": {"size": [1.8, 1.8], "solid": false},
	"bus_stop": {"size": [3.2, 1.3], "solid": false},
	"subway_entrance": {"size": [2.6, 4.0], "solid": true},
	"neon_cross": {"size": [0.6, 0.6], "solid": false},
	"shelter_sign": {"size": [0.2, 0.2], "solid": false},
	"delivery_bike": {"size": [0.6, 1.6], "solid": false},
	"clothes_bin": {"size": [1.0, 0.8], "solid": false},
	"recycling": {"size": [3.4, 0.8], "solid": false},
	"pojangmacha": {"size": [3.2, 2.6], "solid": false},
	"banner": {"size": [4.0, 0.3], "solid": false},
	"window_banner": {"size": [1.4, 0.1], "solid": false},
	"roof_sos": {"size": [3.0, 2.0], "solid": false},
	"jangdok": {"size": [1.6, 1.2], "solid": false},
	"neon_sign": {"size": [0.9, 0.3], "solid": false},
	"air_sign": {"size": [0.7, 0.7], "solid": false},
}
## Default signs on a 상가 front, top floor first (each: text, colour, and how
## its neon burns, see [NeonPattern]).
const SANGGA_SIGNS := [
	["할렐루야교회", "6a2a8a", "steady"], ["수학·영어 학원", "1f5fa8", "dead"], ["PC방", "2a2a30", "blink"], ["노래연습장", "c8326a", "chase"],
	["호프·치킨", "e07a1a", "half"], ["부동산", "2f7a4a", "dead"], ["미용실", "d84a8a", "buzz"], ["약국", "2f9a5a", "steady"],
]
const FACING := {"south": 0.0, "north": PI, "east": PI * 0.5, "west": -PI * 0.5}


## True when [param kind] is one of these props.
static func has(kind: String) -> bool:
	return FOOTPRINTS.has(kind)


## True when [param kind] is a building drawn here.
static func draws(kind: String) -> bool:
	return kind == "sangga"


## The plane rect a prop [param d] covers (after its facing).
static func footprint(d: Dictionary) -> Rect2:
	var f: Dictionary = FOOTPRINTS.get(str(d.get("kind", "")), {"size": [1.0, 1.0]})
	var sz := Vector2(float(f["size"][0]), float(f["size"][1]))
	if str(d.get("facing", "south")) in ["east", "west"]:
		sz = Vector2(sz.y, sz.x)
	var a: Array = d.get("pos", [0, 0])
	return Rect2(Vector2(float(a[0]), float(a[1])) - sz * 0.5, sz)


## The collider of prop [param d] when its kind is solid (built even
## without visuals, so headless runs walk the same map).
static func block(w: World, d: Dictionary) -> void:
	var f: Dictionary = FOOTPRINTS.get(str(d.get("kind", "")), {})
	if not bool(f.get("solid", false)):
		return
	var r := footprint(d)
	w._collider(r, 1.2, World.LAYER_WALL)
	w.building_rects.append(r)


## Builds the look of prop [param d] into [param w].
static func build(w: World, d: Dictionary) -> void:
	var kind := str(d.get("kind", ""))
	var a: Array = d.get("pos", [0, 0])
	var p := Vector2(float(a[0]), float(a[1]))
	var facing := str(d.get("facing", "south"))
	var n := _pivot(w, p, facing, float(d.get("y", 0.0)))
	match kind:
		"parasol_table":
			_parasol_table(w, n, d)
		"bus_stop":
			_bus_stop(w, n, d)
		"subway_entrance":
			_subway(w, n, d)
		"neon_cross":
			_neon_cross(w, n, float(d.get("size", 1.0)))
		"shelter_sign":
			_shelter_sign(w, n, d)
		"delivery_bike":
			_delivery_bike(w, n)
		"clothes_bin":
			_clothes_bin(w, n)
		"recycling":
			_recycling(w, n)
		"pojangmacha":
			_pojangmacha(w, n, str(d.get("text", "포장마차")))
		"banner":
			_banner(w, n, d)
		"window_banner":
			_window_banner(w, n, d)
		"roof_sos":
			_roof_sos(w, n, d)
		"jangdok":
			_jangdok(w, n)
		"neon_sign":
			_neon_sign(w, p, d)
		"air_sign":
			_air_sign(w, p, d)


## Building [param b] of kind "sangga" over [param r], [param h] tall.
static func building(w: World, r: Rect2, h: float, b: Dictionary) -> void:
	var base := Color(str(b.get("color", "c8c0b0")))
	var c := r.get_center()
	var fz := r.end.y + 0.03
	w.box(Vector3(r.size.x, h, r.size.y), w.to3(c, h * 0.5), base)
	w.box(Vector3(r.size.x + 0.2, 0.25, r.size.y + 0.2), w.to3(c, h + 0.1), base.darkened(0.25))
	w.box(Vector3(r.size.x + 0.06, 0.35, r.size.y + 0.06), w.to3(c, 0.175), base.darkened(0.35))
	# Ground floor: shop glass under a strip of small signs.
	w.mat_box(Vector3(r.size.x * 0.86, 1.4, 0.06), Vector3(c.x, 0.95, fz), w.mat(Color("5f7f96"), 0.05, Color.BLACK, 0.4))
	for k in 3:
		w.box(Vector3(0.08, 1.5, 0.1), Vector3(r.position.x + r.size.x * (0.25 + k * 0.25), 0.95, fz + 0.04), Color("3a3c40"))
	# Upper floors: windows behind a stack of signs (the 상가 look).
	var signs: Array = b.get("signs", SANGGA_SIGNS)
	var floors := maxi(int((h - 1.8) / 1.15), 1)
	var k2 := 0
	for f in floors:
		var y := 2.25 + f * 1.15
		w.box(Vector3(r.size.x * 0.8, 0.5, 0.05), Vector3(c.x, y + 0.25, fz), Color("2c3a48"), 0.2)
		for side in [-1.0, 1.0]:
			if k2 >= signs.size():
				break
			var sg: Array = signs[signs.size() - 1 - k2]
			k2 += 1
			var sc := Color(str(sg[1]))
			var sw := r.size.x * 0.44
			var sx: float = c.x + side * r.size.x * 0.24
			w.neon.add(str(sg[0]), Vector3(sx, y - 0.2, fz + 0.08), Vector2(sw, 0.66), NeonSigns.hue(sc),
				{"mode": str(sg[2]) if sg.size() > 2 else "steady", "light": k2 == 2})
	# Vertical sign (세로 간판) sticking out past one corner, facing the street.
	var name_v := str(b.get("vertical", "상가"))
	var vh := name_v.length() * 0.62 + 0.3
	var vp := Vector3(r.end.x + 0.42, maxf(h - vh * 0.5, vh * 0.5 + 0.9), fz - 0.1)
	for dy in [-0.35, 0.35]:
		w.box(Vector3(0.5, 0.06, 0.06), Vector3(r.end.x + 0.1, vp.y + vh * dy, fz - 0.2), Color("3a3c40"), 0.4)
	w.neon.add(name_v, vp, Vector2(0.74, vh), NeonSigns.hue(Color(str(b.get("vertical_color", "c8281e")))),
		{"mode": str(b.get("vertical_neon", "blink")), "vertical": true, "px": 54, "light": true})
	if bool(b.get("cross", true)):
		var n := _pivot(w, Vector2(r.position.x + 1.2, r.end.y - 1.0), "south", h + 0.2)
		_neon_cross(w, n, 1.5)
	# Rooftop clutter: water tank and an aerial.
	w.box(Vector3(1.2, 0.9, 1.0), w.to3(r.end - Vector2(1.4, 1.4), h + 0.55), Color("3a7ab8"), 0.5)


## Extras on an "apartment" building [param b] over [param r]: the big
## 동 number painted on both ends, a name along the roof and balcony rails.
static func apartment(w: World, r: Rect2, h: float, b: Dictionary) -> void:
	var fz := r.end.y + 0.03
	var y := 1.0
	while y < h - 1.0:
		w.box(Vector3(r.size.x * 0.92, 0.06, 0.32), Vector3(r.get_center().x, y - 0.42, fz + 0.16), Color("d8d8d2"))
		w.box(Vector3(r.size.x * 0.92, 0.32, 0.03), Vector3(r.get_center().x, y - 0.26, fz + 0.32), Color("c8ccd0"), 0.4)
		y += 1.6
	if not w._font:
		return
	var digits := ""
	for ch in str(b.get("name", "")):
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits != "":
		for side in [-1.0, 1.0]:
			var x: float = (r.position.x - 0.03) if side < 0 else (r.end.x + 0.03)
			var l := w._label(digits, Vector3(x, h * 0.62, r.get_center().y), 150, Color("4a4a4a"))
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			l.outline_size = 0
			l.rotation.y = side * PI * 0.5
	if b.has("brand"):
		var bl := w.sign_label(str(b["brand"]), Vector3(r.get_center().x, h + 0.55, fz - 0.2), 60, Color("e8e2d0"))
		bl.outline_size = 10


# --- Pieces (local space: front = +z) -------------------------------------------

static func _pivot(w: World, p: Vector2, facing: String, y: float = 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = World.to3(p, y)
	n.rotation.y = float(FACING.get(facing, 0.0))
	w.add_child(n)
	return n


static func _b(w: World, n: Node3D, sz: Vector3, pos: Vector3, col: Color, rough: float = 0.8) -> MeshInstance3D:
	return w.box(sz, pos, col, rough, n)


static func _glow(w: World, n: Node3D, sz: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := w.box(sz, pos, col, 0.4, n)
	mi.material_override = w.mat(col, 0.4, col)
	return mi


static func _cyl(w: World, n: Node3D, top: float, bottom: float, h: float, pos: Vector3, col: Color, segs: int = 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = w.mat(col, 0.7)
	mi.position = pos
	n.add_child(mi)
	return mi


static func _text(w: World, n: Node3D, text: String, pos: Vector3, px: int, col: Color) -> Label3D:
	if not w._font:
		return null
	var l := w.sign_label(text, Vector3.ZERO, px, col)
	l.reparent(n, false)
	l.position = pos
	return l


static func _parasol_table(w: World, n: Node3D, d: Dictionary) -> void:
	var col := Color(str(d.get("color", "2fa84f")))
	_cyl(w, n, 0.42, 0.42, 0.04, Vector3(0, 0.72, 0), Color("f2f2ee"), 10)
	_cyl(w, n, 0.04, 0.04, 2.1, Vector3(0, 1.05, 0), Color("d8d8d0"))
	# Striped canopy: a flat cone in two colours.
	_cyl(w, n, 0.05, 1.05, 0.38, Vector3(0, 2.0, 0), col, 8)
	_cyl(w, n, 0.05, 0.6, 0.24, Vector3(0, 2.12, 0), Color("f2f2ee"), 8)
	for leg in [Vector3(0.25, 0.36, 0.25), Vector3(-0.25, 0.36, -0.25), Vector3(0.25, 0.36, -0.25), Vector3(-0.25, 0.36, 0.25)]:
		_b(w, n, Vector3(0.04, 0.72, 0.04), leg, Color("e8e8e2"))
	# Plastic chairs; one knocked over.
	var chair := Color(str(d.get("chair", "2a6ab0")))
	for k in 3:
		var ang := TAU * k / 3.0 + 0.4
		var cp := Vector3(cos(ang) * 0.75, 0, sin(ang) * 0.75)
		if k == 2:
			var c := _b(w, n, Vector3(0.42, 0.42, 0.06), cp + Vector3(0, 0.08, 0), chair, 0.5)
			c.rotation = Vector3(PI * 0.5, ang, 0)
			continue
		_b(w, n, Vector3(0.42, 0.05, 0.42), cp + Vector3(0, 0.42, 0), chair, 0.5)
		var back := _b(w, n, Vector3(0.42, 0.4, 0.05), cp + Vector3(cos(ang), 0, sin(ang)) * 0.2 + Vector3(0, 0.64, 0), chair, 0.5)
		back.rotation.y = -ang + PI * 0.5
	# Green soju bottles and a can on the table.
	for k in 3:
		_cyl(w, n, 0.03, 0.035, 0.2, Vector3(-0.12 + k * 0.1, 0.84, 0.05 * k), Color("3a8a4a") if k < 2 else Color("c8c8c0"))


static func _bus_stop(w: World, n: Node3D, d: Dictionary) -> void:
	var frame := Color("3a4a5a")
	var glass := w.mat(Color("8fb0c4"), 0.05, Color.BLACK, 0.3)
	for x in [-1.5, 1.5]:
		_b(w, n, Vector3(0.08, 2.3, 0.08), Vector3(x, 1.15, -0.5), frame, 0.4)
		_b(w, n, Vector3(0.08, 2.3, 0.08), Vector3(x, 1.15, 0.45), frame, 0.4)
	var back := _b(w, n, Vector3(3.0, 1.6, 0.04), Vector3(0, 1.2, -0.5), Color.WHITE)
	back.material_override = glass
	_b(w, n, Vector3(3.3, 0.1, 1.3), Vector3(0, 2.33, 0), Color("dfe3e6"), 0.5)
	_b(w, n, Vector3(2.0, 0.08, 0.4), Vector3(0, 0.45, -0.25), Color("8a6a4a"))
	# Route map panel and the blue stop sign with its arrival board.
	_glow(w, n, Vector3(0.9, 1.2, 0.05), Vector3(-1.0, 1.3, -0.46), Color("e8eef2"))
	_b(w, n, Vector3(0.08, 2.8, 0.08), Vector3(1.85, 1.4, 0.45), frame, 0.4)
	_b(w, n, Vector3(0.7, 0.5, 0.06), Vector3(1.85, 2.6, 0.45), Color("1f5fa8"), 0.5)
	_glow(w, n, Vector3(1.4, 0.26, 0.06), Vector3(0, 2.1, 0.46), Color("101010")).material_override = w.mat(Color("101010"), 0.4, Color("ff7a20") * 0.6)
	# Its text turns to the camera: a stop usually faces the road, away from us.
	var st := _text(w, n, str(d.get("text", "정류장")), Vector3(1.85, 3.0, 0.5), 34, Color.WHITE)
	var bd := _text(w, n, str(d.get("board", "마을02  운행 중단")), Vector3(0, 2.75, 0.5), 22, Color("ffa040"))
	for l in [st, bd]:
		if l:
			l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			for c in l.get_children():
				(c as Label3D).billboard = BaseMaterial3D.BILLBOARD_FIXED_Y


static func _subway(w: World, n: Node3D, d: Dictionary) -> void:
	var line := Color(str(d.get("line_color", "3aa040")))
	# Stairwell walls around a dark hole, open at the front.
	_b(w, n, Vector3(2.4, 0.05, 3.6), Vector3(0, 0.02, 0), Color("101012"))
	for x in [-1.2, 1.2]:
		_b(w, n, Vector3(0.2, 1.0, 3.8), Vector3(x, 0.5, 0), Color("8a8c90"))
		_b(w, n, Vector3(0.06, 0.06, 3.8), Vector3(x, 1.1, 0), Color("c8ccd0"), 0.3)
	_b(w, n, Vector3(2.6, 1.0, 0.2), Vector3(0, 0.5, -1.9), Color("8a8c90"))
	for k in 6:
		_b(w, n, Vector3(2.2, 0.06, 0.32), Vector3(0, -0.05 - k * 0.04, 1.4 - k * 0.45), Color("5a5c60"))
	# Glass canopy on two posts.
	for x in [-1.1, 1.1]:
		_b(w, n, Vector3(0.1, 2.6, 0.1), Vector3(x, 1.3, -1.6), Color("4a4e54"), 0.4)
	var roof := _b(w, n, Vector3(2.6, 0.06, 2.4), Vector3(0, 2.6, -0.6), Color.WHITE)
	roof.material_override = w.mat(Color("9ab8c8"), 0.05, Color.BLACK, 0.3)
	# Station sign: the line's coloured circle with its number, and the name.
	# A tall post with the line's coloured number and the station name,
	# turned to the camera so it reads from the quarter view.
	_b(w, n, Vector3(0.12, 3.4, 0.12), Vector3(1.45, 1.7, 1.6), Color("4a4e54"), 0.4)
	_glow(w, n, Vector3(0.5, 0.5, 0.5), Vector3(1.45, 3.6, 1.6), line)
	var num := _text(w, n, str(d.get("line", "2")), Vector3(1.45, 3.62, 1.9), 56, Color.WHITE)
	var name_l := _text(w, n, "%s  %s번 출구" % [str(d.get("name", "행복역")), str(d.get("exit", "1"))], Vector3(1.45, 4.25, 1.6), 44, Color.WHITE)
	for l in [num, name_l]:
		if l:
			l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			for c in l.get_children():
				(c as Label3D).billboard = BaseMaterial3D.BILLBOARD_FIXED_Y


static func _neon_cross(w: World, n: Node3D, s: float) -> void:
	_b(w, n, Vector3(0.06, 1.6 * s, 0.06), Vector3(0, 0.8 * s, -0.08), Color("3a3c40"), 0.4)
	var o := n.position
	w.neon.add_shape([[Vector3(0.18 * s, 1.5 * s, 0.1), o + Vector3(0, 1.75 * s, 0)],
		[Vector3(0.9 * s, 0.18 * s, 0.1), o + Vector3(0, 2.1 * s, 0)]], Color("ff2a30"), {"light": true})


## 세로 간판 on its own post by the pavement: {"text", "color", "neon"}.
static func _neon_sign(w: World, p: Vector2, d: Dictionary) -> void:
	var text := str(d.get("text", "모텔"))
	var h := text.length() * 0.62 + 0.3
	var y := float(d.get("lift", 1.3)) + h * 0.5
	w.box(Vector3(0.1, y + h * 0.5, 0.1), World.to3(p + Vector2(0, -0.14), (y + h * 0.5) * 0.5), Color("3a3c40"), 0.4)
	w.box(Vector3(0.5, 0.12, 0.4), World.to3(p + Vector2(0, -0.1), 0.06), Color("4a4c50"))
	w.neon.add(text, World.to3(p, y), Vector2(0.74, h), Color(str(d.get("color", "ff2a50"))),
		{"mode": str(d.get("neon", "steady")), "vertical": true, "px": 54, "light": bool(d.get("light", true))})


## 에어간판: the inflated, lit tube shops stand outside: {"text", "color", "neon"}.
static func _air_sign(w: World, p: Vector2, d: Dictionary) -> void:
	var text := str(d.get("text", "영업중"))
	w.box(Vector3(0.7, 0.2, 0.7), World.to3(p, 0.1), Color("2a2a2e"), 0.5)
	w.neon.add_air(text, World.to3(p, 0.1), text.length() * 0.5 + 0.6, Color(str(d.get("color", "ff8a2a"))),
		{"mode": str(d.get("neon", "steady")), "px": 44, "light": bool(d.get("light", true))})


static func _shelter_sign(w: World, n: Node3D, d: Dictionary) -> void:
	# 민방위 대피소: yellow-green board, a white running figure into a doorway.
	_b(w, n, Vector3(1.3, 0.7, 0.05), Vector3(0, 0, 0), Color("1f8a3a"), 0.5)
	_b(w, n, Vector3(0.36, 0.5, 0.02), Vector3(-0.38, 0, 0.035), Color("f2d43a"), 0.5)
	_b(w, n, Vector3(0.12, 0.3, 0.02), Vector3(-0.4, -0.05, 0.05), Color("1f8a3a"))
	_text(w, n, str(d.get("text", "대피소")), Vector3(0.18, 0.1, 0.05), 30, Color.WHITE)
	var en := _text(w, n, "SHELTER", Vector3(0.18, -0.17, 0.05), 16, Color("f2f2c8"))
	if en:
		en.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED


static func _delivery_bike(w: World, n: Node3D) -> void:
	# Fallen-over-looking delivery scooter with its insulated box.
	_b(w, n, Vector3(0.36, 0.42, 1.2), Vector3(0, 0.45, 0), Color("c8c8c4"), 0.4)
	_b(w, n, Vector3(0.3, 0.6, 0.3), Vector3(0, 0.75, 0.5), Color("c8c8c4"), 0.4)
	_b(w, n, Vector3(0.6, 0.06, 0.06), Vector3(0, 1.08, 0.55), Color("2a2a2c"))
	for z in [-0.5, 0.55]:
		var wh := _cyl(w, n, 0.22, 0.22, 0.12, Vector3(0, 0.22, z), Color("141416"), 10)
		wh.rotation.z = PI * 0.5
	_b(w, n, Vector3(0.52, 0.48, 0.5), Vector3(0, 0.95, -0.38), Color("e8402a"), 0.5)
	_text(w, n, "배달", Vector3(0, 0.98, -0.12), 22, Color.WHITE)


static func _clothes_bin(w: World, n: Node3D) -> void:
	_b(w, n, Vector3(0.95, 1.5, 0.75), Vector3(0, 0.75, 0), Color("3a8a4a"), 0.5)
	_b(w, n, Vector3(0.97, 0.3, 0.77), Vector3(0, 1.25, 0), Color("f2c42a"), 0.5)
	_b(w, n, Vector3(0.5, 0.12, 0.05), Vector3(0, 1.0, 0.38), Color("1a1a1a"))
	_text(w, n, "의류수거함", Vector3(0, 0.6, 0.39), 20, Color.WHITE)
	# Bags of clothes spilling out.
	for k in 2:
		var s := _cyl(w, n, 0.2, 0.25, 0.3, Vector3(0.6 - k * 1.1, 0.15, 0.5), Color("e8e0d0") if k == 0 else Color("2a2a30"), 6)
		s.rotation.z = 0.3


static func _recycling(w: World, n: Node3D) -> void:
	var bins := [["캔·고철", "c83a2a"], ["플라스틱", "2a6ab0"], ["종이", "3a8a4a"], ["유리병", "e0a020"]]
	for k in bins.size():
		var x := -1.25 + k * 0.83
		var col := Color(str(bins[k][1]))
		_b(w, n, Vector3(0.72, 0.95, 0.7), Vector3(x, 0.48, 0), col, 0.5)
		_b(w, n, Vector3(0.76, 0.08, 0.74), Vector3(x, 0.98, 0), col.darkened(0.25), 0.5)
		_text(w, n, str(bins[k][0]), Vector3(x, 0.62, 0.36), 16, Color.WHITE)
	_b(w, n, Vector3(3.4, 0.05, 0.9), Vector3(0, 2.0, 0), Color("6a7076"), 0.4)
	for x in [-1.65, 1.65]:
		_b(w, n, Vector3(0.06, 2.0, 0.06), Vector3(x, 1.0, -0.4), Color("6a7076"), 0.4)


static func _pojangmacha(w: World, n: Node3D, text: String) -> void:
	# Orange tarp tent (주황 천막), a counter, plastic stools, a red lamp.
	var tarp := Color("e0602a")
	for x in [-1.5, 1.5]:
		for z in [-1.2, 1.2]:
			_b(w, n, Vector3(0.06, 2.1, 0.06), Vector3(x, 1.05, z), Color("8a8c90"), 0.4)
	_b(w, n, Vector3(3.2, 0.06, 2.6), Vector3(0, 2.15, 0), tarp, 0.7)
	_b(w, n, Vector3(3.2, 0.06, 1.4), Vector3(0, 2.35, -0.55), tarp.darkened(0.08), 0.7).rotation.x = -0.3
	_b(w, n, Vector3(3.2, 1.2, 0.04), Vector3(0, 1.5, -1.25), tarp.lightened(0.05), 0.7)
	_b(w, n, Vector3(0.04, 1.0, 2.5), Vector3(-1.55, 1.6, 0), tarp, 0.7)
	_b(w, n, Vector3(2.0, 0.8, 0.6), Vector3(0, 0.4, -0.7), Color("8a7a66"))
	_b(w, n, Vector3(1.0, 0.06, 0.6), Vector3(0.4, 0.66, 0.4), Color("c8c0b0"))
	for k in 4:
		_cyl(w, n, 0.16, 0.18, 0.42, Vector3(-1.0 + k * 0.65, 0.21, 0.9 + (k % 2) * 0.2), Color("c8281e") if k % 2 == 0 else Color("2a6ab0"), 8)
	_glow(w, n, Vector3(0.22, 0.26, 0.22), Vector3(0.3, 1.9, -0.2), Color("ff5a3a"))
	var sign_l := _text(w, n, text, Vector3(0, 2.9, 0.6), 44, Color("ffe8c0"))
	if sign_l:
		sign_l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		for c in sign_l.get_children():
			(c as Label3D).billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_b(w, n, Vector3(3.2, 0.36, 0.04), Vector3(0, 1.55, 1.3), tarp.darkened(0.15), 0.7)


static func _banner(w: World, n: Node3D, d: Dictionary) -> void:
	var length := float(d.get("length", 4.0))
	for x in [-length * 0.5, length * 0.5]:
		_b(w, n, Vector3(0.08, 2.6, 0.08), Vector3(x, 1.3, 0), Color("8a8c90"), 0.4)
	var col := Color(str(d.get("color", "f2f2ea")))
	_b(w, n, Vector3(length - 0.1, 0.6, 0.03), Vector3(0, 2.2, 0), col, 0.9)
	var l := _text(w, n, str(d.get("text", "")), Vector3(0, 2.2, 0.03), int(d.get("px", 30)), Color(str(d.get("text_color", "c8281e"))))
	if l:
		l.outline_size = 0
		l.width = (length - 0.3) * 100.0


static func _window_banner(w: World, n: Node3D, d: Dictionary) -> void:
	# A bedsheet hung out of a window with a plea painted on it.
	var sheet := _b(w, n, Vector3(1.3, 1.5, 0.03), Vector3(0, -0.75, 0.06), Color("ecebe4"), 0.95)
	sheet.rotation.z = float(d.get("tilt", 0.04))
	var l := _text(w, n, str(d.get("text", "살려주세요")), Vector3(0, -0.75, 0.09), int(d.get("px", 34)), Color("b01818"))
	if l:
		l.outline_size = 0
		l.rotation.z = sheet.rotation.z


static func _roof_sos(w: World, n: Node3D, d: Dictionary) -> void:
	# Letters painted on a roof, for helicopters that never came.
	var l := _text(w, n, str(d.get("text", "SOS")), Vector3(0, 0.04, 0), int(d.get("px", 260)), Color(str(d.get("color", "e8e4d8"))))
	if l:
		l.rotation.x = -PI * 0.5
		l.outline_size = 0
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		for c in l.get_children():
			c.queue_free()


static func _jangdok(w: World, n: Node3D) -> void:
	# 장독대: brown glazed pots with lids, big at the back.
	var spots := [[-0.5, -0.3, 0.32], [0.1, -0.35, 0.36], [0.6, -0.25, 0.3], [-0.3, 0.3, 0.24], [0.3, 0.32, 0.22]]
	for s in spots:
		var r := float(s[2])
		var pot := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.2
		sm.radial_segments = 10
		sm.rings = 5
		pot.mesh = sm
		pot.material_override = w.mat(Color("4a2a1a"), 0.25)
		pot.position = Vector3(float(s[0]), r * 1.05, float(s[1]))
		n.add_child(pot)
		_cyl(w, n, r * 0.55, r * 0.7, 0.08, Vector3(float(s[0]), r * 2.2, float(s[1])), Color("3a2014"), 10)
	_b(w, n, Vector3(1.6, 0.12, 1.2), Vector3(0, 0.06, 0), Color("9a948a"))
