class_name WorldDecor
extends RefCounted
## Looks for the non-city regions (평택 고속도로 휴게소, 대전 지하철역,
## 부산항 부두): themed ground, flat markings, big set pieces (크레인, 피난선,
## 표지판), and the vehicles and containers that block the way.
##
## Everything here is visual; [World] adds the colliders. Map pieces come
## from a map's "theme", "decor" and "blocks" lists (metres, plane rects).

var w: World


func _init(p_world: World) -> void:
	w = p_world


# --- Ground ------------------------------------------------------------------

## Base ground for [param theme] ("highway", "subway", "port").
func ground(theme: String) -> void:
	var s := w.size
	match theme:
		"highway":
			# Fields around the road.
			w.box(Vector3(s.x + 60, 0.2, s.y + 60), Vector3(s.x * 0.5, -0.1, s.y * 0.5), Color("56603f"))
		"subway":
			w.box(Vector3(s.x + 60, 0.2, s.y + 60), Vector3(s.x * 0.5, -0.1, s.y * 0.5), Color("3a3c40"))
		"port":
			w.box(Vector3(s.x + 60, 0.2, s.y + 60), Vector3(s.x * 0.5, -0.1, s.y * 0.5), Color("7a7c78"))
		_:
			w.box(Vector3(s.x + 60, 0.2, s.y + 60), Vector3(s.x * 0.5, -0.1, s.y * 0.5), Color("55585b"))


## One "decor" entry: {"kind", "rect" or "pos", ...}.
func build(d: Dictionary) -> void:
	var kind := str(d.get("kind", ""))
	var r := Rect2()
	if d.has("rect"):
		var a: Array = d["rect"]
		r = Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
	var p := Vector2.ZERO
	if d.has("pos"):
		var b: Array = d["pos"]
		p = Vector2(float(b[0]), float(b[1]))
	match kind:
		"asphalt":
			w.box(Vector3(r.size.x, 0.04, r.size.y), w.to3(r.get_center(), 0.01), Color(str(d.get("color", "2f3134"))), 0.6)
			for off in d.get("lanes", []):
				_dashes(r, float(off), Color(str(d.get("line", "d8d8cc"))), bool(d.get("solid", false)))
			for off in d.get("edges", []):
				_dashes(r, float(off), Color("e0c040"), true)
		"concrete":
			w.box(Vector3(r.size.x, 0.05, r.size.y), w.to3(r.get_center(), 0.015), Color(str(d.get("color", "8e8f8a"))))
			var step := 6.0
			var x := r.position.x + step
			while x < r.end.x:
				w.box(Vector3(0.05, 0.06, r.size.y), Vector3(x, 0.02, r.get_center().y), Color(0, 0, 0, 1).lightened(0.25))
				x += step
		"parking":
			w.box(Vector3(r.size.x, 0.04, r.size.y), w.to3(r.get_center(), 0.01), Color("35373a"), 0.6)
			var x2 := r.position.x
			while x2 <= r.end.x + 0.01:
				w.box(Vector3(0.1, 0.05, r.size.y * 0.42), Vector3(x2, 0.02, r.position.y + r.size.y * 0.21), Color("e8e8e0"))
				w.box(Vector3(0.1, 0.05, r.size.y * 0.42), Vector3(x2, 0.02, r.end.y - r.size.y * 0.21), Color("e8e8e0"))
				x2 += 2.5
		"tiles":
			var base := Color(str(d.get("color", "b8b4a8")))
			w.box(Vector3(r.size.x, 0.05, r.size.y), w.to3(r.get_center(), 0.015), base)
			var i := 0
			var tx := r.position.x
			while tx < r.end.x - 0.01:
				var tz := r.position.y
				var j := 0
				while tz < r.end.y - 0.01:
					if (i + j) % 2 == 0:
						w.box(Vector3(1.0, 0.02, 1.0), w.to3(Vector2(tx + 0.5, tz + 0.5), 0.05), base.darkened(0.08))
					tz += 1.0
					j += 1
				tx += 1.0
				i += 1
		"rails":
			# Track bed below the platform, two rails on sleepers.
			w.box(Vector3(r.size.x, 0.06, r.size.y), w.to3(r.get_center(), -0.02), Color("2a2724"))
			var sx := r.position.x + 0.4
			while sx < r.end.x:
				w.box(Vector3(0.25, 0.06, r.size.y * 0.7), Vector3(sx, 0.02, r.get_center().y), Color("4a4038"))
				sx += 0.9
			for k in [-0.18, 0.18]:
				w.box(Vector3(r.size.x, 0.1, 0.1), Vector3(r.get_center().x, 0.08, r.get_center().y + k * r.size.y), Color("9a9ca0"), 0.3)
		"safety_line":
			w.box(Vector3(r.size.x, 0.06, r.size.y), w.to3(r.get_center(), 0.03), Color("f2c42a"), 0.6)
		"water":
			var m := w.mat(Color("244e66"), 0.08, Color.BLACK, 0.25)
			var sea := w.box(Vector3(r.size.x + 80, 0.04, r.size.y + 30), w.to3(r.get_center() + Vector2(0, 15), 0.02), Color.WHITE)
			sea.material_override = m
			for k in 14:
				var wp := Vector2(r.position.x + w._deco_rng.randf() * r.size.x, r.position.y + 1.0 + w._deco_rng.randf() * (r.size.y - 1.0))
				w.box(Vector3(1.6, 0.02, 0.08), w.to3(wp, 0.05), Color("4a7a92"))
			# Quay edge.
			w.box(Vector3(r.size.x, 0.5, 0.5), w.to3(Vector2(r.get_center().x, r.position.y), -0.1), Color("6a6c68"))
			var bx := r.position.x + 3.0
			while bx < r.end.x:
				w.box(Vector3(0.35, 0.45, 0.35), w.to3(Vector2(bx, r.position.y - 0.5), 0.22), Color("2a2a2c"), 0.4)
				bx += 7.0
		"crane":
			_crane(p, float(d.get("height", 11.0)), Color(str(d.get("color", "d8a02a"))))
		"ship":
			_ship(r, str(d.get("name", "")))
		"gantry_sign":
			_gantry_sign(r, str(d.get("text", "")))
		"escalator":
			w.box(Vector3(r.size.x, 1.0, r.size.y), w.to3(r.get_center(), 0.5), Color("5a5e64"), 0.4)
			var steps := int(r.size.x / 0.5)
			for k in steps:
				w.box(Vector3(0.08, 0.04, r.size.y * 0.8), Vector3(r.position.x + 0.25 + k * 0.5, 1.02, r.get_center().y), Color("8a8e94"))
			if w._font:
				w._label(str(d.get("text", "")), w.to3(r.get_center(), 1.6), 44, Color("e8e8e0"))
		"sign":
			if w._font:
				var l := w._label(str(d.get("text", "")), w.to3(p, float(d.get("y", 3.2))), int(d.get("px", 64)), Color(str(d.get("color", "f0e6c8"))))
				l.billboard = BaseMaterial3D.BILLBOARD_ENABLED


