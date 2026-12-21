class_name RoleDuty
extends RefCounted
## "내 역할": what only my profession does, and the one job-shaped thing to do
## right now (playtest 2026-12-21: "간호사를 했는데 동료를 치료해 줄 수
## 없다, 직업이 부각되는 느낌이 없다").
##
## Every profession gets one thing nobody else can do, read from the
## "professions" block (see [Profession]):
## [br]- 간호사 [code]treat_anyone[/code]: treats any hurt teammate with E,
##   no call needed; with no med, a [code]first_aid_heal[/code] 응급처치 on a
##   [code]first_aid_cooldown[/code]. Sees hurt teammates ([code]sight_hurt[/code] m).
## [br]- 배달기사 [code]sight_loot[/code]: sees which buildings still have
##   loot, through roofs.
## [br]- 목수 [code]reinforce_planks[/code]: nails planks past the normal cap
##   (보강). Sees every opening's planks in the shelter.
## [br]- 예비군 [code]sight_zombies[/code]: sees zombies through walls and in
##   the dark nearby.
##
## [method pick] turns facts about the game into the job's task line; texts
## come from the "role_duty" block of game_balance.json and use {name} {hp}
## {count} {place} {item} {n}. Pure rules, unit-tested; [Hud] fills the facts.
##
## Facts (all optional):
## [br]- nurse: [code]hurt[/code] Array of {name, hp (0..1), infected}, [code]med[/code] count, [code]first_aid_ready[/code] bool
## [br]- courier: [code]loot_place[/code] name of the nearest building with loot (""), [code]loot_count[/code], [code]team_short[/code] item name the team lacks ("")
## [br]- carpenter: [code]weak[/code] label of the weakest opening (""), [code]weak_planks[/code], [code]planks[/code] count, [code]can_reinforce[/code] label (""), [code]phase[/code]
## [br]- reservist: [code]threat_mate[/code] teammate with zombies near (""), [code]threat_count[/code], [code]ammo[/code] count, [code]ammo_low[/code] int


## True when [param p] may treat any hurt teammate (not only one who called).
static func treats_anyone(p: Profession) -> bool:
	return p != null and p.bonus("treat_anyone") > 0.0


## Planks over the normal cap [param p] may nail (목수 보강).
static func extra_planks(p: Profession) -> int:
	return int(p.bonus("reinforce_planks")) if p else 0


## True when [param hp]/[param max_hp] (and [param infected]) is worth a
## med. [param cures] says whether the med cures infection; [param below]
## (a 간호사's [code]treat_below[/code]) keeps a scratch from taking E away
## from searching and boarding.
static func needs_care(hp: float, max_hp: float, infected: bool, cures: bool, below: float = 1.0) -> bool:
	return hp < minf(max_hp - 5.0, max_hp * below) or (infected and cures)


## HP a nurse's 응급처치 heals, 0 while it is on cooldown
## ([param cooldown_left] > 0) or the profession has none.
static func first_aid_amount(p: Profession, cooldown_left: float) -> float:
	if p == null or cooldown_left > 0.0:
		return 0.0
	return p.bonus("first_aid_heal")


## The job's task line for profession [param job] from facts [param f].
## Returns {key, text}; key "" means nothing to show.
static func pick(job: String, f: Dictionary, texts: Dictionary) -> Dictionary:
	match job:
		"nurse":
			var hurt: Array = f.get("hurt", [])
			if not hurt.is_empty():
				var worst: Dictionary = hurt[0]
				for h in hurt:
					if _care_score(h) < _care_score(worst):
						worst = h
				var g := {"name": worst.get("name", ""), "hp": int(round(float(worst.get("hp", 1.0)) * 100.0))}
				if int(f.get("med", 0)) > 0:
					return _out("nurse_treat_infected" if worst.get("infected", false) else "nurse_treat", texts, g)
				if f.get("first_aid_ready", false):
					return _out("nurse_first_aid", texts, g)
				return _out("nurse_no_med_hurt", texts, g)
			if int(f.get("med", 0)) <= 0:
				return _out("nurse_find_med", texts, {})
			return _out("nurse_ready", texts, {"n": int(f.get("med", 0))})
		"courier":
			var short := str(f.get("team_short", ""))
			var place := str(f.get("loot_place", ""))
			if short != "" and place != "":
				return _out("courier_short", texts, {"item": short, "place": place})
			if place != "":
				return _out("courier_loot", texts, {"place": place, "count": int(f.get("loot_count", 0))})
			return _out("courier_far", texts, {})
		"carpenter":
			var weak := str(f.get("weak", ""))
			var planks := int(f.get("planks", 0))
			if weak != "" and planks > 0:
				return _out("carpenter_board", texts, {"place": weak, "n": int(f.get("weak_planks", 0))})
			if weak != "" or (planks <= 0 and str(f.get("phase", "day")) != "night"):
				return _out("carpenter_no_planks", texts, {"place": weak})
			if str(f.get("can_reinforce", "")) != "" and planks > 0:
				return _out("carpenter_reinforce", texts, {"place": str(f.get("can_reinforce", ""))})
			return _out("carpenter_craft", texts, {})
		"reservist":
			var mate := str(f.get("threat_mate", ""))
			if mate != "":
				return _out("reservist_cover", texts, {"name": mate, "count": int(f.get("threat_count", 0))})
			if int(f.get("ammo", 0)) <= int(f.get("ammo_low", 6)):
				return _out("reservist_ammo", texts, {"n": int(f.get("ammo", 0))})
			return _out("reservist_lead", texts, {})
	return {"key": "", "text": ""}


## Lower is more urgent: HP ratio, with infection counted as 0.2 less.
static func _care_score(h: Dictionary) -> float:
	return float(h.get("hp", 1.0)) - (0.2 if h.get("infected", false) else 0.0)


static func _out(key: String, texts: Dictionary, g: Dictionary) -> Dictionary:
	var t := str(texts.get(key, ""))
	for k in g:
		t = t.replace("{%s}" % k, str(g[k]))
	return {"key": key, "text": t}
