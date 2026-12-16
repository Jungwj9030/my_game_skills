class_name WeaponModels
extends RefCounted
## Low-poly models of every weapon, so each one reads at a glance in a
## survivor's hand: a bat's thick barrel, nails sticking out of the nail bat,
## the long bamboo spear, the crowbar's claw, the red fire axe, the sledge's
## block head, the chainsaw's bar, and the guns' different barrels, stocks
## and magazines.
##
## Each model is one vertex-coloured mesh (one draw call), cached for the
## session. Frame: the grip is at the origin, the weapon runs along -Y (the
## way the forearm points); heads, claws and blades stick out along X so
## they show from the quarter-view camera. For guns -Y is the
## muzzle, +Y the stock and -Z is down while aiming.
## Usage: `mi.mesh = WeaponModels.mesh("axe")` with `World.actor_vc_mat()`.

static var _cache: Dictionary = {}

const WOOD := Color("b08a5a")
const WOOD_DARK := Color("6b4a2e")
const STEEL := Color("9aa3ad")
const DARK := Color("2a2b2e")
const BLACK := Color("161618")
const TAPE := Color("3a3d42")


## The mesh for weapon [param id] (falls back to a plain stick).
static func mesh(id: String) -> ArrayMesh:
	if _cache.has(id):
		return _cache[id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match id:
		"bat":
			_bat(st, WOOD)
		"nail_bat":
			_bat(st, Color("9a7448"))
			for k in 9:
				var y := -0.5 - (k % 3) * 0.1
				var a := k * 2.1
				var d := Vector3(cos(a), 0.0, sin(a))
				_box(st, Vector3(0, y, 0) + d * 0.08, Vector3(0.024, 0.024, 0.024) + d.abs() * 0.1, STEEL)
		"spear":
			_cyl(st, Vector3(0, -0.55, 0), 0.03, 0.03, 1.6, Color("b9a060"))
			for k in 4:
				_cyl(st, Vector3(0, 0.05 - k * 0.38, 0), 0.036, 0.036, 0.03, Color("8a7a40"))
			_cyl(st, Vector3(0, -1.47, 0), 0.03, 0.0, 0.26, Color("d8c890"))
		"crowbar":
			_cyl(st, Vector3(0, -0.33, 0), 0.026, 0.026, 0.78, Color("8a3030"), 6)
			_box(st, Vector3(0.05, -0.74, 0), Vector3(0.14, 0.05, 0.035), Color("8a3030"))
			_box(st, Vector3(0.13, -0.72, 0), Vector3(0.04, 0.04, 0.05), STEEL)
			_box(st, Vector3(-0.03, 0.08, 0), Vector3(0.08, 0.05, 0.03), Color("8a3030"))
		"pipe":
			_cyl(st, Vector3(0, -0.36, 0), 0.032, 0.032, 0.86, STEEL, 8)
			_cyl(st, Vector3(0, -0.78, 0), 0.05, 0.05, 0.09, Color("7a828a"), 8)
			_cyl(st, Vector3(0, 0.0, 0), 0.04, 0.04, 0.16, TAPE, 8)
		"axe":
			_cyl(st, Vector3(0, -0.35, 0), 0.028, 0.032, 0.9, Color("e0c040"), 6)
			_box(st, Vector3(0.1, -0.74, 0), Vector3(0.2, 0.12, 0.04), Color("d0402a"))
			_box(st, Vector3(0.23, -0.74, 0), Vector3(0.06, 0.22, 0.025), Color("dcdcdc"))
			_box(st, Vector3(-0.12, -0.74, 0), Vector3(0.2, 0.05, 0.03), Color("d0402a"))
		"sledge":
			_cyl(st, Vector3(0, -0.4, 0), 0.026, 0.03, 1.0, WOOD, 6)
			_box(st, Vector3(0, -0.92, 0), Vector3(0.32, 0.14, 0.12), Color("5a5e66"))
			_box(st, Vector3(0.17, -0.92, 0), Vector3(0.03, 0.15, 0.13), Color("7a7e86"))
			_box(st, Vector3(-0.17, -0.92, 0), Vector3(0.03, 0.15, 0.13), Color("7a7e86"))
		"chainsaw":
			_box(st, Vector3(0.03, -0.05, 0), Vector3(0.22, 0.3, 0.16), Color("e07a20"))
			_box(st, Vector3(0.15, 0.08, 0), Vector3(0.04, 0.14, 0.05), BLACK)
			_box(st, Vector3(0.0, -0.5, 0), Vector3(0.11, 0.62, 0.03), Color("b8bcc2"))
			for k in 8:
				_box(st, Vector3(0.065, -0.24 - k * 0.075, 0), Vector3(0.025, 0.03, 0.034), DARK)
				_box(st, Vector3(-0.065, -0.24 - k * 0.075, 0), Vector3(0.025, 0.03, 0.034), DARK)
		"pistol":
			_box(st, Vector3(0, -0.12, 0.0), Vector3(0.04, 0.22, 0.06), BLACK)
			_box(st, Vector3(0, -0.02, -0.07), Vector3(0.035, 0.06, 0.12), DARK)
		"pipe_gun":
			_cyl(st, Vector3(0, -0.28, 0.0), 0.03, 0.03, 0.56, Color("8a8f96"), 8)
			_box(st, Vector3(0, 0.1, -0.02), Vector3(0.04, 0.26, 0.07), WOOD_DARK)
			for k in 3:
				_cyl(st, Vector3(0, -0.08 - k * 0.16, 0.0), 0.037, 0.037, 0.05, Color("c0a040"), 8)
		"crossbow":
			_box(st, Vector3(0, -0.12, 0.0), Vector3(0.05, 0.5, 0.06), WOOD_DARK)
			_box(st, Vector3(0, -0.34, 0.02), Vector3(0.62, 0.04, 0.04), DARK)
			_box(st, Vector3(0, -0.2, 0.02), Vector3(0.58, 0.01, 0.01), Color("e8e0c8"))
			_box(st, Vector3(0, -0.3, 0.05), Vector3(0.015, 0.36, 0.015), Color("c8c0a0"))
			_box(st, Vector3(0, 0.16, -0.02), Vector3(0.05, 0.12, 0.1), WOOD_DARK)
		"shotgun":
			_cyl(st, Vector3(0, -0.34, 0.02), 0.022, 0.022, 0.62, BLACK, 8)
			_box(st, Vector3(0, -0.3, -0.03), Vector3(0.05, 0.14, 0.05), WOOD)
			_box(st, Vector3(0, 0.02, -0.01), Vector3(0.05, 0.18, 0.07), DARK)
			_box(st, Vector3(0, 0.22, -0.04), Vector3(0.05, 0.26, 0.09), WOOD)
		"smg":
			_box(st, Vector3(0, -0.1, 0.0), Vector3(0.05, 0.32, 0.08), BLACK)
			_cyl(st, Vector3(0, -0.32, 0.01), 0.014, 0.014, 0.14, DARK, 6)
			_box(st, Vector3(0, -0.12, -0.11), Vector3(0.035, 0.05, 0.16), DARK)
			_box(st, Vector3(0, 0.12, 0.0), Vector3(0.02, 0.16, 0.05), DARK)
		"rifle":
			_cyl(st, Vector3(0, -0.5, 0.02), 0.016, 0.016, 0.5, BLACK, 6)
			_box(st, Vector3(0, -0.12, 0.0), Vector3(0.05, 0.36, 0.08), Color("3a4030"))
			_box(st, Vector3(0, -0.12, -0.1), Vector3(0.035, 0.06, 0.14), BLACK)
			_box(st, Vector3(0, 0.2, -0.02), Vector3(0.05, 0.28, 0.09), Color("3a4030"))
			_cyl(st, Vector3(0, -0.12, 0.08), 0.022, 0.022, 0.18, BLACK, 6)
		"flamethrower":
			_cyl(st, Vector3(0, -0.3, 0.0), 0.025, 0.035, 0.5, Color("6a6e72"), 8)
			_cyl(st, Vector3(0, -0.58, 0.0), 0.045, 0.03, 0.08, BLACK, 8)
			_cyl(st, Vector3(0, -0.05, -0.08), 0.06, 0.06, 0.26, Color("c83020"), 8)
			_box(st, Vector3(0, -0.4, -0.05), Vector3(0.015, 0.03, 0.05), Color("ffb040"))
		_:
			_cyl(st, Vector3(0, -0.36, 0), 0.035, 0.035, 0.82, WOOD, 6)
	st.generate_normals()
	var m := st.commit()
	_cache[id] = m
	return m


static func _bat(st: SurfaceTool, col: Color) -> void:
	# Thin grip widening into a thick barrel, with a knob at the end.
	_cyl(st, Vector3(0, -0.16, 0), 0.022, 0.028, 0.4, col, 8)
	_cyl(st, Vector3(0, -0.58, 0), 0.03, 0.05, 0.44, col, 8)
	_cyl(st, Vector3(0, -0.81, 0), 0.05, 0.04, 0.03, col.darkened(0.1), 8)
	_cyl(st, Vector3(0, 0.05, 0), 0.038, 0.038, 0.03, col.darkened(0.25), 8)
	_cyl(st, Vector3(0, -0.04, 0), 0.03, 0.03, 0.16, TAPE, 8)


## Adds a box of [param sz] centred at [param at].
static func _box(st: SurfaceTool, at: Vector3, sz: Vector3, col: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = sz
	_add(st, bm, at, col)


## Adds a cylinder along Y centred at [param at] (radius [param r_top] at +Y).
static func _cyl(st: SurfaceTool, at: Vector3, r_top: float, r_bottom: float, h: float, col: Color, seg: int = 6) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	_add(st, cm, at, col)


static func _add(st: SurfaceTool, m: PrimitiveMesh, at: Vector3, col: Color) -> void:
	var a := m.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in idx:
		st.set_color(col)
		st.add_vertex(v[i] + at)
