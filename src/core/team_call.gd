class_name TeamCall
extends RefCounted
## Calls (부르기): what a survivor can ask of teammates from the call wheel
## (hold the mouse wheel or Z) or a quick ping (wheel click, Q). Bots obey
## them ([BotBrain]); online, people see the bubble, the marker and the log.
##
## Eight calls, clockwise from the top of the wheel:
## [br]- help 이리 와줘: teammates come to the caller and fight around them.
## [br]- heal 치료해줘: the closest bot brings a med; a person can hold
##   interact on the caller to treat them.
## [br]- danger 위험!: teammates go there to deal with it.
## [br]- ammo 물자 있어: teammates come and search what is there.
## [br]- hold 여기서 기다려: teammates wait at the spot (fight only close by).
## [br]- follow 따라와: teammates follow the caller in a loose file, walking
##   quietly when the caller does.
## [br]- here 저쪽으로 가자: teammates go to the spot.
## [br]- free 각자 움직여: cancels the team call; everyone uses their judgment.
## Texts, colours and how long each lasts come from "calls" in
## game_balance.json. Pure rules, unit-tested.

const WHEEL := ["help", "heal", "danger", "ammo", "hold", "follow", "here", "free"]
## Calls that make teammates move along with the caller.
const WITH_CALLER := ["help", "follow"]

## Fallback texts when the balance file lacks a call.
const DEFAULTS := {
	"help": {"text": "이리 와줘!", "color": "7dff8a", "reply": "간다!", "seconds": 15.0},
	"heal": {"text": "치료해줘!", "color": "ff8ad0", "reply": "약 가져갈게!", "seconds": 20.0},
	"danger": {"text": "위험!", "color": "ff4a3a", "reply": "조심해!", "seconds": 12.0},
	"ammo": {"text": "여기 물자 있어!", "color": "ffd24a", "reply": "챙길게!", "seconds": 15.0},
	"hold": {"text": "여기서 기다려!", "color": "b8a8ff", "reply": "여기 있을게!", "seconds": 90.0},
	"follow": {"text": "따라와!", "color": "9fe6ff", "reply": "따라갈게!", "seconds": 120.0},
	"here": {"text": "저쪽으로 가자!", "color": "5fd0ff", "reply": "알았어!", "seconds": 20.0},
	"free": {"text": "각자 움직여!", "color": "dfe6ee", "reply": "알아서 할게!", "seconds": 0.0},
}


## Text, colour, reply and seconds of call [param kind] from the "calls"
## block [param defs] (missing fields fall back to [constant DEFAULTS]).
static func info(defs: Dictionary, kind: String) -> Dictionary:
	var base: Dictionary = (DEFAULTS.get(kind, DEFAULTS["here"]) as Dictionary).duplicate()
	var d: Dictionary = defs.get(kind, {})
	for k in d:
		base[k] = d[k]
	return base


## True for a known call.
static func is_call(kind: String) -> bool:
	return DEFAULTS.has(kind)


## Wheel option for a mouse offset [param off] from the wheel centre (eight
## slices clockwise from the top, see [constant WHEEL]), or "" inside the
## dead zone of [param dead] pixels.
static func wheel_choice(off: Vector2, dead: float = 24.0) -> String:
	if off.length() < dead:
		return ""
	var slice := TAU / WHEEL.size()
	var a := fposmod(off.angle() + PI / 2.0 + slice / 2.0, TAU)
	return WHEEL[int(a / slice) % WHEEL.size()]


## Screen direction of wheel option [param k] (0 = up, clockwise).
static func wheel_dir(k: int) -> Vector2:
	return Vector2.UP.rotated(TAU / WHEEL.size() * k)


## Where teammate number [param slot] (0, 1, 2) stands when following a
## leader at [param leader] facing [param facing]: a loose fan behind them,
## [param gap] metres back.
static func follow_spot(leader: Vector2, facing: Vector2, slot: int, gap: float = 1.8) -> Vector2:
	var back := -facing.normalized() if facing.length() > 0.01 else Vector2.DOWN
	var side := back.orthogonal()
	var spread: float = [0.0, -1.5, 1.5, 0.0][posmod(slot, 4)]
	var depth := gap * (1.0 if slot < 3 else 2.0) + (0.6 if slot > 0 else 0.0)
	return leader + back * depth + side * spread


## Where teammate number [param slot] waits around a called spot [param at],
## so they do not all stand on one point.
static func around(at: Vector2, slot: int, radius: float = 1.2) -> Vector2:
	if slot <= 0:
		return at
	return at + Vector2.RIGHT.rotated(TAU / 3.0 * (slot - 1) + 0.5) * radius


## Index into [param candidates] (plane positions of standing bots) of the
## one that should answer a heal call from [param at]: the closest, or -1.
## [param meds] is how many meds the team has (none: nobody comes).
static func pick_healer(at: Vector2, candidates: Array, meds: int) -> int:
	if meds <= 0:
		return -1
	var best := -1
	var best_d := INF
	for k in candidates.size():
		var d := at.distance_squared_to(candidates[k])
		if d < best_d:
			best_d = d
			best = k
	return best


## True when a zombie at [param zombie] may be fought by a teammate under
## call [param kind]: with "hold" only near the held spot [param anchor],
## with "follow"/"help" only near the caller at [param anchor] — never
## farther than [param leash] metres. Other calls let them fight anything.
static func may_engage(kind: String, anchor: Vector2, zombie: Vector2, leash: float) -> bool:
	if kind in ["hold", "follow", "help"]:
		return anchor.distance_to(zombie) <= leash
	return true
