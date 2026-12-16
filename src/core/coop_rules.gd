class_name CoopRules
extends RefCounted
## Pure rules for the team-only actions (협동 행동), so they can be tested
## without a scene:
## - 업기: how fast a downed survivor bleeds out ([method bleed_mul]) and how
##   slowly the carrier walks ([method carry_speed_mul]).
## - 셔터: a heavy shutter only moves with [code]need[/code] people lifting
##   at once ([method shutter_rate]).
## - 담 넘기: where a boosted survivor lands across a building wall
##   ([method climb_landing]).
## Numbers: the "coop" block of game_balance.json.


## Bleed-out clock speed for a downed survivor: 0 inside a building (safe to
## treat), [code]carried_mul[/code] while on a teammate's back, and
## [code]zombie_mul[/code] faster for each zombie within reach (feeding).
static func bleed_mul(defs: Dictionary, in_shelter: bool, carried: bool, zombies_near: int) -> float:
	if in_shelter and not carried:
		return float(defs.get("bleed_shelter_mul", 0.0))
	var m := 1.0
	if carried:
		m *= float(defs.get("bleed_carried_mul", 0.5))
	if zombies_near > 0:
		m *= 1.0 + float(defs.get("bleed_zombie_mul", 1.0)) * mini(zombies_near, 3)
	return m


## Walking speed multiplier while carrying someone.
static func carry_speed_mul(defs: Dictionary) -> float:
	return clampf(float(defs.get("carry_speed_mul", 0.6)), 0.1, 1.0)


## Progress per second on a heavy shutter (1 = [code]shutter_seconds[/code]
## to open) with [param holders] people lifting it. Under
## [code]shutter_need[/code] it does not move at all; each extra pair of
## hands adds [code]shutter_extra_holder[/code].
static func shutter_rate(defs: Dictionary, holders: int) -> float:
	var need := int(defs.get("shutter_need", 2))
	if holders < need:
		return 0.0
	var secs := maxf(float(defs.get("shutter_seconds", 3.5)), 0.1)
	return (1.0 + float(defs.get("shutter_extra_holder", 0.35)) * (holders - need)) / secs


## Where someone boosted over the wall of building [param rect] (wall
## thickness [param wall]) from [param p] lands: straight across the
## nearest side, [param depth] past it. Returns Vector2.INF when [param p] is
## not within [param reach] of a side (or is past the corners).
static func climb_landing(rect: Rect2, wall: float, p: Vector2, reach: float, depth: float) -> Vector2:
	var inside := rect.has_point(p)
	var best := INF
	var out := Vector2.INF
	# Distances to the four sides, measured only beside the side's length.
	var sides := [
		[absf(p.y - rect.position.y), p.x, rect.position.x, rect.end.x, Vector2(0, -1), rect.position.y],
		[absf(p.y - rect.end.y), p.x, rect.position.x, rect.end.x, Vector2(0, 1), rect.end.y],
		[absf(p.x - rect.position.x), p.y, rect.position.y, rect.end.y, Vector2(-1, 0), rect.position.x],
		[absf(p.x - rect.end.x), p.y, rect.position.y, rect.end.y, Vector2(1, 0), rect.end.x],
	]
	for sd in sides:
		var d := float(sd[0])
		var along := float(sd[1])
		if d > reach + wall or along < float(sd[2]) + 0.4 or along > float(sd[3]) - 0.4 or d >= best:
			continue
		best = d
		var n: Vector2 = sd[4]
		# Outward normal n: inside lands outside (+n), outside lands inside (-n).
		var line := float(sd[5])
		var dir := n if inside else -n
		var off := wall + depth
		if n.x == 0.0:
			out = Vector2(along, line + dir.y * off)
		else:
			out = Vector2(line + dir.x * off, along)
	return out
