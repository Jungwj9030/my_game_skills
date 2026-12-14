class_name Balance
extends RefCounted
## Read-only view over res://assets/data/game_balance.json.
##
## Every gameplay number lives in that file. Systems receive a Balance (or a
## sub-dictionary of it) instead of reading globals, so tests can inject their
## own values with [method Balance.from_dict].

const DEFAULT_PATH := "res://assets/data/game_balance.json"

var data: Dictionary = {}


## Loads the balance file at [param path]. Returns an empty Balance and pushes
## an error when the file is missing or not valid JSON.
static func load_file(path: String = DEFAULT_PATH) -> Balance:
	var b := Balance.new()
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Balance: cannot read %s" % path)
		return b
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		b.data = parsed
	else:
		push_error("Balance: %s is not a JSON object" % path)
	return b


## Builds a Balance from an in-memory dictionary (used by tests).
static func from_dict(d: Dictionary) -> Balance:
	var b := Balance.new()
	b.data = d
	return b


## Returns the value at a dotted [param key_path] such as "survivor.max_hp",
## or [param fallback] when any segment is missing.
func get_value(key_path: String, fallback: Variant = null) -> Variant:
	var node: Variant = data
	for part in key_path.split("."):
		if node is Dictionary and (node as Dictionary).has(part):
			node = (node as Dictionary)[part]
		elif node is Array and part.is_valid_int() and int(part) < (node as Array).size():
			node = (node as Array)[int(part)]
		else:
			return fallback
	return node


## Float at [param key_path], or [param fallback].
func f(key_path: String, fallback: float = 0.0) -> float:
	return float(get_value(key_path, fallback))


## Int at [param key_path], or [param fallback].
func i(key_path: String, fallback: int = 0) -> int:
	return int(get_value(key_path, fallback))


## Dictionary at [param key_path], or an empty one.
func dict(key_path: String) -> Dictionary:
	var v: Variant = get_value(key_path, {})
	return v if v is Dictionary else {}
