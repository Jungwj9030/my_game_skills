extends GdUnitTestSuite
## Tests for how neon signs burn: steady and dead ones never change, blinking
## and failing ones do, and nothing flashes fast enough to be a
## photosensitivity risk (more than three flashes in any second).

const STEP := 0.02


func _samples(mode: String, phase: float, seconds: float) -> Array[float]:
	var out: Array[float] = []
	for i in int(seconds / STEP):
		out.append(NeonPattern.level(mode, i * STEP, phase, {}))
	return out


## Most rises from dark to lit within any one second of [param v].
func _worst_flashes(v: Array[float]) -> int:
	var rises: Array[int] = []
	for i in range(1, v.size()):
		if v[i - 1] < 0.5 and v[i] >= 0.5:
			rises.append(i)
	var worst := 0
	for a in rises:
		worst = maxi(worst, rises.filter(func(b: int) -> bool: return b >= a and (b - a) * STEP < 1.0).size())
	return worst


func test_steady_and_dead_never_change() -> void:
	for t in [0.0, 1.3, 77.7]:
		assert_float(NeonPattern.level("steady", t, 0.4)).is_equal(1.0)
		assert_float(NeonPattern.level("dead", t, 0.4)).is_equal(0.0)


func test_blink_and_buzz_go_dark_and_come_back() -> void:
	for mode in ["blink", "buzz"]:
		var v := _samples(mode, 0.3, 30.0)
		assert_float(v.min()).override_failure_message(mode).is_less(0.2)
		assert_float(v.max()).override_failure_message(mode).is_equal(1.0)


func test_a_failing_sign_is_lit_most_of_the_time() -> void:
	var v := _samples("buzz", 0.6, 60.0)
	var lit := v.filter(func(x: float) -> bool: return x >= 0.8).size()
	assert_float(float(lit) / v.size()).is_greater(0.7)


func test_bulb_groups_take_turns() -> void:
	for t in [0.1, 0.6, 1.1, 9.3]:
		var a := NeonPattern.bulbs(0, t, 0.2)
		var b := NeonPattern.bulbs(1, t, 0.2)
		assert_float(maxf(a, b)).is_equal(1.0)
		assert_float(minf(a, b)).is_less(0.5)


func test_never_more_than_three_flashes_a_second() -> void:
	for mode in NeonPattern.MODES:
		for k in 10:
			assert_int(_worst_flashes(_samples(mode, k / 10.0, 40.0))).override_failure_message(mode).is_less_equal(3)
	# Even with settings that ask for a strobe.
	var v: Array[float] = []
	for i in 500:
		v.append(NeonPattern.level("blink", i * STEP, 0.0, {"blink_on": 0.05, "blink_off": 0.05}))
	assert_int(_worst_flashes(v)).is_less_equal(3)
