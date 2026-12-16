extends GdUnitTestSuite
## Tests for Radio: shouting range, call cost, drain and charge.

func _radio() -> Radio:
	return Radio.from_defs({"voice_range": 10.0, "battery_max": 100.0, "start_battery": 20.0, "call_cost": 8.0,
		"link_drain_per_second": 1.0, "charge_per_second": 5.0})


func test_shouting_is_free() -> void:
	var r := _radio()
	assert_bool(r.send(9.0)).is_true()
	assert_float(r.battery).is_equal(20.0)


func test_far_call_costs_battery() -> void:
	var r := _radio()
	assert_bool(r.send(30.0)).is_true()
	assert_float(r.battery).is_equal(12.0)


func test_last_bit_of_battery_still_sends_then_dead() -> void:
	var r := _radio()
	r.battery = 3.0
	assert_bool(r.send(30.0)).is_true()
	assert_float(r.battery).is_equal(0.0)
	assert_bool(r.send(30.0)).is_false()
	assert_bool(r.reaches(30.0)).is_false()
	assert_bool(r.reaches(5.0)).is_true()


func test_drains_only_with_a_far_teammate() -> void:
	var r := _radio()
	r.tick(5.0, false, false)
	assert_float(r.battery).is_equal(20.0)
	r.tick(5.0, true, false)
	assert_float(r.battery).is_equal(15.0)


func test_charging_wins_and_caps() -> void:
	var r := _radio()
	r.tick(100.0, true, true)
	assert_float(r.battery).is_equal(100.0)


func test_add_returns_what_fit() -> void:
	var r := _radio()
	r.battery = 90.0
	assert_float(r.add(40.0)).is_equal(10.0)
