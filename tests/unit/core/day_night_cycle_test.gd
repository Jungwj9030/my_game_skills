extends GdUnitTestSuite
## Tests for DayNightCycle: three nights, phase changes, dusk warning, win.

func _cycle() -> DayNightCycle:
	return DayNightCycle.new(10.0, 5.0, 3.0, 3)


func test_new_cycle_starts_on_day_one() -> void:
	var c := _cycle()
	assert_int(c.phase).is_equal(DayNightCycle.Phase.DAY)
	assert_int(c.night_index).is_equal(1)
	assert_float(c.time_left).is_equal(10.0)


func test_advance_past_day_enters_night() -> void:
	var c := _cycle()
	c.advance(10.0)
	assert_int(c.phase).is_equal(DayNightCycle.Phase.NIGHT)
	assert_float(c.time_left).is_equal(5.0)


func test_dusk_is_last_warning_seconds_of_day() -> void:
	var c := _cycle()
	c.advance(6.9)
	assert_bool(c.is_dusk()).is_false()
	c.advance(0.2)
	assert_bool(c.is_dusk()).is_true()


func test_surviving_night_starts_next_day() -> void:
	var c := _cycle()
	c.advance(15.0)
	assert_int(c.phase).is_equal(DayNightCycle.Phase.DAY)
	assert_int(c.night_index).is_equal(2)


func test_surviving_third_night_wins() -> void:
	var c := _cycle()
	var won := [false]
	c.run_won.connect(func() -> void: won[0] = true)
	c.advance(45.0)
	assert_int(c.phase).is_equal(DayNightCycle.Phase.WON)
	assert_bool(won[0]).is_true()


func test_won_cycle_does_not_advance() -> void:
	var c := _cycle()
	c.advance(45.0)
	c.advance(100.0)
	assert_int(c.phase).is_equal(DayNightCycle.Phase.WON)
	assert_int(c.night_index).is_equal(3)


func test_dusk_signal_fires_once_per_day() -> void:
	var c := _cycle()
	var fired := [0]
	c.dusk_started.connect(func(_n: int) -> void: fired[0] += 1)
	for _i in 100:
		c.advance(0.1)
	assert_int(fired[0]).is_equal(1)
