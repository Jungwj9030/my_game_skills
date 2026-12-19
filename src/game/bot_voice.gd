class_name BotVoice
extends RefCounted
## The teammate bots' voice (봇과 소통), host side. Built on [BotTalk]:
## [br]- Chatter: [BotBrain] and the game call [method event] when something
##   happens; a bot speaks a line in its skill's voice ([member BotSkill.voice])
##   as a speech bubble (mirrored to friends by [method Survivor.say]). The
##   time of day ("dusk", "night") and small talk ("quiet") come from
##   [method tick].
## [br]- "다들 어때?" ([method ask_team], the ask_team key): every bot that
##   hears the asker answers in turn with [method BotTalk.status_line].
## [br]- Asks: now and then a bot proposes something to a person (Y yes,
##   N no; [method BotTalk.pick_ask]). Yes turns into a team call or a
##   heal ([method Game.set_ping], [member Game.heal_healer]). The card for
##   the player of this game is [member mine]; a friend's goes over the
##   network as personal "bot_ask" and comes back as action "ask_answer".
## Lines and thresholds: "bot_talk" in game_balance.json.

var game: Game
var talk := BotTalk.new()
var defs: Dictionary = {}
## The ask waiting on the player of this game (HUD card), or {}:
## {id, from (index), kind, text, t}.
var mine: Dictionary = {}
## Open asks by person index: {id, from, kind, t}.
var _asks: Dictionary = {}
var _seq := 0
var _now := 0.0
var _check := 0.0
## Person index → time before which no new ask goes to them.
var _ask_ready: Dictionary = {}
## Person index → seconds spent far from every teammate.
var _alone: Dictionary = {}
## Status answers waiting their turn: [{at, who, to (Survivor), text}].
var _queue: Array = []
var _was_dusk := false
var _was_night := false


func setup(g: Game) -> void:
	game = g
	defs = g.balance.dict("bot_talk")


## The skill voice the bots speak in.
func _voice() -> String:
	return game.bot_skill.voice if game.bot_skill else "normal"


## Bot [param s] says an [param event] line if it may ([method BotTalk.allow]).
## [param vars] fills {n}, {item}, {name}. Returns true when it spoke.
func event(s: Survivor, ev: String, vars: Dictionary = {}, urgent: bool = false) -> bool:
	if s == null or not s.is_bot or s.stats.is_downed or game.ended:
		return false
	if not talk.allow(defs, ev, s.index, _now, urgent):
		return false
	s.say(talk.line(defs, ev, _voice(), game.rng, vars), _color(ev), 2.6)
	return true


func _color(ev: String) -> Color:
	match ev:
		"spot", "hurt", "no_ammo":
			return Color("ffb08a")
		"save":
			return Color("7dff8a")
		"found":
			return Color("ffe28a")
		"thanks":
			return Color("9fe6ff")
	return Color("dfe6ee")


## A survivor found [param found]: a bot mentions the first item worth
## mentioning ("bot_talk.found_items").
func on_found(s: Survivor, found: Array) -> void:
	if not s.is_bot:
		return
	var worth: Array = defs.get("found_items", [])
	for item in found:
		if str(item) in worth:
			event(s, "found", {"item": Game.ITEM_NAMES.get(str(item), str(item))})
			return


## [param reviver] brought [param revived] back up: a bot thanks a person.
func on_revived(reviver: Survivor, revived: Survivor) -> void:
	if revived.is_bot and not reviver.is_bot:
		event(revived, "thanks", {"name": reviver.display_name}, true)


## A friend's mirror: only counts down the ask card ([member mine]).
func tick_card(delta: float) -> void:
	if not mine.is_empty():
		mine["t"] = float(mine["t"]) - delta
		if float(mine["t"]) <= 0.0:
			mine = {}


