class_name TeamStash
extends RefCounted
## The team's shared supplies: food, med, antidote (해독제), planks, ammo,
## bolts (화살, for the crossbow), the crafting materials scrap (고철), cloth
## (천), parts (부품) and fuel (기름), and the crafted extras molotov (화염병),
## decoy (폭죽 미끼) and adrenaline (아드레날린 주사).
##
## This is the storage (보관함) every building's box reaches; what a survivor
## carries is in their own [Bag] (see [Supplies]).

signal changed

const ITEMS: Array[String] = ["food", "med", "antidote", "planks", "ammo", "bolts", "scrap", "cloth", "parts", "fuel",
	"molotov", "decoy", "adrenaline"]

var counts: Dictionary = {}


func _init() -> void:
	for item in ITEMS:
		counts[item] = 0


## Builds a stash filled from the "start_stash" block of [param b].
static func from_balance(b: Balance) -> TeamStash:
	var s := TeamStash.new()
	var start := b.dict("start_stash")
	for item in ITEMS:
		s.counts[item] = int(start.get(item, 0))
	return s


## Everything in it as {item: count}, without the zeros.
func contents_dict() -> Dictionary:
	var out := {}
	for item in counts:
		if int(counts[item]) > 0:
			out[item] = int(counts[item])
	return out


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
