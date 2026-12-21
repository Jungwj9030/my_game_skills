class_name ZombieDifficulty
extends RefCounted
## How hard the zombies are (좀비 난이도), picked on the team screen (D):
## [br]- easy 쉬움: fewer zombies, far fewer big ones (덩치·비명·악취), softer
##   hits. For seeing the whole road south. The run pays less experience.
## [br]- normal 보통: the game as designed (hard, learn by dying).
## [br]- hard 어려움: more and tougher zombies for teams that know the game.
##   Pays more experience.
## It sits on top of the team-size scaling ([TeamScaling]): [method apply]
## multiplies the scaling the team size and region already set.
## Every knob is a multiplier from "zombie_difficulty" in game_balance.json;
## a missing level or field falls back to normal (1.0). Pure data, unit-tested.

const ORDER := ["easy", "normal", "hard"]
const DEFAULT := "normal"

var id := DEFAULT
var display_name := "보통"
## One line for the team screen.
var line := ""
## × every zombie count (night waves, day streets, lurkers, hordes).
var zombies := 1.0
## Extra × on the big and special zombies only ([constant TeamScaling.SPECIALS]).
var specials := 1.0
## × zombie hit points.
var zombie_hp := 1.0
## × zombie (and boss) hits on survivors.
var zombie_damage := 1.0
## × boss hit points.
var boss_hp := 1.0
## × the experience the player's character earns this run.
var xp := 1.0


## Level [param level_id] from the "zombie_difficulty" block [param defs].
## An unknown id gives normal.
static func from_defs(defs: Dictionary, level_id: String) -> ZombieDifficulty:
	var z := ZombieDifficulty.new()
	var levels: Dictionary = defs.get("levels", {})
	if not levels.has(level_id):
		level_id = DEFAULT
	z.id = level_id
	var d: Dictionary = levels.get(level_id, {})
	z.display_name = str(d.get("name", {"easy": "쉬움", "normal": "보통", "hard": "어려움"}.get(level_id, level_id)))
	z.line = str(d.get("line", ""))
	z.zombies = maxf(float(d.get("zombies", 1.0)), 0.05)
	z.specials = maxf(float(d.get("specials", 1.0)), 0.0)
	z.zombie_hp = maxf(float(d.get("zombie_hp", 1.0)), 0.05)
	z.zombie_damage = maxf(float(d.get("zombie_damage", 1.0)), 0.0)
	z.boss_hp = maxf(float(d.get("boss_hp", 1.0)), 0.05)
	z.xp = maxf(float(d.get("xp", 1.0)), 0.0)
	return z


## The level after [param level_id] on the team screen (wraps round).
static func next_id(level_id: String) -> String:
	var i := ORDER.find(level_id)
	return ORDER[(i + 1) % ORDER.size()] if i >= 0 else DEFAULT


## True for a known level id.
static func is_level(level_id: String) -> bool:
	return level_id in ORDER


## Multiplies [param scaling] by this level. Kill goals follow the zombie
## count so a "kill N" goal stays reachable.
func apply(scaling: TeamScaling) -> void:
	scaling.zombie_mul *= zombies
	scaling.kill_goal_mul *= zombies
	scaling.special_mul *= specials
	scaling.hp_mul *= zombie_hp
	scaling.damage_mul *= zombie_damage
	scaling.boss_hp_mul *= boss_hp
