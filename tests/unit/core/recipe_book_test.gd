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


## Every recipe in the real balance file uses known items, makes something
## and names a real weapon, armour or trap kind.
func test_balance_file_recipes_are_complete() -> void:
	var bal := Balance.load_file()
	var book := RecipeBook.from_defs(bal.dict("recipes"))
	assert_int(book.order.size()).is_greater_equal(15)
	for id in book.order:
		var r := book.get_recipe(id)
		for item in book.cost(id):
			assert_bool(TeamStash.ITEMS.has(item)).override_failure_message("%s cost %s" % [id, item]).is_true()
		for item in r.get("makes", {}):
			assert_bool(TeamStash.ITEMS.has(item)).override_failure_message("%s makes %s" % [id, item]).is_true()
		var wid := str(r.get("weapon", ""))
		if wid != "":
			var known := bal.dict("weapons").has(wid) or bal.dict("armor").has(wid)
			assert_bool(known).override_failure_message("%s weapon %s" % [id, wid]).is_true()
		if r.has("trap"):
			assert_bool(bal.dict("traps").has(str(r["trap"]))).override_failure_message(id).is_true()
		if r.has("furniture"):
			assert_bool(ShelterKit.PIECES.has(str(r["furniture"]))).override_failure_message(id).is_true()
		var does_something := r.has("makes") or wid != "" or r.has("trap") or r.has("furniture")
		assert_bool(does_something).override_failure_message(id).is_true()


func test_balance_file_has_many_weapons_with_noise() -> void:
	var w := Balance.load_file().dict("weapons")
	var melee := 0
	var guns := 0
	for id in w:
		var d: Dictionary = w[id]
		assert_bool(d.has("noise")).override_failure_message(id).is_true()
		if d["slot"] == "melee":
			melee += 1
		else:
			guns += 1
	assert_int(melee).is_greater_equal(7)
	assert_int(guns).is_greater_equal(6)


func test_shown_hides_unearned_blueprints() -> void:
	var b := RecipeBook.from_defs({"a": {}, "gun": {"blueprint": true}, "c": {}})
	assert_array(b.shown([])).is_equal(["a", "c"])
	assert_array(b.shown(["gun"])).is_equal(["a", "gun", "c"])


func test_step_choice_walks_only_what_can_be_made() -> void:
	var shown := ["a", "b", "c", "d"]
	assert_str(RecipeBook.step_choice("a", 1, shown, ["a", "c"])).is_equal("c")
	assert_str(RecipeBook.step_choice("c", 1, shown, ["a", "c"])).is_equal("a")
	assert_str(RecipeBook.step_choice("a", -1, shown, ["a", "c"])).is_equal("c")


func test_step_choice_from_an_unready_recipe_goes_to_the_next_ready_one() -> void:
	var shown := ["a", "b", "c", "d"]
	assert_str(RecipeBook.step_choice("b", 1, shown, ["a", "d"])).is_equal("d")
	assert_str(RecipeBook.step_choice("b", -1, shown, ["a", "d"])).is_equal("a")


func test_step_choice_falls_back_to_everything_when_nothing_is_ready() -> void:
	assert_str(RecipeBook.step_choice("b", 1, ["a", "b", "c"], [])).is_equal("c")
	assert_str(RecipeBook.step_choice("x", 1, [], [])).is_equal("x")
