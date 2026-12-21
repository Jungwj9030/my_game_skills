class_name CharacterProfile
extends RefCounted
## A character the player raises across runs (내 캐릭터): a name, a gender
## (성별: how the body looks and sounds), the job they chose for good, and
## experience. Levels add a little health and
## stamina, and unlock job perks (more of what the job is already good at).
## Dying still keeps what was learned: every run's XP is kept.
##
## Level table, per-level gains and perks come from "progression" in
## game_balance.json. Pure rules, unit-tested; saving is [SaveStore]'s job.

const MALE := "male"
const FEMALE := "female"
const GENDERS := [MALE, FEMALE]

var id := ""
var name := ""
## [constant MALE] or [constant FEMALE]. Looks and voice only: no numbers
## change with it. Saves made before genders existed load as male.
var gender := MALE
var profession := ""
var xp := 0
var runs := 0
var deaths := 0
## Furthest region reached (1-based count of regions entered).
var best_region := 0
var bosses := 0
## Weapon blueprints (설계도) earned: recipe ids this character can craft.
var blueprints: Array = []
## Lifetime records (기록): counters such as "kills", "kills_runner",
## "nights", "rescues", "ghost_nights"; keys starting with "best_" keep the
## highest value instead of adding up. See [method add_records].
var records: Dictionary = {}
## Achievement ids earned (업적), in the order they were earned.
var achievements: Array = []


## A new level-1 character.
static func create(p_id: String, p_name: String, p_profession: String, p_gender: String = MALE) -> CharacterProfile:
	var c := CharacterProfile.new()
	c.id = p_id
	c.name = p_name
	c.profession = p_profession
	c.gender = CharacterProfile.clean_gender(p_gender)
	return c


## [param g] if it is a known gender, otherwise [constant MALE] (old saves,
## bad network data).
static func clean_gender(g: Variant) -> String:
	var s := str(g)
	return s if GENDERS.has(s) else MALE


## The other gender (the name screen's toggle).
static func other_gender(g: String) -> String:
	return MALE if clean_gender(g) == FEMALE else FEMALE


## Whether this character has a female body and voice.
func is_female() -> bool:
	return gender == FEMALE


## Rebuilds a character from [method to_dict] output.
static func from_dict(d: Dictionary) -> CharacterProfile:
	var c := CharacterProfile.create(str(d.get("id", "")), str(d.get("name", "")), str(d.get("profession", "")),
		str(d.get("gender", MALE)))
	c.xp = int(d.get("xp", 0))
	c.runs = int(d.get("runs", 0))
	c.deaths = int(d.get("deaths", 0))
	c.best_region = int(d.get("best_region", 0))
	c.bosses = int(d.get("bosses", 0))
	c.blueprints = (d.get("blueprints", []) as Array).duplicate()
	var rec: Variant = d.get("records", {})
	if rec is Dictionary:
		for k in rec:
			c.records[str(k)] = int(rec[k])
	c.achievements = (d.get("achievements", []) as Array).duplicate()
	return c


## Plain dictionary for saving.
func to_dict() -> Dictionary:
	return {"id": id, "name": name, "gender": gender, "profession": profession, "xp": xp, "runs": runs,
		"deaths": deaths, "best_region": best_region, "bosses": bosses, "blueprints": blueprints.duplicate(),
		"records": records.duplicate(), "achievements": achievements.duplicate()}


## Adds one run's [param run] counters to [member records]; "best_*" keys
## keep the larger value.
func add_records(run: Dictionary) -> void:
	for k in run:
		var key := str(k)
		var v := int(run[k])
		if key.begins_with("best_"):
			records[key] = maxi(int(records.get(key, 0)), v)
		else:
			records[key] = int(records.get(key, 0)) + v


## Everything achievements can look at: [member records] plus level, runs,
## bosses, furthest region and blueprints known.
func totals(prog: Dictionary) -> Dictionary:
	var t := records.duplicate()
	t["level"] = level(prog)
	t["runs"] = runs
	t["bosses"] = bosses
	t["best_region"] = best_region
	t["blueprints"] = blueprints.size()
	return t


