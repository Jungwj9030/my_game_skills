extends GdUnitTestSuite
## Tests for when street lamps and flashlights come on ([method Look.lamp_level]).

const FROM := 0.2
const FULL := 0.5


func test_lamps_are_off_by_day() -> void:
	assert_float(Look.lamp_level(0.0, FROM, FULL)).is_equal(0.0)
	assert_float(Look.lamp_level(FROM - 0.01, FROM, FULL)).is_equal(0.0)


func test_lamps_come_on_during_sunset_and_brighten() -> void:
	var early := Look.lamp_level(FROM, FROM, FULL)
	var later := Look.lamp_level(0.35, FROM, FULL)
	assert_float(early).is_greater(0.0)
	assert_float(later).is_greater(early)


func test_lamps_are_full_from_mid_sunset_through_night() -> void:
	assert_float(Look.lamp_level(FULL, FROM, FULL)).is_equal_approx(1.0, 0.001)
	assert_float(Look.lamp_level(1.0, FROM, FULL)).is_equal(1.0)


func test_equal_thresholds_do_not_divide_by_zero() -> void:
	assert_float(Look.lamp_level(FROM, FROM, FROM)).is_between(0.0, 1.0)
	assert_float(Look.lamp_level(1.0, FROM, FROM)).is_equal(1.0)