func _dashes(r: Rect2, off: float, col: Color, solid: bool) -> void:
	if r.size.x >= r.size.y:
		var z := r.position.y + off
		if solid:
			w.box(Vector3(r.size.x, 0.05, 0.12), Vector3(r.get_center().x, 0.03, z), col)
			return
		var x := r.position.x
		while x < r.end.x:
			w.box(Vector3(2.0, 0.05, 0.12), Vector3(x + 1.0, 0.03, z), col)
			x += 4.5
	else:
		var x2 := r.position.x + off
		if solid:
			w.box(Vector3(0.12, 0.05, r.size.y), Vector3(x2, 0.03, r.get_center().y), col)
			return
		var z2 := r.position.y
		while z2 < r.end.y:
			w.box(Vector3(0.12, 0.05, 2.0), Vector3(x2, 0.03, z2 + 1.0), col)
			z2 += 4.5


# --- Blocks (they have colliders; these are their looks) -----------------------

## Looks for a "blocks" entry of [param kind] over [param r] ([param h] tall).
func block(kind: String, r: Rect2, h: float) -> void:
	match kind:
		"guardrail":
			var along_x := r.size.x >= r.size.y
			w.box(Vector3(r.size.x, 0.32, r.size.y), w.to3(r.get_center(), 0.62), Color("b8bcc0"), 0.3)
			var n := int((r.size.x if along_x else r.size.y) / 2.0)
			for k in n + 1:
				var t := float(k) / maxf(n, 1)
				var pp := Vector2(lerpf(r.position.x, r.end.x, t), r.get_center().y) if along_x else Vector2(r.get_center().x, lerpf(r.position.y, r.end.y, t))
				w.box(Vector3(0.12, 0.8, 0.12), w.to3(pp, 0.4), Color("7a7e82"), 0.4)
		"jersey":
			w.box(Vector3(r.size.x, h, r.size.y), w.to3(r.get_center(), h * 0.5), Color("b4b2aa"))
			w.box(Vector3(r.size.x + 0.2, 0.25, r.size.y + 0.25), w.to3(r.get_center(), 0.12), Color("a2a098"))
		"pillar":
			w.box(Vector3(r.size.x, h, r.size.y), w.to3(r.get_center(), h * 0.5), Color("c8c4b8"))
			w.box(Vector3(r.size.x + 0.08, 1.2, r.size.y + 0.08), w.to3(r.get_center(), 0.6), Color("4a6a9a"))
			if w._font and r.size.x >= 0.9:
				var l := w._label("대전", w.to3(r.get_center() + Vector2(0, r.size.y * 0.5 + 0.02), 2.0), 28, Color.WHITE)
				l.visible = w._deco_rng.randf() < 0.3
		"fence":
			w.box(Vector3(r.size.x, h, r.size.y), w.to3(r.get_center(), h * 0.5), Color("6a7076"), 0.5)
		"water", "invisible":
			pass
		_:
			w.box(Vector3(r.size.x, h, r.size.y), w.to3(r.get_center(), h * 0.5), Color("6a6f75"))


