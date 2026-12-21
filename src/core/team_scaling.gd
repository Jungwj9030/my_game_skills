class_name TeamScaling
extends RefCounted
## How hard a run is for a team of [member size] survivors (1 = 솔로, 4 = full
## team). More survivors means more zombies, tougher zombies and stronger hits,
## so a full team faces the hardest run while one survivor alone can still win.
##
## Numbers come from "team_scaling.by_size" in game_balance.json:
## [br]- [code]zombies[/code]: multiplier on every zombie count (night waves,
##   day streets, building lurkers, crate guards, noise hordes)
## [br]- [code]zombie_hp[/code]: multiplier on zombie hit points
## [br]- [code]zombie_damage[/code]: multiplier on zombie hits against survivors
## [br]- [code]kill_goals[/code]: multiplier on "kill N zombies" day goals
## [br]- [code]start_bonus[/code]: {item: count} added to the start stash
## Pure rules (no nodes), so it is unit-tested.
## Design: design/game-brief.md (Team size).

## Zombie types that [member special_mul] scales: the big (덩치) and special
## ones that make a night hard.
const SPECIALS := ["brute", "screamer", "stinker"]

var size := 4
var zombie_mul := 1.0
var hp_mul := 1.0
var damage_mul := 1.0
var kill_goal_mul := 1.0
## Boss hit points multiplier ("boss_hp").
var boss_hp_mul := 1.0
## Extra multiplier on the big and special zombies ([constant SPECIALS]) on
## top of [member zombie_mul] (zombie difficulty, [ZombieDifficulty]).
var special_mul := 1.0
var start_bonus: Dictionary = {}


## Builds the scaling for a team of [param p_size] from the "team_scaling"
## block. A size with no entry uses the nearest smaller one that has one.
static func from_defs(defs: Dictionary, p_size: int) -> TeamScaling:
	var t := TeamScaling.new()
	t.size = clampi(p_size, 1, 4)
	var by: Dictionary = defs.get("by_size", {})
	var row: Dictionary = {}
	for n in range(t.size, 0, -1):
		if by.has(str(n)):
			row = by[str(n)]
			break
	t.zombie_mul = float(row.get("zombies", 1.0))
	t.hp_mul = float(row.get("zombie_hp", 1.0))
	t.damage_mul = float(row.get("zombie_damage", 1.0))
	t.kill_goal_mul = float(row.get("kill_goals", t.zombie_mul))
	t.start_bonus = row.get("start_bonus", {})
	t.boss_hp_mul = float(row.get("boss_hp", 1.0))
	return t


## [param n] zombies scaled for this team. Never turns a non-zero count into
## zero, so a solo night still has every zombie type that was planned.
func count(n: int) -> int:
	if n <= 0:
		return 0
	return maxi(1, roundi(n * zombie_mul))


## [param n] zombies of [param type] scaled for this team: [method count],
## times [member special_mul] for the big and special types. A planned
## special still never drops to zero.
func count_of(type: String, n: int) -> int:
	if n <= 0:
		return 0
	if type in SPECIALS:
		return maxi(1, roundi(n * zombie_mul * special_mul))
	return count(n)


## Every count in [param counts] (type → count) scaled with [method count_of].
func counts(p_counts: Dictionary) -> Dictionary:
	var out := {}
	for k in p_counts:
		out[k] = count_of(str(k), int(p_counts[k]))
	return out


## Kill-goal target [param n] scaled for this team (at least 1).
func kill_goal(n: int) -> int:
	return maxi(1, roundi(n * kill_goal_mul))
