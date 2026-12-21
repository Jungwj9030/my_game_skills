class_name NowTask
extends RefCounted
## "지금 할 일": the one thing a player should do right now, always on screen.
## Picks from what is happening (a teammate down, infection, hunger, dusk,
## night, today's goals) so a first-time player is never left wondering what
## to do. Pure rules, unit-tested; [Hud] fills the facts and draws the line.
##
## Facts (all optional):
## [br]- [code]me_downed[/code] bool, [code]mate_downed[/code] name of a downed teammate ("")
## [br]- [code]infected[/code] bool, [code]antidote[/code] count
## [br]- [code]starving[/code] bool, [code]food[/code] count
## [br]- [code]phase[/code] "day" | "dusk" | "night"
## [br]- [code]in_shelter[/code] bool, [code]shelter[/code] name of where to spend the night
## [br]- [code]bare[/code] label of a shelter opening with no planks (""), [code]planks[/code] count
## [br]- [code]weakest[/code] label of the weakest opening ("")
## [br]- [code]goal[/code] text of the first unfinished day goal ("")
## [br]- [code]calm[/code] whole seconds until tonight's horde starts (0: it has)
## Texts ("now_task" in game_balance.json) use {name} {shelter} {opening} {goal} {calm}.
## Returns {kind, text}; kind "shelter" means "go to the shelter" (the HUD
## points at it), "" means nothing to show.


static func pick(f: Dictionary, texts: Dictionary) -> Dictionary:
	if f.get("me_downed", false):
		return _out("downed", texts, f)
	if str(f.get("mate_downed", "")) != "":
		return _out("mate_downed", texts, f)
	if f.get("infected", false):
		return _out("infected_antidote" if int(f.get("antidote", 0)) > 0 else "infected", texts, f)
	if f.get("starving", false) and int(f.get("food", 0)) > 0:
		return _out("starving", texts, f)
	var phase := str(f.get("phase", "day"))
	if phase == "night":
		if not f.get("in_shelter", false):
			return _out("night_out", texts, f, "shelter")
		if int(f.get("calm", 0)) > 0:
			return _out("night_calm", texts, f)
		if str(f.get("weakest", "")) != "" and int(f.get("planks", 0)) > 0:
			return _out("night_board", texts, f)
		return _out("night_hold", texts, f)
	if phase == "dusk":
		if not f.get("in_shelter", false):
			return _out("dusk_go", texts, f, "shelter")
		if str(f.get("bare", "")) != "" and int(f.get("planks", 0)) > 0:
			return _out("dusk_board", texts, f)
		return _out("dusk_ready", texts, f)
	if str(f.get("goal", "")) != "":
		return _out("day_goal", texts, f)
	return _out("day_free", texts, f)


static func _out(key: String, texts: Dictionary, f: Dictionary, kind: String = "") -> Dictionary:
	var t := str(texts.get(key, ""))
	t = t.replace("{name}", str(f.get("mate_downed", ""))).replace("{shelter}", str(f.get("shelter", ""))) \
		.replace("{opening}", str(f.get("bare", ""))).replace("{goal}", str(f.get("goal", ""))) \
		.replace("{weakest}", str(f.get("weakest", ""))).replace("{calm}", str(int(f.get("calm", 0))))
	return {"kind": kind if kind != "" else key, "key": key, "text": t}
