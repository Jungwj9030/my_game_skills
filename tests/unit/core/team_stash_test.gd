extends GdUnitTestSuite
## Tests for TeamStash.

func test_start_stash_comes_from_balance() -> void:
	var b := Balance.from_dict({"start_stash": {"food": 2, "ammo": 5}})
	var s := TeamStash.from_balance(b)
	assert_int(s.count("food")).is_equal(2)
	assert_int(s.count("ammo")).is_equal(5)
	assert_int(s.count("med")).is_equal(0)


func test_take_fails_when_empty() -> void:
	var s := TeamStash.new()
	assert_bool(s.take("planks")).is_false()
	s.add("planks", 1)
	assert_bool(s.take("planks")).is_true()
	assert_int(s.count("planks")).is_equal(0)


func test_unknown_item_is_ignored() -> void:
	var s := TeamStash.new()
	s.add("gold", 3)
	assert_int(s.count("gold")).is_equal(0)
