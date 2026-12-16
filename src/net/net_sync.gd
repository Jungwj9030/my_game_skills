class_name NetSync
extends Node
## Keeps friends' games looking like the host's during an online run.
##
## Host: every [constant SNAP_EVERY] physics frames sends a snapshot
## (survivors, zombies, boss, clock, stash, barricades…, plus the effects and
## sounds since the last one); zombie spawns and deaths go reliably.
## Friend: applies snapshots to mirror ("puppet") nodes and spawns or removes
## zombies by id. Nothing is simulated on the friend's side except their own
## survivor's movement, which is predicted and eased toward the host.
## Design: design/gdd/online-coop.md.

## Physics frames between snapshots (60 / 3 = 20 a second).
const SNAP_EVERY := 3
## Snapshots between the slow parts (gear, loot, goals…): 4 a second.
const SLOW_EVERY := 5
## Most effects and sounds carried by one snapshot.
const MAX_EVENTS := 64
## Numbers per zombie in a snapshot (see [method Zombie.net_state]).
const ZSTRIDE := 11
## Zombies per packet.
const ZCHUNK := 32
## Effects per packet.
const EV_CHUNK := 16
## Most bytes of effect events in one packet (MTU ~1392 B, minus headers).
const EV_BYTES := 1000

var game: Game
var net: NetSession
var _tick := 0
var _snaps := 0
var _events: Array = []
var _spawns: Array = []
var _deaths: Array = []
var _by_id: Dictionary = {}
var _traps_sig := ""
var _trap_nodes: Array[Node3D] = []


## Wires the sync for [param p_game] over [param p_net].
func setup(p_game: Game, p_net: NetSession) -> void:
	game = p_game
	net = p_net
	if net.is_host():
		game.fx.relay = func(method: String, args: Array) -> void: _event("fx", method, args)
		game.sfx.relay = func(method: String, args: Array) -> void: _event("sfx", method, args)


func _event(target: String, method: String, args: Array) -> void:
	if _events.size() < MAX_EVENTS:
		_events.append([target, method, args])


## Host: a zombie (or the boss) appeared.
func on_spawned(z: Zombie) -> void:
	_spawns.append(_spawn_info(z))


## Host: a zombie died (friends drop its corpse).
func on_died(z: Zombie) -> void:
	_deaths.append([z.net_id, z.death_dir.x, z.death_dir.y])


## Host: a speech bubble over survivor [param s].
func on_say(s: Survivor, text: String, col: Color, seconds: float) -> void:
	_event("say", str(s.index), [text, col, seconds])


func _spawn_info(z: Zombie) -> Array:
	return [z.net_id, z.type, z.spawn_outfit, z.max_hp, z.global_position.x, z.global_position.z, z.aggressive]


## Host: sends friend [param peer] every zombie that already exists (they
## just finished loading).
func send_world(peer: int) -> void:
	var all: Array = []
	for z in game.zombies:
		if is_instance_valid(z):
			all.append(_spawn_info(z))
	net.send_msg("ents", [all, []], peer)


# --- host ----------------------------------------------------------------------

## Host: sends a snapshot right away (the run just ended).
func flush() -> void:
	_tick = SNAP_EVERY - 1
	host_tick()


