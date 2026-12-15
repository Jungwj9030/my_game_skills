class_name Weather
extends RefCounted
## Today's weather (맑음, 폭우, 짙은 안개), rolled every morning per region.
##
## Each kind changes the day and the night after it: rain hides footsteps
## (the night meter fills slower) but blurs sight, fog shortens how far
## zombies see by day and thickens the air. Pure rules with an injected RNG,
## unit-tested. Numbers come from "weather" in game_balance.json.

## Kind id ("clear", "rain", "fog").
var id := "clear"
## The kind's block ("name", "rain", "fog", "sight_mul", "fill_mul", "note").
var data: Dictionary = {}


## Picks a kind from [param weights] ({id: weight}) using [param rng].
## Unknown or zero-weight ids are skipped; returns "clear" when none is left.
static func pick(weights: Dictionary, kinds: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in weights:
		if kinds.has(k) and float(weights[k]) > 0.0:
			total += float(weights[k])
	if total <= 0.0:
		return "clear"
	var roll := rng.randf() * total
	var out := "clear"
	for k in weights:
		if not kinds.has(k) or float(weights[k]) <= 0.0:
			continue
		out = str(k)
		roll -= float(weights[k])
		if roll < 0.0:
			break
	return out


## Weather of kind [param p_id] from the "weather.kinds" block.
static func of(p_id: String, kinds: Dictionary) -> Weather:
	var w := Weather.new()
	w.id = p_id if kinds.has(p_id) else "clear"
	w.data = kinds.get(w.id, {})
	return w


## Display name ("폭우").
func label() -> String:
	return str(data.get("name", "맑음"))


## Multiplier from the kind's block ([param key] = "sight_mul", "fill_mul", "fog").
func mul(key: String) -> float:
	return float(data.get(key, 1.0))


## True when rain falls.
func is_raining() -> bool:
	return bool(data.get("rain", false))
