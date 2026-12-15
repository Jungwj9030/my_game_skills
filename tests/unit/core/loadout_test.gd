extends GdUnitTestSuite
## Tests for Loadout: slot upgrades by tier.

const WEAPONS := {
	"bat": {"slot": "melee", "tier": 1, "name": "야구방망이", "damage": 34},
	"pipe": {"slot": "melee", "tier": 2, "name": "쇠파이프", "damage": 48},
	"pistol": {"slot": "gun", "tier": 1, "name": "권총"},
	"shotgun": {"slot": "gun", "tier": 2, "name": "산탄총"},
	"firesuit": {"slot": "body", "tier": 1, "name": "소방복", "damage_taken": 0.85},
	"vest": {"slot": "body", "tier": 2, "name": "방탄복", "damage_taken": 0.6},
}


func test_higher_tier_replaces_slot() -> void:
	var l := Loadout.new(WEAPONS)
	assert_bool(l.offer("pipe")).is_true()
	assert_str(l.melee).is_equal("pipe")
	assert_str(l.gun).is_equal("pistol")


func test_same_or_lower_tier_is_refused() -> void:
	var l := Loadout.new(WEAPONS, "pipe")
	assert_bool(l.offer("bat")).is_false()
	assert_bool(l.offer("pipe")).is_false()
	assert_str(l.melee).is_equal("pipe")


func test_unknown_weapon_is_refused() -> void:
	var l := Loadout.new(WEAPONS)
	assert_bool(l.offer("laser")).is_false()


func test_stat_reads_equipped_weapon() -> void:
	var l := Loadout.new(WEAPONS)
	assert_float(l.stat("melee", "damage")).is_equal(34.0)
	l.offer("pipe")
	assert_float(l.stat("melee", "damage")).is_equal(48.0)
	assert_str(l.display_name("gun")).is_equal("권총")


func test_body_slot_starts_empty_and_takes_armor() -> void:
	var l := Loadout.new(WEAPONS)
	assert_str(l.body).is_equal("")
	assert_float(l.stat("body", "damage_taken", 1.0)).is_equal(1.0)
	assert_bool(l.offer("firesuit")).is_true()
	assert_bool(l.offer("vest")).is_true()
	assert_bool(l.offer("firesuit")).is_false()
	assert_str(l.in_slot("body")).is_equal("vest")
	assert_float(l.stat("body", "damage_taken", 1.0)).is_equal(0.6)
	assert_str(l.melee).is_equal("bat")


func test_equip_ignores_tier_but_not_the_same_weapon() -> void:
	var lo := Loadout.new(Balance.load_file().dict("weapons"), "pipe", "pistol")
	assert_bool(lo.equip("spear")).is_true()
	assert_str(lo.melee).is_equal("spear")
	assert_bool(lo.equip("spear")).is_false()
	assert_bool(lo.equip("nope")).is_false()


func test_ammo_of_reads_weapon_ammo() -> void:
	var lo := Loadout.new(Balance.load_file().dict("weapons"), "bat", "pistol")
	assert_str(lo.ammo_of("gun")).is_equal("ammo")
	assert_str(lo.ammo_of("melee")).is_equal("")
	lo.equip("crossbow")
	assert_str(lo.ammo_of("gun")).is_equal("bolts")
	lo.equip("chainsaw")
	assert_str(lo.ammo_of("melee")).is_equal("fuel")
