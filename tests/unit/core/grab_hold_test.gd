extends GdUnitTestSuite
## Tests for GrabHold: mashing breaks a grab, slow tapping does not, bites
## come on a timer, bots struggle by themselves, and the hold always ends.

const DEFS := {"struggle_per_press": 0.2, "struggle_decay_per_second": 0.5, "first_bite": 0.5,
	"bite_interval": 1.0, "max_seconds": 6.0, "bot_presses_per_second": 4.0}


func test_fast_mashing_breaks_free() -> void:
	var g := GrabHold.from_defs(DEFS)
	var free := false
	for i in 10:
		free = g.struggle() or free
		if free:
			break
		g.tick(0.1)
	assert_bool(free).is_true()
	assert_float(g.progress).is_equal(1.0)


func test_slow_tapping_slips_back() -> void:
	var g := GrabHold.from_defs(DEFS)
	for i in 10:
		g.struggle()
		var r := g.tick(0.5)
		assert_bool(r["free"]).is_false()
	assert_float(g.progress).is_less(0.25)


func test_bites_on_a_timer() -> void:
	var g := GrabHold.from_defs(DEFS)
	assert_bool(g.tick(0.4)["bite"]).is_false()
	assert_bool(g.tick(0.2)["bite"]).is_true()
	assert_bool(g.tick(0.5)["bite"]).is_false()
	assert_bool(g.tick(0.5)["bite"]).is_true()
	assert_int(g.bites).is_equal(2)


func test_bot_struggles_by_itself() -> void:
	var g := GrabHold.from_defs(DEFS)
	var free := false
	var t := 0.0
	while not free and t < 5.0:
		free = g.tick(0.05, true)["free"]
		t += 0.05
	assert_bool(free).is_true()
	assert_float(t).is_less(3.0)


func test_never_lasts_forever() -> void:
	var g := GrabHold.from_defs(DEFS)
	var free := false
	for i in 70:
		free = g.tick(0.1)["free"]
		if free:
			break
	assert_bool(free).is_true()
	assert_float(g.elapsed).is_equal_approx(6.0, 0.11)
