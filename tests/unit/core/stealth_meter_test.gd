extends GdUnitTestSuite
## Tests for StealthMeter: walking fills slowly, standing still drains, a
## zombie in contact spots you fast, and you hide again once it drains.


func _m() -> StealthMeter:
	return StealthMeter.from_defs({"still_drain_per_second": 0.5, "walk_fill_per_second": 0.1,
		"move_fill_per_second": 0.25, "sprint_fill_per_second": 1.0, "contact_fill_per_second": 2.0, "hide_below": 0.4})


func test_walking_fills_slower_than_moving() -> void:
	var a := _m()
	var b := _m()
	a.tick(2.0, "walk")
	b.tick(2.0, "move")
	assert_float(a.level).is_equal_approx(0.2, 0.001)
	assert_float(b.level).is_equal_approx(0.5, 0.001)
	assert_bool(a.spotted).is_false()


func test_standing_still_drains() -> void:
	var m := _m()
	m.tick(4.0, "move")
	m.tick(1.0, "still")
	assert_float(m.level).is_equal_approx(0.5, 0.001)
	m.tick(5.0, "still")
	assert_float(m.level).is_equal(0.0)


func test_contact_spots_fast_even_when_still() -> void:
	var m := _m()
	assert_bool(m.tick(0.3, "still", 1)).is_false()
	assert_bool(m.tick(0.3, "still", 1)).is_true()
	assert_bool(m.spotted).is_true()


func test_stays_spotted_until_hidden() -> void:
	var m := _m()
	m.tick(1.0, "sprint")
	assert_bool(m.spotted).is_true()
	m.tick(1.0, "still")
	assert_bool(m.spotted).is_true()
	m.tick(0.3, "still")
	assert_bool(m.spotted).is_false()


func test_weather_scales_fill_not_drain() -> void:
	var m := _m()
	m.tick(2.0, "move", 0, 0.5)
	assert_float(m.level).is_equal_approx(0.25, 0.001)
	m.tick(0.2, "still", 0, 0.5)
	assert_float(m.level).is_equal_approx(0.15, 0.001)


func test_gunshot_chunk_spots_once() -> void:
	var m := _m()
	assert_bool(m.add(1.0)).is_true()
	assert_bool(m.add(1.0)).is_false()
	m.reset()
	assert_bool(m.spotted).is_false()
	assert_float(m.level).is_equal(0.0)


func _lm() -> StealthMeter:
	return StealthMeter.from_defs({"still_drain_per_second": 0.5, "move_fill_per_second": 0.2,
		"light_fill_mul": 1.5, "light_drain_mul": 0.5, "lit_fill_per_second": 0.3})


func test_flashlight_on_fills_faster_while_moving() -> void:
	var dark := _lm()
	var lit := _lm()
	dark.tick(2.0, "move")
	lit.tick(2.0, "move", 0, 1.0, true)
	assert_float(dark.level).is_equal_approx(0.4, 0.001)
	assert_float(lit.level).is_equal_approx(0.6, 0.001)


func test_flashlight_on_drains_slower_when_still() -> void:
	var dark := _lm()
	var lit := _lm()
	dark.level = 0.8
	lit.level = 0.8
	dark.tick(1.0, "still")
	lit.tick(1.0, "still", 0, 1.0, true)
	assert_float(dark.level).is_equal_approx(0.3, 0.001)
	assert_float(lit.level).is_equal_approx(0.55, 0.001)


func test_zombies_in_the_beam_fill_even_standing_still() -> void:
	var m := _lm()
	m.tick(2.0, "still", 0, 1.0, true, 2)
	assert_float(m.level).is_equal_approx(1.0, 0.001)
	assert_bool(m.spotted).is_true()
	var off := _lm()
	off.tick(2.0, "still", 0, 1.0, false, 2)
	assert_float(off.level).is_equal(0.0)
