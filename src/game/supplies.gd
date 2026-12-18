class_name Supplies
extends RefCounted
## Who holds what: every survivor's own bag ([Bag], 개인 가방) and the team's
## storage boxes (보관함, [member Game.stash]). One box stands in every
## building next to a workbench; all boxes reach the same shared store, so
## what is put in one can be taken out of another.
##
## Rules (numbers in "bag" of game_balance.json):
## [br]- What a survivor picks up goes into their own bag. When it is full the
##   rest is left on the floor as a pile (떨어진 짐) anyone can pick up.
## [br]- Inside a building a survivor uses the storage first, then their bag
##   (eating, meds, ammo, planks, crafting, fuel). Outside only their bag.
## [br]- Standing by a box, the inventory screen (Tab) moves things between
##   bag and box. Only what is in the box is shared.
## [br]- Teammates hand things over (close), toss them (farther), or trade:
##   an offer of some items for some of theirs that they accept or refuse.
##   Bots answer at once ([SupplyShare.refuse_reason]); a person gets a card
##   (Y accept, N refuse) and the offer lapses after "bag.trade_seconds".
##
## Every change happens on the host (or offline); friends send actions
## ([method Game.do_action]) and see the bags through [method Survivor.net_slow].

var g: Game
## Open trade offers: {id, from, to, give, ask, t}.
var trades: Array[Dictionary] = []
## The offer waiting on the player of this game (shown by the HUD), as
## {id, from (index), give, ask, t}; empty when none.
var incoming: Dictionary = {}
## The player's own offer waiting on someone: {id, to (index), give, ask, t}.
var outgoing: Dictionary = {}
var _seq := 0
var _piles := 0


func _init(p_game: Game) -> void:
	g = p_game


func _f(key: String, fallback: float) -> float:
	return g.balance.f("bag." + key, fallback)


# --- where things are ----------------------------------------------------------

## Building [param s] is in (doorway included), or null outdoors.
func building_of(s: Survivor) -> Shelter:
	var p := s.plane_pos()
	for sh in g.world.shelters:
		if sh.rect.grow(0.6).has_point(p):
			return sh
	return null


## True when [param s] can use the shared storage (inside any building).
func reaches_storage(s: Survivor) -> bool:
	return building_of(s) != null


## Building whose storage box [param s] stands by (null if none).
func near_box(s: Survivor) -> Shelter:
	var reach := _f("box_range", 2.4)
	for sh in g.world.shelters:
		if sh.box_pos != Vector2.INF and s.plane_pos().distance_to(sh.box_pos) <= reach:
			return sh
	return null


## Building whose workbench [param s] stands by (null if none).
func near_bench(s: Survivor, reach: float = -1.0) -> Shelter:
	if reach < 0.0:
		reach = g.balance.f("survivor.interact_range", 1.5) + 0.4
	for sh in g.world.shelters:
		if sh.bench_pos != Vector2.INF and s.plane_pos().distance_to(sh.bench_pos) <= reach:
			return sh
	return null


# --- using things ----------------------------------------------------------------

## How many [param item] [param s] can use now: their bag, plus the storage
## when inside a building.
func have(s: Survivor, item: String) -> int:
	if s == null:
		return g.stash.count(item)
	return s.bag.count(item) + (g.stash.count(item) if reaches_storage(s) else 0)


## Uses [param n] [param item] for [param s]: from the storage first when
## inside a building, then from the bag. Returns false (and uses nothing)
## when there is not enough.
func use(s: Survivor, item: String, n: int = 1) -> bool:
	if s == null:
		return g.stash.take(item, n)
	if have(s, item) < n:
		return false
	var left := n
	if reaches_storage(s):
		var from_box := mini(left, g.stash.count(item))
		if from_box > 0:
			g.stash.take(item, from_box)
			left -= from_box
	if left > 0:
		s.bag.take(item, left)
	return true


## What [param s] can use now as one stash (for recipe checks).
## With [param as_inside] the storage counts as if [param s] were inside
## (a bot planning what to make before it walks to the bench).
func pool(s: Survivor, as_inside: bool = false) -> TeamStash:
	var t := TeamStash.new()
	for item in TeamStash.ITEMS:
		t.counts[item] = have(s, item) if not as_inside else s.bag.count(item) + g.stash.count(item)
	return t


## Takes recipe cost [param cost] ({item: count}) for [param s]. False when
## short (then nothing is taken).
func spend(s: Survivor, cost: Dictionary) -> bool:
	for item in cost:
		if have(s, str(item)) < int(cost[item]):
			return false
	for item in cost:
		use(s, str(item), int(cost[item]))
	return true


