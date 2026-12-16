class_name StealthMeter
extends RefCounted
## One survivor's "내 소음" (being noticed) at night.
##
## At night zombies are fast and strong, but they only hunt a survivor they
## have noticed. Every survivor carries this meter, 0..1:
## [br]- standing still drains it ("still_drain_per_second"),
## [br]- walking (Ctrl) fills it slowly, moving normally faster, running fastest,
## [br]- each zombie touching distance fills it very fast ("contact_fill_per_second"),
## [br]- swings and gunshots add a chunk at once ([method add]).
## [br]When it reaches 1 the survivor is spotted (들킴): zombies nearby come for
## them. It stays spotted until the meter drains down to "hide_below".
## Weather scales the fill (rain covers footsteps). A lit flashlight gives you
## away: moving with it on fills faster ("light_fill_mul"), standing still
## with it on drains slower ("light_drain_mul"), and every zombie caught in
## the beam fills it ("lit_fill_per_second"). Pure rules, unit-tested.
## Numbers come from "stealth" in game_balance.json.

## Current meter, 0..1.
var level := 0.0
## True from the moment the meter fills until it drains to [member hide_below].
var spotted := false
var still_drain := 0.35
var walk_fill := 0.05
var move_fill := 0.2
var sprint_fill := 0.7
var contact_fill := 1.4
var hide_below := 0.45
var light_fill_mul := 1.0
var light_drain_mul := 1.0
var lit_fill := 0.0


## Builds a meter from the "stealth" block.
static func from_defs(defs: Dictionary) -> StealthMeter:
	var m := StealthMeter.new()
	m.still_drain = float(defs.get("still_drain_per_second", 0.35))
	m.walk_fill = float(defs.get("walk_fill_per_second", 0.05))
	m.move_fill = float(defs.get("move_fill_per_second", 0.2))
	m.sprint_fill = float(defs.get("sprint_fill_per_second", 0.7))
	m.contact_fill = float(defs.get("contact_fill_per_second", 1.4))
	m.hide_below = clampf(float(defs.get("hide_below", 0.45)), 0.0, 0.99)
	m.light_fill_mul = maxf(float(defs.get("light_fill_mul", 1.0)), 0.0)
	m.light_drain_mul = maxf(float(defs.get("light_drain_mul", 1.0)), 0.0)
	m.lit_fill = maxf(float(defs.get("lit_fill_per_second", 0.0)), 0.0)
	return m


## Fill per second for a [param motion] ("still", "walk", "move", "sprint").
## Negative while standing still.
func rate_for(motion: String) -> float:
	match motion:
		"walk": return walk_fill
		"move": return move_fill
		"sprint": return sprint_fill
	return -still_drain


## Advances [param delta] seconds. [param contacts] = zombies within touching
## distance; [param fill_mul] scales filling (weather); [param light] is true
## while the flashlight is on and [param lit] counts zombies in its beam.
## Returns true on the frame the survivor becomes spotted.
func tick(delta: float, motion: String, contacts: int = 0, fill_mul: float = 1.0, light: bool = false, lit: int = 0) -> bool:
	var rate := rate_for(motion)
	if rate > 0.0:
		rate *= fill_mul * (light_fill_mul if light else 1.0)
	elif light:
		rate *= light_drain_mul
	if light and lit > 0:
		rate = maxf(rate, 0.0) + lit_fill * mini(lit, 3)
	if contacts > 0:
		rate = maxf(rate, 0.0) + contact_fill * mini(contacts, 3)
	level = clampf(level + rate * delta, 0.0, 1.0)
	return _update()


## Adds a chunk at once (a swing, a gunshot). Returns true when it spots.
func add(amount: float) -> bool:
	if amount <= 0.0:
		return false
	level = clampf(level + amount, 0.0, 1.0)
	return _update()


## Clears the meter (new day, revived).
func reset() -> void:
	level = 0.0
	spotted = false


func _update() -> bool:
	if not spotted and level >= 1.0:
		spotted = true
		return true
	if spotted and level <= hide_below:
		spotted = false
	return false
