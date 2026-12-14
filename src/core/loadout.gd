class_name Loadout
extends RefCounted
## A survivor's two weapon slots: "melee" and "gun".
##
## Weapon stats (name, slot, tier, damage...) come from the "weapons" block of
## game_balance.json. A found weapon replaces the one in its slot only when its
## tier is higher.

var weapons: Dictionary
var melee := ""
var gun := ""


## [param p_weapons] is the "weapons" block; slots start with the given ids.
func _init(p_weapons: Dictionary, p_melee: String = "bat", p_gun: String = "pistol") -> void:
	weapons = p_weapons
	melee = p_melee
	gun = p_gun


## Weapon id equipped in [param slot] ("melee" or "gun").
func in_slot(slot: String) -> String:
	return melee if slot == "melee" else gun


## Slot that weapon [param id] belongs to ("" if unknown).
func slot_of(id: String) -> String:
	return str((weapons.get(id, {}) as Dictionary).get("slot", ""))


## Tier of weapon [param id] (0 if unknown).
func tier_of(id: String) -> int:
	return int((weapons.get(id, {}) as Dictionary).get("tier", 0))


## True when [param id] would be an upgrade over the weapon in its slot.
func would_upgrade(id: String) -> bool:
	var slot := slot_of(id)
	if slot == "":
		return false
	return tier_of(id) > tier_of(in_slot(slot))


## Equips [param id] if it is an upgrade. Returns true when equipped.
func offer(id: String) -> bool:
	if not would_upgrade(id):
		return false
	if slot_of(id) == "melee":
		melee = id
	else:
		gun = id
	return true


## Stat [param key] of the weapon in [param slot], or [param fallback].
func stat(slot: String, key: String, fallback: float = 0.0) -> float:
	return float((weapons.get(in_slot(slot), {}) as Dictionary).get(key, fallback))


## Korean display name of the weapon in [param slot].
func display_name(slot: String) -> String:
	return str((weapons.get(in_slot(slot), {}) as Dictionary).get("name", in_slot(slot)))
