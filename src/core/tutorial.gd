class_name Tutorial
extends RefCounted
## First-run guide (처음 하는 사람을 위한 안내): a short list of steps shown one
## at a time — each ticks off when the player actually does it — plus one-shot
## tips that pop up the first time something happens (first night, first
## infection, a teammate down ...). Pure rules, unit-tested; [Game] reports
## what the player did with [method did] and asks for tips with [method tip].
##
## Data ("tutorial" in game_balance.json):
## [br]- [code]steps[/code]: [{id, text}] in order; [code]id[/code] is the action that completes it
## [br]- [code]tips[/code]: {tip id: text}
## Usage: `var t := Tutorial.from_defs(defs, roster.tips_seen)`, then
## `t.did("move")`, `var text := t.tip("first_night")`.

signal step_done(step: Dictionary)
signal finished

var steps: Array = []
var index := 0
var tips: Dictionary = {}
## Tip ids already shown (shared with the save so tips never repeat).
var seen: Array[String] = []
var skipped := false


## Builds a guide from the "tutorial" block. [param p_seen] is the saved list
## of tips already shown (kept by reference so it fills as tips show).
static func from_defs(defs: Dictionary, p_seen: Array[String] = []) -> Tutorial:
	var t := Tutorial.new()
	for s in defs.get("steps", []):
		if s is Dictionary and str(s.get("id", "")) != "":
			t.steps.append(s)
	t.tips = defs.get("tips", {})
	t.seen = p_seen
	return t


## The step being shown ({} when the guide is over).
func current() -> Dictionary:
	if skipped or index >= steps.size():
		return {}
	return steps[index]


## True once every step is done or the guide was skipped.
func is_done() -> bool:
	return skipped or index >= steps.size()


## The player did [param action]. Completes the current step when it matches
## (steps are done in order; doing a later one early does not count yet).
## Returns true when a step completed.
func did(action: String) -> bool:
	var cur := current()
	if cur.is_empty() or str(cur.get("id", "")) != action:
		return false
	index += 1
	step_done.emit(cur)
	if is_done():
		finished.emit()
	return true


## Ends the guide now.
func skip() -> void:
	if is_done():
		return
	skipped = true
	finished.emit()


## Text of tip [param id] the first time it is asked for, "" after that (or
## when there is no such tip).
func tip(id: String) -> String:
	if seen.has(id) or not tips.has(id):
		return ""
	seen.append(id)
	return str(tips[id])
