class_name WavePlan
extends RefCounted
## Turns a night's zombie counts into a timed spawn schedule.
##
## Spawns are spread evenly over [member spawn_fraction] of the night, starting
## after a quiet lead (the calm right after sunset, for the workbench and the
## last planks), and zombie types are interleaved so tougher ones arrive mixed in.

## Each entry: {"time": float seconds into the night, "type": String}.
var entries: Array[Dictionary] = []


## Builds the schedule for [param counts] (type → count) over a night of
## [param night_seconds], spawning during [param spawn_fraction] of it. The
## first spawn comes [param lead] seconds into the night (clamped so the whole
## window still fits before dawn).
static func build(counts: Dictionary, night_seconds: float, spawn_fraction: float, lead: float = 0.0) -> WavePlan:
	var plan := WavePlan.new()
	var remaining: Dictionary = {}
	var total := 0
	for t in counts:
		var c := int(counts[t])
		if c > 0:
			remaining[t] = c
			total += c
	if total == 0:
		return plan
	var window := maxf(night_seconds * clampf(spawn_fraction, 0.0, 1.0), 0.0)
	var start := clampf(lead, 0.0, maxf(night_seconds - window, 0.0))
	var step := window / float(total)
	var types: Array = remaining.keys()
	types.sort()
	var idx := 0
	var n := 0
	while n < total:
		var t: String = types[idx % types.size()]
		idx += 1
		if int(remaining[t]) <= 0:
			continue
		remaining[t] = int(remaining[t]) - 1
		plan.entries.append({"time": start + step * n, "type": t})
		n += 1
	return plan


## Number of scheduled zombies of [param type] (all types when empty).
func count(type: String = "") -> int:
	if type == "":
		return entries.size()
	var c := 0
	for e in entries:
		if e["type"] == type:
			c += 1
	return c


## Removes and returns entries due at or before [param elapsed] seconds.
func pop_due(elapsed: float) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	while not entries.is_empty() and float(entries[0]["time"]) <= elapsed:
		due.append(entries.pop_front())
	return due


## A gentler night for learning (첫 밤): every count × [code]defs.zombies[/code],
## and a type listed in [code]defs.types[/code] × its own factor on top. A
## count that was above 0 stays at least 1. Other keys are left alone.
static func soften(counts: Dictionary, defs: Dictionary) -> Dictionary:
	var out := counts.duplicate()
	var all := float(defs.get("zombies", 1.0))
	var per: Dictionary = defs.get("types", {})
	for t in out:
		var c := int(out[t])
		if c <= 0:
			continue
		out[t] = maxi(int(round(c * all * float(per.get(t, 1.0)))), 1)
	return out
