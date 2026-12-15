class_name NetCodec
extends RefCounted
## Small pure helpers for online co-op (리슨 서버: the host plays and runs the
## game, friends send their input and watch the host's world):
## packing a player's input into a few numbers, handing out seats, and how
## big the team is once friends have joined.
## Pure rules (no nodes), so it is unit-tested.
## Design: design/gdd/online-coop.md.

## Input button bits (see [method pack_input]).
const ATTACK := 1
const INTERACT := 2
const SPRINT := 4
const WALK := 8

## Seats 0..3: seat 0 is always the host.
const SEATS := 4


## Packs one frame of input: move vector, aim vector and held buttons.
static func pack_input(move: Vector2, aim: Vector2, attack: bool, interact: bool, sprint: bool, walk: bool) -> PackedFloat32Array:
	var bits := (ATTACK if attack else 0) | (INTERACT if interact else 0) | (SPRINT if sprint else 0) | (WALK if walk else 0)
	return PackedFloat32Array([move.x, move.y, aim.x, aim.y, float(bits)])


## Unpacks [method pack_input]. Bad or short data gives a still, idle input.
## The move vector is limited to length 1 and the aim vector is normalised,
## so a cheating client cannot run faster by sending a long vector.
static func unpack_input(data: PackedFloat32Array) -> Dictionary:
	var out := {"move": Vector2.ZERO, "aim": Vector2.DOWN, "attack": false, "interact": false, "sprint": false, "walk": false}
	if data.size() < 5:
		return out
	var move := Vector2(data[0], data[1])
	var aim := Vector2(data[2], data[3])
	if not (is_finite(move.x) and is_finite(move.y)):
		move = Vector2.ZERO
	out["move"] = move.limit_length(1.0)
	if is_finite(aim.x) and is_finite(aim.y) and aim.length() > 0.001:
		out["aim"] = aim.normalized()
	var bits := int(data[4])
	out["attack"] = bits & ATTACK != 0
	out["interact"] = bits & INTERACT != 0
	out["sprint"] = bits & SPRINT != 0
	out["walk"] = bits & WALK != 0
	return out


## The first free seat (1..3) for a friend joining, given [param taken]
## (seat numbers already used). -1 when the room is full.
static func free_seat(taken: Array) -> int:
	for k in range(1, SEATS):
		if not taken.has(k):
			return k
	return -1


## Team size for a run: what the host chose on the team screen, raised to fit
## everyone who joined ([param humans] people, host included). Empty seats are
## bots, so 친구 1명 + 넷이서 = 2 people + 2 bots.
static func team_size(chosen: int, humans: int) -> int:
	return clampi(maxi(chosen, humans), 1, SEATS)


## Short text for an address the host can read out to friends.
static func address_text(ips: Array, port: int) -> String:
	var shown: Array[String] = []
	for ip in ips:
		var s := str(ip)
		if s.begins_with("127.") or s.contains(":") or s.begins_with("169.254."):
			continue
		shown.append("%s:%d" % [s, port])
	if shown.is_empty():
		return "127.0.0.1:%d" % port
	return " / ".join(shown)


## Splits "host[:port]" typed by a friend. Bad ports fall back to
## [param default_port].
static func parse_address(text: String, default_port: int) -> Dictionary:
	var t := text.strip_edges()
	var host := t
	var port := default_port
	var colon := t.rfind(":")
	if colon > 0 and t.count(":") == 1:
		host = t.substr(0, colon)
		var p := t.substr(colon + 1)
		if p.is_valid_int() and int(p) > 0 and int(p) < 65536:
			port = int(p)
	if host == "":
		host = "127.0.0.1"
	return {"host": host, "port": port}
