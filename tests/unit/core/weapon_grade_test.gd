extends GdUnitTestSuite
## Tests for weapon grades and durability in Loadout, blueprint locks in
## RecipeBook and blueprints kept by CharacterProfile.

const WEAPONS := {
	"bat": {"slot": "melee", "tier": 1, "damage": 30.0},
	"axe": {"slot": "melee", "tier": 3, "damage": 80.0, "durability": 10.0},
	"pipe": {"slot": "melee", "tier": 2, "damage": 40.0},
	"pistol": {"slot": "gun", "tier": 1, "damage": 40.0},
	"vest": {"slot": "body", "tier": 2},
}
const GRADES := {
	"order": ["worn", "common", "good", "best"],
	"grades": {
		"worn": {"name": "낡은", "damage": 0.8, "durability": 0.5},
		"common": {"name": "보통", "damage": 1.0, "durability": 1.0},
		"good": {"name": "좋은", "damage": 1.25, "durability": 1.5},
		"best": {"name": "최상급", "damage": 1.5, "durability": 2.0},
	},
	"base_durability": {"melee": 20.0, "gun": 30.0},
	"starters": {"melee": "bat", "gun": "pistol"},
}


func _lo() -> Loadout:
	var l := Loadout.new(WEAPONS)
	l.configure_grades(GRADES)
	return l


func test_grade_scales_damage_and_durability() -> void:
	var l := _lo()
	assert_bool(l.offer("axe", "good")).is_true()
	assert_float(l.stat("melee", "damage")).is_equal_approx(100.0, 0.001)
	assert_float(l.max_durability("axe", "good")).is_equal_approx(15.0, 0.001)
	assert_float(l.max_durability("pipe", "worn")).is_equal_approx(10.0, 0.001)
	assert_str(l.graded_name("melee")).is_equal("좋은 axe")


func test_weapon_breaks_back_to_starter() -> void:
	var l := _lo()
	l.offer("axe", "worn")
	assert_str(l.use("melee", 4.0)).is_equal("")
	assert_float(l.durability_ratio("melee")).is_equal_approx(0.2, 0.001)
	assert_str(l.use("melee", 1.0)).is_equal("axe")
	assert_str(l.melee).is_equal("bat")
	assert_str(l.use("melee", 100.0)).is_equal("")
	assert_float(l.durability_ratio("melee")).is_equal(1.0)


func test_good_grade_beats_one_tier_up_but_worn_does_not() -> void:
	var l := _lo()
	l.offer("pipe", "best")
	assert_bool(l.would_upgrade("axe", "worn")).is_false()
	assert_bool(l.would_upgrade("axe", "common")).is_false()
	assert_bool(l.would_upgrade("axe", "good")).is_true()


func test_nearly_broken_weapon_is_replaced_by_same_kind() -> void:
	var l := _lo()
	l.offer("pipe", "common")
	assert_bool(l.would_upgrade("pipe", "common")).is_false()
	l.use("melee", 18.0)
	assert_bool(l.would_upgrade("pipe", "common")).is_true()


func test_armour_and_starters_never_break() -> void:
	var l := _lo()
	l.offer("vest")
	assert_str(l.use("body", 999.0)).is_equal("")
	assert_str(l.body).is_equal("vest")
	assert_float(l.max_durability("bat", "best")).is_equal(0.0)


func test_blueprint_lock_and_profile_keeps_them() -> void:
	var book := RecipeBook.from_defs({"bandage": {"cost": {}}, "crossbow": {"cost": {}, "blueprint": true},
		"sledge": {"cost": {}, "blueprint": true}})
	assert_array(book.blueprint_ids()).is_equal(["crossbow", "sledge"])
	assert_bool(book.locked("bandage", [])).is_false()
	assert_bool(book.locked("crossbow", [])).is_true()
	assert_bool(book.locked("crossbow", ["crossbow"])).is_false()
	var c := CharacterProfile.create("c1", "김하나", "carpenter")
	assert_bool(c.learn("crossbow")).is_true()
	assert_bool(c.learn("crossbow")).is_false()
	var rng := RandomNumberGenerator.new()
	assert_str(c.pick_new_blueprint(book.blueprint_ids(), rng)).is_equal("sledge")
	c.learn("sledge")
	assert_str(c.pick_new_blueprint(book.blueprint_ids(), rng)).is_equal("")
	var back := CharacterProfile.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	assert_array(back.blueprints).is_equal(["crossbow", "sledge"])


func test_balance_file_grades_and_blueprints() -> void:
	var b := Balance.load_file()
	var g := b.dict("weapon_grades")
	assert_int((g.get("order", []) as Array).size()).is_equal(4)
	for id in g["order"]:
		assert_bool((g["grades"] as Dictionary).has(id)).is_true()
	var book := RecipeBook.from_defs(b.dict("recipes"))
	assert_int(book.blueprint_ids().size()).is_greater_equal(5)
	for src in (g.get("drops", {}) as Dictionary):
		for id in (g["drops"][src] as Dictionary):
			assert_bool((g["grades"] as Dictionary).has(id)).is_true()
