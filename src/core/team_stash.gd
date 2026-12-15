class_name TeamStash
extends RefCounted
## The team's shared supplies: food, med, antidote (해독제), planks, ammo, and
## the crafting materials scrap (고철) and cloth (천).
##
## One shared pool keeps the first build simple; per-survivor inventories are
## a later decision.

signal changed

const ITEMS: Array[String] = ["food", "med", "antidote", "planks", "ammo", "scrap", "cloth"]

var counts: Dictionary = {"food": 0, "med": 0, "antidote": 0, "planks": 0, "ammo": 0, "scrap": 0, "cloth": 0}


## Builds a stash filled from the "start_stash" block of [param b].
static func from_balance(b: Balance) -> TeamStash:
	var s := TeamStash.new()
	var start := b.dict("start_stash")
	for item in ITEMS:
		s.counts[item] = int(start.get(item, 0))
	return s


## Count of [param item].
func count(item: String) -> int:
	return int(counts.get(item, 0))


## Adds [param amount] of [param item].
func add(item: String, amount: int = 1) -> void:
	if not counts.has(item) or amount <= 0:
		return
	counts[item] += amount
	changed.emit()


## Removes one [param item] if any. Returns true on success.
func take(item: String, amount: int = 1) -> bool:
	if count(item) < amount:
		return false
	counts[item] -= amount
	changed.emit()
	return true
