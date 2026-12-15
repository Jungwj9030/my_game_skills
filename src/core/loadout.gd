class_name Loadout
extends RefCounted
## A survivor's equipment slots: "melee", "gun" and "body" (방탄복, 소방복).
##
## Item stats (name, slot, tier, damage...) come from the "weapons" and
## "armor" blocks of game_balance.json, merged into one dictionary. A found
## item replaces the one in its slot only when it is better ([method value]).
## "body" starts empty.
##
## Weapon grades (등급, "weapon_grades" in the balance file, set with
## [method configure_grades]): every melee weapon and gun in hand has a grade
## (낡은 · 보통 · 좋은 · 최상급) that multiplies its damage and its durability
## (내구도: swings or shots before it breaks). A broken weapon is dropped and
## the starter weapon (야구방망이, 권총) comes back; starters never break.

var weapons: Dictionary
var melee := ""
var gun := ""
var body := ""
## Grade id per slot ("melee", "gun"); missing = the default grade.
var grades: Dictionary = {}
## Uses left per slot before the weapon breaks (missing = never breaks).
var wear: Dictionary = {}
var _grade_defs: Dictionary = {}
var _grade_order: Array = []
var _starters: Dictionary = {"melee": "bat", "gun": "pistol"}
var _base_durability: Dictionary = {}


## [param p_weapons] is the "weapons" block; slots start with the given ids.
func _init(p_weapons: Dictionary, p_melee: String = "bat", p_gun: String = "pistol") -> void:
	weapons = p_weapons
	melee = p_melee
	gun = p_gun


## Turns on grades and durability from the "weapon_grades" block. Without
## it every weapon is the default grade and never breaks.
func configure_grades(defs: Dictionary) -> void:
	_grade_defs = defs.get("grades", {})
	_grade_order = defs.get("order", [])
	_base_durability = defs.get("base_durability", {})
	var st: Dictionary = defs.get("starters", {})
	if not st.is_empty():
		_starters = st


## Default grade id (보통).
func default_grade() -> String:
	return str(_grade_order[mini(1, _grade_order.size() - 1)]) if not _grade_order.is_empty() else ""


## Grade id of the weapon in [param slot].
func grade_of(slot: String) -> String:
	return str(grades.get(slot, default_grade()))


## Korean name of grade [param g] ("" when grades are off).
func grade_name(g: String) -> String:
	return str((_grade_defs.get(g, {}) as Dictionary).get("name", ""))


## Display colour of grade [param g] (hex).
func grade_color(g: String) -> String:
	return str((_grade_defs.get(g, {}) as Dictionary).get("color", "ffffff"))


## Damage multiplier of the weapon in [param slot] from its grade.
func damage_mul(slot: String) -> float:
	return float((_grade_defs.get(grade_of(slot), {}) as Dictionary).get("damage", 1.0))


## Uses weapon [param id] of grade [param g] lasts before breaking
## (0 = never breaks: a starter, armour, or grades off).
func max_durability(id: String, g: String) -> float:
	var slot := slot_of(id)
	if _grade_defs.is_empty() or slot == "body" or slot == "" or _starters.get(slot, "") == id:
		return 0.0
	var base := float((weapons.get(id, {}) as Dictionary).get("durability", _base_durability.get(slot, 0.0)))
	return base * float((_grade_defs.get(g, {}) as Dictionary).get("durability", 1.0))


## 0..1 durability left in [param slot] (1.0 for weapons that never break).
func durability_ratio(slot: String) -> float:
	if not wear.has(slot):
		return 1.0
	var m := max_durability(in_slot(slot), grade_of(slot))
	return clampf(float(wear[slot]) / m, 0.0, 1.0) if m > 0.0 else 1.0


## How good weapon [param id] of grade [param g] is: its tier, plus or minus
## a step per grade away from 보통.
func value(id: String, g: String) -> float:
	var step := float(_grade_order.find(g) - _grade_order.find(default_grade())) if _grade_order.has(g) else 0.0
	return tier_of(id) + step * 0.6


