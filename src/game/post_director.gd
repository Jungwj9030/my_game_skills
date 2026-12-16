class_name PostDirector
extends RefCounted
## 역할이 갈리는 밤 (night posts) on the field, owned by [Game] ([member Game.posts]).
##
## From dusk to dawn the team's night shelter ([method Game.night_shelter_for])
## has posts ([NightPosts]): one by each opening (문 지키기), a ladder to the
## roof (지붕 망보기) and, where a generator stands, the generator (발전기
## 돌보기). A post counts as held while someone stands on its marker:
## [br]- a held door braces its planks; an empty one gives way faster and
##   hordes head for it ([method damage_mul], [method horde_side]);
## [br]- the lookout calls the next horde's side early ([method watch_held],
##   used by [method Game._spawn_wave_zombie]); with nobody up there the
##   team only hears it;
## [br]- a running generator nobody tends stops after a while.
## Bots go to the posts [method plan_bots] gives them ([method target_for]);
## a person sends a bot to a post with the call wheel's 여기서 기다려 or 저쪽으로
## 가자 on its marker ([method order_at]). Online the host runs it and sends
## [method net_slow]; friends draw the markers from it.
## Numbers: "night_posts" in game_balance.json.

const THINK := 0.5

var game: Game
var defs: Dictionary
var board: NightPosts = null
var shelter: Shelter = null
## Bot seat → post id (last plan).
var bot_posts: Dictionary = {}
## Seconds the running generator has had nobody by it.
var stall := 0.0
## Counts this run, for the RUN line ([method Game.run_summary]).
var stats := {"warned": 0, "blind": 0, "stalls": 0, "orders": 0, "held_hits": 0, "empty_hits": 0, "gap_hordes": 0}
## Post id → zombie blows its door took while empty tonight.
var _empty_hits: Dictionary = {}
var _acc := 0.0
var _key := ""
var _nodes: Dictionary = {}
var _root: Node3D = null
var _stall_warned := false
var _shown := {}


func _init(p_game: Game) -> void:
	game = p_game
	defs = game.balance.dict("night_posts")


## True while posts are up (dusk and night).
func active() -> bool:
	return board != null


# --- Rules used elsewhere ----------------------------------------------------

## Zombie damage multiplier for barricade [param b] (1.0 outside the night
## shelter or by day). Also counts the blow for the dawn report.
func damage_mul(b: Barricade) -> float:
	if board == null or shelter == null or not shelter.owns(b) or not game.is_night():
		return 1.0
	var id := NightPosts.door_id(b.id)
	if board.is_held(id):
		stats["held_hits"] += 1
	else:
		stats["empty_hits"] += 1
		_empty_hits[id] = int(_empty_hits.get(id, 0)) + 1
	return board.door_damage_mul(b.id, defs)


## True when someone is up on the roof watching.
func watch_held() -> bool:
	return board != null and board.is_held("watch")


## Side (0..3) for the next horde: biased to sides nobody holds.
func horde_side(fallback: int) -> int:
	if board == null:
		return fallback
	var empty := board.empty_door_sides()
	var side := NightPosts.horde_side(empty, game.rng.randf(), float(defs.get("empty_side_bias", 0.5)), fallback)
	if empty.has(side):
		stats["gap_hordes"] += 1
	return side


## The lookout called a horde from [param side]: if nobody holds the door
## on that side, the closest bot holding a quiet door moves over to it (a
## person's order is never overridden). Returns that bot, or null.
func on_warned(side: int) -> Survivor:
	if board == null:
		return null
	var gap := ""
	for p in board.posts:
		if p["kind"] == "door" and int(p["side"]) == side and not board.is_held(p["id"]) \
				and not bot_posts.values().has(p["id"]):
			gap = str(p["id"])
	if gap == "":
		return null
	var best: Survivor = null
	for s in game.survivors:
		var mine := str(bot_posts.get(s.index, ""))
		if not s.is_bot or s.stats.is_downed or board.orders.has(s.index) or not mine.begins_with("door:"):
			continue
		if int(board.post(mine)["side"]) == side:
			continue
		if best == null or s.plane_pos().distance_to(board.post(gap)["pos"]) < best.plane_pos().distance_to(board.post(gap)["pos"]):
			best = s
	if best:
		bot_posts[best.index] = gap
		best.say("%s 막으러 간다!" % board.post(gap)["label"], Color("ffd24a"), 2.0)
	return best


