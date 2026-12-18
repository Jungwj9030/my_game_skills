extends GdUnitTestSuite
## Tests for RunTwist: weighted roll, forcing, deck multipliers and the
## alert text.

const DEFS := {"kinds": {
	"blackout": {"weight": 1, "name": "정전", "street_lights": 0.0, "alert": "{place} 정전"},
	"relief": {"weight": 1, "name": "구호물자", "stash": true, "alert": "{stash}에 구호물자"},
	"off": {"weight": 0, "name": "없음"}}}


func test_roll_mixes_and_skips_zero_weight() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var seen := {}
	for i in 40:
		seen[RunTwist.roll(DEFS, rng).id] = true
	assert_bool(seen.has("blackout") and seen.has("relief")).is_true()
	assert_bool(seen.has("off")).is_false()


func test_forced_and_none() -> void:
	var rng := RandomNumberGenerator.new()
	assert_str(RunTwist.roll(DEFS, rng, "relief").id).is_equal("relief")
	var none := RunTwist.roll(DEFS, rng, "none")
	assert_str(none.id).is_equal("")
	assert_float(none.f("street_lights")).is_equal(1.0)


func test_forcing_keeps_rng_in_step() -> void:
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 8
	b.seed = 8
	RunTwist.roll(DEFS, a)
	RunTwist.roll(DEFS, b, "relief")
	assert_int(a.randi()).is_equal(b.randi())


func test_deck_multipliers() -> void:
	var t := RunTwist.of("x", {"x": {"deck_mul": {"heli": 3.0, "nope": 2.0}}})
	var deck := t.deck({"heli": 2, "rescue": 3})
	assert_float(float(deck["heli"])).is_equal(6.0)
	assert_float(float(deck["rescue"])).is_equal(3.0)
	assert_bool(deck.has("nope")).is_false()


func test_alert_fills_place_and_stash() -> void:
	var t := RunTwist.of("relief", DEFS["kinds"])
	assert_str(t.alert_text("서울", "행복마트")).is_equal("행복마트에 구호물자")
	assert_bool(t.flag("stash")).is_true()


func test_balance_twists_are_valid() -> void:
	var kinds: Dictionary = Balance.load_file().dict("run_twists").get("kinds", {})
	assert_int(kinds.size()).is_greater_equal(5)
	for k in kinds:
		assert_str(str(kinds[k].get("name", ""))).is_not_empty()
		assert_str(str(kinds[k].get("alert", ""))).is_not_empty()
