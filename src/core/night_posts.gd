class_name NightPosts
extends RefCounted
## 밤 자리 (night posts): the places in the team's night shelter that someone
## has to hold for the night. Pure rules, unit-tested, plain-data serializable
## ([method to_dict] / [method from_dict]) so a host can send them to friends.
##
## Three kinds (numbers from "night_posts" in game_balance.json):
## [br]- door 문 지키기, one per opening: someone standing at it braces the
##   planks, so zombies break them slower ([code]door.held_damage_mul[/code]).
##   An empty one breaks faster ([code]door.empty_damage_mul[/code]), and
##   hordes go for empty sides ([code]empty_side_bias[/code]).
## [br]- watch 지붕 망보기: whoever is up the ladder calls where the next
##   horde comes from [code]watch.warn_seconds[/code] before it arrives.
##   Nobody up there: the team only learns when they hit.
## [br]- power 발전기 돌보기, only where a generator stands: a running
##   generator left alone for [code]power.stall_seconds[/code] stops.
## A post is held by whoever stands within its radius (one person a post,
## the closest; one post a person). Bots are given posts by [method plan];
## a person can send a bot to a post ([member orders]).
## Design: design/game-brief.md (Night posts).

const KINDS: Array[String] = ["door", "watch", "power"]
## Horde sides as [Game] numbers them.
const SIDE_NAMES: Array[String] = ["북쪽", "남쪽", "서쪽", "동쪽"]

## Each: {"id", "kind", "label", "pos": Vector2, "side": int (-1 if none), "radius": float}.
var posts: Array[Dictionary] = []
## Post id → seat standing there now (see [method occupy]).
var holders: Dictionary = {}
## Seat → post id a person sent that bot to.
var orders: Dictionary = {}


## Posts for one shelter. [param doors]: Array of {"id", "label", "side",
## "pos"} (side 0..3 as [constant SIDE_NAMES]). [param watch_pos] is the
## ladder; [param power_pos] the generator, or Vector2.INF when there is
## none. Radii come from [param defs] (the "night_posts" block).
static func build(doors: Array, watch_pos: Vector2, power_pos: Vector2, defs: Dictionary) -> NightPosts:
	var np := NightPosts.new()
	for d: Dictionary in doors:
		np.posts.append({"id": "door:" + str(d["id"]), "kind": "door", "label": str(d["label"]),
			"pos": d["pos"], "side": int(d.get("side", -1)), "radius": _radius(defs, "door", 2.6)})
	np.posts.append({"id": "watch", "kind": "watch", "label": "지붕 망보기", "pos": watch_pos, "side": -1,
		"radius": _radius(defs, "watch", 1.6)})
	if power_pos != Vector2.INF:
		np.posts.append({"id": "power", "kind": "power", "label": "발전기 돌보기", "pos": power_pos, "side": -1,
			"radius": _radius(defs, "power", 2.0)})
	return np


static func _radius(defs: Dictionary, kind: String, fallback: float) -> float:
	return float((defs.get(kind, {}) as Dictionary).get("radius", fallback))


## The post with [param id], or an empty dictionary.
func post(id: String) -> Dictionary:
	for p in posts:
		if p["id"] == id:
			return p
	return {}


## Post id for the door post of barricade [param barricade_id].
static func door_id(barricade_id: String) -> String:
	return "door:" + barricade_id


## Works out who holds which post. [param spots][seat] is that survivor's
## plane position, or Vector2.INF when they cannot hold anything (down, gone).
## Each person holds at most the post closest to them; each post is held by
## the closest person within its radius. Returns and stores [member holders].
func occupy(spots: Array) -> Dictionary:
	holders = {}
	# Every (distance, seat, post) pair within reach, closest first.
	var pairs: Array = []
	for seat in spots.size():
		var at: Vector2 = spots[seat]
		if at == Vector2.INF:
			continue
		for p in posts:
			var d := at.distance_to(p["pos"])
			if d <= float(p["radius"]):
				pairs.append([d, seat, p["id"]])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var used := {}
	for e in pairs:
		if used.has(e[1]) or holders.has(e[2]):
			continue
		holders[e[2]] = int(e[1])
		used[e[1]] = true
	return holders


## True when someone stands at post [param id].
func is_held(id: String) -> bool:
	return holders.has(id)


## Seat holding post [param id], or -1.
func holder(id: String) -> int:
	return int(holders.get(id, -1))


## Post [param seat] holds now, or "".
func post_of(seat: int) -> String:
	for id in holders:
		if int(holders[id]) == seat:
			return str(id)
	return ""


