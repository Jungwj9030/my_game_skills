class_name Achievements
extends RefCounted
## Achievements (업적) a character earns from their lifetime records.
##
## Each achievement in "achievements" (game_balance.json) names one record
## ("stat") and the number to reach ("goal"), e.g. 거인 사냥꾼 = "bosses" ≥ 1.
## Records are the totals a [CharacterProfile] keeps ([method
## CharacterProfile.totals]). Pure rules, unit-tested.


## Ids of achievements in [param defs] reached by [param totals] that are not
## in [param have] yet, in list order.
static func check(defs: Array, totals: Dictionary, have: Array) -> Array[String]:
	var out: Array[String] = []
	for d in defs:
		if not (d is Dictionary):
			continue
		var id := str(d.get("id", ""))
		if id == "" or have.has(id):
			continue
		if progress(d, totals) >= 1.0:
			out.append(id)
	return out


## How close [param totals] is to achievement [param def], 0..1.
static func progress(def: Dictionary, totals: Dictionary) -> float:
	var goal := maxf(float(def.get("goal", 1)), 1.0)
	return clampf(float(totals.get(str(def.get("stat", "")), 0)) / goal, 0.0, 1.0)


## The achievement with [param id] in [param defs] (empty when unknown).
static func find(defs: Array, id: String) -> Dictionary:
	for d in defs:
		if d is Dictionary and str(d.get("id", "")) == id:
			return d
	return {}