## Plane point bot [param s] should stand on tonight, or Vector2.INF.
func target_for(s: Survivor) -> Vector2:
	if board == null:
		return Vector2.INF
	var id := str(bot_posts.get(s.index, ""))
	if id == "":
		return Vector2.INF
	var p := board.post(id)
	return p["pos"] if not p.is_empty() else Vector2.INF


## Post bot [param s] was given, or "".
func post_for(s: Survivor) -> String:
	return str(bot_posts.get(s.index, "")) if board else ""


## A call at [param pos] from [param by]: when it lands on a post marker, the
## closest bot that heard it takes that post for the night. True if handled.
func order_at(pos: Vector2, by: Survivor, heard: int) -> bool:
	if board == null:
		return false
	var id := board.post_at(pos)
	if id == "":
		return false
	var best: Survivor = null
	for s in game.survivors:
		if not s.is_bot or s.stats.is_downed or s.stats.is_dead or heard & (1 << s.index) == 0:
			continue
		if str(board.orders.get(s.index, "")) == id:
			best = s
			break
		if best == null or s.plane_pos().distance_to(pos) < best.plane_pos().distance_to(pos):
			best = s
	if best == null:
		game.personal(by, "toast", ["그 자리로 보낼 동료 봇이 없다"])
		return true
	board.order(best.index, id)
	stats["orders"] += 1
	_think_now()
	best.say("내가 %s 맡을게!" % _short(board.post(id)), Color("b8a8ff"), 2.2)
	game.toast("%s → %s" % [best.display_name, board.post(id)["label"]])
	return true


# --- Tick (host / single player) ---------------------------------------------

func tick(delta: float) -> void:
	var up := game.is_night() or game.cycle.is_dusk()
	if not up:
		if board != null:
			_take_down()
		return
	_acc -= delta
	if _acc <= 0.0:
		_acc = THINK
		_think_now()
	_tick_power(delta)


func _think_now() -> void:
	var sh := game.night_shelter_for(game.player)
	var gen := game.kit.has(sh.name, "generator")
	var key := sh.name + (":gen" if gen else "")
	if key != _key:
		var orders := board.orders if board and shelter == sh else {}
		_key = key
		shelter = sh
		board = _build(sh, gen)
		board.orders = orders
		bot_posts.clear()
		_build_nodes()
		if game.cycle.is_dusk() or game.is_night():
			game.show_tip("night_posts")
	var spots: Array = []
	for s in game.survivors:
		var ok := not s.stats.is_downed and not s.stats.is_dead and s.carried_by == null and s.grabbed_by == null
		spots.append(s.plane_pos() if ok else Vector2.INF)
	var before := board.holders.duplicate()
	board.occupy(spots)
	_announce(before)
	_plan()
	_refresh_nodes()


## Builds the posts of [param sh]: a door post just inside each opening, the
## ladder in the quietest corner, the generator if [param gen].
func _build(sh: Shelter, gen: bool) -> NightPosts:
	var doors: Array = []
	for b in sh.barricades:
		doors.append({"id": b.id, "label": b.label, "side": side_of(b.normal), "pos": b.inner_point() - b.normal * 0.9})
	var r := sh.rect.grow(-sh.wall - 0.9)
	var gen_spot := Vector2(r.end.x - 0.5, r.position.y + 0.6)
	var power := gen_spot.move_toward(sh.center(), 1.1) if gen else Vector2.INF
	var avoid: Array[Vector2] = [Vector2(r.position.x + 0.5, r.position.y + 1.0), gen_spot,
		Vector2(r.position.x + 0.9, r.end.y - 0.4)]
	for p in [sh.box_pos, sh.bench_pos]:
		if p != Vector2.INF:
			avoid.append(p)
	for d in doors:
		avoid.append(d["pos"])
	var c := sh.rect.grow(-sh.wall - 0.6)
	var best := sh.center()
	var best_q := -1.0
	for p in [c.position, Vector2(c.end.x, c.position.y), Vector2(c.position.x, c.end.y), c.end]:
		var q := INF
		for a in avoid:
			q = minf(q, p.distance_to(a))
		if q > best_q:
			best_q = q
			best = p
	return NightPosts.build(doors, best, power, defs)


