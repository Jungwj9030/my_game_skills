extends GdUnitTestSuite
## Tests for CoopRules: bleed-out speed, carrying, shutters, wall climbing.

const DEFS := {"bleed_shelter_mul": 0.0, "bleed_carried_mul": 0.5, "bleed_zombie_mul": 1.0,
	"carry_speed_mul": 0.6, "shutter_need": 2, "shutter_seconds": 4.0, "shutter_extra_holder": 0.5}


func test_bleed_stops_in_a_shelter() -> void:
	assert_float(CoopRules.bleed_mul(DEFS, true, false, 0)).is_equal(0.0)


func test_bleed_keeps_running_while_carried_through_a_shelter() -> void:
	assert_float(CoopRules.bleed_mul(DEFS, true, true, 0)).is_equal_approx(0.5, 0.001)


func test_bleed_speeds_up_with_zombies_capped_at_three() -> void:
	assert_float(CoopRules.bleed_mul(DEFS, false, false, 1)).is_equal_approx(2.0, 0.001)
	assert_float(CoopRules.bleed_mul(DEFS, false, false, 9)).is_equal_approx(4.0, 0.001)


func test_carry_speed_is_clamped() -> void:
	assert_float(CoopRules.carry_speed_mul(DEFS)).is_equal_approx(0.6, 0.001)
	assert_float(CoopRules.carry_speed_mul({"carry_speed_mul": 3.0})).is_equal(1.0)


func test_shutter_needs_two_people() -> void:
	assert_float(CoopRules.shutter_rate(DEFS, 1)).is_equal(0.0)
	assert_float(CoopRules.shutter_rate(DEFS, 2)).is_equal_approx(0.25, 0.001)


func test_shutter_extra_hands_help() -> void:
	assert_float(CoopRules.shutter_rate(DEFS, 3)).is_equal_approx(1.5 / 4.0, 0.001)


func test_climb_from_outside_lands_inside() -> void:
	var r := Rect2(10, 10, 8, 6)
	var land := CoopRules.climb_landing(r, 0.5, Vector2(14, 9.4), 0.9, 0.8)
	assert_vector(land).is_equal_approx(Vector2(14, 11.3), Vector2(0.001, 0.001))
	assert_bool(r.has_point(land)).is_true()


func test_climb_from_inside_lands_outside() -> void:
	var r := Rect2(10, 10, 8, 6)
	var land := CoopRules.climb_landing(r, 0.5, Vector2(17.5, 13), 0.9, 0.8)
	assert_vector(land).is_equal_approx(Vector2(19.3, 13), Vector2(0.001, 0.001))


func test_climb_needs_to_be_beside_a_wall() -> void:
	var r := Rect2(10, 10, 8, 6)
	assert_vector(CoopRules.climb_landing(r, 0.5, Vector2(14, 5), 0.9, 0.8)).is_equal(Vector2.INF)
	assert_vector(CoopRules.climb_landing(r, 0.5, Vector2(14, 13), 0.9, 0.8)).is_equal(Vector2.INF)
	# Past the corner.
	assert_vector(CoopRules.climb_landing(r, 0.5, Vector2(9.5, 9.5), 0.9, 0.8)).is_equal(Vector2.INF)
