class_name GameSettings
extends RefCounted
## The player's settings: graphics quality and display, sound volumes, screen
## shake and key bindings. Saved as JSON on this computer
## (user://settings.json), separate from the characters ([SaveStore]).
## Pure data and rules; [SettingsApply] pushes them into the engine.
##
## Usage:
## [codeblock]
## var s := GameSettings.load_file()
## s.music = 0.5
## s.set_key("interact", KEY_F)   # swaps with "flashlight", which had F
## s.save_file()
## [/codeblock]

const PATH := "user://settings.json"
## Graphics levels, worst to best. "high" is the look the game was tuned on.
const QUALITIES := ["low", "medium", "high"]
const QUALITY_NAMES := {"low": "낮음", "medium": "보통", "high": "높음"}
## What each graphics level turns on. flashlight_shadows: "none", "mine"
## (only my own flashlight casts shadows) or "all". aa: "fxaa" or "smaa" edge
## smoothing; bounce: light bouncing off walls and ground (SSIL);
## contact_shadows: crisp shadows where feet and props touch the ground;
## neon_lights: neon signs colour the street around them.
const PRESETS := {
	"low": {"ssao": false, "mist": false, "smoke": false, "glow": false, "moon_shadows": false,
		"flashlight_shadows": "none", "shadow_size": 2048, "aa": "fxaa", "bounce": false, "contact_shadows": false, "neon_lights": false},
	"medium": {"ssao": false, "mist": true, "smoke": true, "glow": true, "moon_shadows": true,
		"flashlight_shadows": "mine", "shadow_size": 4096, "aa": "smaa", "bounce": false, "contact_shadows": true, "neon_lights": true},
	"high": {"ssao": true, "mist": true, "smoke": true, "glow": true, "moon_shadows": true,
		"flashlight_shadows": "all", "shadow_size": 4096, "aa": "smaa", "bounce": true, "contact_shadows": true, "neon_lights": true},
}
## Frame-rate caps offered in the menu (0 = no cap).
const FPS_CAPS := [0, 30, 60, 120, 144]
## 3D render scales offered in the menu (1 = full resolution).
const RENDER_SCALES := [0.5, 0.67, 0.75, 0.85, 1.0]
## Actions the player may rebind, in menu order, with their Korean names.
const REBINDABLE := [
	["move_up", "위로 이동"], ["move_down", "아래로 이동"], ["move_left", "왼쪽 이동"], ["move_right", "오른쪽 이동"],
	["sprint", "달리기"], ["walk", "걷기 (조용히)"], ["roll", "구르기·뿌리치기"],
	["interact", "길게: 뒤지기·막기·살리기"], ["coop", "업기·담 넘기·받쳐 주기"], ["ping", "핑 (길게: 부르기 휠)"],
	["flashlight", "손전등 켜기/끄기"],
	["weapon_melee", "근접 무기"], ["weapon_gun", "총"], ["eat", "먹기"], ["use_med", "약"], ["use_antidote", "해독제"],
	["throw_decoy", "폭죽 미끼"], ["throw_molotov", "화염병"],
	["inventory", "가방·보관함·거래 창"], ["craft_next", "제작법 다음"], ["craft_prev", "제작법 이전"],
	["trade_yes", "거래·봇 제안 수락"], ["trade_no", "거래·봇 제안 거절"], ["ask_team", "동료에게 다들 어때?"], ["toggle_goals", "목표 창 켜기/끄기"], ["help", "조작 안내 (길게)"],
	["team_plan", "밤 계획"], ["power", "발전기"],
]
## Bumped when the default layout changes; older saves lose their rebinds.
const KEYS_VERSION := 2
## Keys that cannot be bound (menus and the guide use them).
const RESERVED := [KEY_ESCAPE, KEY_F1, KEY_ENTER, KEY_KP_ENTER]

## Volumes, 0 (silent) … 1 (full).
var master := 0.8
var music := 0.7
var sfx := 0.9
## One of [constant QUALITIES].
var quality := "high"
var fullscreen := false
var vsync := true
## Frame-rate cap, 0 = none (see [constant FPS_CAPS]).
var fps_limit := 0
## 3D resolution multiplier (see [constant RENDER_SCALES]).
var render_scale := 1.0
## Screen shake strength, 0 (off) … 1 (full).
var shake := 1.0
## Show the mission panels (지금 할 일, 오늘의 목표) on the left.
var show_goals := true
## Game language: one of [constant Lang.LANGS], or "" to follow the computer
## ([method Lang.pick]).
var language := ""
## Teammate-bot skill last picked on the team screen ([BotSkill] id, "" =
## the balance default).
var bot_skill := ""
## Zombie difficulty last picked on the team screen ([ZombieDifficulty] id,
## "" = the balance default).
var zombie_difficulty := ""
## Rebound keys: action → physical keycode. Missing = the default key.
var binds: Dictionary = {}
## Default keys per action (action → Array of keycodes, first = main key).
var defaults: Dictionary = InputSetup.KEYS
## True when this was read from a save made before the current key layout
## (not saved): the game says once what moved.
var layout_changed := false