## Gives [param s] the found [param items] (a list of item names): into the
## bag; what does not fit is left at their feet as a pile. Returns the
## items left behind.
func pick_up(s: Survivor, items: Array) -> Array[String]:
	var left: Array[String] = []
	for item in items:
		if s.bag.put(str(item), 1) < 1:
			left.append(str(item))
	if not left.is_empty():
		drop_pile(s.plane_pos() + s.aim_dir.normalized() * 0.6, left)
		if not s.is_bot:
			g.personal(s, "toast", ["가방이 꽉 찼다! %s은(는) 바닥에 두었다. 보관함에 넣고 오자 ({k:inventory})" % Game.items_text(left)])
	return left


## Gives [param items] ({item: count}) to [param s]'s bag, the rest to the
## storage (rewards handed out in a building, starting gear).
func give_bag_or_box(s: Survivor, items: Dictionary) -> void:
	for item in items:
		var n := int(items[item])
		var fit := s.bag.put(str(item), n)
		if n - fit > 0:
			g.stash.add(str(item), n - fit)


## Leaves [param items] on the floor at [param at] as a pile (떨어진 짐) that
## anyone can pick up (searched like a zombie's body).
func drop_pile(at: Vector2, items: Array) -> void:
	if items.is_empty():
		return
	_piles += 1
	var b := BodyLoot.new()
	g._body_seq += 1
	b.setup_body(g._body_seq, "떨어진 짐", {"items": items.duplicate(), "gear": ""}, _f("pile_seconds", 150.0))
	b.pile = true
	b.position = World.to3(at)
	g.add_child(b)
	g.bodies.append(b)


# --- box -------------------------------------------------------------------------

## Puts [param n] [param item] from [param s]'s bag in the storage (by a
## box). Returns how many moved.
func deposit(s: Survivor, item: String, n: int) -> int:
	if near_box(s) == null:
		return 0
	var k := mini(n, s.bag.count(item))
	if k <= 0:
		return 0
	s.bag.take(item, k)
	g.stash.add(item, k)
	return k


## Takes [param n] [param item] out of the storage into [param s]'s bag (by
## a box), as many as fit. Returns how many moved.
func withdraw(s: Survivor, item: String, n: int) -> int:
	if near_box(s) == null:
		return 0
	var k := mini(mini(n, g.stash.count(item)), s.bag.room_for(item))
	if k <= 0:
		return 0
	g.stash.take(item, k)
	s.bag.add(item, k)
	return k


## Puts everything in [param s]'s bag in the box except [param keep]
## ({item: count}). Returns {item: moved}.
func deposit_all(s: Survivor, keep: Dictionary = {}) -> Dictionary:
	var moved := {}
	for item in s.bag.contents():
		var n := s.bag.count(item) - int(keep.get(item, 0))
		if n > 0:
			var k := deposit(s, item, n)
			if k > 0:
				moved[item] = k
	return moved


## The kit [param s] wants on them when going out ([SupplyShare.kit]).
func kit_of(s: Survivor) -> Dictionary:
	return SupplyShare.kit(g.balance.dict("bag"), s.loadout.ammo_of("gun"))


# --- between teammates -------------------------------------------------------------

## How [param from] can pass things to [param to] now: "hand", "throw" or ""
## (too far, or one of them is down).
func pass_mode(from: Survivor, to: Survivor) -> String:
	if from == to or from.stats.is_downed:
		return ""
	var d := from.plane_pos().distance_to(to.plane_pos())
	if d <= _f("hand_range", 2.6):
		return "hand"
	if d <= _f("throw_range", 12.0):
		return "throw"
	return ""


## [param from] gives [param to] [param n] [param item] from their bag:
## handed over close by, tossed farther away (small things only). What
## does not fit in [param to]'s bag lands at their feet. Returns how many
## left [param from]'s bag.
func give(from: Survivor, to: Survivor, item: String, n: int) -> int:
	var mode := pass_mode(from, to)
	if mode == "" or (mode == "throw" and not item in SupplyShare.THROWABLE):
		return 0
	var k := mini(n, from.bag.count(item))
	if k <= 0:
		return 0
	from.bag.take(item, k)
	var fit := to.bag.put(item, k)
	if k - fit > 0:
		var rest: Array[String] = []
		for _i in k - fit:
			rest.append(item)
		drop_pile(to.plane_pos(), rest)
	if mode == "throw":
		toss_fx(from.plane_pos(), to.plane_pos(), item)
	else:
		g.sfx.play("pickup", to.global_position, -6.0)
	var what := "%s %d" % [Game.ITEM_NAMES.get(item, item), k]
	g.personal(to, "toast", ["%s이(가) %s을(를) %s" % [from.display_name, what, "던져 줬다" if mode == "throw" else "건네줬다"]])
	if not from.is_bot:
		g.personal(from, "toast", ["%s에게 %s %s" % [to.display_name, what, "던져 줬다" if mode == "throw" else "건넸다"]])
	elif not to.is_bot:
		from.say("%s 받아!" % Game.ITEM_NAMES.get(item, item), Color("ffe28a"), 1.8)
	from.stats.items_given += k
	return k