## Called every physics frame by [Game] (host or alone).
func tick(delta: float) -> void:
	_now += delta
	for i in range(_queue.size() - 1, -1, -1):
		var q: Dictionary = _queue[i]
		if _now >= float(q["at"]):
			var who: Survivor = q["who"]
			if is_instance_valid(who) and not who.stats.is_downed:
				# A short bubble over the head, the whole answer in the log.
				who.say(str(q["text"]).get_slice(" · ", 0), Color("cfe8ff"), 3.0)
				if is_instance_valid(q["to"]):
					game.personal(q["to"], "toast", ["%s: %s" % [who.display_name, q["text"]]])
			_queue.remove_at(i)
	for k in _asks.keys():
		var a: Dictionary = _asks[k]
		a["t"] = float(a["t"]) - delta
		if float(a["t"]) <= 0.0:
			_asks.erase(k)
	if not mine.is_empty():
		mine["t"] = float(mine["t"]) - delta
		if float(mine["t"]) <= 0.0:
			mine = {}
	_check -= delta
	if _check > 0.0 or game.ended:
		return
	_check = 1.0
	_time_of_day()
	for p in game.survivors:
		if not p.is_bot:
			_track_alone(p)
			_maybe_ask(p)


func _bots() -> Array[Survivor]:
	var out: Array[Survivor] = []
	for s in game.survivors:
		if s.is_bot and not s.stats.is_downed and not s.stats.is_dead:
			out.append(s)
	return out


func _time_of_day() -> void:
	var dusk := game.cycle.is_dusk()
	var night := game.cycle.phase == DayNightCycle.Phase.NIGHT
	var bots := _bots()
	if not bots.is_empty():
		var who: Survivor = bots[game.rng.randi_range(0, bots.size() - 1)]
		if dusk and not _was_dusk:
			event(who, "dusk")
		elif night and not _was_night:
			event(who, "night")
		elif not dusk and not night and game.rng.randf() < float(defs.get("quiet_chance", 0.04)):
			var z := 0
			for zz in game.zombies:
				if zz.plane_pos().distance_to(who.plane_pos()) < float(defs.get("quiet_zombie_radius", 14.0)):
					z += 1
			if z == 0:
				event(who, "quiet")
	_was_dusk = dusk
	_was_night = night


func _track_alone(p: Survivor) -> void:
	var near := INF
	for o in game.survivors:
		if o != p and not o.stats.is_downed and not o.stats.is_dead:
			near = minf(near, o.plane_pos().distance_to(p.plane_pos()))
	var a: Dictionary = defs.get("asks", {})
	if near > float(a.get("regroup_beyond", 30.0)) and near != INF:
		_alone[p.index] = float(_alone.get(p.index, 0.0)) + 1.0
	else:
		_alone[p.index] = 0.0


## Puts at most one ask to person [param p] when one fits and the last one
## was long enough ago.
func _maybe_ask(p: Survivor) -> void:
	if p.stats.is_downed or _asks.has(p.index) or _now < float(_ask_ready.get(p.index, 0.0)):
		return
	if p == game.player and not game.supplies.incoming.is_empty():
		return
	var a: Dictionary = defs.get("asks", {})
	var bots := _bots()
	if bots.is_empty():
		return
	var day := game.cycle.phase == DayNightCycle.Phase.DAY
	var home := game.night_shelter_for(p)
	var zombies_near := 0
	for z in game.zombies:
		if z.plane_pos().distance_to(p.plane_pos()) < float(a.get("heal_zombie_radius", 8.0)):
			zombies_near += 1
	# The bot that asks: the closest one with a med when the person is hurt,
	# else the closest one.
	var closest: Survivor = null
	var medic: Survivor = null
	for b in bots:
		var d := b.plane_pos().distance_to(p.plane_pos())
		if closest == null or d < closest.plane_pos().distance_to(p.plane_pos()):
			closest = b
		if d <= float(a.get("heal_check_radius", 16.0)) and game.supplies.have(b, "med") > 0 \
				and (medic == null or d < medic.plane_pos().distance_to(p.plane_pos())):
			medic = b
	var rich: Survivor = null
	if day:
		for b in bots:
			var sh := game.world.shelter_at(b.plane_pos())
			if sh == null or sh.has_point(p.plane_pos()):
				continue
			var left := 0
			for spot in sh.loot_spots:
				if spot.has_loot():
					left += 1
			if left >= int(a.get("loot_min_left", 3)):
				rich = b
				break
	var facts := {
		"day": day, "dusk": game.cycle.is_dusk(),
		"player_hp_ratio": p.stats.hp / p.stats.max_hp, "bot_has_med": medic != null, "zombies_near": zombies_near,
		"player_outside": game.world.shelter_at(p.plane_pos()) == null,
		"shelter_dist": home.center().distance_to(p.plane_pos()) if home else 0.0,
		"alone_dist": closest.plane_pos().distance_to(p.plane_pos()),
		"alone_seconds": float(_alone.get(p.index, 0.0)),
		"rich_spot": rich != null,
	}
	var kind := BotTalk.pick_ask(defs, facts)
	if kind == "":
		return
	var from: Survivor = medic if kind == "heal" else (rich if kind == "loot" else closest)
	if kind == "loot" and game.rng.randf() > float(a.get("loot_chance", 0.25)):
		return
	_open(p, from, kind)


