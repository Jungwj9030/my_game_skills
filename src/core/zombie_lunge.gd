class_name ZombieLunge
extends RefCounted
## A zombie's lunge (덮치기): when its target is a few metres away it crouches
## for [member windup] seconds (a hiss, the tell — roll now), then throws
## itself forward for [member dash] seconds at [member speed_mul] × its speed,
## then needs [member cooldown] seconds before the next one. Being hit during
## the windup cancels it (the caller calls [method cancel]).
## Numbers per zombie type: "lunge" inside game_balance.json "zombies.<type>".
## Pure rules, unit-tested.

enum Phase { READY, WINDUP, DASH, RECOVER }

var min_range := 1.1
var max_range := 3.4
var windup := 0.4
var dash := 0.32
var speed_mul := 3.2
var cooldown := 3.5
var grab_chance := 0.5
var phase := Phase.READY
var _t := 0.0


## A lunge from a type's "lunge" block, or null when the type has none.
static func from_defs(defs: Variant) -> ZombieLunge:
	if not (defs is Dictionary) or (defs as Dictionary).is_empty():
		return null
	var d: Dictionary = defs
	var l := ZombieLunge.new()
	l.min_range = float(d.get("min_range", l.min_range))
	l.max_range = float(d.get("max_range", l.max_range))
	l.windup = float(d.get("windup", l.windup))
	l.dash = float(d.get("dash", l.dash))
	l.speed_mul = float(d.get("speed_mul", l.speed_mul))
	l.cooldown = float(d.get("cooldown", l.cooldown))
	l.grab_chance = float(d.get("grab_chance", l.grab_chance))
	# Not all at once: the first lunge comes a little later for each zombie.
	return l


## True when a lunge may start at [param dist] metres from the target.
func can_start(dist: float) -> bool:
	return phase == Phase.READY and dist >= min_range and dist <= max_range


## Starts the windup (call when [method can_start]).
func start() -> void:
	phase = Phase.WINDUP
	_t = windup


## Stops a windup or dash (the zombie was hit, stunned or grabbed someone).
func cancel() -> void:
	if phase == Phase.WINDUP or phase == Phase.DASH:
		phase = Phase.RECOVER
		_t = cooldown


## Puts the lunge on cooldown for [param seconds] without starting it.
func hold_off(seconds: float) -> void:
	if phase == Phase.READY:
		phase = Phase.RECOVER
		_t = seconds


## Advances [param delta]. Returns the phase it moved into this tick, or -1.
func tick(delta: float) -> int:
	if phase == Phase.READY:
		return -1
	_t -= delta
	if _t > 0.0:
		return -1
	match phase:
		Phase.WINDUP:
			phase = Phase.DASH
			_t = dash
		Phase.DASH:
			phase = Phase.RECOVER
			_t = cooldown
		Phase.RECOVER:
			phase = Phase.READY
	return phase


## 0 … 1 through the windup (for the crouch pose).
func windup_ratio() -> float:
	return 1.0 - clampf(_t / maxf(windup, 0.001), 0.0, 1.0) if phase == Phase.WINDUP else 0.0
