extends GdUnitTestSuite
## Tests for ZombieLoot: outfits carry what their job would, ammo comes in a
## stack, some bodies carry nothing, unknown outfits use "casual", and gear
## is rare.

const DEFS := {
	"names": {"soldier": "군인", "casual": "시민"},
	"outfits": {
		"soldier": {"chance": 1.0, "rolls": [2, 2], "items": {"ammo": 1}, "stack": {"ammo": 3},
			"gear_chance": 1.0, "gear": {"rifle": 1}},
		"doctor": {"chance": 1.0, "rolls": [1, 1], "items": {"med": 1}},
		"casual": {"chance": 1.0, "rolls": [1, 1], "items": {"food": 1}},
		"jogger": {"chance": 0.0, "rolls": [1, 1], "items": {"food": 1}},
	},
}


func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	return r


func test_soldier_carries_stacked_ammo_and_gear() -> void:
	var l := ZombieLoot.roll(DEFS, "soldier", _rng())
	assert_array(l["items"]).has_size(6)
	assert_array(l["items"]).contains_same(["ammo"])
	assert_str(str(l["gear"])).is_equal("rifle")
	assert_bool(ZombieLoot.has_any(l)).is_true()


func test_doctor_carries_meds() -> void:
	var l := ZombieLoot.roll(DEFS, "doctor", _rng())
	assert_array(l["items"]).contains_exactly(["med"])
	assert_str(str(l["gear"])).is_equal("")


func test_zero_chance_carries_nothing() -> void:
	var l := ZombieLoot.roll(DEFS, "jogger", _rng())
	assert_bool(ZombieLoot.has_any(l)).is_false()


func test_unknown_outfit_uses_casual() -> void:
	var l := ZombieLoot.roll(DEFS, "astronaut", _rng())
	assert_array(l["items"]).contains_exactly(["food"])
	assert_str(ZombieLoot.person(DEFS, "astronaut")).is_equal("시민")
	assert_str(ZombieLoot.person(DEFS, "soldier")).is_equal("군인")


func test_real_balance_soldiers_carry_more_ammo_than_students() -> void:
	var defs := Balance.load_file().dict("zombie_loot")
	var r := _rng()
	var ammo := {"soldier": 0, "student": 0}
	for outfit in ammo:
		for _k in 400:
			ammo[outfit] += (ZombieLoot.roll(defs, outfit, r)["items"] as Array).count("ammo")
	assert_int(ammo["soldier"]).is_greater(ammo["student"] * 3)
	assert_int(ammo["soldier"]).is_greater(0)