## [Game] horde side number for an opening facing [param normal].
static func side_of(normal: Vector2) -> int:
	if absf(normal.y) > absf(normal.x):
		return 0 if normal.y < 0.0 else 1
	return 2 if normal.x < 0.0 else 3


## Bots' posts: generator first when it runs (it stops without someone), then
## the roof, then doors weakest first (a door with a trap last: it can be left
## as a kill zone).
func _plan() -> void:
	var bots := {}
	var people: Array = []
	for s in game.survivors:
		if s.stats.is_downed or s.stats.is_dead:
			continue
		if s.is_bot:
			bots[s.index] = s.plane_pos()
		else:
			people.append(s.index)
	var prio: Array = []
	if not board.post("power").is_empty() and game.kit.is_powered(shelter.name):
		prio.append("power")
	prio.append("watch")
	var bars := shelter.barricades.duplicate()
	bars.sort_custom(func(a: Barricade, b: Barricade) -> bool:
		var ta := _trapped(a)
		var tb := _trapped(b)
		if ta != tb:
			return tb
		return a.state.hp < b.state.hp)
	for b in bars:
		prio.append(NightPosts.door_id(b.id))
	if not board.post("power").is_empty() and not prio.has("power"):
		prio.append("power")
	bot_posts = board.plan(bots, people, prio, bot_posts)


func _trapped(b: Barricade) -> bool:
	for t in game.traps:
		if t.barricade == b:
			return true
	return false


## Tells people the post they just stepped on, and what it does.
func _announce(before: Dictionary) -> void:
	for id in board.holders:
		var seat := int(board.holders[id])
		if int(before.get(id, -1)) == seat or seat >= game.survivors.size():
			continue
		var s := game.survivors[seat]
		if s.is_bot:
			continue
		var key := "%d:%s" % [seat, id]
		var p := board.post(str(id))
		var what := str((defs.get("texts", {}) as Dictionary).get(str(p["kind"]), ""))
		if _shown.has(key):
			game.personal(s, "toast", ["%s 맡음" % p["label"]])
		else:
			_shown[key] = true
			game.personal(s, "toast", ["%s 맡음: %s" % [p["label"], what]])


func _tick_power(delta: float) -> void:
	if not game.is_night() or board.post("power").is_empty() or not game.kit.is_powered(shelter.name):
		stall = 0.0
		_stall_warned = false
		return
	if board.is_held("power"):
		stall = 0.0
		_stall_warned = false
		return
	stall += delta
	var limit := float((defs.get("power", {}) as Dictionary).get("stall_seconds", 25.0))
	if not _stall_warned and stall >= limit * 0.6:
		_stall_warned = true
		game.alert("발전기가 털털거린다! 아무도 돌보지 않으면 꺼진다")
	if stall >= limit:
		stall = 0.0
		_stall_warned = false
		game.kit.power_off(shelter.name)
		stats["stalls"] += 1
		game.sfx.play("break", World.to3(board.post("power")["pos"], 0.5), -4.0)
		game.alert("%s 발전기가 멈췄다! 아무도 곁에 없었다" % shelter.name)


## Dawn: say which empty post took the most, then take the markers down.
func _take_down() -> void:
	var worst := ""
	var most := 0
	for id in _empty_hits:
		if int(_empty_hits[id]) > most:
			most = int(_empty_hits[id])
			worst = str(id)
	if worst != "" and board and not board.post(worst).is_empty() \
			and most >= int(defs.get("report_min_hits", 6)):
		game.toast("지난밤 빈 자리 %s이(가) 가장 많이 맞았다 (%d번). 오늘 밤엔 누가 맡을까?" % [board.post(worst)["label"], most])
	_empty_hits.clear()
	board = null
	shelter = null
	bot_posts.clear()
	_key = ""
	stall = 0.0
	_clear_nodes()


