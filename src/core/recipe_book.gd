class_name RecipeBook
extends RefCounted
## Workbench recipes: turn scavenged materials in the team stash into useful
## things. Pure rules (no nodes), so it is unit-tested.
##
## A recipe (from "recipes" in game_balance.json):
## [br]- [code]name[/code]: Korean display name
## [br]- [code]cost[/code]: {item: count} taken from the stash
## [br]- [code]makes[/code]: {item: count} added to the stash (may be empty)
## [br]- [code]weapon[/code]: optional weapon id handed to the crafter
## [br]- [code]trap[/code]: true when the result is a trap placed outside an opening
## [br]- [code]seconds[/code]: hold-E time at the workbench
## [br]- [code]bonus_by[/code]: optional {profession id: extra count of each made item}
## [br]- [code]blueprint[/code]: true when it needs a 설계도 (weapon blueprint)
##   the character has earned ([method locked])
## Design: design/game-brief.md (Crafting).

var recipes: Dictionary = {}
## Recipe ids in display order.
var order: Array[String] = []


## Builds a book from the "recipes" block (keeps the block's key order).
static func from_defs(defs: Dictionary) -> RecipeBook:
	var b := RecipeBook.new()
	b.recipes = defs
	for k in defs:
		b.order.append(str(k))
	return b


## Recipe [param id] ({} if unknown).
func get_recipe(id: String) -> Dictionary:
	return recipes.get(id, {})


## True when [param id] needs a blueprint that [param unlocked] (recipe ids
## the character owns) does not have.
func locked(id: String, unlocked: Array) -> bool:
	return bool(get_recipe(id).get("blueprint", false)) and not unlocked.has(id)


## Recipe ids that need a blueprint, in display order.
func blueprint_ids() -> Array[String]:
	var out: Array[String] = []
	for id in order:
		if get_recipe(id).get("blueprint", false):
			out.append(id)
	return out


## Recipe ids the workbench lists for a character owning blueprints
## [param unlocked]: everything except blueprint recipes not yet earned, in
## display order. (The locked ones are only counted, so the list stays short.)
func shown(unlocked: Array) -> Array[String]:
	var out: Array[String] = []
	for id in order:
		if not locked(id, unlocked):
			out.append(id)
	return out


## The recipe the workbench moves to from [param current] when C (+1) or X
## (-1) is pressed. Steps only through [param ready] (what can be made now)
## when there is any, else through [param shown]; keeps the display order.
static func step_choice(current: String, step: int, shown: Array, ready: Array) -> String:
	var pool: Array = ready if not ready.is_empty() else shown
	if pool.is_empty():
		return current
	var i := pool.find(current)
	if i < 0:
		# Not in the pool (e.g. it just ran out of materials): the next one
		# after it in display order, or the last before it going back.
		var at := shown.find(current)
		if at >= 0:
			var n := shown.size()
			for k in range(1, n + 1):
				var cand: String = shown[posmod(at + k * signi(step if step != 0 else 1), n)]
				if pool.has(cand):
					return cand
		return pool[0] if step >= 0 else pool[-1]
	return pool[posmod(i + step, pool.size())]


## Korean name of [param id].
func display_name(id: String) -> String:
	return str(get_recipe(id).get("name", id))


## Cost of [param id] as {item: count}.
func cost(id: String) -> Dictionary:
	return get_recipe(id).get("cost", {})


## Items still missing to craft [param id] from [param stash], as {item: shortfall}.
func missing(stash: TeamStash, id: String) -> Dictionary:
	var out := {}
	var c := cost(id)
	for item in c:
		var short := int(c[item]) - stash.count(item)
		if short > 0:
			out[item] = short
	return out


## True when [param stash] holds everything [param id] needs.
func can_craft(stash: TeamStash, id: String) -> bool:
	return recipes.has(id) and missing(stash, id).is_empty()


## Items made by [param id] for a crafter of [param profession_id], with that
## profession's bonus added.
func output(id: String, profession_id: String = "") -> Dictionary:
	var out: Dictionary = (get_recipe(id).get("makes", {}) as Dictionary).duplicate()
	var extra := int((get_recipe(id).get("bonus_by", {}) as Dictionary).get(profession_id, 0))
	if extra > 0:
		for item in out:
			out[item] = int(out[item]) + extra
	return out


## Crafts [param id]: takes the cost from [param stash] and adds
## [method output]. Returns false (and changes nothing) when it cannot be
## crafted. Weapons and traps are the caller's to hand out.
func craft(stash: TeamStash, id: String, profession_id: String = "") -> bool:
	if not can_craft(stash, id):
		return false
	var c := cost(id)
	for item in c:
		stash.take(item, int(c[item]))
	var made := output(id, profession_id)
	for item in made:
		stash.add(item, int(made[item]))
	return true
