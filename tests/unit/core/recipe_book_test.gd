extends GdUnitTestSuite
## Tests for RecipeBook: costs, shortfalls, crafting and profession bonuses.

const DEFS := {
	"bandage": {"name": "붕대", "cost": {"cloth": 2}, "makes": {"med": 1}, "bonus_by": {"nurse": 1}},
	"trap": {"name": "못 함정", "cost": {"scrap": 2, "planks": 1}, "trap": true},
}


func _stash(cloth: int, scrap: int, planks: int) -> TeamStash:
	var s := TeamStash.new()
	s.add("cloth", cloth)
	s.add("scrap", scrap)
	s.add("planks", planks)
	return s


func test_order_follows_definition() -> void:
	assert_array(RecipeBook.from_defs(DEFS).order).is_equal(["bandage", "trap"])


func test_missing_lists_shortfall() -> void:
	var b := RecipeBook.from_defs(DEFS)
	var m := b.missing(_stash(0, 1, 0), "trap")
	assert_int(int(m["scrap"])).is_equal(1)
	assert_int(int(m["planks"])).is_equal(1)
	assert_bool(b.can_craft(_stash(0, 1, 0), "trap")).is_false()


func test_craft_takes_cost_and_adds_output() -> void:
	var b := RecipeBook.from_defs(DEFS)
	var s := _stash(3, 0, 0)
	assert_bool(b.craft(s, "bandage")).is_true()
	assert_int(s.count("cloth")).is_equal(1)
	assert_int(s.count("med")).is_equal(1)


func test_craft_without_materials_changes_nothing() -> void:
	var b := RecipeBook.from_defs(DEFS)
	var s := _stash(1, 0, 0)
	assert_bool(b.craft(s, "bandage")).is_false()
	assert_int(s.count("cloth")).is_equal(1)
	assert_int(s.count("med")).is_equal(0)


func test_profession_bonus_adds_output() -> void:
	var b := RecipeBook.from_defs(DEFS)
	var s := _stash(2, 0, 0)
	b.craft(s, "bandage", "nurse")
	assert_int(s.count("med")).is_equal(2)


func test_trap_recipe_consumes_cost_only() -> void:
	var b := RecipeBook.from_defs(DEFS)
	var s := _stash(0, 2, 1)
	assert_bool(b.craft(s, "trap")).is_true()
	assert_int(s.count("scrap")).is_equal(0)
	assert_int(s.count("planks")).is_equal(0)


func test_unknown_recipe_cannot_be_crafted() -> void:
	assert_bool(RecipeBook.from_defs(DEFS).can_craft(_stash(9, 9, 9), "rocket")).is_false()