# --- Markers -----------------------------------------------------------------

func _clear_nodes() -> void:
	if _root and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_nodes.clear()


func _build_nodes() -> void:
	_clear_nodes()
	if game.world == null or board == null:
		return
	_root = Node3D.new()
	game.add_child(_root)
	var h := shelter.height if shelter else 1.3
	for p in board.posts:
		var n := Node3D.new()
		n.position = World.to3(p["pos"])
		_root.add_child(n)
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.5
		cm.height = 0.02
		cm.radial_segments = 20
		disc.mesh = cm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		disc.material_override = m
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position.y = 0.06
		n.add_child(disc)
		var l := Label3D.new()
		l.font = game.font
		l.font_size = 34
		l.pixel_size = 0.01
		l.outline_size = 12
		l.outline_modulate = Color(0, 0, 0, 0.8)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.render_priority = 2
		l.position.y = 0.5
		n.add_child(l)
		if p["kind"] == "watch":
			_build_ladder(n, h)
		_nodes[p["id"]] = [n, m, l]
	_refresh_nodes()


func _build_ladder(n: Node3D, h: float) -> void:
	var col := Color("8a7a5a")
	var top := h + 0.7
	for dx in [-0.25, 0.25]:
		game.world.box(Vector3(0.06, top, 0.06), Vector3(dx, top * 0.5, 0.35), col, 0.8, n)
	var k := 0.3
	while k < top:
		game.world.box(Vector3(0.5, 0.04, 0.05), Vector3(0, k, 0.35), col, 0.8, n)
		k += 0.32
	game.world.box(Vector3(0.9, 0.06, 0.7), Vector3(0, top, 0.2), Color("5a5048"), 0.9, n)


func _refresh_nodes() -> void:
	if board == null:
		return
	var night := game.is_night()
	for id in _nodes:
		var e: Array = _nodes[id]
		var p := board.post(str(id))
		var seat := board.holder(str(id))
		var held := seat >= 0 and seat < game.survivors.size()
		var col := Color("7dff8a") if held else (Color("ff5a4a") if night else Color("ffd24a"))
		(e[1] as StandardMaterial3D).albedo_color = Color(col, 0.45)
		# Whoever holds it already has a name tag: only an empty post says so.
		var l := e[2] as Label3D
		l.text = _short(p) if held else "%s · 비었음" % _short(p)
		l.modulate = col


## Short marker name: "망보기", "발전기", or the opening's label.
func _short(p: Dictionary) -> String:
	match str(p.get("kind", "")):
		"watch":
			return "망보기"
		"power":
			return "발전기"
	return str(p.get("label", ""))


## Short name of post [param id] for the HUD.
func short_name(id: String) -> String:
	return _short(board.post(id)) if board else ""


# --- Network -----------------------------------------------------------------

func net_slow() -> Dictionary:
	if board == null:
		return {}
	var d := board.to_dict()
	d["sh"] = shelter.name if shelter else ""
	d["stall"] = snappedf(stall, 0.1)
	return d


## Friend: mirrors the host's posts and markers.
func net_apply_slow(d: Dictionary) -> void:
	if d.is_empty():
		if board != null:
			board = null
			shelter = null
			_key = ""
			_clear_nodes()
		return
	var sh_name := str(d.get("sh", ""))
	var nb := NightPosts.from_dict(d)
	stall = float(d.get("stall", 0.0))
	if sh_name != _key or board == null or nb.posts.size() != board.posts.size():
		_key = sh_name
		shelter = null
		for sh in game.world.shelters:
			if sh.name == sh_name:
				shelter = sh
		board = nb
		_build_nodes()
		return
	board = nb
	_refresh_nodes()
