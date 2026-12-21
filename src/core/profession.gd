class_name Profession
extends RefCounted
## A survivor's job before the outbreak (간호사, 배달기사, 목수, 예비군).
##
## Anyone can do every task; a profession only makes some tasks better, so a
## team that splits the work by profession does best. Every effect is a
## multiplier or bonus read from the "professions" block of game_balance.json;
## a key a profession does not list is 1.0 (multipliers) or 0 (bonuses).
## Design: design/game-brief.md (Professions).

## Display order and ids. Each run has one survivor of each.
const IDS: Array[String] = ["nurse", "courier", "carpenter", "reservist"]

var id := ""
var data: Dictionary = {}


## Builds profession [param p_id] from the [param defs] dictionary
## ("professions" block). An unknown id gives a profession with no effects.
static func from_defs(defs: Dictionary, p_id: String) -> Profession:
	var p := Profession.new()
	p.id = p_id
	p.data = defs.get(p_id, {})
	return p


## Korean display name ("간호사").
func display_name() -> String:
	return str(data.get("name", id))


## One-line description of what this profession is good at.
func summary() -> String:
	return str(data.get("summary", ""))


## Multiplier [param key] (1.0 when not listed).
func mul(key: String) -> float:
	return float(data.get(key, 1.0))


## Additive bonus [param key] (0 when not listed).
func bonus(key: String) -> float:
	return float(data.get(key, 0.0))


## Seconds a task of [param base_seconds] takes, given speed multiplier
## [param speed_key] (a 2.0 multiplier halves the time).
func task_seconds(base_seconds: float, speed_key: String) -> float:
	return base_seconds / maxf(mul(speed_key), 0.01)


## Assigns professions to [param count] survivors: survivor 0 gets
## [param first] (if valid) and the rest get the remaining ids in [constant IDS]
## order, so every profession appears once in a team of four.
static func assign(first: String, count: int = 4) -> Array[String]:
	var rest: Array[String] = IDS.duplicate()
	var out: Array[String] = []
	if IDS.has(first):
		out.append(first)
		rest.erase(first)
	while out.size() < count and not rest.is_empty():
		out.append(rest.pop_front())
	while out.size() < count:
		out.append(IDS[out.size() % IDS.size()])
	return out


## Teammate jobs for a team of [param count] led by [param first], by
## [param mix]: "balanced" (every job once, see [method assign]), "same"
## (everyone has [param first]'s job: a squad of 예비군, a crew of 목수) or
## "random" (any jobs, repeats allowed; [param rng] decides).
static func assign_mix(first: String, count: int, mix: String, rng: RandomNumberGenerator = null) -> Array[String]:
	match mix:
		"same":
			var out: Array[String] = []
			for k in count:
				out.append(first if IDS.has(first) else IDS[0])
			return out
		"random":
			var out: Array[String] = [first if IDS.has(first) else IDS[0]]
			while out.size() < count:
				out.append(IDS[rng.randi_range(0, IDS.size() - 1)] if rng else IDS[out.size() % IDS.size()])
			return out
	return assign(first, count)


## Short lines for what only this profession can do ("only" list; see
## [RoleDuty]). Empty when the profession lists none.
func only_lines() -> Array[String]:
	var out: Array[String] = []
	for line in data.get("only", []):
		out.append(str(line))
	return out
