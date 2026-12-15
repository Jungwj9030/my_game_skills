class_name BossAggro
extends RefCounted
## Who a boss zombie is after (어그로), and who it will be after next.
##
## Every hit on the boss adds threat to the survivor who landed it: hits from
## the front add more than their damage, hits from behind less. Every
## [member switch_seconds] the boss picks the survivor with the most threat.
## [member warn_seconds] before that, the next target is locked in and
## announced, so the team can plan: one survivor holds the boss's attention
## from the front while the others strike its back.
## When the current target goes down, the boss switches at once.
##
## Survivors are plain ints (team slot), so this is pure and unit-tested.
## Numbers come from "boss" in game_balance.json.

var switch_seconds := 12.0
var warn_seconds := 4.0
## Threat kept after each switch (0 = everyone starts fresh).
var keep_ratio := 0.3
var front_threat := 1.5
var back_threat := 0.5

## Current target slot (-1 = none).
var target := -1
## Announced next target (-1 while no warning is up).
var next_target := -1
## Seconds until the next switch.
var time_left := 0.0
var threat: Dictionary = {}


## Builds aggro rules from the "boss" block.
static func from_defs(defs: Dictionary) -> BossAggro:
	var a := BossAggro.new()
	a.switch_seconds = maxf(float(defs.get("aggro_seconds", 12.0)), 1.0)
	a.warn_seconds = clampf(float(defs.get("aggro_warn_seconds", 4.0)), 0.0, a.switch_seconds)
	a.keep_ratio = float(defs.get("aggro_keep_ratio", 0.3))
	a.front_threat = float(defs.get("front_threat", 1.5))
	a.back_threat = float(defs.get("back_threat", 0.5))
	a.time_left = a.switch_seconds
	return a


## Starts on [param slot] (usually the nearest survivor).
func start(slot: int) -> void:
	target = slot
	next_target = -1
	time_left = switch_seconds


## Records a hit of [param damage] by [param slot]; [param from_behind] hits
## add less threat.
func on_hit(slot: int, damage: float, from_behind: bool) -> void:
	if slot < 0 or damage <= 0.0:
		return
	var k := back_threat if from_behind else front_threat
	threat[slot] = float(threat.get(slot, 0.0)) + damage * k


## Advances the clock by [param delta]. [param standing] lists the slots that
## can be targeted (not downed). Returns "warn" when the next target was just
## announced, "switch" when the target just changed, else "".
func tick(delta: float, standing: Array) -> String:
	if standing.is_empty():
		return ""
	if not standing.has(target):
		target = pick(standing, -1)
		next_target = -1
		time_left = switch_seconds
		_decay()
		return "switch"
	time_left -= delta
	if next_target == -1 and time_left <= warn_seconds:
		next_target = pick(standing, target)
		return "warn"
	if time_left <= 0.0:
		var changed := next_target != target
		target = next_target if standing.has(next_target) else pick(standing, target)
		next_target = -1
		time_left = switch_seconds
		_decay()
		return "switch" if changed else ""
	return ""


## The slot in [param standing] with the most threat; ties keep
## [param current], then the lowest slot.
func pick(standing: Array, current: int) -> int:
	var best := -1
	var best_t := -1.0
	for slot in standing:
		var t := float(threat.get(slot, 0.0))
		if t > best_t or (is_equal_approx(t, best_t) and slot == current):
			best_t = t
			best = slot
	return best


func _decay() -> void:
	for k in threat:
		threat[k] = float(threat[k]) * keep_ratio
