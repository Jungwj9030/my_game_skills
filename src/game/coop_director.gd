class_name CoopDirector
extends RefCounted
## Team-only actions (협동 행동) on the field, owned by [Game]:
## - 업기 (carry): U (action "coop") next to a downed teammate puts them on your shoulders.
##   You walk slowly with no weapon, no running and no rolling; U again puts
##   them down. Downed survivors bleed out ([SurvivorStats], "coop"
##   numbers): a building stops the clock, so carrying someone inside buys
##   time to revive them.
## - 잠긴 건물 (locked building): some buildings have steel shutters
##   ([ShutterGate]) down over every doorway, with untouched supplies inside.
##   Two ways in, both needing the team: lift a shutter together from
##   outside (loud), or boost someone over the wall who then unlatches it
##   from inside alone (quiet).
## - 담 넘기 (boost): U by a building wall. From outside it takes two: if a
##   teammate already boosts there you climb over; if a bot is near it comes
##   to boost you; otherwise you crouch and boost (a teammate, or the nearest
##   bot, climbs over). From inside you climb out alone (shelves, boxes).
##   Zombies never climb.
## - 변이 (turning): infection left too long turns a survivor into a strong
##   zombie with their name over it; the team has to put it down.
## - 무전기 (radio, [Radio]): calls reach teammates out of shouting range
##   only over the radio, which costs battery; with a flat battery far
##   teammates neither hear you nor show on the screen edge.
## Bots take part through [BotBrain] (carry, lift, boost, climb).

var game: Game
var defs: Dictionary
var radio_defs: Dictionary
var gates: Array[ShutterGate] = []
## Survivor waiting for a bot to come and boost them, and that bot.
var boost_for: Survivor = null
var boost_helper: Survivor = null
## Survivor boosting and waiting for a bot to climb over, and that bot.
var climb_by: Survivor = null
var climb_helper: Survivor = null
## Zombies a teammate turned into: zombie → survivor.
var turned: Dictionary = {}
## Friend: net zombie id → survivor index of turned teammates.
var _turned_net: Dictionary = {}
var _warned: Dictionary = {}
## Counts this run, for the RUN line ([method Game.run_summary]).
var stats := {"carries": 0, "climbs": 0, "shutters": 0, "bled_out": 0, "turned": 0, "radio_cut": 0}
var _radio_acc := 0.0
var _gate_acc := 0.0


func _init(p_game: Game) -> void:
	game = p_game
	defs = game.balance.dict("coop")
	radio_defs = game.balance.dict("radio")
	gates = game.world.gates
	for gt in gates:
		gt.opened.connect(_on_gate_opened.bind(gt))
		gt.set_font(game.font)


# --- Rules used by Survivor --------------------------------------------------

## Bleed-out clock speed for downed [param s] (see [CoopRules.bleed_mul]).
func bleed_mul(s: Survivor) -> float:
	if not s.stats.is_downed:
		return 1.0
	var r := float(defs.get("bleed_zombie_radius", 2.2))
	var near := 0
	for z in game.zombies:
		if is_instance_valid(z) and z.plane_pos().distance_squared_to(s.plane_pos()) <= r * r:
			near += 1
	return CoopRules.bleed_mul(defs, game.world.shelter_at(s.plane_pos()) != null, s.carried_by != null, near)


func carry_mul() -> float:
	return CoopRules.carry_speed_mul(defs)


## 0..1 through [param s]'s climb.
func climb_progress(s: Survivor) -> float:
	return clampf(s.climb_t / maxf(float(defs.get("climb_seconds", 0.9)), 0.05), 0.0, 1.0)


## Clears what downed [param s] was doing: puts down whoever it carried,
## stops boosting or waiting to climb.
func drop_coop_state(s: Survivor) -> void:
	if s.carrying:
		put_down(s)
	s.boosting = false
	s.want_climb = false
	if s.climb_t >= 0.0:
		s.move_climb(1.0)


