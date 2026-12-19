class_name Lang
extends RefCounted
## Game language (한국어 / English). The game is written in Korean; this
## turns any Korean text into the chosen language just before it is shown.
##
## The catalogue (res://assets/data/lang/en.json) maps Korean to English in
## two ways:
## - exact lines: "해가 진다!" → "The sun is going down!"
## - templates, a Korean line with %s / %d / %.1f holes, copied from the code's
##   own format strings: "%s 쓰러짐!" → "%s is down!". The holes are filled
##   back in order; "{1}", "{2}"… in the English reorder them. Whatever filled
##   a hole is itself translated (an item or place name).
## Lines that match neither are split at " · ", ", " and line breaks and
## translated piece by piece. What is still Korean is remembered in
## [member missing] (dump with --lang-dump=PATH) and shown as is.
##
## Text drawn by the HUD goes through [method t] (Game.relabel); Labels,
## Buttons and Label3D go through Godot's own translation ([LangTranslation]),
## so most code never calls this. Signs in the world stay in Hangul on purpose.
##
## Usage:
## [codeblock]
## Lang.use("en")            # or Lang.use(Lang.pick(settings.language))
## Lang.t("%d번째 밤이 왔다" % 2)   # "Night 2 has come"
## [/codeblock]

const PATH := "res://assets/data/lang/%s.json"
## Languages offered, in menu order, each named in itself.
const LANGS := ["ko", "en"]
const LANG_NAMES := {"ko": "한국어", "en": "English"}
## Where a line is cut when it is not in the catalogue as a whole.
const SEPARATORS := ["\n", " · ", " — ", " → ", " | ", ", ", ": ", "  "]
## Marks in front of a line that stay as they are ("□ 판자 모으기").
const MARKS := ["□ ", "✔ ", "▶ ", "· ", "— ", "+"]

## Current language ("ko" shows the text as written).
static var locale := "ko"
## Korean lines seen with no translation (line → true).
static var missing: Dictionary = {}
static var _exact: Dictionary = {}
static var _tpls: Array = []
static var _cache: Dictionary = {}
static var _hangul: RegEx
static var _hole: RegEx
static var _loaded := ""


## The language for a saved setting [param saved] ("" = follow the computer:
## Korean on a Korean system, English anywhere else).
static func pick(saved: String, system: String = "") -> String:
	if saved in LANGS:
		return saved
	var sys := system if system != "" else OS.get_locale_language()
	return "ko" if sys == "ko" else "en"


## Switches to [param lang]; loads its catalogue from disk the first time.
## Also tells Godot, so Labels and Buttons redraw in the new language.
static func use(lang: String) -> void:
	if lang != "ko" and lang != _loaded:
		var text := FileAccess.get_file_as_string(PATH % lang)
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		load_catalog(parsed if parsed is Dictionary else {})
		_loaded = lang
	locale = lang if lang in LANGS else "ko"
	_cache.clear()
	LangTranslation.install(locale)


## Replaces the catalogue with [param d] ({korean: english}; keys with holes
## become templates). Keys starting with "_" are notes.
static func load_catalog(d: Dictionary) -> void:
	_ensure_regex()
	_exact.clear()
	_tpls.clear()
	_cache.clear()
	missing.clear()
	for k in d:
		var ko := str(k)
		if ko.begins_with("_") or not d[k] is String:
			continue
		if _hole.search(ko):
			var tp := _template(ko, str(d[k]))
			if not tp.is_empty():
				_tpls.append(tp)
		else:
			_exact[ko] = str(d[k])
	# Most specific first: the one with the most fixed text wins.
	_tpls.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["weight"]) > int(b["weight"]))


## [param s] in the current language.
static func t(s: String) -> String:
	if locale == "ko" or s == "":
		return s
	if _cache.has(s):
		return _cache[s]
	_ensure_regex()
	var out := _tr(s, 0)
	if _hangul.search(out) and _exact.get(s, "") != s:
		missing[s] = true
	if _cache.size() > 6000:
		_cache.clear()
	_cache[s] = out
	return out


## True when [param s] has Hangul in it.
static func has_korean(s: String) -> bool:
	_ensure_regex()
	return _hangul.search(s) != null


