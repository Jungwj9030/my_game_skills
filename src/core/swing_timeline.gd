class_name SwingTimeline
extends RefCounted
## Timing of one melee swing, shared by the hit and the animation.
##
## A swing has four parts: wind-up (the weapon is drawn back; the blow has
## not landed yet), strike (a fast arc; the hit lands at its start), follow-
## through (the weapon carries on past the target) and recover (back to the
## ready pose). [method curve] gives the weapon's position along its arc:
## 0 ready, -1 fully drawn back, +1 at the end of the strike, a little past
## +1 in the follow-through, then back to 0.
## Durations come from "combat.swing" in game_balance.json; a weapon may set
## its own "windup". Pure rules, unit-tested.

var windup := 0.08
var strike := 0.07
var follow := 0.14
var recover := 0.2
## How far the follow-through carries past +1.
var overshoot := 0.2


## Builds the timeline for a weapon. [param defs] is "combat.swing";
## [param weapon_windup] (> 0) overrides the wind-up; [param heavy] uses the
## heavy-weapon durations; [param tired] slows the whole swing by "tired_slow"
## (a winded survivor visibly drags the weapon round).
static func make(defs: Dictionary, weapon_windup: float = 0.0, heavy: bool = false,
		tired: bool = false) -> SwingTimeline:
	var s := SwingTimeline.new()
	var pre := "heavy_" if heavy else ""
	s.windup = float(defs.get(pre + "windup", 0.14 if heavy else 0.08))
	if weapon_windup > 0.0:
		s.windup = weapon_windup
	s.strike = float(defs.get(pre + "strike", 0.09 if heavy else 0.07))
	s.follow = float(defs.get(pre + "follow", 0.18 if heavy else 0.14))
	s.recover = float(defs.get(pre + "recover", 0.26 if heavy else 0.2))
	s.overshoot = float(defs.get("overshoot", 0.2))
	if tired:
		var m := float(defs.get("tired_slow", 1.7))
		s.windup *= m
		s.strike *= m
		s.follow *= m
		s.recover *= m
	return s


## Seconds from the start of the swing until the blow lands.
func hit_time() -> float:
	return windup


## Whole swing length in seconds.
func length() -> float:
	return windup + strike + follow + recover


## Part of the swing at time [param t]: 0 wind-up, 1 strike, 2 follow-through,
## 3 recover, 4 done.
func part(t: float) -> int:
	if t < windup:
		return 0
	if t < windup + strike:
		return 1
	if t < windup + strike + follow:
		return 2
	if t < length():
		return 3
	return 4


## Weapon position along the arc at time [param t] (see class notes).
func curve(t: float) -> float:
	if t <= 0.0 or t >= length():
		return 0.0
	if t < windup:
		# Drawing back: fast at first, settling into the cocked pose.
		return -_ease_out(t / windup)
	t -= windup
	if t < strike:
		# The blow: accelerates through the target.
		return lerpf(-1.0, 1.0, _ease_in(t / strike))
	t -= strike
	if t < follow:
		var k := t / follow
		return 1.0 + overshoot * sin(k * PI * 0.5)
	t -= follow
	return (1.0 + overshoot) * (1.0 - _smooth(t / recover))


## 0..1 bump that peaks right as the blow lands (body drive, hip drop).
func drive(t: float) -> float:
	var centre := windup + strike * 0.5
	var width := strike + follow * 0.6
	return clampf(1.0 - absf(t - centre) / width, 0.0, 1.0)


static func _ease_out(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 - (1.0 - k) * (1.0 - k)


static func _ease_in(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k


static func _smooth(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)