## Host: once per physics frame, after the world moved.
func host_tick() -> void:
	if not _spawns.is_empty() or not _deaths.is_empty():
		net.send_msg("ents", [_spawns, _deaths])
		_spawns = []
		_deaths = []
	_tick += 1
	if _tick % SNAP_EVERY != 0:
		return
	_snaps += 1
	var snap := {
		"c": [int(game.cycle.phase), game.cycle.night_index, snappedf(game.cycle.time_left, 0.01)],
		"s": _pack_survivors(),
		"bar": game.world.all_barricades().map(func(b: Barricade) -> float: return snappedf(b.state.hp, 0.1)),
		"ping": [game.ping_kind, game.ping_pos.x, game.ping_pos.y, snappedf(game.ping_time_left, 0.1),
			game.ping_by.index if game.ping_by and is_instance_valid(game.ping_by) else 0,
			game.heal_by.index if game.heal_by and is_instance_valid(game.heal_by) else -1, snappedf(game.heal_time_left, 0.1),
			game.ping_heard],
	}
	if game.boss and is_instance_valid(game.boss):
		snap["boss"] = [game.boss.net_id, game.boss.net_boss_state()]
	net.send_snapshot(snap)
	# Zombies in packets of ZCHUNK, each under one UDP packet (MTU ~1400 B).
	var zf := _pack_zombies()
	var per := ZCHUNK * ZSTRIDE
	for from in range(0, zf.size(), per):
		net.send_snapshot({"z": zf.slice(from, from + per)})
	# Slow parts go reliably (they are bigger and must not be lost);
	# effects go in their own unreliable packet.
	if _snaps % SLOW_EVERY == 0:
		net.send_msg("slow", [_slow_state()])
	# Effects in packets of at most EV_CHUNK events and EV_BYTES bytes: a
	# burst of effects with long arguments must not go over one UDP packet
	# (over the MTU a packet is split and far more likely to be lost).
	var chunk: Array = []
	var bytes := 0
	for ev in _events.slice(0, MAX_EVENTS):
		var b := var_to_bytes(ev).size()
		if not chunk.is_empty() and (chunk.size() >= EV_CHUNK or bytes + b > EV_BYTES):
			net.send_snapshot({"ev": chunk})
			chunk = []
			bytes = 0
		chunk.append(ev)
		bytes += b
	if not chunk.is_empty():
		net.send_snapshot({"ev": chunk})
	_events = []


func _pack_survivors() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s in game.survivors:
		for v in s.net_state():
			out.append(float(v))
	return out


## Every zombie's [method Zombie.net_state] in one flat float array
## ([constant ZSTRIDE] numbers each), much smaller on the wire than arrays.
func _pack_zombies() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(game.zombies.size() * ZSTRIDE)
	var k := 0
	for z in game.zombies:
		if not is_instance_valid(z):
			continue
		var st := z.net_state()
		for j in ZSTRIDE:
			out[k * ZSTRIDE + j] = float(st[j])
		k += 1
	out.resize(k * ZSTRIDE)
	return out


func _slow_state() -> Dictionary:
	var loot: Array = []
	for spot in game.world.loot_spots:
		loot.append(spot.searches_left)
	var traps: Array = []
	var bars := game.world.all_barricades()
	for t in game.traps:
		traps.append([bars.find(t.barricade), t.position.x, t.position.z, t.kind])
	var out := {
		"stash": game.stash.counts.duplicate(),
		"sv": game.survivors.map(func(s: Survivor) -> Array: return s.net_slow()),
		"loot": loot,
		"goals": game.goals.goals.duplicate(true) if game.goals else [],
		"noise": game.noise.level,
		"weather": game.weather.id,
		"traps": traps,
		"plan": game.team_together,
		"event": game.event_id,
		"kit": game.kit.to_dict(),
	}
	var bodies: Array = []
	for b in game.bodies:
		if is_instance_valid(b) and b.has_loot():
			bodies.append([b.body_id, snappedf(b.position.x, 0.01), snappedf(b.position.z, 0.01), b.label, snappedf(b.life, 0.1)])
	out["bodies"] = bodies
	out["coop"] = game.coop.net_slow()
	out["posts"] = game.posts.net_slow()
	out["warn"] = [game.horde_warn_at.x, game.horde_warn_at.y, game.horde_warn_left] if game.horde_warn_at != Vector2.INF else []
	for key in ["crate", "event_crate"]:
		var c: SupplyCrate = game.get(key)
		if c and is_instance_valid(c):
			out[key] = [c.position.x, c.position.z, c.searches_left, c.label]
	if game.stranded and is_instance_valid(game.stranded):
		var st := game.stranded
		out["stranded"] = [st.position.x, st.position.z, st.rescued, st.progress, st.raise, st.time_left]
	return out


# --- friend --------------------------------------------------------------------

