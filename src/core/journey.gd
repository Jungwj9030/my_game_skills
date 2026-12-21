class_name Journey
extends RefCounted
## The trip south (여정): 서울 → ... → 부산항, a few nights in each region.
##
## Surviving a region's last night moves the team to the next region with
## what it can carry: weapons, armour, health and a backpack-limited share of
## the stash. Losing ends the journey. The state outlives the scene reload
## between regions through [member current] (a static).
## Regions and carry rules come from "journey" in game_balance.json.
## Pure rules, unit-tested.

## The journey in progress, or null (a fresh start).
static var current: Journey = null

var regions: Array = []
## 0-based region the team is in.
var index := 0
## Carried stash: item → count.
var stash: Dictionary = {}
## Per survivor slot: {"melee", "gun", "body", "hp_ratio", "infected"}.
var survivors: Array = []
## Team setup kept between regions.
var team_size := 4
var mix := "balanced"
## Teammate-bot skill ([BotSkill] id) carried to the next region.
var bot_skill := "normal"
## Zombie difficulty ([ZombieDifficulty] id) carried to the next region.
var difficulty := "normal"
## Jobs of the team, slot by slot, so bots keep theirs between regions.
var professions: Array = []
## The player's raised character ([CharacterProfile] id; "" in demos).
var character_id := ""
var max_per_item := 6
var heal_on_travel := 0.5


## Builds a journey at the first region from the "journey" block.
static func from_defs(defs: Dictionary) -> Journey:
	var j := Journey.new()
	j.regions = defs.get("regions", [])
	var carry: Dictionary = defs.get("carry", {})
	j.max_per_item = int(carry.get("max_per_item", 6))
	j.heal_on_travel = float(defs.get("heal_on_travel", 0.5))
	return j


## Data of the current region (empty when out of range).
func region() -> Dictionary:
	return regions[index] if index >= 0 and index < regions.size() else {}


## Data of the region after this one (empty on the last).
func next_region() -> Dictionary:
	return regions[index + 1] if index + 1 < regions.size() else {}


## True in the last region (surviving it ends the game in a win).
func is_last() -> bool:
	return index >= regions.size() - 1


## Region multiplier [param key] (1.0 when not listed).
func mul(key: String) -> float:
	return float(region().get(key, 1.0))


## What fits in the backpack from [param counts]: at most
## [member max_per_item] of each item.
func pack(counts: Dictionary) -> Dictionary:
	var out := {}
	for k in counts:
		var n := mini(int(counts[k]), max_per_item)
		if n > 0:
			out[k] = n
	return out


## Moves on to the next region carrying [param counts] and the
## [param p_survivors] snapshot. Health heals by [member heal_on_travel] of
## what is missing on the way. Returns false on the last region.
func travel(counts: Dictionary, p_survivors: Array) -> bool:
	if is_last():
		return false
	index += 1
	stash = pack(counts)
	survivors = []
	for s in p_survivors:
		var d: Dictionary = (s as Dictionary).duplicate()
		var hp := float(d.get("hp_ratio", 1.0))
		d["hp_ratio"] = clampf(hp + (1.0 - hp) * heal_on_travel, 0.1, 1.0)
		survivors.append(d)
	return true
