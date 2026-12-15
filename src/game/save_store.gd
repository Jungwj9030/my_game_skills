class_name SaveStore
extends RefCounted
## Reads and writes the player's characters ([CharacterRoster]) as JSON on
## this computer (user://characters.json). Online play will move this to a
## server later; the roster format stays the same.

const PATH := "user://characters.json"


## The saved roster, or an empty one when there is no save yet (or it is
## unreadable).
static func load_roster(path: String = PATH) -> CharacterRoster:
	if not FileAccess.file_exists(path):
		return CharacterRoster.new()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return CharacterRoster.from_dict(parsed)
	push_warning("SaveStore: %s is not valid, starting fresh" % path)
	return CharacterRoster.new()


## Writes [param roster]. Returns true on success.
static func save_roster(roster: CharacterRoster, path: String = PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("SaveStore: cannot write %s" % path)
		return false
	f.store_string(JSON.stringify(roster.to_dict(), "  "))
	return true
