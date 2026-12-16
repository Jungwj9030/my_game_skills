class_name SupplyShare
extends RefCounted
## How survivors share supplies between their own bags ([Bag]) and the
## team's storage boxes (보관함). Bots use these rules to decide what to
## keep on them (their kit), what to put in the box, what to take out of
## it before heading out, when to hand a teammate something, and whether
## to agree to a trade (거래). Pure rules, unit-tested; the numbers come
## from "bag" in game_balance.json.
##
## A kit is {item: count} a survivor wants in their bag when going out:
## a couple of meds and meals, an antidote, and ammo for their gun.

## Items small enough to throw to a teammate (던져 주기).
const THROWABLE := ["food", "med", "antidote", "ammo", "bolts", "adrenaline", "decoy", "molotov", "cloth"]


## The kit for a survivor whose gun uses [param ammo_item] ("" for none),
## from the "bag" block [param defs] ("kit" and "kit_ammo").
static func kit(defs: Dictionary, ammo_item: String) -> Dictionary:
	var out: Dictionary = (defs.get("kit", {"med": 2, "food": 2, "antidote": 1}) as Dictionary).duplicate()
	if ammo_item != "":
		var per: Dictionary = defs.get("kit_ammo", {})
		out[ammo_item] = int(out.get(ammo_item, 0)) + int(per.get(ammo_item, 20))
	return out


## What [param have] holds beyond [param kit] (everything not in the kit
## is surplus): the part to put in the storage box.
static func surplus(have: Dictionary, p_kit: Dictionary) -> Dictionary:
	var out := {}
	for item in have:
		var n := int(have[item]) - int(p_kit.get(item, 0))
		if n > 0:
			out[item] = n
	return out


## What [param have] still lacks to fill [param kit].
static func shortfall(have: Dictionary, p_kit: Dictionary) -> Dictionary:
	var out := {}
	for item in p_kit:
		var n := int(p_kit[item]) - int(have.get(item, 0))
		if n > 0:
			out[item] = n
	return out


## What to take out of [param storage] to fill the kit, leaving the rest of
## the team ([param team] people in all) their fair share: at most
## ceil(stock / team) of each item.
static func withdraw_plan(have: Dictionary, storage: Dictionary, p_kit: Dictionary, team: int) -> Dictionary:
	var out := {}
	var short := shortfall(have, p_kit)
	for item in short:
		var stock := int(storage.get(item, 0))
		var fair := ceili(float(stock) / float(maxi(team, 1)))
		var n := mini(int(short[item]), fair)
		if n > 0:
			out[item] = n
	return out


## What a giver holding [param giver] (kit [param giver_kit]) should hand a
## teammate holding [param taker] (kit [param taker_kit]): for each kit item
## the teammate is nearly out of (below [param low] of their kit), up to
## what they lack, while the giver keeps at least half of their own kit.
static func gift_for(giver: Dictionary, giver_kit: Dictionary, taker: Dictionary, taker_kit: Dictionary,
		low: float = 0.34) -> Dictionary:
	var out := {}
	for item in taker_kit:
		var want := int(taker_kit[item])
		var has := int(taker.get(item, 0))
		if want <= 0 or float(has) >= float(want) * low:
			continue
		var keep := int(ceil(float(giver_kit.get(item, 0)) * 0.5))
		var spare := int(giver.get(item, 0)) - keep
		var n := mini(spare, want - has)
		if n > 0:
			out[item] = n
	return out


## A teammate (holding [param have], kit [param p_kit]) is offered a trade:
## they would give [param ask] and get [param give]. Returns "" to agree,
## or why not ("없어", "나도 모자라").
static func refuse_reason(give: Dictionary, ask: Dictionary, have: Dictionary, p_kit: Dictionary) -> String:
	for item in ask:
		var n := int(ask[item])
		var has := int(have.get(item, 0))
		if has < n:
			return "없어"
		# Swapping like for like never hurts; otherwise keep half the kit.
		var back := int(give.get(item, 0))
		if has - n + back < int(floor(float(p_kit.get(item, 0)) * 0.5)):
			return "나도 모자라"
	return ""


## True when [param d] ({item: count}) has nothing in it.
static func is_none(d: Dictionary) -> bool:
	for item in d:
		if int(d[item]) > 0:
			return false
	return true