## Per-frame co-op part of [param s]'s move, after its controller. Returns
## true when it used up the frame (climbing, boosting).
func step(s: Survivor, delta: float) -> bool:
	if s.climb_t >= 0.0:
		s.climb_t += delta
		s.velocity = Vector3.ZERO
		if s.move_climb(climb_progress(s)):
			game.sfx.play("step", s.global_position, -4.0, 0.2)
			if not s.is_bot:
				game.personal(s, "shake", [0.12])
		return true
	if s.carrying:
		if not is_instance_valid(s.carrying) or not s.carrying.stats.is_downed or s.carrying.stats.is_dead:
			put_down(s)
		s.want_attack = false
		s.want_sprint = false
		s.want_roll = false
		s.want_interact = false
		return false
	if s.boosting:
		if s.move_dir.length() > 0.3 or s.want_attack or s.want_roll:
			s.boosting = false
			return false
		s.velocity = Vector3.ZERO
		s.want_interact = false
		s.motion = "still"
		return true
	if s.want_climb:
		if s.move_dir.length() > 0.3 and not s.is_bot:
			s.want_climb = false
			if boost_for == s:
				boost_for = null
				boost_helper = null
			return false
		var booster := _booster_near(s)
		if booster:
			_start_climb(s, booster)
			return true
	return false


## Keeps carried teammate on [param carrier]'s shoulders.
func hold_on_back(carrier: Survivor) -> void:
	var c := carrier.carrying
	if c == null or not is_instance_valid(c):
		carrier.carrying = null
		return
	c.global_position = carrier.global_position


## Picks up downed [param target] onto [param s]'s back. Returns true on success.
func pick_up(s: Survivor, target: Survivor) -> bool:
	if s.stats.is_downed or s.carrying or target == null or not target.stats.is_downed \
			or target.stats.is_dead or target.carried_by or s.is_grabbed():
		return false
	target.stats.reset_revive()
	s.carrying = target
	target.carried_by = s
	s.boosting = false
	s.want_climb = false
	s.set_weapon("melee")
	game.sfx.play("swing", s.global_position, -6.0, 0.1)
	stats["carries"] += 1
	game.toast("%s이(가) %s을(를) 업었다" % [s.display_name, target.display_name])
	game.guide_did(s, "carry")
	return true


## Puts the carried teammate down just in front of [param s].
func put_down(s: Survivor) -> void:
	var c := s.carrying
	s.carrying = null
	if c == null or not is_instance_valid(c):
		return
	c.carried_by = null
	var spot := s.plane_pos() + s.aim_dir.normalized() * 0.7
	if not free_spot(spot):
		spot = s.plane_pos()
	c.global_position = World.to3(spot)


## U (협동 행동) for [param s]: put down / pick up / climb / ask for a boost / boost.
func on_coop_key(s: Survivor) -> void:
	if s.stats.is_downed or game.ended:
		return
	if s.carrying:
		put_down(s)
		return
	var target := _downed_near(s)
	if target:
		pick_up(s, target)
		return
	if s.boosting:
		s.boosting = false
		return
	if s.want_climb:
		s.want_climb = false
		return
	if landing_for(s) == Vector2.INF:
		game.personal(s, "toast", ["업기: 쓰러진 동료 옆에서 · 담 넘기: 건물 벽 바로 앞에서"])
		return
	var booster := _booster_near(s)
	if booster:
		_start_climb(s, booster)
		return
	if game.world.shelter_at(s.plane_pos()) != null:
		# Inside: climb out alone off the shelves.
		_start_climb(s, null)
		return
	var bot := _free_bot_near(s, float(game.balance.get_value("bots.boost_help_radius", 16.0)))
	if bot:
		s.want_climb = true
		boost_for = s
		boost_helper = bot
		bot.say("받쳐 줄게!", Color("9fe6ff"), 2.0)
		game.personal(s, "toast", ["%s이(가) 받쳐 주러 온다. 기다려" % bot.display_name])
		return
	start_boost(s)


## [param s] crouches by the wall to boost a teammate over; the nearest
## free bot comes to climb if no person does.
func start_boost(s: Survivor) -> void:
	s.boosting = true
	s.want_climb = false
	game.sfx.play("click", s.global_position, -8.0)
	if not s.is_bot:
		var bot := _free_bot_near(s, float(game.balance.get_value("bots.boost_help_radius", 16.0)))
		if bot:
			climb_by = s
			climb_helper = bot
			bot.say("넘어갈게!", Color("9fe6ff"), 2.0)
		game.personal(s, "toast", ["받쳐 주는 중. 동료가 {k:coop} 키로 넘어간다 (움직이면 멈춤)"])


