class_name NeonPattern
extends RefCounted
## How brightly a neon sign (네온 간판) burns at a moment: steady, a sign that
## blinks on purpose, one with a broken transformer that stutters, or a dead
## tube. Pure function of the clock, so it needs no state and is unit-tested.
##
## Nothing here flashes more than three times a second (the usual
## photosensitivity limit), whatever the settings say.
## Usage: `var lit := NeonPattern.level("buzz", seconds, seed, balance.dict("neon"))`.

## Every way a sign can burn.
## steady  always on
## blink   whole sign on, then off, on purpose
## chase   letters steady, border bulbs take turns ([method bulbs])
## buzz    failing: now and then it stutters, and stays dim for a moment
## half    sign steady but one letter fails ([method letter])
## dead    never lights
const MODES := ["steady", "blink", "chase", "buzz", "half", "dead"]
## Shortest time between two flashes of one sign, in seconds (3 per second).
const MIN_PERIOD := 0.334


## 0 (off) … 1 (full) for a sign in [param mode] at [param t] seconds.
## [param phase] (0 … 1) keeps neighbours out of step. [param defs] is the
## "neon" block of game_balance.json.
static func level(mode: String, t: float, phase: float, defs: Dictionary = {}) -> float:
	match mode:
		"dead":
			return 0.0
		"blink":
			var on := float(defs.get("blink_on", 1.6))
			var period := maxf(on + float(defs.get("blink_off", 0.7)), MIN_PERIOD)
			return 1.0 if fposmod(t + phase * period, period) < on else 0.0
		"buzz":
			return _stutter(t, phase, defs)
	return 1.0


## Brightness of border bulb group [param group] (0 or 1) of a "chase" sign:
## the two groups take turns.
static func bulbs(group: int, t: float, phase: float, defs: Dictionary = {}) -> float:
	var step := maxf(float(defs.get("chase_step", 0.5)), MIN_PERIOD * 0.5)
	return 1.0 if posmod(int(floorf(t / step + phase * 2.0)), 2) == group else 0.12


## Brightness of the failing letter of a "half" sign: dark, with a feeble try
## to light now and then.
static func letter(t: float, phase: float, defs: Dictionary = {}) -> float:
	return 0.75 * (1.0 - _stutter(t, phase + 0.37, defs))


## Mostly 1; once per "buzz_every" seconds a short run of dips.
static func _stutter(t: float, phase: float, defs: Dictionary) -> float:
	var every := maxf(float(defs.get("buzz_every", 5.0)), 2.0)
	var clock := t + phase * every
	var slot := floorf(clock / every)
	# Each slot starts its stutter at its own moment, so it never feels looped.
	var start := fposmod(sin((slot + phase) * 12.9898) * 43758.5453, 1.0) * (every - 1.5)
	var s := clock - slot * every - start
	if s < 0.0 or s >= 1.4:
		return 1.0
	# Three dips, 0.36 s apart, then a weak glow before it catches again.
	if s < 1.08:
		return 0.08 if fmod(s, 0.36) < 0.14 else 0.85
	return 0.45