# --- Buildings (vehicles, containers, trains) -------------------------------

## True when [param kind] is drawn here instead of as a city building.
static func draws(kind: String) -> bool:
	return kind in ["truck", "container", "train"]


## Looks for a building entry [param b] of a kind [method draws] accepts.
func building(kind: String, r: Rect2, h: float, b: Dictionary) -> void:
	var base := Color(str(b.get("color", "8a8a90")))
	var along_x := r.size.x >= r.size.y
	match kind:
		"truck":
			# Cab at one end, a tall box behind it.
			var cab_len := minf(2.0, (r.size.x if along_x else r.size.y) * 0.3)
			var cab_at := 1.0 if str(b.get("facing", "east")) in ["east", "south"] else -1.0
			var c := r.get_center()
			var axis := Vector2.RIGHT if along_x else Vector2.DOWN
			var length := r.size.x if along_x else r.size.y
			var width := r.size.y if along_x else r.size.x
			var cab_c := c + axis * cab_at * (length * 0.5 - cab_len * 0.5)
			var box_c := c - axis * cab_at * (cab_len * 0.5 + 0.1)
			var box_len := length - cab_len - 0.2
			w.box(Vector3(cab_len if along_x else width, h * 0.62, width if along_x else cab_len), w.to3(cab_c, h * 0.31 + 0.35), Color(str(b.get("cab", "d8d8d0"))), 0.5)
			w.box(Vector3(0.06 if along_x else width * 0.8, h * 0.25, width * 0.8 if along_x else 0.06), w.to3(cab_c + axis * cab_at * cab_len * 0.5, h * 0.45 + 0.35), Color("27313c"), 0.1)
			w.box(Vector3(box_len if along_x else width, h, width if along_x else box_len), w.to3(box_c, h * 0.5 + 0.35), base, 0.7)
			for k in [-0.38, 0.0, 0.38]:
				for sd in [-0.5, 0.5]:
					var wp: Vector2 = c + axis * length * k + (Vector2.DOWN if along_x else Vector2.RIGHT) * width * sd
					w.box(Vector3(0.7, 0.7, 0.3) if along_x else Vector3(0.3, 0.7, 0.7), w.to3(wp, 0.35), Color("151515"))
			if w._font and b.has("text"):
				var l := w._label(str(b["text"]), w.to3(box_c + (Vector2.DOWN if along_x else Vector2.RIGHT) * (width * 0.5 + 0.03), h * 0.6 + 0.35), 48, Color("f2f2f2"))
				if not along_x:
					l.rotation.y = PI / 2
		"container":
			# Stacked shipping containers, ribbed, each its own colour.
			var tiers := maxi(int(b.get("tiers", 2)), 1)
			var cols: Array = b.get("colors", [str(b.get("color", "b04a30"))])
			var th := 1.3
			for t in tiers:
				var col := Color(str(cols[t % cols.size()]))
				var shrink := 0.0 if t == 0 else 0.1 * t
				w.box(Vector3(r.size.x - shrink, th - 0.04, r.size.y - shrink), w.to3(r.get_center(), t * th + th * 0.5), col, 0.6)
				if along_x:
					var x := r.position.x + 0.3
					while x < r.end.x - 0.2:
						w.box(Vector3(0.08, th - 0.2, r.size.y + 0.04), Vector3(x, t * th + th * 0.5, r.get_center().y), col.darkened(0.2))
						x += 0.6
				else:
					var z := r.position.y + 0.3
					while z < r.end.y - 0.2:
						w.box(Vector3(r.size.x + 0.04, th - 0.2, 0.08), Vector3(r.get_center().x, t * th + th * 0.5, z), col.darkened(0.2))
						z += 0.6
			if w._font and b.has("text"):
				w._label(str(b["text"]), w.to3(Vector2(r.get_center().x, r.end.y + 0.06), th * 0.55), 40, Color(1, 1, 1, 0.85))
		"train":
			# A stopped subway car: silver body, blue stripe, windows and doors.
			w.box(Vector3(r.size.x, h, r.size.y), w.to3(r.get_center(), h * 0.5 + 0.1), Color("c8ccd0"), 0.35)
			w.box(Vector3(r.size.x + 0.02, 0.25, r.size.y + 0.02), w.to3(r.get_center(), h * 0.42), Color(str(b.get("stripe", "2a6ab0"))), 0.4)
			w.box(Vector3(r.size.x - 0.2, 0.08, r.size.y - 0.2), w.to3(r.get_center(), h + 0.14), Color("9a9ea2"))
			var x3 := r.position.x + 1.0
			while x3 < r.end.x - 0.8:
				for sd in [-1.0, 1.0]:
					var zz: float = r.get_center().y + sd * (r.size.y * 0.5 + 0.02)
					w.box(Vector3(1.1, 0.7, 0.04), Vector3(x3 + 0.6, h * 0.72, zz), Color("2a3440"), 0.1)
				x3 += 2.2
			for k in 3:
				var dx := r.position.x + r.size.x * (0.2 + k * 0.3)
				for sd in [-1.0, 1.0]:
					w.box(Vector3(1.0, h * 0.85, 0.05), Vector3(dx, h * 0.45, r.get_center().y + sd * (r.size.y * 0.5 + 0.03)), Color("8a9096"), 0.3)


