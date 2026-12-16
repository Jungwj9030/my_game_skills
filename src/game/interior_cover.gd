class_name InteriorCover
extends Node3D
## Roofs over the enterable buildings (실내 가림), so a building's inside —
## its shelves, its loot and whatever lurks there — stays unseen until you
## walk in. The roof of the building the local player stands in fades away;
## zombies inside the other buildings are not drawn. Rules: [InteriorView].
##
## Each roof is a slab on the walls with a rim and a few rooftop boxes, plus
## a shadow-only copy that stays even while the roof is faded, so inside it
## stays dim like a real room. The safehouse has no roof: it is home, and you
## need to watch its openings.
## Usage: `cover.build(world, defs)`, then `cover.refresh(player_pos, delta, zombies)`
## each frame.

var view: InteriorView
var _roofs: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []
var _shelters: Array[Shelter] = []
var _zombie_t := 0.0


## Puts a roof on every enterable building of [param world].
## [param defs] is the "interior" block of the balance file.
func build(world: World, defs: Dictionary) -> void:
	view = InteriorView.from_defs(defs)
	var col := Color(str(defs.get("roof_color", "4a4a48")))
	for sh in world.shelters:
		if sh.is_safehouse:
			continue
		view.add(sh.rect)
		_shelters.append(sh)
		var mesh := _roof_mesh(sh, col)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.95
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_roofs.append(mi)
		_mats.append(m)
		var shadow := MeshInstance3D.new()
		shadow.mesh = mesh
		shadow.material_override = m.duplicate()
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(shadow)


## One roof as a single vertex-coloured mesh: slab, rim and rooftop clutter.
static func _roof_mesh(sh: Shelter, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := sh.rect.grow(0.12)
	var y := sh.height
	var c := r.get_center()
	_box(st, Vector3(c.x, y + 0.1, c.y), Vector3(r.size.x, 0.2, r.size.y), col)
	var rim := col.lightened(0.12)
	_box(st, Vector3(c.x, y + 0.3, r.position.y + 0.1), Vector3(r.size.x, 0.2, 0.2), rim)
	_box(st, Vector3(c.x, y + 0.3, r.end.y - 0.1), Vector3(r.size.x, 0.2, 0.2), rim)
	_box(st, Vector3(r.position.x + 0.1, y + 0.3, c.y), Vector3(0.2, 0.2, r.size.y), rim)
	_box(st, Vector3(r.end.x - 0.1, y + 0.3, c.y), Vector3(0.2, 0.2, r.size.y), rim)
	# Air-conditioner units and a vent, placed from the rectangle so each
	# building's roof looks a little different but the same on every screen.
	var hash := absi(int(r.position.x * 13.0 + r.position.y * 7.0))
	var ac := Vector3(r.position.x + 1.2 + float(hash % 3), y + 0.45, r.position.y + 1.3)
	_box(st, ac, Vector3(1.0, 0.5, 0.7), Color("9a9c98"))
	_box(st, ac + Vector3(0, 0.26, 0), Vector3(0.7, 0.04, 0.5), Color("5a5c58"))
	if r.size.x > 7.0:
		_box(st, ac + Vector3(1.4, 0, 0), Vector3(1.0, 0.5, 0.7), Color("9a9c98"))
	_box(st, Vector3(r.end.x - 1.5, y + 0.5, r.end.y - 1.6 - float(hash % 2)), Vector3(0.5, 0.6, 0.5), Color("6a6c6a"))
	_box(st, Vector3(c.x + 0.8, y + 0.22, c.y + 0.4), Vector3(r.size.x * 0.3, 0.04, 0.1), col.darkened(0.25))
	st.generate_normals()
	return st.commit()


static func _box(st: SurfaceTool, at: Vector3, sz: Vector3, col: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = sz
	var a := bm.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in idx:
		st.set_color(col)
		st.add_vertex(v[i] + at)


## Fades roofs for the local player at [param viewer] and hides zombies
## inside buildings the player is not in (checked 10 times a second).
func refresh(viewer: Vector2, delta: float, zombies: Array) -> void:
	if view == null:
		return
	view.update(viewer, delta)
	for k in _roofs.size():
		var a := view.alpha(k)
		var m := _mats[k]
		_roofs[k].visible = a > 0.001
		if a < 0.999:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = a
		elif m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			m.albedo_color.a = 1.0
	_zombie_t -= delta
	if _zombie_t > 0.0:
		return
	_zombie_t = 0.1
	for z in zombies:
		if not is_instance_valid(z):
			continue
		var zz := z as Zombie
		zz.visible = zz.type == "boss" or not view.hides(zz.plane_pos())