func _texts(kind: String) -> Dictionary:
	return ((defs.get("asks", {}) as Dictionary).get("texts", {}) as Dictionary).get(kind, {})


func _open(p: Survivor, from: Survivor, kind: String) -> void:
	var a: Dictionary = defs.get("asks", {})
	_seq += 1
	var t := float(a.get("ask_seconds", 12.0))
	var text := str(_texts(kind).get("ask", "…"))
	_asks[p.index] = {"id": _seq, "from": from.index, "kind": kind, "t": t}
	_ask_ready[p.index] = _now + float(a.get("ask_cooldown", 45.0))
	from.say(text, Color("ffe7a8"), 3.0)
	game.sfx.play_ui("ping", -10.0)
	if p == game.player and not game.net_puppet:
		mine = {"id": _seq, "from": from.index, "kind": kind, "text": text, "t": t}
	else:
		game.personal(p, "bot_ask", [_seq, from.index, kind, text, t])


## Person [param p] answered ask [param id]: yes acts on it, no gets a
## friendly word back. Stale or unknown ids are ignored.
func answer(p: Survivor, id: int, yes: bool) -> void:
	var a: Dictionary = _asks.get(p.index, {})
	if p == game.player:
		mine = {}
	if a.is_empty() or int(a["id"]) != id:
		return
	_asks.erase(p.index)
	var from: Survivor = game.survivors[clampi(int(a["from"]), 0, game.survivors.size() - 1)]
	if from.stats.is_downed:
		return
	var kind := str(a["kind"])
	var tx := _texts(kind)
	from.say(str(tx.get("yes" if yes else "no", "알았어")), Color("9fe6ff") if yes else Color(1, 1, 1, 0.85), 2.2)
	if not yes:
		return
	match kind:
		"heal":
			game.heal_by = p
			game.heal_healer = from
			game.heal_time_left = float(game.call_info("heal")["seconds"])
		"go_in":
			game.order_bots("follow", p.plane_pos(), p)
		"regroup":
			game.order_bots("help", p.plane_pos(), p)
		"loot":
			game.order_bots("ammo", from.plane_pos(), p)


## "다들 어때?" from [param asker]: each bot within earshot (or over the
## radio) answers in turn with how it is doing.
func ask_team(asker: Survivor) -> void:
	if game.ended:
		return
	asker.say(str(defs.get("ask_team_text", "다들 어때?")), Color("cfe8ff"), 1.8)
	var mask := game.coop.reach_mask(asker)
	var at := _now + 0.5
	var answered := 0
	for b in _bots():
		if mask & (1 << b.index) == 0:
			continue
		var brain := b.controller as BotBrain
		var ammo_item := b.loadout.ammo_of("gun")
		var facts := {"hp_ratio": b.stats.hp / b.stats.max_hp, "meds": game.supplies.have(b, "med"),
			"ammo": game.supplies.have(b, ammo_item) if ammo_item != "" else 0,
			"infected": b.stats.infected, "doing": brain.doing if brain else "", "lacking": ""}
		if b.stats.hunger < float(defs.get("status_hungry_below", 30.0)) and game.supplies.have(b, "food") == 0:
			facts["lacking"] = "먹을 거"
		elif ammo_item != "" and int(facts["ammo"]) == 0:
			facts["lacking"] = Game.ITEM_NAMES.get(ammo_item, ammo_item)
		_queue.append({"at": at, "who": b, "to": asker, "text": BotTalk.status_line(facts)})
		at += float(defs.get("status_spacing", 0.7))
		answered += 1
	if answered == 0:
		game.personal(asker, "toast", ["대답이 없다. 동료가 멀거나 무전기 배터리가 없다"])
