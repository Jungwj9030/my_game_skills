class_name BotTalk
extends RefCounted
## What teammate bots say on their own (봇 말 걸기) and what they ask the
## player (봇 제안). Three parts, all pure and unit-tested:
## [br]- Chatter: a bot speaks up when something happens ("spot" zombies
##   coming, "hurt", "found" something good, "dusk", "night", "save" a downed
##   person, "thanks" for a revive, "no_ammo", "quiet" small talk by day).
##   Each event has lines per voice ([member BotSkill.voice]: rookie scared,
##   veteran precise) in "bot_talk.events"; [method allow] keeps one bot from
##   repeating itself ("cooldown" per event and bot) and the team from talking
##   over each other ("gap_seconds" between any two lines).
## [br]- Status: the answer to "다들 어때?" (the ask_team key), one short
##   line per bot built by [method status_line].
## [br]- Asks: a bot proposes something the player answers with Y / N
##   ([method pick_ask]): treat the player's wounds, walk in together at dusk,
##   regroup when the player wandered off alone, come loot a rich building.
##   "ask_cooldown" seconds pass between two asks to the same person.

## Fallback lines when the balance file lacks an event.
const DEFAULT_LINES := {
	"spot": ["좀비다! {n}마리!"],
	"hurt": ["나 다쳤어!"],
	"found": ["{item} 찾았다!"],
	"dusk": ["해 진다. 들어가자!"],
	"night": ["온다… 자리 잡아!"],
	"save": ["버텨! 지금 간다!"],
	"thanks": ["살았다… 고마워!"],
	"no_ammo": ["총알 떨어졌어!"],
	"quiet": ["…조용하네."],
}

var _next_any := 0.0
## "event:who" → time before which that bot keeps quiet about that event.
var _next: Dictionary = {}
## "event:voice" → index of the line used last (not repeated next time).
var _last: Dictionary = {}


## True (and remembered) when bot [param who] may say an [param event] line
## at time [param now]: nobody spoke in the last "gap_seconds" and this bot
## did not say this event in the last "cooldown" seconds. [param urgent]
## lines ("save", "thanks") skip the team gap but not the bot's own cooldown.
func allow(defs: Dictionary, event: String, who: int, now: float, urgent: bool = false) -> bool:
	if not urgent and now < _next_any:
		return false
	var key := "%s:%d" % [event, who]
	if now < float(_next.get(key, -1.0)):
		return false
	var ev: Dictionary = (defs.get("events", {}) as Dictionary).get(event, {})
	_next[key] = now + float(ev.get("cooldown", 20.0))
	_next_any = now + float(defs.get("gap_seconds", 3.5))
	return true


## Lines for [param event] in [param voice] ("lines_rookie" …), else the
## event's plain "lines", else [constant DEFAULT_LINES].
static func lines(defs: Dictionary, event: String, voice: String) -> Array:
	var ev: Dictionary = (defs.get("events", {}) as Dictionary).get(event, {})
	var own: Array = ev.get("lines_" + voice, [])
	if not own.is_empty():
		return own
	var plain: Array = ev.get("lines", [])
	return plain if not plain.is_empty() else DEFAULT_LINES.get(event, ["…"])


## A line for [param event] in [param voice] with {n}, {item}, {name}
## filled from [param vars]; never the same line twice in a row when there
## is more than one.
func line(defs: Dictionary, event: String, voice: String, rng: RandomNumberGenerator, vars: Dictionary = {}) -> String:
	var options := lines(defs, event, voice)
	var key := "%s:%s" % [event, voice]
	var k := rng.randi_range(0, options.size() - 1)
	if options.size() > 1 and k == int(_last.get(key, -1)):
		k = (k + 1) % options.size()
	_last[key] = k
	return fill(str(options[k]), vars)


## [param text] with every {key} replaced by [param vars][key].
static func fill(text: String, vars: Dictionary) -> String:
	for v in vars:
		text = text.replace("{%s}" % v, str(vars[v]))
	return text


## One bot's answer to "다들 어때?": how hurt it is, meds and ammo, what it
## is doing and what it lacks. [param facts]: hp_ratio, meds, ammo, doing,
## infected, lacking (item name or "").
static func status_line(facts: Dictionary) -> String:
	var hp := float(facts.get("hp_ratio", 1.0))
	var parts: Array[String] = []
	if hp >= 0.75:
		parts.append("멀쩡해")
	elif hp >= 0.4:
		parts.append("좀 다쳤어")
	else:
		parts.append("많이 다쳤어!")
	if bool(facts.get("infected", false)):
		parts.append("감염됐어")
	parts.append("약 %d" % int(facts.get("meds", 0)))
	parts.append("탄 %d" % int(facts.get("ammo", 0)))
	var doing := str(facts.get("doing", ""))
	if doing != "":
		parts.append(doing)
	var lacking := str(facts.get("lacking", ""))
	if lacking != "":
		parts.append("%s 필요해" % lacking)
	return " · ".join(parts)


## Which ask a bot puts to the player now, or "". [param facts]:
## [br]- day, dusk (bool): time of day.
## [br]- player_hp_ratio (float), bot_has_med (bool), zombies_near (int,
##   zombies close to the player): "heal" when the player is badly hurt,
##   this bot has a med and nothing is on them.
## [br]- player_outside (bool), shelter_dist (float, player to the night
##   shelter): "go_in" at dusk when the player is out and far from it.
## [br]- alone_dist (float, player to the nearest standing teammate),
##   alone_seconds (float): "regroup" by day after the player has been far
##   from everyone for a while.
## [br]- rich_spot (bool, this bot stands by a building with plenty left):
##   "loot", by day.
## Thresholds from the "bot_talk.asks" block [param defs].
static func pick_ask(defs: Dictionary, facts: Dictionary) -> String:
	var a: Dictionary = defs.get("asks", {})
	var day := bool(facts.get("day", false))
	var dusk := bool(facts.get("dusk", false))
	if float(facts.get("player_hp_ratio", 1.0)) < float(a.get("heal_below_ratio", 0.45)) \
			and bool(facts.get("bot_has_med", false)) and int(facts.get("zombies_near", 0)) == 0:
		return "heal"
	if dusk and bool(facts.get("player_outside", false)) \
			and float(facts.get("shelter_dist", 0.0)) > float(a.get("go_in_beyond", 18.0)):
		return "go_in"
	if day and not dusk and float(facts.get("alone_dist", 0.0)) > float(a.get("regroup_beyond", 30.0)) \
			and float(facts.get("alone_seconds", 0.0)) >= float(a.get("regroup_after_seconds", 25.0)):
		return "regroup"
	if day and not dusk and bool(facts.get("rich_spot", false)):
		return "loot"
	return ""