## Friend: applies one snapshot from the host.
func apply(snap: Dictionary) -> void:
	for e: Array in snap.get("ev", []):
		_play_event(e)
	var c: Array = snap.get("c", [])
	if c.size() == 3:
		var phase := int(c[0]) as DayNightCycle.Phase
		if phase != game.cycle.phase:
			game.net_phase_changed(phase)
		game.cycle.phase = phase
		game.cycle.night_index = int(c[1])
		game.cycle.time_left = float(c[2])
	var sf: PackedFloat32Array = snap.get("s", PackedFloat32Array())
	var st := Survivor.NET_STRIDE
	for k in mini(sf.size() / st, game.survivors.size()):
		game.survivors[k].net_apply(Array(sf.slice(k * st, (k + 1) * st)))
	var zf: PackedFloat32Array = snap.get("z", PackedFloat32Array())
	for k in zf.size() / ZSTRIDE:
		var z: Zombie = _by_id.get(int(zf[k * ZSTRIDE]))
		if z and is_instance_valid(z):
			z.net_apply(Array(zf.slice(k * ZSTRIDE, (k + 1) * ZSTRIDE)))
	var bars := game.world.all_barricades()
	var bh: Array = snap.get("bar", [])
	for k in mini(bh.size(), bars.size()):
		var b := bars[k]
		if absf(b.state.hp - float(bh[k])) > 0.05:
			b.state.hp = float(bh[k])
			b.state.changed.emit()
	var p: Array = snap.get("ping", [])
	if p.size() >= 5:
		game.ping_kind = str(p[0])
		game.ping_pos = Vector2(float(p[1]), float(p[2]))
		game.ping_time_left = float(p[3])
		game.ping_by = game.survivors[clampi(int(p[4]), 0, game.survivors.size() - 1)]
	if p.size() >= 7:
		var hb := int(p[5])
		game.heal_by = game.survivors[hb] if hb >= 0 and hb < game.survivors.size() else null
		game.heal_time_left = float(p[6]) if game.heal_by else 0.0
	if p.size() >= 8:
		game.ping_heard = int(p[7])
	if snap.has("boss"):
		var bd: Array = snap["boss"]
		var bz := _by_id.get(int(bd[0])) as Boss
		if bz and is_instance_valid(bz):
			bz.net_boss_apply(bd[1])


func _play_event(e: Array) -> void:
	var method := str(e[1])
	var args: Array = e[2]
	match str(e[0]):
		"fx":
			if game.fx.has_method(method):
				game.fx.callv(method, args)
		"sfx":
			if game.sfx.has_method(method):
				game.sfx.callv(method, args)
		"say":
			var k := int(method)
			if k < game.survivors.size():
				game.survivors[k].say(str(args[0]), args[1], float(args[2]))


## Friend: gear, stash, loot, goals… (4 times a second, reliable).
func apply_slow(d: Dictionary) -> void:
	for item in d.get("stash", {}):
		game.stash.counts[item] = int(d["stash"][item])
	var sv: Array = d.get("sv", [])
	for k in mini(sv.size(), game.survivors.size()):
		game.survivors[k].net_apply_slow(sv[k])
	var loot: Array = d.get("loot", [])
	for k in mini(loot.size(), game.world.loot_spots.size()):
		var spot := game.world.loot_spots[k]
		if spot.searches_left != int(loot[k]):
			spot.searches_left = int(loot[k])
			spot.call("_refresh")
	if game.goals:
		var gl: Array[Dictionary] = []
		for g in d.get("goals", []):
			gl.append(g)
		game.goals.goals = gl
	game.noise.level = float(d.get("noise", 0.0))
	game.net_set_weather(str(d.get("weather", "clear")))
	game.team_together = bool(d.get("plan", true))
	game.event_id = str(d.get("event", ""))
	_apply_traps(d.get("traps", []))
	_apply_kit(d.get("kit", {}))
	game.crate = _mirror_crate(game.crate, d.get("crate", []), false)
	game.event_crate = _mirror_crate(game.event_crate, d.get("event_crate", []), true)
	_mirror_stranded(d.get("stranded", []))
	_mirror_bodies(d.get("bodies", []))
	game.coop.net_apply_slow(d.get("coop", {}), _by_id)
	game.posts.net_apply_slow(d.get("posts", {}))
	var w: Array = d.get("warn", [])
	game.horde_warn_at = Vector2(float(w[0]), float(w[1])) if w.size() == 3 else Vector2.INF
	game.horde_warn_left = float(w[2]) if w.size() == 3 else 0.0