## A settings object read from [param d] (a parsed save); bad or unknown
## values fall back to the defaults.
static func from_dict(d: Dictionary) -> GameSettings:
	var s := GameSettings.new()
	s.master = _vol(d.get("master"), s.master)
	s.music = _vol(d.get("music"), s.music)
	s.sfx = _vol(d.get("sfx"), s.sfx)
	s.shake = _vol(d.get("shake"), s.shake)
	if str(d.get("quality", "")) in QUALITIES:
		s.quality = str(d["quality"])
	s.fullscreen = bool(d.get("fullscreen", s.fullscreen))
	s.vsync = bool(d.get("vsync", s.vsync))
	s.show_goals = bool(d.get("show_goals", s.show_goals))
	if str(d.get("bot_skill", "")) in BotSkill.ORDER:
		s.bot_skill = str(d["bot_skill"])
	if str(d.get("zombie_difficulty", "")) in ZombieDifficulty.ORDER:
		s.zombie_difficulty = str(d["zombie_difficulty"])
	if str(d.get("language", "")) in Lang.LANGS:
		s.language = str(d["language"])
	var fps: Variant = d.get("fps_limit", 0)
	if (fps is int or fps is float) and FPS_CAPS.has(int(fps)):
		s.fps_limit = int(fps)
	var rs: Variant = d.get("render_scale", 1.0)
	if rs is int or rs is float:
		s.render_scale = clampf(float(rs), RENDER_SCALES[0], 1.0)
	var b: Variant = d.get("binds", {})
	# Saves from before the key layout changed (KEYS_VERSION) drop their
	# rebinds: an old swap would now land on a different, surprising key.
	var v: Variant = d.get("keys_version", 1)
	s.layout_changed = not d.is_empty() and (not (v is int or v is float) or int(v) < KEYS_VERSION)
	if b is Dictionary and (v is int or v is float) and int(v) >= KEYS_VERSION:
		for action in b:
			var key: Variant = b[action]
			if (key is int or key is float) and s.is_rebindable(str(action)) and not RESERVED.has(int(key)) and int(key) > 0:
				s.binds[str(action)] = int(key)
	s._drop_clashes()
	return s


static func _vol(v: Variant, fallback: float) -> float:
	if v is int or v is float:
		return clampf(float(v), 0.0, 1.0)
	return fallback


## The settings as a JSON-ready dictionary.
func to_dict() -> Dictionary:
	return {"master": master, "music": music, "sfx": sfx, "shake": shake, "quality": quality,
		"fullscreen": fullscreen, "vsync": vsync, "fps_limit": fps_limit, "render_scale": render_scale,
		"show_goals": show_goals, "bot_skill": bot_skill, "zombie_difficulty": zombie_difficulty, "language": language, "binds": binds.duplicate(), "keys_version": KEYS_VERSION}


## What [member quality] turns on (see [constant PRESETS]).
func preset() -> Dictionary:
	return PRESETS[quality]


## Volume [param v] (0…1) in decibels for an audio bus; 0 is silence.
static func to_db(v: float) -> float:
	return -80.0 if v <= 0.001 else linear_to_db(v)


## True when the player may rebind [param action].
func is_rebindable(action: String) -> bool:
	for row in REBINDABLE:
		if row[0] == action:
			return true
	return false


## The main key of [param action] (rebound or default), 0 if it has none.
func key_for(action: String) -> int:
	if binds.has(action):
		return int(binds[action])
	var keys: Array = defaults.get(action, [])
	return int(keys[0]) if not keys.is_empty() else 0


## Binds [param action] to [param key]. If another rebindable action had that
## key, the two swap keys and that action's id is returned (else "").
## Reserved keys and unknown actions are refused (returns "!").
func set_key(action: String, key: int) -> String:
	if not is_rebindable(action) or RESERVED.has(key) or key <= 0:
		return "!"
	var old := key_for(action)
	var swapped := ""
	for row in REBINDABLE:
		if row[0] != action and key_for(row[0]) == key:
			swapped = row[0]
			_store(swapped, old)
			break
	_store(action, key)
	return swapped


func _store(action: String, key: int) -> void:
	var keys: Array = defaults.get(action, [])
	if not keys.is_empty() and int(keys[0]) == key:
		binds.erase(action)
	else:
		binds[action] = key


## Two actions on one key (a hand-edited file): the rebind that causes the
## clash goes, so each key does one thing.
func _drop_clashes() -> void:
	for _i in REBINDABLE.size():
		var seen := {}
		var clash := ""
		for row in REBINDABLE:
			var k := key_for(row[0])
			if seen.has(k):
				# Undo whichever of the two was rebound (the later one first).
				clash = row[0] if binds.has(row[0]) else str(seen[k])
				break
			seen[k] = row[0]
		if clash == "" or not binds.has(clash):
			return
		binds.erase(clash)


## Puts every key back to its default.
func reset_keys() -> void:
	binds.clear()


## Extra default keys of [param action] (arrows for moving, and so on) that
## no other action now uses as its main key.
func extra_keys(action: String) -> Array[int]:
	var out: Array[int] = []
	var keys: Array = defaults.get(action, [])
	for k in range(1, keys.size()):
		var key := int(keys[k])
		var taken := false
		for row in REBINDABLE:
			taken = taken or (row[0] != action and key_for(row[0]) == key)
		if not taken:
			out.append(key)
	return out


## The settings saved at [param path], or defaults when there is no file
## (or it is unreadable).
static func load_file(path: String = PATH) -> GameSettings:
	if not FileAccess.file_exists(path):
		return GameSettings.new()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return from_dict(parsed)
	push_warning("GameSettings: %s is not valid, using defaults" % path)
	return GameSettings.new()


## Writes the settings to [param path]. Returns true on success.
func save_file(path: String = PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("GameSettings: cannot write %s" % path)
		return false
	f.store_string(JSON.stringify(to_dict(), "  "))
	return true
