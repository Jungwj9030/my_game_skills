class_name NoiseMeter
extends RefCounted
## The team's noise (소음). Every gunshot, chainsaw rev or firework adds to
## it and it drains over time. When it fills up, a horde that heard the noise
## arrives from the edge of the map and the meter empties.
##
## Loud weapons are strong, but every shot brings this moment closer: the
## trade-off behind choosing a quiet crossbow or a spear over a rifle.
## Numbers come from "noise" in game_balance.json. Pure rules, unit-tested.

## Current noise, 0..[member threshold].
var level := 0.0
## Noise that triggers a horde.
var threshold := 20.0
## Noise drained per second.
var decay := 1.0


## Builds a meter from the "noise" block.
static func from_defs(defs: Dictionary) -> NoiseMeter:
	var m := NoiseMeter.new()
	m.threshold = maxf(float(defs.get("threshold", 20.0)), 0.1)
	m.decay = float(defs.get("decay_per_second", 1.0))
	return m


## Adds [param amount] of noise. Returns true when the meter filled up (a horde
## should come); the meter then starts again from zero.
func add(amount: float) -> bool:
	if amount <= 0.0:
		return false
	level += amount
	if level >= threshold:
		level = 0.0
		return true
	return false


## Drains the meter for [param delta] seconds.
func tick(delta: float) -> void:
	level = maxf(level - decay * delta, 0.0)


## How full the meter is, 0..1.
func ratio() -> float:
	return clampf(level / threshold, 0.0, 1.0)