# --- Interiors of the new enterable buildings --------------------------------

## Furniture for shelters of kind garage, warehouse or office.
func interior(sh: Shelter) -> void:
	var r := sh.rect
	var o := r.position
	match sh.kind:
		"garage":
			# A car up on a lift, tyres and a tool wall.
			var cp := Vector2(o.x + r.size.x * 0.55, o.y + r.size.y * 0.55)
			w.box(Vector3(3.6, 0.9, 1.7), w.to3(cp, 1.0), Color("3a6a9a"), 0.4)
			w.box(Vector3(2.0, 0.6, 1.5), w.to3(cp, 1.7), Color("27313c"), 0.2)
			for dx in [-1.6, 1.6]:
				w.box(Vector3(0.2, 0.55, 2.0), w.to3(cp + Vector2(dx, 0), 0.28), Color("e0b020"))
			for k in 4:
				w.box(Vector3(0.7, 0.25, 0.7), w.to3(Vector2(o.x + 1.2, o.y + 1.2 + k * 0.0), 0.15 + k * 0.26), Color("151515"))
			w.box(Vector3(3.0, 1.6, 0.2), w.to3(Vector2(o.x + r.size.x - 2.2, o.y + 0.7), 0.9), Color("8a3a2a"))
		"warehouse":
			for k in 3:
				var sp := Vector2(o.x + 2.0 + k * 3.2, o.y + r.size.y * 0.45)
				w.box(Vector3(0.6, 2.0, 3.6), w.to3(sp, 1.0), Color("2a5a9a"), 0.5)
				for lvl in 3:
					w.box(Vector3(0.9, 0.5, 0.9), w.to3(sp + Vector2(0, -1.0 + lvl * 0.0), 0.4 + lvl * 0.6), Color("a07a4a"))
					w.box(Vector3(0.9, 0.5, 0.9), w.to3(sp + Vector2(0, 1.0), 0.4 + lvl * 0.6), Color("8a6a40"))
			w.box(Vector3(1.2, 0.15, 1.2), w.to3(Vector2(o.x + r.size.x - 1.6, o.y + r.size.y - 1.4), 0.1), Color("b0884a"))
		"office":
			for k in 3:
				var dp := Vector2(o.x + 2.0 + k * 3.0, o.y + 2.2)
				w.box(Vector3(1.6, 0.75, 0.8), w.to3(dp, 0.38), Color("8a7a66"))
				w.box(Vector3(0.6, 0.45, 0.05), w.to3(dp + Vector2(0, -0.2), 1.0), Color("1e2228"), 0.2)
			w.box(Vector3(r.size.x * 0.6, 1.1, 0.5), w.to3(Vector2(r.get_center().x, o.y + r.size.y - 1.4), 0.55), Color("5a6a7a"))


