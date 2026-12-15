class_name ShelterKit
extends RefCounted
## What the team has set up inside each building it can spend the night in:
## 침대 (bed), 발전기 (generator), 정비대 (repair bench). Pure state and rules,
## unit-tested and plain-data serializable ([method to_dict] /
## [method from_dict]) so a host can send it to clients.
##
## Furniture is built at the workbench and carried ([member pending]); when
## night falls it is set up in the building the team sleeps in. Effects (numbers from "shelter_kit" in game_balance.json):
## [br]- bed: everyone who wakes up in that building heals [code]bed.heal_ratio[/code] of max HP
## [br]- bench: weapons of everyone who wakes up there get [code]bench.repair_ratio[/code] durability back
## [br]- generator: switched on at night for [code]generator.fuel[/code] 기름, it
##   lights the building and shocks zombies hitting its barricades, but its
##   noise draws zombies all night.
## Design: design/game-brief.md (Shelter furnishing).

const PIECES: Array[String] = ["bed", "generator", "bench"]

## {shelter name: Array of piece ids}.
var built: Dictionary = {}
## Shelter names whose generator is running tonight.
var powered: Array[String] = []
## Built but not yet set up (carried until night).
var pending: Array[String] = []


## Carries a newly built [param piece] until night.
func carry(piece: String) -> bool:
	if not PIECES.has(piece):
		return false
	pending.append(piece)
	return true


## Nightfall: sets up every carried piece that [param shelter] lacks and
## returns them; pieces it already has stay carried.
func set_up(shelter: String) -> Array[String]:
	var placed: Array[String] = []
	var keep: Array[String] = []
	for piece in pending:
		if add(shelter, piece):
			placed.append(piece)
		else:
			keep.append(piece)
	pending = keep
	return placed


## True when [param shelter] has [param piece].
func has(shelter: String, piece: String) -> bool:
	return (built.get(shelter, []) as Array).has(piece)


## Adds [param piece] to [param shelter]. False when unknown or already there.
func add(shelter: String, piece: String) -> bool:
	if not PIECES.has(piece) or has(shelter, piece):
		return false
	if not built.has(shelter):
		built[shelter] = []
	(built[shelter] as Array).append(piece)
	return true


## Pieces in [param shelter], in build order.
func pieces(shelter: String) -> Array:
	return (built.get(shelter, []) as Array).duplicate()


## True when [param shelter]'s generator runs.
func is_powered(shelter: String) -> bool:
	return powered.has(shelter)


## Why the generator of [param shelter] cannot be switched on ("" when it
## can): no generator, already on, or not enough fuel in [param fuel_left].
func power_blocker(shelter: String, fuel_left: int, fuel_cost: int) -> String:
	if not has(shelter, "generator"):
		return "발전기 없음"
	if is_powered(shelter):
		return "이미 켜짐"
	if fuel_left < fuel_cost:
		return "기름 %d개 필요" % fuel_cost
	return ""


## Switches [param shelter]'s generator on (caller takes the fuel).
func power_on(shelter: String) -> bool:
	if not has(shelter, "generator") or is_powered(shelter):
		return false
	powered.append(shelter)
	return true


## Switches [param shelter]'s generator off.
func power_off(shelter: String) -> void:
	powered.erase(shelter)


## Dawn: generators run dry.
func dawn() -> void:
	powered.clear()


## Morning effects for someone who slept in [param shelter]:
## {"heal_ratio": float, "repair_ratio": float}, zeros when nothing applies.
func morning(shelter: String, defs: Dictionary) -> Dictionary:
	var out := {"heal_ratio": 0.0, "repair_ratio": 0.0}
	if has(shelter, "bed"):
		out["heal_ratio"] = float((defs.get("bed", {}) as Dictionary).get("heal_ratio", 0.0))
	if has(shelter, "bench"):
		out["repair_ratio"] = float((defs.get("bench", {}) as Dictionary).get("repair_ratio", 0.0))
	return out


## Plain-data copy for saving or sending over the network.
func to_dict() -> Dictionary:
	return {"built": built.duplicate(true), "powered": powered.duplicate(), "pending": pending.duplicate()}


## Rebuilds a kit from [method to_dict] output.
static func from_dict(d: Dictionary) -> ShelterKit:
	var k := ShelterKit.new()
	var b: Dictionary = d.get("built", {})
	for s in b:
		for p in b[s]:
			k.add(str(s), str(p))
	for s in d.get("powered", []):
		if k.has(str(s), "generator"):
			k.powered.append(str(s))
	for p in d.get("pending", []):
		k.carry(str(p))
	return k
