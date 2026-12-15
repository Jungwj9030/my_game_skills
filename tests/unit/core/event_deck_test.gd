extends GdUnitTestSuite
## Tests for EventDeck: weighted picks, never the same event twice in a row.


func test_never_repeats_back_to_back() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var deck := EventDeck.new({"rescue": 3.0, "heli": 2.0, "horde_pass": 1.0}, rng)
	var prev := ""
	var seen := {}
	for k in 60:
		var e := deck.draw()
		assert_str(e).is_not_equal(prev)
		prev = e
		seen[e] = true
	assert_int(seen.size()).is_equal(3)


func test_single_event_and_empty_deck() -> void:
	var rng := RandomNumberGenerator.new()
	assert_str(EventDeck.new({"heli": 1.0}, rng).draw()).is_equal("heli")
	assert_str(EventDeck.new({"heli": 0.0, "_note": 1}, rng).draw()).is_equal("")