# --- Set pieces ----------------------------------------------------------------

func _crane(p: Vector2, h: float, col: Color) -> void:
	# Container gantry crane: four legs straddling a lane, a beam and a boom over the sea.
	for dx in [-2.5, 2.5]:
		for dz in [-1.8, 1.8]:
			w.box(Vector3(0.35, h, 0.35), w.to3(p + Vector2(dx, dz), h * 0.5), col, 0.5)
	w.box(Vector3(5.6, 0.6, 0.5), w.to3(p + Vector2(0, -1.8), h * 0.55), col, 0.5)
	w.box(Vector3(5.6, 0.6, 0.5), w.to3(p + Vector2(0, 1.8), h * 0.55), col, 0.5)
	w.box(Vector3(1.0, 0.7, 16.0), w.to3(p + Vector2(0, 4.0), h), col, 0.5)
	w.box(Vector3(2.2, 1.6, 2.2), w.to3(p + Vector2(0, -0.5), h + 0.9), Color("e8e8e0"), 0.5)
	w.box(Vector3(1.4, 0.8, 1.0), w.to3(p + Vector2(0, 6.0), h - 0.75), Color("3a3c40"), 0.4)


func _ship(r: Rect2, name: String) -> void:
	# The evacuation ship at the quay (out of reach, in the water).
	var c := r.get_center()
	w.box(Vector3(r.size.x, 3.0, r.size.y), w.to3(c, 0.6), Color("1e2a3a"), 0.5)
	w.box(Vector3(r.size.x - 0.4, 0.6, r.size.y + 0.04), w.to3(c, 1.7), Color("c83a2a"), 0.5)
	w.box(Vector3(r.size.x * 0.3, 3.4, r.size.y * 0.7), w.to3(c + Vector2(r.size.x * 0.25, 0), 3.8), Color("e8e8e0"), 0.5)
	for k in 4:
		w.box(Vector3(0.6, 0.4, 0.05), Vector3(c.x + r.size.x * 0.15 + k * 0.9, 4.4, c.y - r.size.y * 0.35 - 0.02), Color("2a3440"))
	w.box(Vector3(0.8, 2.2, 0.8), w.to3(c + Vector2(r.size.x * 0.28, 0), 6.5), Color("c83a2a"), 0.5)
	if w._font and name != "":
		w._label(name, Vector3(c.x - r.size.x * 0.15, 1.9, c.y - r.size.y * 0.5 - 0.05), 90, Color("f2f2f2"))


func _gantry_sign(r: Rect2, text: String) -> void:
	# Green highway direction sign on a gantry over the road.
	var along_x := r.size.x >= r.size.y
	var a := Vector2(r.get_center().x, r.position.y) if not along_x else Vector2(r.position.x, r.get_center().y)
	var b := Vector2(r.get_center().x, r.end.y) if not along_x else Vector2(r.end.x, r.get_center().y)
	for e in [a, b]:
		w.box(Vector3(0.25, 5.5, 0.25), w.to3(e, 2.75), Color("8a8e92"), 0.4)
	w.box(Vector3(0.3 if not along_x else r.size.x, 0.25, r.size.y if not along_x else 0.3), w.to3(r.get_center(), 5.4), Color("8a8e92"), 0.4)
	var sz := Vector3(0.15, 1.6, minf(r.size.y * 0.6, 8.0)) if not along_x else Vector3(minf(r.size.x * 0.6, 8.0), 1.6, 0.15)
	w.box(sz, w.to3(r.get_center(), 4.5), Color("1e6a3a"), 0.5)
	if w._font:
		var l := w._label(text, w.to3(r.get_center() + (Vector2(0.1, 0) if not along_x else Vector2(0, 0.1)), 4.5), 64, Color.WHITE)
		if not along_x:
			l.rotation.y = PI / 2


## Ceiling light bar for the subway (instead of a street lamp).
func ceiling_light(p: Vector2) -> void:
	w.box(Vector3(2.4, 0.12, 0.3), w.to3(p, 4.2), Color("e8f0ff")).material_override = \
		w.mat(Color("e8f0ff"), 0.4, Color("c8d8ff"))
	w.box(Vector3(0.05, 1.0, 0.05), w.to3(p, 4.8), Color("3a3c40"))
