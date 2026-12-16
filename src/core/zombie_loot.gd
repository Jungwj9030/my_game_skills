class_name ZombieLoot
extends RefCounted
## What a dead zombie still carries (좀비 소지품). They were people once: a
## soldier may have a magazine, a nurse a box of pills, a mart clerk a snack.
## The body has to be searched (hold interact) before it disappears, so the
## loot costs time and attention — at night, standing over a body in the
## open is how you get spotted.
##
## "zombie_loot.outfits.<outfit>" in game_balance.json:
## [br]- chance: odds the body carries anything at all,
## [br]- rolls: [min, max] item rolls when it does,
## [br]- items: weighted table; "stack" says how many one roll gives
##   (ammo comes in a few rounds, not one),
## [br]- gear_chance / gear: odds of a weapon or armour piece and its table.
## Outfits without an entry use "casual". Pure rules, unit-tested.


## Rolls the belongings of a zombie in [param outfit] from the "zombie_loot"
## block [param defs]. Returns {"items": Array[String], "gear": String}
## ("" gear for none); both empty when the body carries nothing.
static func roll(defs: Dictionary, outfit: String, rng: RandomNumberGenerator) -> Dictionary:
	var out := {"items": [] as Array[String], "gear": ""}
	var outfits: Dictionary = defs.get("outfits", {})
	var d: Dictionary = outfits.get(outfit, outfits.get("casual", {}))
	if d.is_empty() or rng.randf() >= float(d.get("chance", 0.0)):
		return out
	var rolls: Array = d.get("rolls", [1, 1])
	var n := rng.randi_range(int(rolls[0]), int(rolls[min(1, rolls.size() - 1)]))
	var table := LootTable.new(d.get("items", {}), rng)
	var stack: Dictionary = d.get("stack", {})
	var items: Array[String] = []
	for _k in n:
		var it := table.roll()
		if it == "":
			continue
		for _s in maxi(int(stack.get(it, 1)), 1):
			items.append(it)
	out["items"] = items
	if rng.randf() < float(d.get("gear_chance", 0.0)):
		out["gear"] = LootTable.new(d.get("gear", {}), rng).roll()
	return out


## True when [param loot] (from [method roll]) has anything to find.
static func has_any(loot: Dictionary) -> bool:
	return not (loot.get("items", []) as Array).is_empty() or str(loot.get("gear", "")) != ""


## Korean name of the person an [param outfit] belonged to ("군인").
static func person(defs: Dictionary, outfit: String) -> String:
	var names: Dictionary = defs.get("names", {})
	return str(names.get(outfit, names.get("casual", "시민")))
