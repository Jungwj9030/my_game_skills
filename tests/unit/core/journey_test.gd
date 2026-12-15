extends GdUnitTestSuite
## Tests for Journey: moving region to region with a backpack-limited stash,
## healing on the road, and stopping at the last region.


func _j() -> Journey:
	return Journey.from_defs({"regions": [{"id": "a", "zombies": 1.0}, {"id": "b", "zombies": 1.2}],
		"carry": {"max_per_item": 5}, "heal_on_travel": 0.5})


func test_travel_packs_stash_and_heals() -> void:
	var j := _j()
	assert_bool(j.is_last()).is_false()
	assert_bool(j.travel({"ammo": 12, "food": 2, "med": 0}, [{"melee": "axe", "hp_ratio": 0.2}])).is_true()
	assert_int(j.index).is_equal(1)
	assert_dict(j.stash).is_equal({"ammo": 5, "food": 2})
	assert_float(float(j.survivors[0]["hp_ratio"])).is_equal_approx(0.6, 0.001)
	assert_str(str(j.survivors[0]["melee"])).is_equal("axe")
	assert_float(j.mul("zombies")).is_equal(1.2)
	assert_float(j.mul("missing")).is_equal(1.0)


func test_last_region_cannot_travel() -> void:
	var j := _j()
	j.travel({}, [])
	assert_bool(j.is_last()).is_true()
	assert_bool(j.travel({}, [])).is_false()
	assert_dict(j.next_region()).is_empty()


func test_balance_file_journey_has_maps() -> void:
	var j := Journey.from_defs(Balance.load_file().dict("journey"))
	assert_int(j.regions.size()).is_greater_equal(3)
	for r in j.regions:
		assert_bool(FileAccess.file_exists(str(r.get("map", "")))).is_true()
