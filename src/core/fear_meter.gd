class_name FearMeter
extends RefCounted
## How scared the player should feel right now (공포, 0 … 1), for the
## heartbeat, breathing, the dark edges and the drained colours — look and
## sound only, never rules.
##
## Built from what is close: each hunting zombie within [member radius]
## counts more the nearer it is (a zombie at arm's length counts fully,
## one at the edge barely), being grabbed is full fear, and low health and
## night add a floor. The level rises fast and falls slowly, so a scare
## lingers. Numbers come from "fear" in game_balance.json. Unit-tested.

var radius := 9.0
## Weighted zombies that make full fear.
var full_at := 2.2
var night_floor := 0.12
var low_hp_floor := 0.45
var low_hp_ratio := 0.35
var rise := 3.0
var fall := 0.35
var level := 0.0


static func from_defs(defs: Dictionary) -> FearMeter:
	var f := FearMeter.new()
	f.radius = float(defs.get("radius", f.radius))
	f.full_at = maxf(float(defs.get("full_at", f.full_at)), 0.1)
	f.night_floor = float(defs.get("night_floor", f.night_floor))
	f.low_hp_floor = float(defs.get("low_hp_floor", f.low_hp_floor))
	f.low_hp_ratio = float(defs.get("low_hp_ratio", f.low_hp_ratio))
	f.rise = float(defs.get("rise_per_second", f.rise))
	f.fall = float(defs.get("fall_per_second", f.fall))
	return f


## The fear the moment calls for. [param dists]: distances (m) to zombies
## that hunt the player (or are close enough to). [param hp_ratio] 0 … 1.
func target(dists: Array, hp_ratio: float, night: bool, grabbed: bool) -> float:
	if grabbed:
		return 1.0
	var w := 0.0
	for d in dists:
		var k := 1.0 - clampf(float(d) / radius, 0.0, 1.0)
		w += k * k
	var t := clampf(w / full_at, 0.0, 1.0)
	if night:
		t = maxf(t, night_floor)
	if hp_ratio < low_hp_ratio:
		t = maxf(t, low_hp_floor)
	return t


## Moves [member level] toward [method target] (fast up, slow down) and returns it.
func update(dists: Array, hp_ratio: float, night: bool, grabbed: bool, delta: float) -> float:
	var t := target(dists, hp_ratio, night, grabbed)
	level = move_toward(level, t, (rise if t > level else fall) * delta)
	return level


## Heartbeat speed (pitch multiplier of the loop): calm 0.85 … panic 1.6.
func heart_rate() -> float:
	return lerpf(0.85, 1.6, level)