## Where [param s] would land climbing the building wall it stands at
## (Vector2.INF: not by a wall).
func landing_for(s: Survivor) -> Vector2:
	var p := s.plane_pos()
	for sh in game.world.shelters:
		var land := CoopRules.climb_landing(sh.rect, sh.wall, p, float(defs.get("climb_reach", 0.9)),
			float(defs.get("climb_depth", 0.8)))
		if land != Vector2.INF and free_spot(land):
			return land
	return Vector2.INF


## True if a survivor can stand at [param p]: inside the map, clear of solid
## buildings and of building walls (inside a building is fine).
func free_spot(p: Vector2) -> bool:
	if p.x < 0.5 or p.y < 0.5 or p.x > game.world.size.x - 0.5 or p.y > game.world.size.y - 0.5:
		return false
	for r in game.world.building_rects:
		if r.grow(0.3).has_point(p):
			return false
	for sh in game.world.shelters:
		var outer := sh.rect.grow(0.35)
		var inner := sh.rect.grow(-sh.wall - 0.3)
		if outer.has_point(p) and not inner.has_point(p):
			return false
	return true


func _start_climb(s: Survivor, booster: Survivor) -> void:
	var land := landing_for(s)
	if land == Vector2.INF:
		s.want_climb = false
		return
	if booster:
		booster.boosting = false
	if boost_for == s:
		boost_for = null
		boost_helper = null
	if climb_helper == s:
		climb_by = null
		climb_helper = null
	s.begin_climb(land)
	stats["climbs"] += 1
	game.sfx.play("swing", s.global_position, -4.0, 0.1)
	game.make_noise(s.plane_pos(), 3.0, 0.0, s)
	game.guide_did(s, "climb")


## A teammate boosting within reach of [param s] (and at the same wall).
func _booster_near(s: Survivor) -> Survivor:
	var r := float(defs.get("boost_range", 1.7))
	for o in game.survivors:
		if o != s and o.boosting and not o.stats.is_downed and o.plane_pos().distance_to(s.plane_pos()) <= r:
			return o
	return null


func _downed_near(s: Survivor) -> Survivor:
	var r := float(defs.get("carry_range", 1.8))
	var best: Survivor = null
	for o in game.survivors:
		if o != s and o.stats.is_downed and not o.stats.is_dead and o.carried_by == null \
				and o.plane_pos().distance_to(s.plane_pos()) <= r \
				and (best == null or o.plane_pos().distance_to(s.plane_pos()) < best.plane_pos().distance_to(s.plane_pos())):
			best = o
	return best


## The nearest standing bot within [param r] that is not busy carrying,
## climbing or helping someone else.
func _free_bot_near(s: Survivor, r: float) -> Survivor:
	var best: Survivor = null
	for o in game.survivors:
		if o == s or not o.is_bot or o.stats.is_downed or o.carrying or o.climb_t >= 0.0 or o.is_grabbed():
			continue
		if o == boost_helper or o == climb_helper:
			continue
		var d := o.plane_pos().distance_to(s.plane_pos())
		if d <= r and (best == null or d < best.plane_pos().distance_to(s.plane_pos())):
			best = o
	return best


# --- Every frame (host) -------------------------------------------------------

func tick(delta: float) -> void:
	_tick_gates(delta)
	_tick_requests()
	_tick_turn_warnings()
	_radio_acc += delta
	if _radio_acc >= 0.5:
		_tick_radios(_radio_acc)
		_radio_acc = 0.0


func _tick_requests() -> void:
	if boost_for and (not is_instance_valid(boost_for) or not boost_for.want_climb or boost_for.stats.is_downed \
			or boost_helper == null or boost_helper.stats.is_downed):
		if boost_for and is_instance_valid(boost_for):
			boost_for.want_climb = false
		boost_for = null
		boost_helper = null
	if climb_by and (not is_instance_valid(climb_by) or not climb_by.boosting or climb_helper == null \
			or climb_helper.stats.is_downed):
		climb_by = null
		climb_helper = null