## A small parcel arcing from [param a] to [param b] (also on friends' screens).
func toss_fx(a: Vector2, b: Vector2, item: String) -> void:
	if g.net and g.net.is_host():
		g.net.send_msg("toss", [a, b, item])
	g.sfx.play("swing", World.to3(a, 1.0), -6.0, 0.1)
	if g.world == null or not g.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.16, 0.16)
	m.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("d8b060") if item != "med" else Color("f4f4f0")
	mat.emission_enabled = true
	mat.emission = mat.albedo_color * 0.4
	m.material_override = mat
	g.add_child(m)
	var t := _f("throw_flight", 0.55)
	var tw := g.create_tween()
	m.position = World.to3(a, 1.2)
	var arc := 0.6 + a.distance_to(b) * 0.12
	var fly := func(k: float) -> void:
		if is_instance_valid(m):
			m.position = World.to3(a.lerp(b, k), 1.2 + sin(k * PI) * arc)
			m.rotation = Vector3(k * 9.0, k * 5.0, 0.0)
	tw.tween_method(fly, 0.0, 1.0, t)
	tw.tween_callback(m.queue_free)


## [param from] offers [param to] a trade: [param give] of theirs for
## [param ask] of [param to]'s ({item: count}). With nothing asked it is a
## plain gift. Bots answer at once. Returns "" when sent or done, else why
## not.
func offer(from: Survivor, to: Survivor, give_d: Dictionary, ask: Dictionary) -> String:
	if from == to or to == null or from.stats.is_downed:
		return "상대가 없다"
	give_d = _clean(give_d)
	ask = _clean(ask)
	if SupplyShare.is_none(give_d) and SupplyShare.is_none(ask):
		return "고른 물건이 없다"
	for item in give_d:
		if from.bag.count(item) < int(give_d[item]):
			return "가방에 %s이(가) 모자라다" % Game.ITEM_NAMES.get(item, item)
	if SupplyShare.is_none(ask):
		if pass_mode(from, to) == "":
			return "%s이(가) 너무 멀다 (던지기 %dm)" % [to.display_name, int(_f("throw_range", 12.0))]
		var moved := 0
		for item in give_d:
			moved += give(from, to, str(item), int(give_d[item]))
		return "" if moved > 0 else "던질 수 없는 물건이다 (가까이 가서 건네자)"
	if from.plane_pos().distance_to(to.plane_pos()) > _f("trade_range", 18.0):
		return "%s이(가) 너무 멀다 (거래 %dm)" % [to.display_name, int(_f("trade_range", 18.0))]
	_seq += 1
	var t := {"id": _seq, "from": from, "to": to, "give": give_d, "ask": ask, "t": _f("trade_seconds", 20.0)}
	if to.is_bot:
		var why := SupplyShare.refuse_reason(give_d, ask, to.bag.contents(), kit_of(to))
		if why != "":
			to.say("그거 없어!" if why == "없어" else "나도 모자라!", Color("ff9a8a"), 2.2)
			g.personal(from, "toast", ["%s: 거래 거절 (%s)" % [to.display_name, why]])
			return ""
		_execute(t)
		to.say("좋아, 바꾸자!", Color("9fe6ff"), 2.0)
		return ""
	trades.append(t)
	if from == g.player and not g.net_puppet:
		outgoing = {"id": _seq, "to": to.index, "give": give_d, "ask": ask, "t": t["t"]}
	elif from.peer_id != 0:
		g.personal(from, "trade_out", [_seq, to.index, give_d, ask, t["t"]])
	if to == g.player and not g.net_puppet:
		incoming = {"id": _seq, "from": from.index, "give": give_d, "ask": ask, "t": t["t"]}
		g.sfx.play_ui("click", 2.0)
	elif to.peer_id != 0:
		g.personal(to, "trade_in", [_seq, from.index, give_d, ask, t["t"]])
	return ""


## [param s] answers trade [param id]: [param yes] accepts.
func answer(s: Survivor, id: int, yes: bool) -> void:
	for k in trades.size():
		var t: Dictionary = trades[k]
		if int(t["id"]) != id or t["to"] != s:
			continue
		trades.remove_at(k)
		_close(t)
		var from: Survivor = t["from"]
		if not yes:
			g.personal(from, "toast", ["%s이(가) 거래를 거절했다" % s.display_name])
			if from.is_bot:
				from.say("알았어, 다음에", Color(1, 1, 1, 0.8), 1.8)
			return
		var why := _execute(t)
		if why != "":
			g.personal(s, "toast", ["거래 실패: " + why])
			g.personal(from, "toast", ["거래 실패: " + why])
		elif from.is_bot:
			from.say("고마워!", Color("9fe6ff"), 1.8)
		return


