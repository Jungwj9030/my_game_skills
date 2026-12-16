extends GdUnitTestSuite
## Tests for World routing through safehouse openings (plane metres) and
## LootSpot restock.

func _world() -> World:
	var w: World = auto_free(World.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	w.build(World.load_map(), Balance.load_file(), rng, null, false)
	return w


func _east(w: World) -> Barricade:
	for b in w.barricades:
		if b.id == "east":
			return b
	return null


func test_walker_lined_up_outside_window_heads_inside() -> void:
	# Regression: a zombie just outside a broken window flipped between the
	# outer and inner points every frame and never got in.
	var w := _world()
	var b := _east(w)
	var target := w.safehouse_rect.get_center()
	for out: float in [0.3, 0.6, 1.0]:
		var from := b.center() + b.normal * out
		assert_vector(w.next_waypoint(from, target, b)).is_equal(b.inner_point())


func test_walker_off_to_the_side_lines_up_first() -> void:
	var w := _world()
	var b := _east(w)
	var from := b.center() + b.normal * 2.0 + b.normal.orthogonal() * 3.0
	assert_vector(w.next_waypoint(from, w.safehouse_rect.get_center(), b)).is_equal(b.outer_point())


func test_same_side_goes_straight_to_target() -> void:
	var w := _world()
	var to := Vector2(3, 3)
	assert_vector(w.next_waypoint(Vector2(6, 5), to)).is_equal(to)


func test_open_points_avoid_buildings() -> void:
	var w := _world()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for _i in 30:
		assert_bool(w.is_blocked(w.random_open_point(rng, 10.0))).is_false()


func test_restock_refills_up_to_original_count() -> void:
	var spot: LootSpot = auto_free(LootSpot.new())
	spot.setup("편의점", "convenience", LootTable.new({"food": 1}, RandomNumberGenerator.new()), 3, 1)
	spot.search()
	spot.search()
	spot.search()
	assert_bool(spot.has_loot()).is_false()
	spot.restock(2)
	assert_int(spot.searches_left).is_equal(2)
	spot.restock(5)
	assert_int(spot.searches_left).is_equal(3)


func test_supply_crate_opens_once_with_fixed_contents() -> void:
	var c: SupplyCrate = auto_free(SupplyCrate.new())
	c.setup_crate({"contents": {"ammo": 2, "med": 1}, "weapon": "shotgun"})
	var got := c.search()
	got.sort()
	assert_array(got).is_equal(["ammo", "ammo", "med"])
	assert_array(c.search()).is_empty()
	assert_str(c.bonus_weapon).is_equal("shotgun")


# --- Enterable buildings (shelters) ----------------------------------------

func _shelter(w: World, kind: String) -> Shelter:
	for sh in w.shelters:
		if sh.kind == kind:
			return sh
	return null


func test_map_has_safehouse_and_four_enterable_buildings() -> void:
	var w := _world()
	assert_bool(w.shelters[0].is_safehouse).is_true()
	for kind in ["mart", "hospital", "police", "fire"]:
		var sh := _shelter(w, kind)
		assert_object(sh).is_not_null()
		assert_bool(sh.barricades.is_empty()).is_false()
		assert_bool(sh.loot_spots.is_empty()).is_false()
		for spot in sh.loot_spots:
			assert_bool(sh.has_point(World.to2(spot.position))).is_true()
			assert_str(spot.kind).is_equal(kind)


func test_interior_searches_are_random_within_range() -> void:
	var w := _world()
	var extra := int(Balance.load_file().get_value("coop.locked_extra_searches", 2))
	for sh in w.shelters:
		var hi := 3 + (extra if _locked(w, sh) else 0)
		for spot in sh.loot_spots:
			assert_int(spot.searches_left).is_between(1, hi)


func test_locked_buildings_have_a_shutter_on_every_doorway() -> void:
	var w := _world()
	for sh in w.shelters:
		if not _locked(w, sh):
			continue
		assert_bool(sh == w.safehouse).is_false()
		var n := 0
		for gt in w.gates:
			if gt.shelter == sh:
				n += 1
				assert_bool(gt.locked).is_true()
		assert_int(n).is_equal(sh.barricades.size())


func test_shutter_knows_inside_from_outside() -> void:
	var w := _world()
	for gt in w.gates:
		assert_bool(gt.is_inside(gt.barricade.inner_point())).is_true()
		assert_bool(gt.is_inside(gt.barricade.outer_point())).is_false()


func _locked(w: World, sh: Shelter) -> bool:
	for gt in w.gates:
		if gt.shelter == sh:
			return true
	return false


func test_shelters_do_not_overlap_buildings_or_each_other() -> void:
	var w := _world()
	for i in w.shelters.size():
		for j in w.shelters.size():
			if i != j:
				assert_bool(w.shelters[i].rect.intersects(w.shelters[j].rect)).is_false()
		for r in w.building_rects:
			assert_bool(w.shelters[i].rect.intersects(r)).is_false()


func test_walker_outside_heads_for_the_shelter_opening() -> void:
	var w := _world()
	var police := _shelter(w, "police")
	var door := police.nearest_barricade(police.center() + Vector2(20, 0))
	var from := door.outer_point() + door.normal * 3.0 + door.normal.orthogonal() * 3.0
	assert_vector(w.next_waypoint(from, police.center())).is_equal(door.outer_point())


func test_walker_in_safehouse_leaves_before_going_to_another_shelter() -> void:
	var w := _world()
	var fire := _shelter(w, "fire")
	var from := w.safehouse.center()
	var wp := w.next_waypoint(from, fire.center())
	var b := w.safehouse.nearest_barricade(from)
	assert_bool(wp == b.inner_point() or wp == b.outer_point()).is_true()
	assert_object(w.shelter_at(from)).is_equal(w.safehouse)


func test_shelter_of_finds_owner_of_each_opening() -> void:
	var w := _world()
	for sh in w.shelters:
		for b in sh.barricades:
			assert_object(w.shelter_of(b)).is_same(sh)


func test_detour_walks_around_a_block_in_the_way() -> void:
	var w := _world()
	var mart := _shelter(w, "mart")
	var from := Vector2(mart.rect.end.x + 2.0, mart.center().y)
	var to := Vector2(mart.rect.position.x - 2.0, mart.center().y)
	var wp := w.detour(from, to)
	assert_bool(wp == to).is_false()
	assert_bool(World.segment_hits_rect(from, wp, mart.rect)).is_false()


func test_detour_keeps_a_clear_line() -> void:
	var w := _world()
	var from := Vector2(30, 19)
	var to := Vector2(45, 19)
	assert_vector(w.detour(from, to)).is_equal(to)


func test_walker_in_a_window_gap_steps_out_before_crossing_the_street() -> void:
	# Regression: a bot in the hospital's east window, heading for the fire
	# station, lined up with the fire station's window and walked into a wall.
	var w := _world()
	var hospital := _shelter(w, "hospital")
	var fire := _shelter(w, "fire")
	var gap := hospital.nearest_barricade(Vector2(hospital.rect.end.x, hospital.center().y))
	var from := gap.center() + gap.normal * 0.1
	assert_vector(w.next_waypoint(from, fire.center())).is_equal(gap.outer_point())


func test_far_walker_in_line_with_an_opening_goes_to_its_outer_point_first() -> void:
	var w := _world()
	var fire := _shelter(w, "fire")
	for b in fire.barricades:
		var from := b.outer_point() + b.normal * 8.0
		if w.shelter_at(from) == null and not w.is_blocked(from):
			assert_vector(w.next_waypoint(from, fire.center(), b)).is_equal(b.outer_point())


func test_detour_from_a_corner_moves_on_to_the_next_corner() -> void:
	# Regression: standing on the corner it picked, a bot aimed at itself.
	var w := _world()
	var r := w.safehouse.rect
	var corner := Vector2(r.end.x + 1.4, r.position.y - 1.4)
	var to := Vector2(r.position.x - 6.0, r.get_center().y)
	var wp := w.detour(corner, to)
	assert_float(corner.distance_to(wp)).is_greater(1.0)
