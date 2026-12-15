extends GdUnitTestSuite
## Tests for TeamScaling: bigger teams face more and tougher zombies, solo
## still meets every zombie type, missing sizes fall back.

const DEFS := {"by_size": {
	"1": {"zombies": 0.4, "zombie_hp": 0.8, "zombie_damage": 0.85, "kill_goals": 0.5, "start_bonus": {"adrenaline": 1}},
	"2": {"zombies": 0.6, "zombie_hp": 0.9},
	"4": {"zombies": 1.0, "zombie_hp": 1.0},
}}


func test_bigger_team_means_more_zombies() -> void:
	var solo := TeamScaling.from_defs(DEFS, 1)
	var duo := TeamScaling.from_defs(DEFS, 2)
	var full := TeamScaling.from_defs(DEFS, 4)
	assert_int(solo.count(30)).is_equal(12)
	assert_int(duo.count(30)).is_equal(18)
	assert_int(full.count(30)).is_equal(30)
	assert_float(solo.hp_mul).is_less(full.hp_mul)


func test_scaled_count_never_drops_a_planned_zombie_type_to_zero() -> void:
	var solo := TeamScaling.from_defs(DEFS, 1)
	assert_int(solo.count(1)).is_equal(1)
	assert_int(solo.count(0)).is_equal(0)
	var c := solo.counts({"normal": 30, "brute": 1, "screamer": 0})
	assert_int(int(c["normal"])).is_equal(12)
	assert_int(int(c["brute"])).is_equal(1)
	assert_int(int(c["screamer"])).is_equal(0)


func test_missing_size_uses_nearest_smaller_row() -> void:
	var trio := TeamScaling.from_defs(DEFS, 3)
	assert_float(trio.zombie_mul).is_equal(0.6)
	assert_int(trio.size).is_equal(3)


func test_kill_goal_and_start_bonus() -> void:
	var solo := TeamScaling.from_defs(DEFS, 1)
	assert_int(solo.kill_goal(12)).is_equal(6)
	assert_int(solo.kill_goal(1)).is_equal(1)
	assert_int(int(solo.start_bonus["adrenaline"])).is_equal(1)
	# kill_goals falls back to the zombie multiplier.
	assert_float(TeamScaling.from_defs(DEFS, 2).kill_goal_mul).is_equal(0.6)


func test_size_is_clamped() -> void:
	assert_int(TeamScaling.from_defs(DEFS, 9).size).is_equal(4)
	assert_int(TeamScaling.from_defs(DEFS, 0).size).is_equal(1)


func test_balance_file_rows_grow_with_team_size() -> void:
	var defs := Balance.load_file().dict("team_scaling")
	var prev := 0.0
	for n in range(1, 5):
		var t := TeamScaling.from_defs(defs, n)
		assert_float(t.zombie_mul).is_greater(prev)
		prev = t.zombie_mul
