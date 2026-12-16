extends GdUnitTestSuite
## Tests for draw-call batching: [StaticBatcher] folds plain static boxes
## into one mesh per material and cell and leaves scripted, kept, hidden and
## see-through parts alone; [method Humanoid.bake] merges a body into one
## mesh per joint, keeps colours as vertex colours and spares held items.


func _world() -> World:
	return auto_free(World.new())


func _box(w: World, parent: Node, pos: Vector3, col: Color) -> MeshInstance3D:
	return w.box(Vector3.ONE, pos, col, 0.9, parent)


func _drawn(root: Node) -> Array:
	return root.find_children("*", "MeshInstance3D", true, false).filter(
		func(m: MeshInstance3D) -> bool: return m.mesh != null)


func test_same_material_same_cell_becomes_one_mesh() -> void:
	var w := _world()
	for k in 5:
		_box(w, w, Vector3(k, 0, 0), Color.RED)
	var merged := StaticBatcher.merge(w)
	assert_int(merged).is_equal(5)
	assert_int(_drawn(w).size()).is_equal(1)


func test_cells_and_materials_stay_apart() -> void:
	var w := _world()
	_box(w, w, Vector3(1, 0, 1), Color.RED)
	_box(w, w, Vector3(2, 0, 1), Color.BLUE)
	_box(w, w, Vector3(1 + StaticBatcher.CELL * 2, 0, 1), Color.RED)
	StaticBatcher.merge(w)
	assert_int(_drawn(w).size()).is_equal(3)


func test_kept_scripted_hidden_and_transparent_are_skipped() -> void:
	var w := _world()
	var kept := _box(w, w, Vector3.ZERO, Color.RED)
	var scripted: Node3D = auto_free(LootSpot.new())
	w.add_child(scripted)
	var in_scripted := _box(w, scripted, Vector3.ZERO, Color.RED)
	var hidden := _box(w, w, Vector3.ZERO, Color.RED)
	hidden.visible = false
	var glass := _box(w, w, Vector3.ZERO, Color.RED)
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.material_override = gm
	assert_int(StaticBatcher.merge(w, [kept])).is_equal(0)
	for m in [kept, in_scripted, hidden, glass]:
		assert_object((m as MeshInstance3D).mesh).is_not_null()


func test_bake_merges_per_joint_and_keeps_held_items() -> void:
	var w := _world()
	var body: Humanoid = auto_free(Humanoid.new())
	body.build(w, {"zombie": true})
	var held := body.box(body.hand_r, Vector3(0.1, 0.5, 0.1), Vector3.ZERO, Color.BROWN, 0.6)
	var before := body.meshes.size()
	body.bake([held])
	# 12 joints, plus the two glowing eyes and the held item kept apart.
	assert_int(body.meshes.size()).is_less(before)
	assert_int(body.meshes.size()).is_less_equal(12 + 2 + 1)
	assert_bool(body.meshes.has(held)).is_true()
	assert_object(held.material_override).is_equal(w.actor_mat(Color.BROWN, 0.6))
	for m in body.meshes:
		assert_bool(is_instance_valid(m)).is_true()


func test_baked_mesh_carries_part_colours() -> void:
	var w := _world()
	var body: Humanoid = auto_free(Humanoid.new())
	body.build(w, {"shirt": Color("ff0000"), "pants": Color("0000ff")})
	body.bake()
	var colours := {}
	for m in body.meshes:
		if m.mesh is ArrayMesh:
			for c in (m.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
				colours[(c as Color).to_html(false)] = true
			assert_bool((m.material_override as StandardMaterial3D).vertex_color_use_as_albedo).is_true()
	assert_bool(colours.has("ff0000")).is_true()
	assert_bool(colours.has("0000ff")).is_true()
