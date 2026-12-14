extends GdUnitTestSuite
## Tests for LootTable with a seeded RNG.

func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func test_single_item_table_always_returns_it() -> void:
	var t := LootTable.new({"food": 3}, _rng(1))
	for _i in 20:
		assert_str(t.roll()).is_equal("food")


func test_zero_weight_item_never_rolls() -> void:
	var t := LootTable.new({"food": 1, "ammo": 0}, _rng(7))
	for item in t.roll_many(50):
		assert_str(item).is_equal("food")


func test_empty_table_returns_nothing() -> void:
	var t := LootTable.new({}, _rng(1))
	assert_str(t.roll()).is_equal("")
	assert_array(t.roll_many(3)).is_empty()


func test_same_seed_gives_same_rolls() -> void:
	var a := LootTable.new({"food": 2, "med": 1, "ammo": 1}, _rng(42)).roll_many(10)
	var b := LootTable.new({"food": 2, "med": 1, "ammo": 1}, _rng(42)).roll_many(10)
	assert_array(a).is_equal(b)
