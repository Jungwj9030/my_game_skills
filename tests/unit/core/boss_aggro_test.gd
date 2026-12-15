extends GdUnitTestSuite
## Tests for BossAggro: the next target is announced before the switch, front
## hits draw more aggro than back hits, and a downed target is dropped at once.


func _aggro() -> BossAggro:
	var a := BossAggro.from_defs({"aggro_seconds": 10.0, "aggro_warn_seconds": 3.0,
		"aggro_keep_ratio": 0.0, "front_threat": 1.5, "back_threat": 0.5})
	a.start(0)
	return a


func test_warns_then_switches_to_most_threat() -> void:
	var a := _aggro()
	a.on_hit(1, 100.0, false)
	a.on_hit(0, 50.0, false)
	assert_str(a.tick(6.0, [0, 1, 2])).is_equal("")
	assert_str(a.tick(1.5, [0, 1, 2])).is_equal("warn")
	assert_int(a.next_target).is_equal(1)
	assert_int(a.target).is_equal(0)
	assert_str(a.tick(3.0, [0, 1, 2])).is_equal("switch")
	assert_int(a.target).is_equal(1)
	assert_int(a.next_target).is_equal(-1)


func test_back_hits_draw_less_aggro_than_front_hits() -> void:
	var a := _aggro()
	a.on_hit(1, 100.0, true)
	a.on_hit(2, 40.0, false)
	assert_int(a.pick([0, 1, 2], 0)).is_equal(2)


func test_target_kept_on_tie_and_when_no_one_hits() -> void:
	var a := _aggro()
	a.tick(8.0, [0, 1])
	assert_int(a.next_target).is_equal(0)
	assert_str(a.tick(3.0, [0, 1])).is_equal("")
	assert_int(a.target).is_equal(0)


func test_downed_target_switches_immediately() -> void:
	var a := _aggro()
	a.on_hit(2, 10.0, false)
	assert_str(a.tick(0.1, [1, 2])).is_equal("switch")
	assert_int(a.target).is_equal(2)
