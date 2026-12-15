extends GdUnitTestSuite
## Tests for ShelterKit: building furniture once per shelter, generator power
## with fuel, dawn shut-off, morning effects and plain-data round trip.

const DEFS := {"bed": {"heal_ratio": 0.4}, "bench": {"repair_ratio": 0.5}}


func test_add_once_per_shelter() -> void:
	var k := ShelterKit.new()
	assert_bool(k.add("마트", "bed")).is_true()
	assert_bool(k.add("마트", "bed")).is_false()
	assert_bool(k.add("병원", "bed")).is_true()
	assert_bool(k.add("마트", "sofa")).is_false()
	assert_array(k.pieces("마트")).contains_exactly(["bed"])


func test_power_needs_generator_and_fuel() -> void:
	var k := ShelterKit.new()
	assert_str(k.power_blocker("마트", 5, 1)).is_equal("발전기 없음")
	k.add("마트", "generator")
	assert_str(k.power_blocker("마트", 0, 1)).is_equal("기름 1개 필요")
	assert_str(k.power_blocker("마트", 1, 1)).is_equal("")
	assert_bool(k.power_on("마트")).is_true()
	assert_str(k.power_blocker("마트", 1, 1)).is_equal("이미 켜짐")
	assert_bool(k.power_on("병원")).is_false()


func test_dawn_switches_generators_off() -> void:
	var k := ShelterKit.new()
	k.add("마트", "generator")
	k.power_on("마트")
	k.dawn()
	assert_bool(k.is_powered("마트")).is_false()
	assert_bool(k.has("마트", "generator")).is_true()


func test_morning_effects_only_where_built() -> void:
	var k := ShelterKit.new()
	k.add("마트", "bed")
	k.add("병원", "bench")
	assert_float(k.morning("마트", DEFS)["heal_ratio"]).is_equal(0.4)
	assert_float(k.morning("마트", DEFS)["repair_ratio"]).is_equal(0.0)
	assert_float(k.morning("병원", DEFS)["repair_ratio"]).is_equal(0.5)
	assert_float(k.morning("경찰서", DEFS)["heal_ratio"]).is_equal(0.0)


func test_round_trip() -> void:
	var k := ShelterKit.new()
	k.add("마트", "generator")
	k.add("마트", "bed")
	k.power_on("마트")
	var back := ShelterKit.from_dict(k.to_dict())
	assert_array(back.pieces("마트")).contains_exactly(["generator", "bed"])
	assert_bool(back.is_powered("마트")).is_true()


func test_set_up_places_carried_pieces_the_shelter_lacks() -> void:
	var k := ShelterKit.new()
	k.add("마트", "bed")
	k.carry("bed")
	k.carry("generator")
	var placed := k.set_up("마트")
	assert_array(placed).contains_exactly(["generator"])
	assert_array(k.pending).contains_exactly(["bed"])
	assert_array(k.set_up("병원")).contains_exactly(["bed"])
	assert_array(k.pending).is_empty()
