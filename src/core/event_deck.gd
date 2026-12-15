class_name EventDeck
extends RefCounted
## Picks today's random event (생존자 구출 요청, 헬기 보급, 무리 이동 ...).
##
## Each event has a weight; the same event never comes twice in a row, so a
## run always mixes them. Pure rules with an injected RNG, unit-tested.
## Numbers come from "events.deck" in game_balance.json.

var weights: Dictionary = {}
var last := ""
var _rng: RandomNumberGenerator


func _init(p_weights: Dictionary, rng: RandomNumberGenerator) -> void:
	for k in p_weights:
		if not str(k).begins_with("_") and float(p_weights[k]) > 0.0:
			weights[str(k)] = float(p_weights[k])
	_rng = rng


## Draws the next event id ("" when the deck is empty).
func draw() -> String:
	var pool := weights.duplicate()
	if pool.size() > 1:
		pool.erase(last)
	var total := 0.0
	for k in pool:
		total += float(pool[k])
	if total <= 0.0:
		return ""
	var roll := _rng.randf() * total
	var out := ""
	for k in pool:
		out = k
		roll -= float(pool[k])
		if roll < 0.0:
			break
	last = out
	return out
