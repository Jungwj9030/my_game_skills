extends GdUnitTestSuite
## Tests for FearMeter: close hunters scare more than far ones, a grab is
## full fear, night and low health set a floor, and it rises fast but fades
## slowly.

const DEFS := {"radius": 10.0, "full_at": 2.0, "night_floor": 0.2, "low_hp_floor": 0.5, "low_hp_ratio": 0.3,
	"rise_per_second": 4.0, "fall_per_second": 0.5}


func test_closer_is_scarier() -> void:
	var f := FearMeter.from_defs(DEFS)
	assert_float(f.target([1.0], 1.0, false, false)).is_greater(f.target([6.0], 1.0, false, false))
	assert_float(f.target([12.0], 1.0, false, false)).is_equal(0.0)


func test_many_close_is_full() -> void:
	var f := FearMeter.from_defs(DEFS)
	assert_float(f.target([0.5, 0.5, 1.0], 1.0, false, false)).is_equal(1.0)


func test_grab_is_full_fear() -> void:
	var f := FearMeter.from_defs(DEFS)
	assert_float(f.target([], 1.0, false, true)).is_equal(1.0)


func test_floors() -> void:
	var f := FearMeter.from_defs(DEFS)
	assert_float(f.target([], 1.0, true, false)).is_equal(0.2)
	assert_float(f.target([], 0.2, false, false)).is_equal(0.5)


func test_rises_fast_falls_slow() -> void:
	var f := FearMeter.from_defs(DEFS)
	f.update([], 1.0, false, true, 0.25)
	assert_float(f.level).is_equal(1.0)
	f.update([], 1.0, false, false, 1.0)
	assert_float(f.level).is_equal_approx(0.5, 0.001)
	assert_float(f.heart_rate()).is_greater(1.0)
