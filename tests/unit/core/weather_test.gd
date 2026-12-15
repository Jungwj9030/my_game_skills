extends GdUnitTestSuite
## Tests for Weather: weighted pick skips unknown and zero kinds, and a kind
## reads its multipliers from the balance block.

const KINDS := {"clear": {"name": "맑음"}, "rain": {"name": "폭우", "rain": true, "fill_mul": 0.7},
	"fog": {"name": "짙은 안개", "sight_mul": 0.6}}


func test_pick_only_from_positive_known_kinds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 50:
		var id := Weather.pick({"rain": 1.0, "snow": 5.0, "fog": 0.0}, KINDS, rng)
		assert_str(id).is_equal("rain")


func test_pick_falls_back_to_clear() -> void:
	var rng := RandomNumberGenerator.new()
	assert_str(Weather.pick({}, KINDS, rng)).is_equal("clear")


func test_pick_mixes_kinds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var seen := {}
	for i in 60:
		seen[Weather.pick({"clear": 1.0, "rain": 1.0, "fog": 1.0}, KINDS, rng)] = true
	assert_int(seen.size()).is_equal(3)


func test_multipliers() -> void:
	var w := Weather.of("rain", KINDS)
	assert_str(w.label()).is_equal("폭우")
	assert_bool(w.is_raining()).is_true()
	assert_float(w.mul("fill_mul")).is_equal_approx(0.7, 0.001)
	assert_float(w.mul("sight_mul")).is_equal(1.0)
	assert_str(Weather.of("hail", KINDS).id).is_equal("clear")