## Horde sides (0..3) whose door post nobody holds, without repeats.
func empty_door_sides() -> Array[int]:
	var out: Array[int] = []
	for p in posts:
		if p["kind"] == "door" and int(p["side"]) >= 0 and not is_held(p["id"]) and not out.has(int(p["side"])):
			out.append(int(p["side"]))
	out.sort()
	return out


## Side the next horde comes from: with chance [param bias] ([param roll] is
## 0..1) one of [param empty_sides] (they smell the gap), otherwise
## [param fallback] (the ordinary random side).
static func horde_side(empty_sides: Array, roll: float, bias: float, fallback: int) -> int:
	if empty_sides.is_empty() or bias <= 0.0 or roll >= bias:
		return fallback
	var k := clampi(int(roll / bias * empty_sides.size()), 0, empty_sides.size() - 1)
	return int(empty_sides[k])


## Multiplier on zombie damage to barricade [param barricade_id]: held door
## posts brace it, empty ones give way. 1.0 for an opening with no post.
func door_damage_mul(barricade_id: String, defs: Dictionary) -> float:
	var id := door_id(barricade_id)
	if post(id).is_empty():
		return 1.0
	var d: Dictionary = defs.get("door", {})
	return float(d.get("held_damage_mul", 0.7)) if is_held(id) else float(d.get("empty_damage_mul", 1.25))


## Which post each bot should go to. [param bots] is {seat: plane position}
## of the bots free to take one; [param people] the seats of people (their
## post is wherever they stand, see [member holders]); [param priority] the
## post ids most important first; [param prev] last plan, kept where still
## valid so bots do not swap back and forth. [member orders] come first.
## Returns {seat: post id}; a bot left out has no post (more bots than posts).
func plan(bots: Dictionary, people: Array, priority: Array, prev: Dictionary = {}) -> Dictionary:
	var taken := {}
	for id in holders:
		if people.has(int(holders[id])):
			taken[id] = true
	var out := {}
	# 1. A person's order.
	for seat in bots:
		var o := str(orders.get(seat, ""))
		if o != "" and not post(o).is_empty() and not taken.has(o):
			out[seat] = o
			taken[o] = true
	# 2. Keep last plan.
	for seat in bots:
		if out.has(seat):
			continue
		var o := str(prev.get(seat, ""))
		if o != "" and not post(o).is_empty() and not taken.has(o):
			out[seat] = o
			taken[o] = true
	# 3. Fill the rest, most important first, nearest free bot.
	for id in priority:
		if taken.has(id) or post(str(id)).is_empty():
			continue
		var best := -1
		var best_d := INF
		for seat in bots:
			if out.has(seat):
				continue
			var d := (bots[seat] as Vector2).distance_to(post(str(id))["pos"])
			if d < best_d:
				best_d = d
				best = int(seat)
		if best < 0:
			break
		out[best] = str(id)
		taken[id] = true
	return out


## Sends bot [param seat] to post [param id] (and frees the post from any
## other bot's order). False for an unknown post.
func order(seat: int, id: String) -> bool:
	if post(id).is_empty():
		return false
	for k in orders.keys():
		if str(orders[k]) == id:
			orders.erase(k)
	orders[seat] = id
	return true


## Post whose spot is within its radius of plane point [param p] (closest), or "".
func post_at(p: Vector2) -> String:
	var best := ""
	var best_d := INF
	for q in posts:
		var d := p.distance_to(q["pos"])
		if d <= float(q["radius"]) + 0.5 and d < best_d:
			best_d = d
			best = str(q["id"])
	return best


## Plain-data copy for the network (positions as [x, y]).
func to_dict() -> Dictionary:
	var ps: Array = []
	for p in posts:
		var v: Vector2 = p["pos"]
		ps.append([p["id"], p["kind"], p["label"], snappedf(v.x, 0.01), snappedf(v.y, 0.01), p["side"], p["radius"]])
	return {"posts": ps, "holders": holders.duplicate()}


## Rebuilds posts from [method to_dict] output.
static func from_dict(d: Dictionary) -> NightPosts:
	var np := NightPosts.new()
	for e: Array in d.get("posts", []):
		np.posts.append({"id": str(e[0]), "kind": str(e[1]), "label": str(e[2]), "pos": Vector2(float(e[3]), float(e[4])),
			"side": int(e[5]), "radius": float(e[6])})
	var h: Dictionary = d.get("holders", {})
	for id in h:
		np.holders[str(id)] = int(h[id])
	return np
