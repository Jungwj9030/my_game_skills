class_name RunTwist
extends RefCounted
## What is going on in this region this run (이번 판 사정): a blackout, a
## relief stash everyone wants, a picked-over town, a roaming horde, a
## military zone. Rolled once per region from the run's seed, so it changes
## every run and a friend gets the same one.
##
## A twist only carries numbers and flags; [Game], [World] and [MapShuffle]
## read them:
##   street_lights / indoor_lights  light multipliers at night (blackout)
##   window_lights   false = no warm windows at night
##   stash           one building becomes the 구호물자 stash (see MapShuffle)
##   loot_delta      searches per spot, added everywhere
##   deck_mul        {event id: weight multiplier} for the day event deck
##   day_zombies     multiplier on the day's street zombies
## Pure rules, unit-tested. Kinds come from "run_twists" in game_balance.json.

## Kind id ("" = nothing unusual).
var id := ""
var data: Dictionary = {}


## Rolls a twist from the "run_twists" block with [param rng] (always one
## draw, so the RNG stays in step whatever is forced). [param forced] picks a
## kind by id ("none" = no twist).
static func roll(defs: Dictionary, rng: RandomNumberGenerator, forced: String = "") -> RunTwist:
	var kinds: Dictionary = defs.get("kinds", {})
	var total := 0.0
	for k in kinds:
		total += maxf(float((kinds[k] as Dictionary).get("weight", 0.0)), 0.0)
	var left := rng.randf() * total
	var pick := ""
	for k in kinds:
		var w := maxf(float((kinds[k] as Dictionary).get("weight", 0.0)), 0.0)
		if w <= 0.0:
			continue
		pick = str(k)
		left -= w
		if left < 0.0:
			break
	if forced != "":
		pick = forced if kinds.has(forced) else ""
	return of(pick, kinds)


## Twist of kind [param p_id] from the "run_twists.kinds" block.
static func of(p_id: String, kinds: Dictionary) -> RunTwist:
	var t := RunTwist.new()
	if kinds.has(p_id):
		t.id = p_id
		t.data = kinds[p_id]
	return t


## Display name ("정전"); "" without a twist.
func label() -> String:
	return str(data.get("name", ""))


## Number [param key] of the twist ([param fallback] when not set).
func f(key: String, fallback: float = 1.0) -> float:
	return float(data.get(key, fallback))


## Flag [param key] of the twist.
func flag(key: String, fallback: bool = false) -> bool:
	return bool(data.get(key, fallback))


## The day event weights [param base] with this twist's "deck_mul" applied.
func deck(base: Dictionary) -> Dictionary:
	var out := base.duplicate()
	var muls: Dictionary = data.get("deck_mul", {})
	for k in muls:
		if out.has(k):
			out[k] = float(out[k]) * float(muls[k])
	return out


## The 재난문자 announcing the twist, with {place} and {stash} filled in.
func alert_text(place: String, stash: String) -> String:
	return str(data.get("alert", "")).replace("{place}", place).replace("{stash}", stash)
