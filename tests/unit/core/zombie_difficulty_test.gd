extends GdUnitTestSuite
## Tests for ZombieDifficulty: levels from the balance block, fallbacks,
## cycling, how it scales TeamScaling, and that 쉬움 is really easier.

const DEFS := {"levels": {
	"easy": {"name": "쉬움", "zombies": 0.75, "specials": 0.5, "zombie_hp": 0.8, "zombie_damage": 0.75, "boss_hp": 0.7, "xp": 0.8},
	"normal": {"name": "보통"},
	"hard": {"name": "어려움", "zombies": 1.2, "specials": 1.25, "zombie_hp": 1.15, "zombie_damage": 1.15, "boss_hp": 1.2, "xp": 1.3},
}}
const TEAM := {"by_size": {"4": {"zombies": 1.0, "zombie_hp": 1.0, "zombie_damage": 1.0, "kill_goals": 1.0, "boss_hp": 1.0}}}


func test_reads_a_level() -> void:
	var z := ZombieDifficulty.from_defs(DEFS, "easy")
	assert_str(z.id).is_equal("easy")
	assert_str(z.display_name).is_equal("쉬움")
	assert_float(z.zombies).is_equal(0.75)
	assert_float(z.specials).is_equal(0.5)
	assert_float(z.xp).is_equal(0.8)


func test_missing_fields_are_normal() -> void:
	var z := ZombieDifficulty.from_defs(DEFS, "normal")
	assert_float(z.zombies).is_equal(1.0)
	assert_float(z.specials).is_equal(1.0)
	assert_float(z.zombie_hp).is_equal(1.0)
	assert_float(z.boss_hp).is_equal(1.0)


func test_unknown_level_gives_normal() -> void:
	assert_str(ZombieDifficulty.from_defs(DEFS, "nightmare").id).is_equal("normal")
	assert_str(ZombieDifficulty.from_defs({}, "hard").id).is_equal("normal")


func test_cycles_easy_normal_hard() -> void:
	assert_str(ZombieDifficulty.next_id("easy")).is_equal("normal")
	assert_str(ZombieDifficulty.next_id("normal")).is_equal("hard")
	assert_str(ZombieDifficulty.next_id("hard")).is_equal("easy")
	assert_str(ZombieDifficulty.next_id("??")).is_equal("normal")


func test_normal_leaves_scaling_alone() -> void:
	var sc := TeamScaling.from_defs(TEAM, 4)
	ZombieDifficulty.from_defs(DEFS, "normal").apply(sc)
	assert_int(sc.counts({"normal": 56, "brute": 8})["brute"]).is_equal(8)
	assert_int(sc.count(56)).is_equal(56)


func test_easy_cuts_big_zombies_more_than_normal_ones() -> void:
	var sc := TeamScaling.from_defs(TEAM, 4)
	ZombieDifficulty.from_defs(DEFS, "easy").apply(sc)
	var c := sc.counts({"normal": 56, "runner": 24, "brute": 8, "screamer": 5, "stinker": 3})
	assert_int(c["normal"]).is_equal(42)
	assert_int(c["runner"]).is_equal(18)
	assert_int(c["brute"]).is_equal(3)
	assert_int(c["stinker"]).is_equal(1)
	assert_float(sc.hp_mul).is_equal_approx(0.8, 0.0001)
	assert_float(sc.damage_mul).is_equal_approx(0.75, 0.0001)
	assert_float(sc.boss_hp_mul).is_equal_approx(0.7, 0.0001)
	# Kill goals follow the zombie count so they stay reachable.
	assert_int(sc.kill_goal(20)).is_equal(15)


func test_a_planned_special_never_drops_to_zero() -> void:
	var sc := TeamScaling.from_defs(TEAM, 4)
	sc.special_mul = 0.1
	assert_int(sc.count_of("brute", 1)).is_equal(1)
	assert_int(sc.count_of("brute", 0)).is_equal(0)


func test_hard_adds_to_the_team_scaling() -> void:
	var sc := TeamScaling.from_defs(TEAM, 4)
	sc.zombie_mul = 0.85
	ZombieDifficulty.from_defs(DEFS, "hard").apply(sc)
	assert_float(sc.zombie_mul).is_equal_approx(1.02, 0.0001)
	assert_int(sc.count_of("brute", 8)).is_equal(10)


func test_balance_file_easy_is_easier_and_normal_is_unchanged() -> void:
	var f := FileAccess.open("res://assets/data/game_balance.json", FileAccess.READ)
	var defs: Dictionary = JSON.parse_string(f.get_as_text())["zombie_difficulty"]
	var easy := ZombieDifficulty.from_defs(defs, "easy")
	var normal := ZombieDifficulty.from_defs(defs, "normal")
	var hard := ZombieDifficulty.from_defs(defs, "hard")
	# 보통 is the game as designed: picking it changes nothing.
	for v in [normal.zombies, normal.specials, normal.zombie_hp, normal.zombie_damage, normal.boss_hp, normal.xp]:
		assert_float(v).is_equal(1.0)
	assert_float(easy.zombies).is_less(1.0)
	assert_float(easy.specials).is_less(1.0)
	assert_float(easy.zombie_damage).is_less(1.0)
	assert_float(hard.zombie_hp).is_greater(1.0)
	assert_float(easy.xp).is_less(hard.xp)