func _tick_turn_warnings() -> void:
	var warn := float(defs.get("turn_warn_ratio", 0.7))
	for s in game.survivors:
		if s.stats.is_dead or not s.stats.infected:
			_warned.erase(s)
			continue
		if s.stats.turn_ratio() >= warn and not _warned.has(s):
			_warned[s] = true
			s.say("몸이… 이상해…", Color("a8e040"), 3.0)
			if not s.is_bot:
				game.personal(s, "alert", ["곧 변한다! 해독제({k:use_antidote})나 간호사가 필요하다"])
			game.toast("%s의 눈빛이 이상하다. 곧 변한다! 치료하거나… 각오하자" % s.display_name)


func _tick_radios(dt: float) -> void:
	var voice := float(radio_defs.get("voice_range", 16.0))
	for s in game.survivors:
		if s.stats.is_dead:
			continue
		var far := false
		for o in game.survivors:
			if o != s and not o.stats.is_dead and o.plane_pos().distance_to(s.plane_pos()) > voice:
				far = true
				break
		var sh := game.world.shelter_at(s.plane_pos())
		var charging := sh != null and game.kit.is_powered(sh.name)
		var was := s.radio.is_on()
		s.radio.tick(dt, far, charging)
		if was and not s.radio.is_on():
			stats["radio_cut"] += 1
		if was and not s.radio.is_on() and not s.is_bot:
			game.personal(s, "toast", ["무전기 배터리가 다 됐다. 멀리 있는 동료와 연락이 끊긴다"])


## Bitmask of survivors (by index) that hear a call from [param by]:
## everyone within shouting range, plus everyone else if [param by]'s
## radio has battery (one call's cost).
func reach_mask(by: Survivor) -> int:
	if by == null:
		return 0xF
	var mask := 0
	var far := false
	var voice := float(radio_defs.get("voice_range", 16.0))
	for o in game.survivors:
		if o == by or o.plane_pos().distance_to(by.plane_pos()) <= voice:
			mask |= 1 << o.index
		else:
			far = true
	if far:
		if by.radio.send(INF):
			mask = 0xF
		elif not by.is_bot:
			game.personal(by, "toast", ["무전기 배터리가 없다! 멀리 있는 동료는 못 들었다"])
	return mask


## True if I (the local player) can see where [param o] is from afar:
## within shouting range, or over the radio while mine has battery.
func can_locate(me: Survivor, o: Survivor) -> bool:
	return o.plane_pos().distance_to(me.plane_pos()) <= float(radio_defs.get("voice_range", 16.0)) or me.radio.is_on()


## A search by [param s] may turn up a battery (건전지) for its radio.
func on_searched(s: Survivor) -> void:
	if game.rng.randf() >= float(radio_defs.get("battery_find_chance", 0.0)):
		return
	var got := s.radio.add(float(radio_defs.get("battery_find_amount", 40.0)))
	if got > 0.0 and not s.is_bot:
		game.personal(s, "toast", ["건전지를 찾아 무전기에 끼웠다 (+%d%%)" % int(got)])


# --- Locked buildings -------------------------------------------------------------

## True while every doorway of [param sh] is shut (no way in but the wall).
func sealed(sh: Shelter) -> bool:
	if sh == null:
		return false
	var any := false
	for gt in gates:
		if gt.shelter == sh:
			any = true
			if not gt.locked:
				return false
	return any


## A shut gate of [param sh] (nearest to [param p]), or null.
func gate_of(sh: Shelter, p: Vector2) -> ShutterGate:
	var best: ShutterGate = null
	for gt in gates:
		if gt.shelter == sh and gt.locked and (best == null or gt.plane_pos().distance_to(p) < best.plane_pos().distance_to(p)):
			best = gt
	return best


## Zombies piled against a shut gate claw it open ("gate_zombie_dps" each).
func _tick_gates(delta: float) -> void:
	_gate_acc += delta
	if _gate_acc < 0.5:
		return
	var dt := _gate_acc
	_gate_acc = 0.0
	var r := float(defs.get("gate_zombie_reach", 1.6))
	for gt in gates:
		if not gt.locked:
			continue
		var n := 0
		for z in game.zombies:
			if is_instance_valid(z) and z.aggressive and z.plane_pos().distance_to(gt.plane_pos()) <= r:
				n += 1
		if n > 0 and gt.damage(float(defs.get("gate_zombie_dps", 6.0)) * n * dt):
			game.alert("좀비들이 %s의 셔터를 뜯어냈다!" % gt.shelter.name)
		elif n > 0 and game.rng.randf() < 0.3:
			game.sfx.play("hammer", gt.global_position + World.to3(gt.plane_pos(), 1.0), -2.0, 0.4)


