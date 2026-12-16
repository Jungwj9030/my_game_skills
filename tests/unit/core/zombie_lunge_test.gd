extends GdUnitTestSuite
## Tests for ZombieLunge: in range it crouches, dives, rests; a hit during
## the crouch cancels it; types without a "lunge" block never lunge.

const DEFS := {"min_range": 1.0, "max_range": 3.0, "windup": 0.4, "dash": 0.3, "speed_mul": 3.0,
	"cooldown": 2.0, "grab_chance": 0.5}


func test_no_block_no_lunge() -> void:
	assert_object(ZombieLunge.from_defs(null)).is_null()
	assert_object(ZombieLunge.from_defs({})).is_null()


func test_range_gate() -> void:
	var l := ZombieLunge.from_defs(DEFS)
	assert_bool(l.can_start(0.5)).is_false()
	assert_bool(l.can_start(2.0)).is_true()
	assert_bool(l.can_start(3.5)).is_false()


func test_windup_dash_recover_ready() -> void:
	var l := ZombieLunge.from_defs(DEFS)
	l.start()
	assert_int(l.phase).is_equal(ZombieLunge.Phase.WINDUP)
	assert_int(l.tick(0.2)).is_equal(-1)
	assert_float(l.windup_ratio()).is_equal_approx(0.5, 0.01)
	assert_int(l.tick(0.25)).is_equal(ZombieLunge.Phase.DASH)
	assert_int(l.tick(0.35)).is_equal(ZombieLunge.Phase.RECOVER)
	assert_bool(l.can_start(2.0)).is_false()
	assert_int(l.tick(2.1)).is_equal(ZombieLunge.Phase.READY)
	assert_bool(l.can_start(2.0)).is_true()


func test_cancel_in_windup_goes_to_cooldown() -> void:
	var l := ZombieLunge.from_defs(DEFS)
	l.start()
	l.cancel()
	assert_int(l.phase).is_equal(ZombieLunge.Phase.RECOVER)
	l.tick(1.0)
	assert_bool(l.can_start(2.0)).is_false()


func test_hold_off_delays_first_lunge() -> void:
	var l := ZombieLunge.from_defs(DEFS)
	l.hold_off(1.0)
	assert_bool(l.can_start(2.0)).is_false()
	l.tick(1.1)
	assert_bool(l.can_start(2.0)).is_true()


func test_balance_types_have_sane_lunges() -> void:
	var b := Balance.load_file()
	for type in ["normal", "runner"]:
		var l := ZombieLunge.from_defs(b.dict("zombies." + type).get("lunge"))
		assert_object(l).is_not_null()
		assert_float(l.windup).is_greater_equal(0.25)
		assert_float(l.min_range).is_less(l.max_range)
	for type in ["brute", "screamer", "stinker"]:
		assert_object(ZombieLunge.from_defs(b.dict("zombies." + type).get("lunge"))).is_null()
