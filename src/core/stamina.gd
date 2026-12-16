class_name Stamina
extends RefCounted
## Stamina (기력) for running (Shift), dodge rolls (Space) and attacks.
##
## Running drains it every second; a roll costs a fixed chunk. It refills
## after a short pause with no running or rolling. When it hits zero the
## survivor is winded: no running and no rolling until it is back above
## [member winded_until] of max, so spending it all is a real risk.
## [br]Each melee swing costs its weapon's "stamina" (guns cost
## "gun_stamina_cost", normally 0). With too little left, or winded, the
## survivor still swings, but tired ([method attack] returns false): the
## caller makes it slower and weaker ("tired_damage_mul", "tired_cooldown_mul").
## A tired swing spends nothing and does not hold back the refill, so you are
## never locked out, you just hit softer until you breathe.
## Numbers come from "movement" in game_balance.json. Pure rules, unit-tested.

var max_value := 100.0
var value := 100.0
var sprint_drain := 22.0
var regen := 18.0
var regen_delay := 0.8
var roll_cost := 30.0
## Fraction of max needed to run or roll again after running dry.
var winded_until := 0.35
var winded := false
## Damage and cooldown multipliers of a tired swing (see [method attack]).
var tired_damage_mul := 0.7
var tired_cooldown_mul := 1.5
var _since_use := 99.0


## Builds stamina from the "movement" block. [param bonus_max] adds to the
## maximum (level and profession bonuses); [param regen_mul] and
## [param roll_mul] scale refill speed and roll cost.
static func from_defs(defs: Dictionary, bonus_max: float = 0.0, regen_mul: float = 1.0,
		roll_mul: float = 1.0) -> Stamina:
	var s := Stamina.new()
	s.max_value = maxf(float(defs.get("stamina_max", 100.0)) + bonus_max, 1.0)
	s.value = s.max_value
	s.sprint_drain = float(defs.get("sprint_drain_per_second", 22.0))
	s.regen = float(defs.get("stamina_regen_per_second", 18.0)) * regen_mul
	s.regen_delay = float(defs.get("stamina_regen_delay", 0.8))
	s.roll_cost = float(defs.get("roll_cost", 30.0)) * roll_mul
	s.winded_until = float(defs.get("winded_until", 0.35))
	s.tired_damage_mul = float(defs.get("tired_damage_mul", 0.7))
	s.tired_cooldown_mul = float(defs.get("tired_cooldown_mul", 1.5))
	return s


## True when the survivor may run this frame.
func can_sprint() -> bool:
	return not winded and value > 0.0


## Spends running stamina for [param delta] seconds. Returns false (and
## spends nothing) when the survivor cannot run.
func sprint(delta: float) -> bool:
	if not can_sprint():
		return false
	_use(sprint_drain * delta)
	return true


## True when a roll can start now.
func can_roll() -> bool:
	return not winded and value >= roll_cost * 0.5


## Pays for a roll. Returns false when there is not enough stamina. A roll
## with at least half its cost left still happens and empties the bar.
func roll() -> bool:
	if not can_roll():
		return false
	_use(roll_cost)
	return true


## Pays [param cost] for one attack. Returns true for a full-strength
## attack. Returns false (spending nothing) when winded or when less than
## [param cost] is left: the attack still happens, tired. Spending the last
## of it winds the survivor like running dry does.
func attack(cost: float) -> bool:
	if cost <= 0.0:
		return true
	if winded or value < cost:
		return false
	_use(cost)
	return true


## Refills after the regen delay. Call every frame with [param delta].
func tick(delta: float) -> void:
	_since_use += delta
	if _since_use >= regen_delay:
		value = minf(value + regen * delta, max_value)
	if winded and value >= max_value * winded_until:
		winded = false


## 0..1 fill.
func ratio() -> float:
	return clampf(value / max_value, 0.0, 1.0)


func _use(amount: float) -> void:
	value = maxf(value - amount, 0.0)
	_since_use = 0.0
	if value <= 0.0:
		winded = true
