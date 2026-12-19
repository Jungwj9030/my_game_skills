class_name BotSkill
extends RefCounted
## How good the teammate bots are (봇 실력), picked on the team screen (B):
## [br]- rookie 신참: slow to react, misses, heals late, scared chatter. The
##   player has to lead and carry; the run pays more experience for it.
## [br]- normal 보통: the bots as they always were.
## [br]- veteran 베테랑: quick, accurate, heals early, calls out what it sees.
##   Strong at backing people up, not at winning alone: its damage barely
##   rises, and with nobody playing the team still falls (design rule: even
##   the best bots never clear a run by themselves).
## Every knob is a multiplier (or an absolute threshold) from "bot_skill" in
## game_balance.json; a missing level or field falls back to normal (1.0).
## Pure data, unit-tested.

const ORDER := ["rookie", "normal", "veteran"]
const DEFAULT := "normal"

var id := DEFAULT
var display_name := "보통"
## One line for the team screen.
var line := ""
## × the bots' aim error (bigger misses more).
var aim_error := 1.0
## × the bots' damage.
var damage := 1.0
## × the seconds between a bot's decisions (bigger reacts slower).
var think := 1.0
## × how far a bot notices and engages zombies.
var notice := 1.0
## HP below which a bot uses a med on itself or a hurt teammate nearby
## (negative: use "bots.heal_below_hp").
var heal_below_hp := -1.0
## × the experience the player's character earns this run.
var xp := 1.0
## Line set the bot chatter uses ([BotTalk]): "rookie", "normal", "veteran".
var voice := "normal"


## Level [param level_id] from the "bot_skill" block [param defs]. An unknown
## id gives normal.
static func from_defs(defs: Dictionary, level_id: String) -> BotSkill:
	var b := BotSkill.new()
	var levels: Dictionary = defs.get("levels", {})
	if not levels.has(level_id):
		level_id = DEFAULT
	b.id = level_id
	b.voice = level_id
	var d: Dictionary = levels.get(level_id, {})
	b.display_name = str(d.get("name", {"rookie": "신참", "normal": "보통", "veteran": "베테랑"}.get(level_id, level_id)))
	b.line = str(d.get("line", ""))
	b.aim_error = float(d.get("aim_error", 1.0))
	b.damage = float(d.get("damage", 1.0))
	b.think = maxf(float(d.get("think", 1.0)), 0.1)
	b.notice = float(d.get("notice", 1.0))
	b.heal_below_hp = float(d.get("heal_below_hp", -1.0))
	b.xp = float(d.get("xp", 1.0))
	return b


## The level after [param level_id] on the team screen (wraps round).
static func next_id(level_id: String) -> String:
	var i := ORDER.find(level_id)
	return ORDER[(i + 1) % ORDER.size()] if i >= 0 else DEFAULT


## True for a known level id.
static func is_level(level_id: String) -> bool:
	return level_id in ORDER


## HP threshold for using a med: this level's, else [param fallback].
func heal_threshold(fallback: float) -> float:
	return heal_below_hp if heal_below_hp >= 0.0 else fallback