static func _tr(s: String, depth: int) -> String:
	if not _hangul.search(s):
		return s
	if _exact.has(s):
		return _exact[s]
	if _cache.has(s):
		return _cache[s]
	# Keep the spaces around a line: "  체력 " → "  Health ".
	var core := s.strip_edges()
	if core != s and core != "":
		var lead := s.substr(0, s.find(core))
		return lead + _tr(core, depth) + s.substr(lead.length() + core.length())
	if depth > 5:
		return s
	for mark in MARKS:
		if s.begins_with(mark) and not _exact.has(s):
			return mark + _tr(s.substr(mark.length()), depth + 1)
	if s.contains("\n"):
		return _split(s, "\n", depth)
	# Try, in order: a template with Korean in its fixed text, cutting the
	# line into pieces, a bare template ("%s %d"). The first that leaves no
	# Korean wins; otherwise the one that leaves the least.
	var best := s
	var best_left := _left(s)
	for pass_no in 3:
		var cands: Array[String] = []
		if pass_no == 1:
			for sep in SEPARATORS:
				if s.contains(sep):
					cands.append(_split(s, sep, depth))
		else:
			var tp := _match(s, pass_no == 0)
			if not tp.is_empty():
				cands.append(_fill(tp["tp"], tp["m"], depth))
		for c in cands:
			var left := _left(c)
			if left == 0:
				_cache[s] = c
				return c
			if left < best_left:
				best = c
				best_left = left
	_cache[s] = best
	return best


## The first template matching [param s]: those whose fixed text has Korean
## when [param korean] is true, the bare ones otherwise.
static func _match(s: String, korean: bool) -> Dictionary:
	for tp in _tpls:
		if bool(tp["korean"]) != korean or not s.contains(str(tp["lit"])):
			continue
		var m: RegExMatch = (tp["re"] as RegEx).search(s)
		if m:
			return {"tp": tp, "m": m}
	return {}


## How many Hangul letters are left in [param s].
static func _left(s: String) -> int:
	return _hangul.search_all(s).size()


static func _split(s: String, sep: String, depth: int) -> String:
	var parts := s.split(sep)
	var out: PackedStringArray = []
	for p in parts:
		out.append(_tr(p, depth + 1))
	return sep.join(out)


static func _fill(tp: Dictionary, m: RegExMatch, depth: int) -> String:
	var args: Array[String] = []
	for i in range(1, m.get_group_count() + 1):
		args.append(_tr(m.get_string(i), depth + 1))
	var en: String = tp["en"]
	if en.contains("{1}"):
		for i in args.size():
			en = en.replace("{%d}" % (i + 1), args[i])
		return en
	var out := ""
	var at := 0
	var k := 0
	for hm in _hole.search_all(en):
		out += en.substr(at, hm.get_start() - at)
		out += args[k] if k < args.size() else ""
		k += 1
		at = hm.get_end()
	return out + en.substr(at)


## A template from a Korean format string: its regex, its longest fixed
## piece (a quick filter) and how much fixed text it has.
static func _template(ko: String, en: String) -> Dictionary:
	var pattern := "^"
	var at := 0
	var longest := ""
	var fixed := 0
	var holes := 0
	for hm in _hole.search_all(ko):
		holes += 1
		var lit := ko.substr(at, hm.get_start() - at).replace("%%", "%")
		pattern += _escape(lit)
		fixed += lit.length()
		if lit.length() > longest.length():
			longest = lit
		var h := hm.get_string()
		pattern += "(.+?)" if h == "%s" else ("([-+]?\\d+)" if h == "%d" else "([-+]?\\d+(?:\\.\\d+)?)")
		at = hm.get_end()
	var tail := ko.substr(at).replace("%%", "%")
	pattern += _escape(tail) + "$"
	fixed += tail.length()
	if tail.length() > longest.length():
		longest = tail
	var re := RegEx.new()
	if re.compile(pattern) != OK:
		return {}
	# More fixed text wins; on a tie, fewer holes (the tighter match).
	return {"re": re, "en": en.replace("%%", "%"), "lit": longest, "weight": fixed * 10 - holes,
		"korean": _hangul.search(ko) != null}


static func _escape(lit: String) -> String:
	var out := ""
	for ch in lit:
		out += ("\\" + ch) if "\\^$.|?*+()[]{}".contains(ch) else ch
	return out


static func _ensure_regex() -> void:
	if _hangul:
		return
	_hangul = RegEx.new()
	_hangul.compile("[\\x{AC00}-\\x{D7A3}\\x{3131}-\\x{318E}]")
	_hole = RegEx.new()
	_hole.compile("%(?:s|d|\\.\\d+f|0\\d+d)")


## Writes the Korean lines that had no translation to [param path], one per
## line (for whoever adds them to the catalogue).
static func dump_missing(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	var keys := missing.keys()
	keys.sort()
	for k in keys:
		f.store_line(JSON.stringify(k))