## Moves the items of trade [param t] both ways. Returns "" or why not.
func _execute(t: Dictionary) -> String:
	var from: Survivor = t["from"]
	var to: Survivor = t["to"]
	var give_d: Dictionary = t["give"]
	var ask: Dictionary = t["ask"]
	if from.plane_pos().distance_to(to.plane_pos()) > _f("trade_range", 18.0) + 4.0:
		return "너무 멀어졌다"
	for item in give_d:
		if from.bag.count(item) < int(give_d[item]):
			return "%s의 가방에 %s이(가) 없다" % [from.display_name, Game.ITEM_NAMES.get(item, item)]
	for item in ask:
		if to.bag.count(item) < int(ask[item]):
			return "%s의 가방에 %s이(가) 없다" % [to.display_name, Game.ITEM_NAMES.get(item, item)]
	for item in give_d:
		from.bag.take(item, int(give_d[item]))
	for item in ask:
		to.bag.take(item, int(ask[item]))
	_land(to, give_d)
	_land(from, ask)
	from.stats.items_given += _total(give_d)
	to.stats.items_given += _total(ask)
	g.sfx.play("pickup", to.global_position, -4.0)
	if from.plane_pos().distance_to(to.plane_pos()) > _f("hand_range", 2.6):
		toss_fx(from.plane_pos(), to.plane_pos(), str(give_d.keys()[0]) if not give_d.is_empty() else "")
		toss_fx(to.plane_pos(), from.plane_pos(), str(ask.keys()[0]) if not ask.is_empty() else "")
	var line := "거래: %s → %s %s / %s → %s %s" % [from.display_name, to.display_name, _text(give_d),
		to.display_name, from.display_name, _text(ask)]
	g.personal(from, "toast", [line])
	g.personal(to, "toast", [line])
	g.trades_done += 1
	return ""


func _land(s: Survivor, items: Dictionary) -> void:
	var rest: Array[String] = []
	for item in items:
		var n := int(items[item])
		var fit := s.bag.put(str(item), n)
		for _i in n - fit:
			rest.append(str(item))
	drop_pile(s.plane_pos(), rest)


func _close(t: Dictionary) -> void:
	# A teammate dropped from a small team (freed) can't be told anything.
	if not is_instance_valid(t["from"]) or not is_instance_valid(t["to"]):
		return
	if t["from"] == g.player and int(outgoing.get("id", -1)) == int(t["id"]):
		outgoing = {}
	elif (t["from"] as Survivor).peer_id != 0:
		g.personal(t["from"], "trade_out", [])
	if t["to"] == g.player and int(incoming.get("id", -1)) == int(t["id"]):
		incoming = {}
	elif (t["to"] as Survivor).peer_id != 0:
		g.personal(t["to"], "trade_in", [])


## Counts down open offers; lapsed ones are dropped.
func tick(delta: float) -> void:
	for k in range(trades.size() - 1, -1, -1):
		var t: Dictionary = trades[k]
		t["t"] = float(t["t"]) - delta
		if float(t["t"]) <= 0.0 or not is_instance_valid(t["from"]) or not is_instance_valid(t["to"]):
			trades.remove_at(k)
			_close(t)
			if is_instance_valid(t["from"]):
				g.personal(t["from"], "toast", ["거래 제안이 시간 초과로 사라졌다"])
	for d in [incoming, outgoing]:
		if not d.is_empty():
			d["t"] = float(d["t"]) - delta


## Items of [param d] as "탄약 10, 약 1" ("없음" when empty).
static func _text(d: Dictionary) -> String:
	var parts: Array[String] = []
	for item in d:
		if int(d[item]) > 0:
			parts.append("%s %d" % [Game.ITEM_NAMES.get(item, item), int(d[item])])
	return ", ".join(parts) if not parts.is_empty() else "없음"


static func _total(d: Dictionary) -> int:
	var n := 0
	for item in d:
		n += int(d[item])
	return n


## Only known items with positive whole counts.
static func _clean(d: Dictionary) -> Dictionary:
	var out := {}
	for item in d:
		if str(item) in TeamStash.ITEMS and int(d[item]) > 0:
			out[str(item)] = int(d[item])
	return out


## Everything the survivors carry plus the storage, as {item: count} (the
## results line, travelling to the next region).
func everything() -> Dictionary:
	var out := g.stash.counts.duplicate()
	for s in g.survivors:
		for item in s.bag.contents():
			out[item] = int(out.get(item, 0)) + s.bag.count(item)
	return out
