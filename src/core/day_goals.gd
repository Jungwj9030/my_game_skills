class_name DayGoals
extends RefCounted
## "오늘의 목표": a short list of goals for one day that point a new player at
## something to do, each paying a small reward into the team stash.
##
## Goal kinds (from "day_goals" in game_balance.json):
## [br]- collect: find [code]count[/code] of [code]item[/code] by searching today
## [br]- kill: kill [code]count[/code] zombies today
## [br]- board: every safehouse opening has at least [code]count[/code] planks
## [br]- supply: open today's supply crate
## [br]- craft: make [code]count[/code] things at the workbench today
## Goals only complete during the day they belong to.

signal goal_completed(goal: Dictionary)

## Each goal: {kind, item, count, text, reward: {item: n}, progress, done}.
var goals: Array[Dictionary] = []


## Builds today's goals from [param defs] (one day's array from the balance file).
static func from_defs(defs: Array) -> DayGoals:
	var g := DayGoals.new()
	for d in defs:
		var goal: Dictionary = (d as Dictionary).duplicate(true)
		goal["progress"] = 0
		goal["done"] = false
		g.goals.append(goal)
	return g


## Records [param amount] of [param item] found by searching.
func on_found(item: String, amount: int = 1) -> void:
	for goal in goals:
		if goal["kind"] == "collect" and goal.get("item", "") == item:
			_advance(goal, amount)


## Records one zombie kill.
func on_kill() -> void:
	for goal in goals:
		if goal["kind"] == "kill":
			_advance(goal, 1)


## Records that the supply crate was opened.
func on_supply_opened() -> void:
	for goal in goals:
		if goal["kind"] == "supply":
			_advance(goal, int(goal.get("count", 1)))


## Records one thing made at the workbench.
func on_crafted() -> void:
	for goal in goals:
		if goal["kind"] == "craft":
			_advance(goal, 1)


## Re-checks board goals against the fewest planks on any opening.
func on_boarded(min_planks: int) -> void:
	for goal in goals:
		if goal["kind"] == "board" and not goal["done"]:
			goal["progress"] = min_planks
			if min_planks >= int(goal.get("count", 1)):
				_finish(goal)


## Number of finished goals.
func done_count() -> int:
	var n := 0
	for goal in goals:
		if goal["done"]:
			n += 1
	return n


func _advance(goal: Dictionary, amount: int) -> void:
	if goal["done"]:
		return
	goal["progress"] = mini(int(goal["progress"]) + amount, int(goal.get("count", 1)))
	if int(goal["progress"]) >= int(goal.get("count", 1)):
		_finish(goal)


func _finish(goal: Dictionary) -> void:
	goal["done"] = true
	goal_completed.emit(goal)
