class_name Broadcasts
extends Node
## The voices of a country falling apart, region by region (balance
## "broadcasts"):
## - 재난문자: each region has its own short chain of emergency texts, one
##   at a set point of each day ("disaster_texts": {region id: [{day, at,
##   text}]}), so three days in a place read like a story. They wait while
##   another alert is on screen.
## - 안내방송: the place's own public address now and then during the day
##   ("pa": {region id: {sound, prefix, lines, first, min_seconds,
##   max_seconds}}): the apartment office (관리사무소) in Seoul, the rest
##   stop in Pyeongtaek, the station in Daejeon, the quay in Busan.
## Runs on the host (or alone); friends get the texts through the usual
## alert and toast messages and hear the chime from [method sound_for].
##
## Usage (Game): [code]var b := Broadcasts.new(); b.game = self; add_child(b)[/code]

## The game this runs in.
var game: Game
var _fired: Dictionary = {}
var _pa_in := -1.0
var _pa_next := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4242


func _process(delta: float) -> void:
	if game == null or game.net_puppet or game.ended or game.in_menu() or game.region.is_empty():
		return
	var region := str(game.region.get("id", ""))
	if game.cycle.phase != DayNightCycle.Phase.DAY:
		return
	var day := game.cycle.night_index
	var at := game.cycle.phase_progress()
	_disaster_texts(region, day, at)
	_announcements(region, delta)


func _disaster_texts(region: String, day: int, at: float) -> void:
	var list: Array = game.balance.dict("broadcasts.disaster_texts").get(region, [])
	for i in list.size():
		var e: Dictionary = list[i]
		var key := "%s:%d" % [region, i]
		if _fired.has(key) or int(e.get("day", 1)) != day or at < float(e.get("at", 0.0)):
			continue
		if game.alert_showing():
			return
		_fired[key] = true
		game.alert(str(e.get("text", "")))
		return


func _announcements(region: String, delta: float) -> void:
	var pa: Dictionary = game.balance.dict("broadcasts.pa").get(region, {})
	var lines: Array = pa.get("lines", [])
	if lines.is_empty():
		return
	if _pa_in < 0.0:
		_pa_in = float(pa.get("first", 25.0))
	_pa_in -= delta
	if _pa_in > 0.0:
		return
	_pa_in = _rng.randf_range(float(pa.get("min_seconds", 70.0)), float(pa.get("max_seconds", 120.0)))
	var line := str(lines[_pa_next % lines.size()])
	_pa_next += 1
	game.toast("%s %s" % [str(pa.get("prefix", "")), line])


## The chime for a shown line [param msg] ("" for none): the 재난문자 alarm
## for emergency texts, the place's chime for its announcements.
static func sound_for(msg: String, balance: Balance) -> String:
	if msg.begins_with("[재난문자]") or msg.begins_with("[긴급재난문자]"):
		return str(balance.get_value("broadcasts.alarm_sound", "cbs_alert"))
	var pa: Dictionary = balance.dict("broadcasts.pa")
	for region in pa:
		var p: Dictionary = pa[region]
		var prefix := str(p.get("prefix", ""))
		if prefix != "" and msg.begins_with(prefix):
			return str(p.get("sound", ""))
	return ""
