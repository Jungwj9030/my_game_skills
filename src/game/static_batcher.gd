class_name StaticBatcher
extends RefCounted
## Merges the map's thousands of small static boxes and cylinders into a few
## meshes, one per material per map cell, so the renderer issues tens of
## draw calls for the scenery instead of thousands. Cells keep frustum
## culling working; shadow settings and layers are kept apart.
##
## Only plain meshes are merged: a mesh is skipped when it sits under a node
## with its own script (barricades, loot spots: they change in play), is
## listed in [param keep] (night windows that switch material), is hidden, or
## uses an overlay, transparency or visibility range. A merged node keeps
## existing (other code may hold it) but loses its mesh.
## Usage: `StaticBatcher.merge(world, world._night_windows)` after building.

## Side of a batching cell in metres.
const CELL := 16.0


## Merges the static meshes under [param root]. Returns how many meshes were
## folded in (0 when nothing qualified).
static func merge(root: Node3D, keep: Array = [], cell: float = CELL) -> int:
	var groups := {}
	var found: Array[MeshInstance3D] = []
	_collect(root, root, keep, found)
	for mi in found:
		var xf := _relative(mi, root)
		var c := Vector2i(floori(xf.origin.x / cell), floori(xf.origin.z / cell))
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.material_override if mi.material_override else mi.get_active_material(s)
			if m == null:
				continue
			var key := [m.get_instance_id(), mi.cast_shadow, mi.layers, c]
			var g: Dictionary = groups.get(key, {})
			if g.is_empty():
				var st := SurfaceTool.new()
				g = {"st": st, "mat": m, "shadow": mi.cast_shadow, "layers": mi.layers, "n": 0}
				groups[key] = g
			(g["st"] as SurfaceTool).append_from(mi.mesh, s, xf)
			g["n"] = int(g["n"]) + 1
	for mi in found:
		mi.mesh = null
	for key in groups:
		var g: Dictionary = groups[key]
		var out := MeshInstance3D.new()
		out.name = "Batch"
		out.mesh = (g["st"] as SurfaceTool).commit()
		out.material_override = g["mat"]
		out.cast_shadow = g["shadow"]
		out.layers = g["layers"]
		root.add_child(out)
	return found.size()


## Transform of [param n] in [param root]'s space (works outside the tree too).
static func _relative(n: Node3D, root: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


static func _collect(node: Node, root: Node3D, keep: Array, out: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child.get_script() != null:
			continue
		if child is Node3D and not (child as Node3D).visible:
			continue
		if child is MeshInstance3D and _mergeable(child, keep):
			out.append(child)
		_collect(child, root, keep, out)


static func _mergeable(mi: MeshInstance3D, keep: Array) -> bool:
	if mi.mesh == null or keep.has(mi) or mi.material_overlay != null or mi.transparency > 0.0:
		return false
	if mi.visibility_range_end > 0.0 or mi.skin != null:
		return false
	for s in mi.mesh.get_surface_count():
		var m: Material = mi.material_override if mi.material_override else mi.get_active_material(s)
		if m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return false
		if m is BaseMaterial3D and (m as BaseMaterial3D).billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			return false
	return true