## Records new achievements from [param defs] reached now; returns their ids.
func earn_achievements(defs: Array, prog: Dictionary) -> Array[String]:
	var fresh := Achievements.check(defs, totals(prog), achievements)
	achievements.append_array(fresh)
	return fresh


## Learns blueprint [param id]. Returns false when already known.
func learn(id: String) -> bool:
	if id == "" or blueprints.has(id):
		return false
	blueprints.append(id)
	return true


## A blueprint from [param pool] this character does not have yet, picked
## with [param rng] ("" when every one is known).
func pick_new_blueprint(pool: Array, rng: RandomNumberGenerator) -> String:
	var left := pool.filter(func(id: Variant) -> bool: return not blueprints.has(id))
	return str(left[rng.randi_range(0, left.size() - 1)]) if not left.is_empty() else ""


## Level for [param p_xp] given cumulative XP thresholds [param table]
## (table[0] is level 1, normally 0).
static func level_for(p_xp: int, table: Array) -> int:
	var lv := 1
	for k in table.size():
		if p_xp >= int(table[k]):
			lv = k + 1
	return lv


## This character's level under [param prog] (the "progression" block).
func level(prog: Dictionary) -> int:
	return CharacterProfile.level_for(xp, prog.get("levels", [0]))


## 0..1 progress to the next level (1.0 at max level).
func level_progress(prog: Dictionary) -> float:
	var table: Array = prog.get("levels", [0])
	var lv := level(prog)
	if lv >= table.size():
		return 1.0
	var from := int(table[lv - 1])
	var to := int(table[lv])
	return clampf(float(xp - from) / maxf(to - from, 1), 0.0, 1.0)


## Adds [param amount] XP. Returns the number of levels gained.
func add_xp(amount: int, prog: Dictionary) -> int:
	var before := level(prog)
	xp += maxi(amount, 0)
	return level(prog) - before


## Perks of this character's job unlocked at its level, in level order.
func perks(prog: Dictionary) -> Array:
	var out: Array = []
	var lv := level(prog)
	for p in prog.get("perks", {}).get(profession, []):
		if int(p.get("level", 99)) <= lv:
			out.append(p)
	return out


## The job's data ("professions" entry in [param defs]) with this
## character's perks applied: "mul" entries multiply (a missing key counts as
## 1.0), "add" entries add (missing = 0). Level gains go in
## "bonus_max_hp" and "bonus_stamina".
func profession_data(defs: Dictionary, prog: Dictionary) -> Dictionary:
	return CharacterProfile.apply_perks(defs.get(profession, {}), perks(prog),
		level(prog), prog.get("per_level", {}))


## Pure merge behind [method profession_data] (also used for bot teammates).
static func apply_perks(base: Dictionary, p_perks: Array, lv: int, per_level: Dictionary) -> Dictionary:
	var d := base.duplicate(true)
	for p in p_perks:
		var m: Dictionary = p.get("mul", {})
		for k in m:
			d[k] = float(d.get(k, 1.0)) * float(m[k])
		var a: Dictionary = p.get("add", {})
		for k in a:
			d[k] = float(d.get(k, 0.0)) + float(a[k])
	var steps := maxi(lv - 1, 0)
	d["bonus_max_hp"] = float(d.get("bonus_max_hp", 0.0)) + float(per_level.get("max_hp", 0.0)) * steps
	d["bonus_stamina"] = float(d.get("bonus_stamina", 0.0)) + float(per_level.get("stamina", 0.0)) * steps
	return d


## Start-of-run items from unlocked perks ("start" entries), item → count.
func start_items(prog: Dictionary) -> Dictionary:
	var out := {}
	for p in perks(prog):
		var st: Dictionary = p.get("start", {})
		for k in st:
			out[k] = int(out.get(k, 0)) + int(st[k])
	return out


## XP for one run from [param counts] (what happened: "kill", "revive",
## "rescue", "night", "region", "boss", "craft", "death" → how many times),
## priced by "xp" in [param prog].
static func run_xp(counts: Dictionary, prog: Dictionary) -> int:
	var prices: Dictionary = prog.get("xp", {})
	var total := 0
	for k in counts:
		total += int(counts[k]) * int(prices.get(k, 0))
	return total