## Friend: the searchable zombie bodies the host has (by id); ones gone from
## the list were searched or rotted away.
func _mirror_bodies(list: Array) -> void:
	var keep := {}
	for d: Array in list:
		keep[int(d[0])] = d
	for b in game.bodies.duplicate():
		if not is_instance_valid(b):
			continue
		if not keep.has(b.body_id):
			game.bodies.erase(b)
			b.queue_free()
		else:
			b.life = float(keep[b.body_id][4])
			keep.erase(b.body_id)
	for id in keep:
		var d: Array = keep[id]
		var b := BodyLoot.new()
		b.setup_body(int(id), str(d[3]), {"items": ["?"]}, float(d[4]))
		b.position = Vector3(float(d[1]), 0.0, float(d[2]))
		game.add_child(b)
		game.bodies.append(b)


func _mirror_crate(c: SupplyCrate, d: Array, heli: bool) -> SupplyCrate:
	if d.is_empty():
		if c and is_instance_valid(c):
			c.queue_free()
		return null
	if c == null or not is_instance_valid(c):
		c = SupplyCrate.new()
		c.setup_crate({"label": str(d[3])} if heli else game.balance.dict("supply_drop"))
		c.always_weapon = heli
		game.add_child(c)
	c.position = Vector3(float(d[0]), 0.0, float(d[1]))
	if c.searches_left != int(d[2]):
		c.searches_left = int(d[2])
		c.call("_refresh")
	return c


func _mirror_stranded(d: Array) -> void:
	var st := game.stranded
	if d.is_empty():
		if st and is_instance_valid(st) and not st.rescued:
			st.queue_free()
		game.stranded = null
		return
	if st == null or not is_instance_valid(st):
		st = Stranded.new()
		st.raise = float(d[4]) if d.size() > 4 else 0.0
		var data := game.balance.dict("events." + game.event_id)
		st.setup(game, data if not data.is_empty() else game.balance.dict("events.rescue"))
		game.add_child(st)
		st.position = Vector3(float(d[0]), 0.0, float(d[1]))
		game.stranded = st
	if bool(d[2]) and not st.rescued:
		st.progress = st.hold_seconds
		st.hold(0.0)
		st.rescued = true
	st.progress = float(d[3])
	if d.size() > 5 and not st.rescued:
		st.time_left = float(d[5])


## Friend: furniture the team set up (and which generators are on).
func _apply_kit(d: Dictionary) -> void:
	if d.is_empty():
		return
	game.kit = ShelterKit.from_dict(d)
	for sh in game.world.shelters:
		for piece in game.kit.pieces(sh.name):
			if not game.has_furniture(sh.name, str(piece)):
				game.build_furniture(sh, str(piece))


func _apply_traps(list: Array) -> void:
	var sig := var_to_str(list)
	if sig == _traps_sig:
		return
	_traps_sig = sig
	for t in game.traps:
		t.queue_free()
	game.traps.clear()
	var bars := game.world.all_barricades()
	for d: Array in list:
		var bi := int(d[0])
		if bi < 0 or bi >= bars.size():
			continue
		var t := Trap.new()
		game.add_child(t)
		t.setup(game, Vector2(float(d[1]), float(d[2])), bars[bi], str(d[3]))
		game.traps.append(t)


## Friend: zombies the host spawned ([param spawns]) and killed ([param deaths]).
func apply_ents(spawns: Array, deaths: Array) -> void:
	for d: Array in spawns:
		var id := int(d[0])
		if _by_id.has(id) and is_instance_valid(_by_id[id]):
			continue
		var z: Zombie
		if str(d[1]) == "boss":
			var b := Boss.new()
			b.net_id = id
			b.look_seed = id
			b.setup_boss(game)
			game.boss = b
			z = b
		else:
			z = Zombie.new()
			z.net_id = id
			z.look_seed = id
			z.setup(game, str(d[1]), str(d[2]))
		z.max_hp = float(d[3])
		z.hp = z.max_hp
		z.aggressive = bool(d[6])
		z.position = Vector3(float(d[4]), 0.0, float(d[5]))
		game.net_add_zombie(z)
		z.net_apply([id, d[4], d[5], 0.0, 0, 1.0, 0.0, -1, 0])
		_by_id[id] = z
	for d: Array in deaths:
		var id := int(d[0])
		var z: Zombie = _by_id.get(id)
		_by_id.erase(id)
		if z == null or not is_instance_valid(z):
			continue
		game.zombies.erase(z)
		if z == game.boss:
			game.boss = null
		game.fx.corpse(z, Vector3(float(d[1]), 0.0, float(d[2])))
		z.queue_free()
