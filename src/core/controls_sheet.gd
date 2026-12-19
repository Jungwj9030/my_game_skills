class_name ControlsSheet
extends RefCounted
## The one-screen controls overview (조작 안내, hold H or the pause screen):
## every key the player uses, grouped by what it is for, and the key tokens
## that let any on-screen text name the player's own keys.
## Pure data and text; [Hud] draws the sheet with the player's current keys.
##
## A row is [key, what it does]. The key is an action id from
## [constant InputSetup.KEYS] (shown with the player's key for it), "@move"
## for the four move keys, or "#text" for a fixed label such as "#클릭".
##
## Usage:
## [codeblock]
## var label := func(a: String) -> String: return game.key_label(a)
## ControlsSheet.fill("{k:eat} 키로 음식을 먹자", label)   # "3 키로 음식을 먹자"
## for g in ControlsSheet.GROUPS:
##     for row in g["rows"]:
##         print(ControlsSheet.key_text(row[0], label), " ", row[1])
## [/codeblock]

const GROUPS := [
	{"title": "움직이기", "rows": [
		["@move", "이동"],
		["sprint", "달리기 (기력을 쓴다)"],
		["walk", "조용히 걷기: 밤에 덜 들킨다"],
		["roll", "구르기 (잠깐 무적) · 붙잡히면 연타"],
	]},
	{"title": "싸우기", "rows": [
		["#클릭", "공격 (마우스로 조준)"],
		["weapon_melee", "근접 무기 들기"],
		["weapon_gun", "총 들기"],
		["throw_decoy", "폭죽 미끼 던지기: 좀비를 끈다"],
		["throw_molotov", "화염병 던지기: 바닥이 불탄다"],
	]},
	{"title": "몸 챙기기", "rows": [
		["eat", "먹기 (배고픔)"],
		["use_med", "약 (체력)"],
		["use_antidote", "해독제 (감염)"],
		["flashlight", "손전등: 끄면 어둡지만 덜 들킨다"],
	]},
	{"title": "뒤지기·만들기", "rows": [
		["interact", "길게: 뒤지기·판자 막기·살리기·만들기"],
		["inventory", "가방·보관함·거래 창"],
		["craft_next", "작업대 제작법 다음"],
		["craft_prev", "작업대 제작법 이전"],
	]},
	{"title": "동료와", "rows": [
		["ping", "짧게: 핑 · 길게: 부르기 휠 (휠 클릭도)"],
		["coop", "쓰러진 동료 업기 · 벽 앞: 담 넘기·받쳐 주기"],
		["trade_yes", "거래·봇 제안 수락"],
		["trade_no", "거래·봇 제안 거절"],
		["ask_team", "다들 어때?: 동료 봇이 상태·하는 일을 말해 준다"],
	]},
	{"title": "밤 준비", "rows": [
		["team_plan", "밤 계획: 동료가 어디서 밤을 보낼지"],
		["power", "발전기 켜기/끄기 (기름 1, 시끄럽다)"],
	]},
	{"title": "화면", "rows": [
		["help", "길게: 이 안내"],
		["toggle_goals", "목표 창 켜기/끄기"],
		["#Esc", "메뉴 (메뉴에서 O: 설정·키 바꾸기)"],
		["guide_skip", "첫 판 안내 끄기"],
	]},
]

static var _token_re: RegEx


## Every action id the sheet shows (in order, "@move" expanded).
static func actions() -> Array[String]:
	var out: Array[String] = []
	for g in GROUPS:
		for row in g["rows"]:
			var id: String = row[0]
			if id == "@move":
				out.append_array(["move_up", "move_left", "move_down", "move_right"])
			elif not id.begins_with("#"):
				out.append(id)
	return out


## The key shown for row key [param id]; [param label] maps an action id to
## the player's key name ([method Game.key_label]).
static func key_text(id: String, label: Callable) -> String:
	if id == "@move":
		return "%s%s%s%s" % [label.call("move_up"), label.call("move_left"), label.call("move_down"), label.call("move_right")]
	if id.begins_with("#"):
		return id.substr(1)
	return str(label.call(id))


## [param text] with every "{k:action}" token swapped for the player's key
## ([param label] maps an action id to its key name). Write on-screen key
## hints this way so they follow rebinding, and online each player sees
## their own keys: "{k:coop} 키로 업자" → "R 키로 업자".
static func fill(text: String, label: Callable) -> String:
	if not text.contains("{k:"):
		return text
	if _token_re == null:
		_token_re = RegEx.create_from_string("\\{k:([a-z_]+)\\}")
	var out := ""
	var at := 0
	for m in _token_re.search_all(text):
		out += text.substr(at, m.get_start() - at) + str(label.call(m.get_string(1)))
		at = m.get_end()
	return out + text.substr(at)


## The few keys worth showing right now under the item bar, most urgent
## first, at most [param most] of them, then always the sheet key.
## [param f] holds what is true now: infected, has_antidote, low_hp, has_med,
## hungry, has_food, can_power, dusk, night, has_decoy, has_molotov.
## Returns rows like [constant GROUPS]' ([action, short text]).
##
## [codeblock]
## ControlsSheet.context_hints({"hungry": true, "has_food": true})
## # → [["eat", "먹기"], ["help", "길게: 모든 조작"]]
## [/codeblock]
static func context_hints(f: Dictionary, most: int = 3) -> Array:
	var out: Array = []
	var want := [
		[f.get("infected", false) and f.get("has_antidote", false), "use_antidote", "해독제"],
		[f.get("low_hp", false) and f.get("has_med", false), "use_med", "약"],
		[f.get("hungry", false) and f.get("has_food", false), "eat", "먹기"],
		[f.get("can_power", false), "power", "발전기 켜기"],
		[f.get("dusk", false) and not f.get("night", false), "team_plan", "밤 계획"],
		[f.get("night", false) and f.get("has_decoy", false), "throw_decoy", "폭죽 미끼"],
		[f.get("night", false) and f.get("has_molotov", false), "throw_molotov", "화염병"],
		[f.get("night", false), "walk", "조용히 걷기"],
	]
	for w in want:
		if w[0] and out.size() < most:
			out.append([w[1], w[2]])
	out.append(["help", "길게: 모든 조작"])
	return out
