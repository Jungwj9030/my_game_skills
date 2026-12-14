extends GdUnitTestSuite
## Tests for DayGoals: progress, completion, rewards reported once.

func _goals() -> DayGoals:
	return DayGoals.from_defs([
		{"kind": "collect", "item": "planks", "count": 3, "text": "판자", "reward": {"ammo": 4}},
		{"kind": "kill", "count": 2, "text": "처치", "reward": {}},
		{"kind": "board", "count": 1, "text": "막기", "reward": {}},
		{"kind": "supply", "count": 1, "text": "보급", "reward": {}},
	])


func test_collect_completes_at_count_and_ignores_other_items() -> void:
	var g := _goals()
	g.on_found("food", 5)
	g.on_found("planks", 2)
	assert_bool(g.goals[0]["done"]).is_false()
	g.on_found("planks", 1)
	assert_bool(g.goals[0]["done"]).is_true()


func test_goal_completed_signal_fires_once() -> void:
	var g := _goals()
	var fired := [0]
	g.goal_completed.connect(func(_goal: Dictionary) -> void: fired[0] += 1)
	g.on_kill()
	g.on_kill()
	g.on_kill()
	assert_int(fired[0]).is_equal(1)
	assert_int(g.goals[1]["progress"]).is_equal(2)


func test_board_needs_every_opening() -> void:
	var g := _goals()
	g.on_boarded(0)
	assert_bool(g.goals[2]["done"]).is_false()
	g.on_boarded(1)
	assert_bool(g.goals[2]["done"]).is_true()


func test_supply_and_done_count() -> void:
	var g := _goals()
	g.on_supply_opened()
	assert_bool(g.goals[3]["done"]).is_true()
	assert_int(g.done_count()).is_equal(1)


func test_from_defs_does_not_share_state_with_defs() -> void:
	var defs := [{"kind": "kill", "count": 1, "text": "x", "reward": {}}]
	var g := DayGoals.from_defs(defs)
	g.on_kill()
	assert_bool(defs[0].has("done")).is_false()


func test_craft_goal_counts_workbench_items() -> void:
	var g := DayGoals.from_defs([{"kind": "craft", "count": 2, "text": "만들기"}])
	g.on_crafted()
	assert_int(g.done_count()).is_equal(0)
	g.on_crafted()
	assert_int(g.done_count()).is_equal(1)
