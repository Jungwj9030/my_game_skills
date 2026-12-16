class_name CharacterName
extends RefCounted
## Rules for a name the player types for a new character (내 캐릭터 이름).
##
## Korean (typed with the IME), English letters, digits and single spaces are
## fine; control characters and leading/trailing spaces are dropped, runs of
## spaces become one. Length is counted in characters (한 글자 = 1), up to
## "character_name.max_length" in game_balance.json. Two characters on this
## computer may not share a name, so the roster and team list stay readable.
## The same cleaned name is what friends see online. Pure rules, unit-tested.

## Characters that may not appear in a name (they break labels or files).
const BANNED := ["\"", "\\", "/", "<", ">", "[", "]", "{", "}", "|", "`"]


## [param raw] made safe: control characters and [constant BANNED] removed,
## spaces trimmed and collapsed, cut to [param max_len] characters.
static func clean(raw: String, max_len: int = 8) -> String:
	var out := ""
	var last_space := true
	for i in raw.length():
		var ch := raw[i]
		var code := raw.unicode_at(i)
		if code < 32 or code == 127 or BANNED.has(ch):
			continue
		if ch == " " or ch == "\t" or code == 0x3000:
			if last_space:
				continue
			out += " "
			last_space = true
			continue
		out += ch
		last_space = false
	out = out.strip_edges()
	if out.length() > max_len:
		out = out.left(max_len).strip_edges()
	return out


## Why [param raw] cannot be used, or "" when it is fine. [param taken] are
## names already on this computer (compared after [method clean]).
static func problem(raw: String, taken: Array = [], min_len: int = 1, max_len: int = 8) -> String:
	var name := clean(raw, 1000)
	if name.length() < min_len:
		return "이름을 %d글자 이상 적어 주세요" % min_len if min_len > 1 else "이름을 적어 주세요"
	if name.length() > max_len:
		return "이름은 %d글자까지예요 (지금 %d글자)" % [max_len, name.length()]
	for t in taken:
		if str(t) == name:
			return "'%s'은(는) 이미 있는 캐릭터예요" % name
	return ""
