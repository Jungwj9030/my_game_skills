extends GdUnitTestSuite
## Tests for Loadout: slot upgrades by tier.

const WEAPONS := {
	"bat": {"slot": "melee", "tier": 1, "name": "야구방망이", "damage": 34},
	"pipe": {"slot": "melee", "tier": 2, "name": "쇠파이프", "damage": 48},
	"pistol": {"slot": "gun", "tier": 1, "name": "권총"},
	"shotgun": {"slot": "gun", "tier": 2, "name": "산탄총"},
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