func _on_gate_opened(by: Survivor, from_inside: bool, gt: ShutterGate) -> void:
	stats["shutters"] += 1
	var at := World.to3(gt.plane_pos(), 1.0)
	if by == null:
		return
	if from_inside:
		# Unlatched from inside: a quiet clack.
		game.sfx.play("click", at, 0.0)
		game.make_noise(gt.plane_pos(), float(defs.get("unlatch_noise_radius", 4.0)), 0.0, by)
		game.toast("%s이(가) 안에서 %s 셔터 걸쇠를 풀었다. 조용히 들어오자" % [by.display_name, gt.shelter.name])
		return
	game.sfx.play("hammer", at, 6.0, 0.3)
	game.shake_at(at, 0.2)
	game.make_noise(gt.plane_pos(), float(defs.get("shutter_noise_radius", 16.0)), float(defs.get("shutter_noise", 0.45)), by)
	game.toast("%s 셔터가 올라갔다! 아무도 안 뒤진 곳이다. 소리가 컸다…" % gt.shelter.name)


# --- Death and turning --------------------------------------------------------

## [param s] bled out or turned.
func on_died(s: Survivor, p_turned: bool) -> void:
	if s.carried_by:
		var c := s.carried_by
		put_down(c)
	if s.grabbed_by:
		game.end_grab(s, "down")
	drop_coop_state(s)
	stats["turned" if p_turned else "bled_out"] += 1
	if p_turned:
		game.sfx.play("groan2", s.global_position, 8.0, 0.1)
		game.shake_at(s.global_position, 0.4)
		game.alert("%s이(가) 변했다! 이제 동료가 아니다" % s.display_name)
		var z := game.spawn_turned(s)
		turned[z] = s
		if not s.is_bot:
			game.personal(s, "alert", ["나는 변해 버렸다… 동료들이 끝내 주기를"])
	else:
		game.sfx.play(s.voice("down"), s.global_position, 4.0, 0.0)
		game.toast("%s이(가) 끝내 숨을 거뒀다. 이번 지역에선 돌아오지 못한다" % s.display_name)
		if not s.is_bot:
			game.personal(s, "alert", ["숨을 거뒀다. 동료들이 살아남는 걸 지켜보자"])
	if s.is_bot:
		for o in game.survivors:
			if o != s and o.is_bot and not o.stats.is_downed:
				o.say("안 돼… %s!" % s.display_name, Color("ff9a8a"), 2.5)
				break
	game.check_team_lost()


## Puts a name tag over a turned teammate's zombie [param z].
static func tag_turned(z: Zombie, s: Survivor, font: Font) -> void:
	if z.has_node("TurnedTag"):
		return
	var l := Label3D.new()
	l.name = "TurnedTag"
	l.text = "변한 %s" % s.display_name
	l.font = font
	l.font_size = 40
	l.pixel_size = 0.01
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = s.vest_color.lerp(Color("ff5a4a"), 0.4)
	l.outline_size = 8
	l.position = Vector3(0, 2.4, 0)
	z.add_child(l)


# --- Online ---------------------------------------------------------------------

## Host: shutters and turned teammates for the slow snapshot.
func net_slow() -> Dictionary:
	var sh: Array = []
	for gt in gates:
		sh.append([1 if gt.locked else 0, snappedf(gt.progress, 0.01), gt.holders()])
	var tz: Array = []
	for z in turned:
		if is_instance_valid(z):
			tz.append([z.net_id, (turned[z] as Survivor).index])
	return {"shut": sh, "turned": tz}


## Friend: applies [method net_slow].
func net_apply_slow(d: Dictionary, by_id: Dictionary) -> void:
	var sh: Array = d.get("shut", [])
	for k in mini(sh.size(), gates.size()):
		var e: Array = sh[k]
		gates[k].net_set(int(e[0]) == 1, float(e[1]), int(e[2]))
	for e: Array in d.get("turned", []):
		var z := by_id.get(int(e[0])) as Zombie
		var k := int(e[1])
		if z and is_instance_valid(z) and k >= 0 and k < game.survivors.size():
			tag_turned(z, game.survivors[k], game.font)