## Uses the weapon in [param slot] [param amount] times. Returns the id of
## the weapon that broke ("" when nothing broke); the starter comes back.
func use(slot: String, amount: float = 1.0) -> String:
	if not wear.has(slot):
		return ""
	wear[slot] = float(wear[slot]) - amount
	if float(wear[slot]) > 0.0:
		return ""
	var broke := in_slot(slot)
	_put(slot, str(_starters.get(slot, "")), default_grade())
	return broke


func _put(slot: String, id: String, g: String) -> void:
	match slot:
		"melee": melee = id
		"gun": gun = id
		"body": body = id
	grades[slot] = g
	var m := max_durability(id, g)
	if m > 0.0:
		wear[slot] = m
	else:
		wear.erase(slot)


## Weapon id equipped in [param slot] ("melee" or "gun").
func in_slot(slot: String) -> String:
	match slot:
		"melee": return melee
		"gun": return gun
		"body": return body
	return ""


## Slot that weapon [param id] belongs to ("" if unknown).
func slot_of(id: String) -> String:
	return str((weapons.get(id, {}) as Dictionary).get("slot", ""))


## Tier of weapon [param id] (0 if unknown).
func tier_of(id: String) -> int:
	return int((weapons.get(id, {}) as Dictionary).get("tier", 0))


## True when [param id] of grade [param g] would be an upgrade over the
## weapon in its slot. A nearly broken weapon (under a quarter left) counts
## for less, so a fresh one of the same kind replaces it.
func would_upgrade(id: String, g: String = "") -> bool:
	var slot := slot_of(id)
	if slot == "":
		return false
	if g == "":
		g = default_grade()
	var cur := value(in_slot(slot), grade_of(slot)) if in_slot(slot) != "" else -1.0
	if durability_ratio(slot) < 0.25:
		cur -= 0.5
	return value(id, g) > cur + 0.01


## Equips [param id] (grade [param g]) if it is an upgrade. Returns true when equipped.
func offer(id: String, g: String = "") -> bool:
	if not would_upgrade(id, g):
		return false
	_put(slot_of(id), id, g if g != "" else default_grade())
	return true


## Equips [param id] (grade [param g]) whatever its value (a weapon the
## player chose to craft). Returns false when [param id] is unknown or the
## same weapon and grade are already in hand.
func equip(id: String, g: String = "") -> bool:
	var slot := slot_of(id)
	if g == "":
		g = default_grade()
	if slot == "" or (in_slot(slot) == id and grade_of(slot) == g and durability_ratio(slot) >= 1.0):
		return false
	_put(slot, id, g)
	return true


## Item id of the ammo the weapon in [param slot] uses ("" for none). Guns use
## "ammo" unless their stats name another item (석궁 → "bolts").
func ammo_of(slot: String) -> String:
	var d: Dictionary = weapons.get(in_slot(slot), {})
	if d.has("ammo"):
		return str(d["ammo"])
	return "ammo" if slot == "gun" else ""


## Stat [param key] of the weapon in [param slot], or [param fallback].
## "damage" includes the grade multiplier.
func stat(slot: String, key: String, fallback: float = 0.0) -> float:
	var v := float((weapons.get(in_slot(slot), {}) as Dictionary).get(key, fallback))
	return v * damage_mul(slot) if key == "damage" else v


## Korean display name of the weapon in [param slot].
func display_name(slot: String) -> String:
	return str((weapons.get(in_slot(slot), {}) as Dictionary).get("name", in_slot(slot)))


## Display name with the grade in front ("좋은 소방도끼"); starters and
## armour have no grade shown.
func graded_name(slot: String) -> String:
	var gn := grade_name(grade_of(slot))
	if gn == "" or slot == "body" or _starters.get(slot, "") == in_slot(slot):
		return display_name(slot)
	return gn + " " + display_name(slot)
