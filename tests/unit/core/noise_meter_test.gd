extends GdUnitTestSuite
## Tests for NoiseMeter: noise builds up, drains, and triggers once when full.


func _meter() -> NoiseMeter:
	return NoiseMeter.from_defs({"threshold": 10.0, "decay_per_second": 2.0})


func test_fills_and_triggers_then_resets() -> void:
	var m := _meter()
	assert_bool(m.add(4.0)).is_false()
	assert_float(m.ratio()).is_equal_approx(0.4, 0.001)
	assert_bool(m.add(6.0)).is_true()
	assert_float(m.level).is_equal(0.0)


func test_drains_over_time_but_not_below_zero() -> void:
	var m := _meter()
	m.add(5.0)
	m.tick(1.0)
	assert_float(m.level).is_equal_approx(3.0, 0.001)
	m.tick(10.0)
	assert_float(m.level).is_equal(0.0)


func test_quiet_actions_add_nothing() -> void:
	var m := _meter()
	assert_bool(m.add(0.0)).is_false()
	assert_float(m.level).is_equal(0.0)
