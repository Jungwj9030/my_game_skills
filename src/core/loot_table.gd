class_name LootTable
extends RefCounted
## Weighted loot rolls. The RNG is injected so tests are deterministic.

var weights: Dictionary
var _rng: RandomNumberGenerator


## [param p_weights] maps item name → integer weight.
func _init(p_weights: Dictionary, rng: RandomNumberGenerator) -> void:
	weights = p_weights
	_rng = rng


## Sum of all weights.
func total_weight() -> int:
	var t := 0
	for k in weights:
		t += int(weights[k])
	return t


## Returns one item name, or "" when the table is empty.
func roll() -> String:
	var total := total_weight()
	if total <= 0:
		return ""
	var pick := _rng.randi_range(1, total)
	for k in weights:
		pick -= int(weights[k])
		if pick <= 0:
			return k
	return ""


## Rolls [param n] times and returns the list of items.
func roll_many(n: int) -> Array[String]:
	var out: Array[String] = []
	for _i in n:
		var item := roll()
		if item != "":
			out.append(item)
	return out
