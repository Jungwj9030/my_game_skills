class_name CharacterRoster
extends RefCounted
## Every character the player has made (up to [member max_slots]) and which
## one was played last. Pure data; [SaveStore] reads and writes it as JSON.

var characters: Array[CharacterProfile] = []
var last_id := ""
var max_slots := 4
## Zombie codex (도감): kills of each zombie type by every character ever,
## kept even when a character is deleted.
var codex: Dictionary = {}
## First-run guide (안내): finished or skipped once, never shown again; and
## the one-shot tips already shown ([Tutorial]).
var tutorial_done := false
var tips_seen: Array[String] = []
var _next := 1


## Rebuilds a roster from [method to_dict] output.
static func from_dict(d: Dictionary) -> CharacterRoster:
	var r := CharacterRoster.new()
	for c in d.get("characters", []):
		if c is Dictionary:
			r.characters.append(CharacterProfile.from_dict(c))
	r.last_id = str(d.get("last_id", ""))
	r._next = int(d.get("next", r.characters.size() + 1))
	var cx: Variant = d.get("codex", {})
	if cx is Dictionary:
		for k in cx:
			r.codex[str(k)] = int(cx[k])
	r.tutorial_done = bool(d.get("tutorial_done", false))
	for t in d.get("tips_seen", []):
		r.tips_seen.append(str(t))
	return r


## Plain dictionary for saving.
func to_dict() -> Dictionary:
	var list: Array = []
	for c in characters:
		list.append(c.to_dict())
	return {"version": 1, "characters": list, "last_id": last_id, "next": _next, "codex": codex.duplicate(),
		"tutorial_done": tutorial_done, "tips_seen": tips_seen.duplicate()}


## Adds kills per zombie type ([param kills] = {type: count}) to the codex.
func add_codex(kills: Dictionary) -> void:
	for t in kills:
		codex[str(t)] = int(codex.get(str(t), 0)) + int(kills[t])


## True when another character fits.
func has_room() -> bool:
	return characters.size() < max_slots


## Makes a new character, or returns null when the roster is full or the
## job is empty.
func add(p_name: String, profession: String, gender: String = CharacterProfile.MALE) -> CharacterProfile:
	if not has_room() or profession == "":
		return null
	var c := CharacterProfile.create("c%d" % _next, p_name, profession, gender)
	_next += 1
	characters.append(c)
	last_id = c.id
	return c


## The character with [param p_id], or null.
func find(p_id: String) -> CharacterProfile:
	for c in characters:
		if c.id == p_id:
			return c
	return null


## Removes the character with [param p_id]. Returns true if it existed.
func remove(p_id: String) -> bool:
	var c := find(p_id)
	if c == null:
		return false
	characters.erase(c)
	if last_id == p_id:
		last_id = ""
	return true
