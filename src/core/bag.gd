class_name Bag
extends TeamStash
## A survivor's own backpack (개인 가방). What a survivor picks up goes here,
## not to the team: only what is put in a building's storage box (보관함,
## the team's [TeamStash]) is shared. A bag holds a limited weight
## ([member capacity]); each item weighs [member weights] (1 when not
## listed), so a pocketful of bullets fits but four planks fill it.
## Pure rules, unit-tested. Numbers come from "bag" in game_balance.json.

## Most weight this bag holds.
var capacity := 24.0
## {item: weight of one}.
var weights: Dictionary = {}


## An empty bag from the "bag" block of [param b]; [param cap_mul] scales
## the capacity (the 배달기사 carries more).
static func from_balance(b: Balance, cap_mul: float = 1.0) -> Bag:
	var bag := Bag.new()
	bag.capacity = b.f("bag.capacity", 24.0) * cap_mul
	bag.weights = b.dict("bag.weights")
	return bag


## Weight of one [param item].
func weight_of(item: String) -> float:
	return float(weights.get(item, 1.0))


## Weight carried now.
func weight() -> float:
	var w := 0.0
	for item in counts:
		w += int(counts[item]) * weight_of(item)
	return w


## 0..1 of the capacity in use.
func ratio() -> float:
	return clampf(weight() / maxf(capacity, 0.01), 0.0, 1.0)


## How many more [param item] fit.
func room_for(item: String) -> int:
	if not counts.has(item):
		return 0
	var w := weight_of(item)
	if w <= 0.0:
		return 1 << 20
	return maxi(int(floor((capacity - weight()) / w + 0.0001)), 0)


## Adds up to [param amount] of [param item], as many as fit. Returns how
## many went in (the rest stays where it was).
func put(item: String, amount: int = 1) -> int:
	var n := mini(amount, room_for(item))
	if n > 0:
		add(item, n)
	return n


## Everything in the bag as {item: count}, without the zeros.
func contents() -> Dictionary:
	var out := {}
	for item in counts:
		if int(counts[item]) > 0:
			out[item] = int(counts[item])
	return out


## True when nothing is in it.
func is_empty() -> bool:
	return contents().is_empty()
