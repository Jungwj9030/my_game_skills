extends GdUnitTestSuite
## Tests that every journey region's map builds: a safehouse with four
## openings, four enterable buildings, loot to search, and openings that face
## out of their buildings (the mirrored maps keep their geometry valid).


func _build(path: String) -> World:
	var w: World = auto_free(World.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	w.build(World.load_map(path), Balance.load_file(), rng, null, false)
	return w


func test_every_region_map_builds() -> void:
	for r in Balance.load_file().dict("journey").get("regions", []):
		var w := _build(str(r["map"]))
		assert_int(w.shelters.size()).is_equal(5)
		assert_int(w.safehouse.barricades.size()).is_equal(4)
		assert_int(w.loot_spots.size()).is_greater(8)
		for sh in w.shelters:
			for b in sh.barricades:
				# The outer point is outside the building, the inner one inside.
				assert_bool(sh.rect.has_point(b.outer_point())).is_false()
				assert_bool(sh.rect.has_point(b.inner_point())).is_true()
		assert_bool(w.safehouse.rect.has_point(w.workbench_pos)).is_true()


func test_regions_have_their_own_look() -> void:
	var seen := {}
	for r in Balance.load_file().dict("journey").get("regions", []):
		var w := _build(str(r["map"]))
		assert_bool(seen.has(w.theme)).is_false()
		seen[w.theme] = true
	assert_int(seen.size()).is_greater_equal(4)


func test_loot_and_openings_are_not_walled_in() -> void:
	for r in Balance.load_file().dict("journey").get("regions", []):
		var w := _build(str(r["map"]))
		for spot in w.loot_spots:
			var p := World.to2(spot.position)
			assert_bool(p.x > 0.0 and p.y > 0.0 and p.x < w.size.x and p.y < w.size.y).is_true()
			for rect in w.building_rects:
				assert_bool(rect.has_point(p)).override_failure_message("%s: %s blocked" % [r["id"], spot.label]).is_false()
		for sh in w.shelters:
			for b in sh.barricades:
				# Someone must be able to stand outside every opening.
				for rect in w.building_rects:
					assert_bool(rect.grow(0.3).has_point(b.outer_point())).override_failure_message("%s: %s blocked" % [r["id"], b.label]).is_false()
