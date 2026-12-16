extends GdUnitTestSuite
## Tests for SwingTimeline: the blow lands after the wind-up, the arc goes
## drawn-back → through → past → ready, and tired or heavy swings are slower.


func _tl() -> SwingTimeline:
	return SwingTimeline.make({"windup": 0.1, "strike": 0.1, "follow": 0.2, "recover": 0.2, "overshoot": 0.2})


func test_hit_lands_after_windup() -> void:
	var s := _tl()
	assert_float(s.hit_time()).is_equal_approx(0.1, 0.0001)
	assert_float(s.length()).is_equal_approx(0.6, 0.0001)


func test_curve_key_points() -> void:
	var s := _tl()
	assert_float(s.curve(0.0)).is_equal(0.0)
	assert_float(s.curve(0.0999)).is_less(-0.99)
	assert_float(s.curve(0.2)).is_equal_approx(1.0, 0.01)
	assert_float(s.curve(0.4)).is_equal_approx(1.2, 0.01)
	assert_float(s.curve(0.6)).is_equal(0.0)
	assert_float(s.curve(5.0)).is_equal(0.0)


func test_strike_moves_forward_every_step() -> void:
	var s := _tl()
	var last := -2.0
	var t := 0.1
	while t < 0.2:
		var c := s.curve(t)
		assert_float(c).is_greater_equal(last)
		last = c
		t += 0.01


func test_parts_in_order() -> void:
	var s := _tl()
	assert_int(s.part(0.05)).is_equal(0)
	assert_int(s.part(0.15)).is_equal(1)
	assert_int(s.part(0.3)).is_equal(2)
	assert_int(s.part(0.5)).is_equal(3)
	assert_int(s.part(0.7)).is_equal(4)


func test_drive_peaks_at_the_blow() -> void:
	var s := _tl()
	assert_float(s.drive(0.15)).is_equal_approx(1.0, 0.001)
	assert_float(s.drive(0.0)).is_less(s.drive(0.12))
	assert_float(s.drive(0.6)).is_equal(0.0)


func test_heavy_weapon_override_and_tired() -> void:
	var defs := {"windup": 0.08, "heavy_windup": 0.15, "tired_slow": 2.0}
	assert_float(SwingTimeline.make(defs, 0.0, true).windup).is_equal_approx(0.15, 0.0001)
	assert_float(SwingTimeline.make(defs, 0.2, true).windup).is_equal_approx(0.2, 0.0001)
	var tired := SwingTimeline.make(defs, 0.0, false, true)
	var fresh := SwingTimeline.make(defs)
	assert_float(tired.windup).is_equal_approx(0.16, 0.0001)
	assert_float(tired.length()).is_equal_approx(fresh.length() * 2.0, 0.0001)
