class_name BotBrain
extends RefCounted
## Bot teammate AI. Fills empty seats until real players join over the network.
##
## Priorities, highest first, re-checked every [constant THINK_INTERVAL]:
## 1. Revive a downed teammate.
## 2. Eat / use med below the thresholds in "bots"; take an antidote when
##    infected (the 간호사 cures infected teammates with an ordinary med, and
##    an infected bot with no antidote walks to the nurse).
## 3. Fight a zombie that is close (bat when adjacent, pistol otherwise;
##    by day only above "bots.day_ammo_reserve" ammo). A stinker is always
##    shot, backing off to "bots.gas_keep_distance" unless wearing a 소방복.
## 4. Answer a team call ([TeamCall], the call wheel): come to the caller,
##    go to a spot, wait there, follow the caller (walking quietly when they
##    do), search what was pointed at. Under 기다려/따라와/이리 와줘 a bot
##    fights only within "bots.call_leash" of the spot or the caller.
##    치료해줘: the bot picked by [method Game.set_ping] brings a med.
## 5. Day: claim a loot spot (outside or inside a building) and search it.
##    Dusk/night: go to the night shelter ([method Game.night_shelter_for]),
##    board up its most damaged opening, then hold the night post
##    ([PostDirector]) it was given: a door, the roof ladder or the
##    generator (a person can send it to another with the call wheel).
## The team's crafter (the bot that crafts fastest, usually the 목수) also
## makes things at the workbench late in the day and at night
## (see [method pick_recipe]); the 간호사 uses a med when a nearby teammate is hurt.
## By day a bot also searches a zombie body close by ("bots.body_search_radius").
## Flashlight: on inside a building, in a fight or once spotted; outdoors at
## night otherwise it matches the nearest person's, so it does not give
## away a team sneaking in the dark.
## The boss 거인 changes everything near it ([method _boss_tactics]): roll out
## of a slam circle or charge lane, kite it when it hunts you, otherwise get
## behind it and hit its weak back. Bots run (Shift) on long trips.
## Co-op ([CoopDirector]): before reviving, a bot carries a downed teammate
## into the nearest building when zombies are near them or it is night (a
## building stops the bleeding), as long as there is time; it comes to boost
## or climb when a person asks (U by a wall); it lifts a heavy shutter with
## whoever is holding one, and starts one itself by day when a teammate is
## close enough to help. Calls only reach a bot within shouting range or
## over the caller's radio ([member Game.ping_heard]).
## Supplies ([Supplies], [SupplyShare]): a bot carries what it finds in its
## own bag. It walks to the nearest storage box to empty it when the bag is
## getting full ("bag.bot_deposit_ratio") and when it settles in for the
## night, keeping its kit; by day, before heading out from a building, it
## takes its kit out of the box (only its fair share). It tosses a teammate
## close by what they have nearly run out of, and asks a person for
## something it badly lacks (a trade card, "bag.bot_ask_cooldown").
## Skill ([BotSkill], 봇 실력 on the team screen) scales how often a bot
## thinks, its aim, how far it notices zombies and when it heals.
## Voice ([BotVoice]): a bot calls out zombies it starts fighting after a
## calm spell, says when it is badly hurt, out of ammo or running to save
## a downed person, and keeps [member doing] for "다들 어때?".
## Thresholds come from game_balance.json "bots".

const THINK_INTERVAL := 0.25

var _think := 0.0
var _goal := Vector2.ZERO
var _interact := false
var _fight: Zombie = null
var _spot: LootSpot = null
var _guard: Barricade = null
var _home: Shelter = null
## Walk quietly (Ctrl) toward the goal (following someone sneaking).
var _quiet := false
## True while running to tear a zombie off a held teammate.
var _rescue := false
var _rng: RandomNumberGenerator
## Shutter this bot is lifting, seconds it has waited alone, and shutters it
## gave up on (→ seconds before trying again).
var _shutter: ShutterGate = null
var _shutter_alone := 0.0
var _shutter_skip: Dictionary = {}
## Seconds spent crouched boosting with nobody climbing.
var _boost_wait := 0.0
var _gift_cd := 0.0
var _ask_cd := 0.0
## True once this bot filled its kit from the box this morning.
var _stocked := false
## What this bot is up to, in words ("물건 찾는 중"), for "다들 어때?".
var doing := ""
## Seconds since this bot last had a zombie to fight (a call-out after a
## calm spell of "bot_talk.spot_after_calm" seconds).
var _calm := 99.0


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng


## Called by [Survivor] every physics frame.
func update(s: Survivor, delta: float) -> void:
	var g := s.game
	_think -= delta
	_calm += delta
	if _think <= 0.0:
		_think = THINK_INTERVAL * (g.bot_skill.think if g.bot_skill else 1.0)
		_decide(s)
	s.want_interact = _interact
	s.want_attack = false
	s.want_sprint = false
	s.want_walk = false
	s.move_dir = Vector2.ZERO
	# On fire: roll to put it out once the flames have had a moment (a
	# slower-thinking bot burns a little longer).
	if s.on_fire > 0.0 and s.on_fire < g.balance.f("fire.survivor_burn_seconds", 2.5) \
			- 0.4 * (g.bot_skill.think if g.bot_skill else 1.0) and s.stamina.can_roll():
		s.want_roll = true
	if s.boosting:
		return
	if s.carrying:
		_fight = null
	if _boss_tactics(s):
		return
	if _fight and is_instance_valid(_fight) and not sees(s, _fight.global_position):
		# Behind a wall: never shoot (or swing) at the wall. Walk round to it
		# by the paths instead, or let it go if it is not worth chasing.
		if _rescue or _may_leave_to_fight(g, s):
			var wp := g.world.detour(s.plane_pos(), g.world.next_waypoint(s.plane_pos(), _fight.plane_pos()))
			s.move_dir = s.plane_pos().direction_to(wp)
			s.aim_dir = s.move_dir
			s.want_sprint = _rescue
			return
		_fight = null
	if _fight and is_instance_valid(_fight):
		var to := _fight.plane_pos() - s.plane_pos()
		var err := deg_to_rad(g.balance.f("bots.aim_error_degrees", 10.0) * s.profession.mul("aim_error") * (g.bot_skill.aim_error if g.bot_skill else 1.0))
		s.aim_dir = to.normalized().rotated(_rng.randf_range(-err, err))
		var reach := s.weapon_stat("range", "melee", 1.6) + _fight.radius
		if _fight.type == "stinker" and s.loadout.stat("body", "gas_immune", 0.0) <= 0.0 and s.has_ammo("gun"):
			# Never melee the stinker: back off and shoot.
			s.set_weapon("gun")
			s.want_attack = to.length() <= s.weapon_stat("range", "gun", 15.0) * 0.8
			if to.length() < g.balance.f("bots.gas_keep_distance", 4.5):
				s.move_dir = -to.normalized()
			elif to.length() > s.weapon_stat("range", "gun", 15.0) * 0.7:
				s.move_dir = to.normalized()
			return
		if to.length() <= reach:
			s.set_weapon("melee")
			s.want_attack = true
		elif _may_shoot(s) and to.length() <= s.weapon_stat("range", "gun", 15.0) * 0.7:
			s.set_weapon("gun")
			s.want_attack = true
		elif _rescue or _may_leave_to_fight(g, s):
			s.set_weapon("melee")
			s.move_dir = to.normalized()
			s.want_sprint = _rescue and to.length() > 3.0
		return
	if _interact:
		return
	if s.plane_pos().distance_to(_goal) > 0.3:
		var wp := g.world.detour(s.plane_pos(), g.world.next_waypoint(s.plane_pos(), _goal))
		s.move_dir = s.plane_pos().direction_to(wp)
		s.aim_dir = s.move_dir
		var far := s.plane_pos().distance_to(_goal) > g.balance.f("bots.sprint_beyond", 10.0)
		s.want_sprint = far and s.stamina.ratio() > g.balance.f("bots.sprint_min_stamina", 0.5)
		s.want_walk = _quiet and not s.want_sprint
	else:
		s.want_walk = false


func _decide(s: Survivor) -> void:
	var g := s.game
	_interact = false
	_fight = null
	_quiet = false
	_rescue = false
	doing = ""
	_pick_light(s)
	for k in _shutter_skip.keys():
		_shutter_skip[k] = float(_shutter_skip[k]) - THINK_INTERVAL
		if float(_shutter_skip[k]) <= 0.0:
			_shutter_skip.erase(k)
	if s.boosting:
		_tick_boost(s)
		if s.boosting:
			return
	# 0. Co-op: carrying someone, or helping someone over a wall.
	if _coop(s):
		return
	# 1. Revive (or first carry them in).
	var downed := _nearest_downed(s)
	if downed:
		doing = "%s 살리는 중" % downed.display_name
		if not downed.is_bot:
			g.voice.event(s, "save", {"name": downed.display_name}, true)
		var shelter := _carry_to(s, downed)
		if shelter:
			_goal = downed.plane_pos()
			if s.plane_pos().distance_to(downed.plane_pos()) <= g.balance.f("coop.carry_range", 1.8):
				if g.coop.pick_up(s, downed):
					s.say("업었다! 안으로 간다", Color("7dff8a"), 2.0)
			return
		_goal = downed.plane_pos()
		_interact = s.plane_pos().distance_to(downed.plane_pos()) <= g.balance.f("survivor.interact_range", 48.0)
		return
	# 2. Self-care.
	var heal_below := g.bot_skill.heal_threshold(g.balance.f("bots.heal_below_hp", 40.0)) if g.bot_skill else g.balance.f("bots.heal_below_hp", 40.0)
	if s.stats.hp < s.stats.max_hp * float(g.voice.defs.get("hurt_below_ratio", 0.35)):
		g.voice.event(s, "hurt")
	if s.stats.hunger < g.balance.f("bots.eat_below_hunger", 35.0):
		s.eat()
	if s.stats.infected:
		s.use_antidote()
	if s.stats.hp < heal_below or (s.stats.infected and s.cures_with_med()):
		s.use_med()
	else:
		for o in s.aura_targets():
			if o.stats.hp < heal_below or o.stats.infected:
				s.use_med()
				break
	# 2b. 치료해줘: bring the caller a med.
	if g.heal_healer == s and g.heal_time_left > 0.0 and g.heal_by and is_instance_valid(g.heal_by):
		var pt := g.heal_by
		if g.supplies.have(s, "med") <= 0:
			s.say(str(g.balance.get_value("calls.no_med_reply", "약이 없어!")), Color("ff9a8a"), 2.0)
			g.heal_healer = null
		elif s.plane_pos().distance_to(pt.plane_pos()) <= g.balance.f("survivor.interact_range", 1.5) + 0.3:
			s.treat(pt)
		else:
			_goal = pt.plane_pos()
			var near := _nearest_zombie(s)
			if near == null or near.plane_pos().distance_to(s.plane_pos()) > 2.2:
				return
	# 2b'. 간호사 duty: walk to a hurt teammate nearby and treat them, no call
	# needed (see [RoleDuty]).
	elif RoleDuty.treats_anyone(s.profession):
		var patient: Survivor = null
		var reach := g.balance.f("bots.nurse_rounds_radius", 12.0)
		for o in g.survivors:
			if o != s and (o.stats.hp < heal_below * 1.5 or o.stats.infected) and s.can_treat(o) \
					and o.plane_pos().distance_to(s.plane_pos()) <= reach \
					and (patient == null or o.stats.hp < patient.stats.hp):
				patient = o
		if patient:
			if s.plane_pos().distance_to(patient.plane_pos()) <= g.balance.f("survivor.interact_range", 1.5) + 0.3:
				s.treat(patient)
			else:
				var near := _nearest_zombie(s)
				if near == null or near.plane_pos().distance_to(s.plane_pos()) > 2.2:
					_goal = patient.plane_pos()
					doing = "%s 치료하러 가는 중" % patient.display_name
					return
	# 2c. A teammate held by a zombie: run in and hit it off them.
	var held := _nearest_grabbed(s)
	if held:
		_fight = held.grabbed_by
		_rescue = true
		doing = "%s 구하는 중" % held.display_name
		_calm = 0.0
		return
	# 3. Fight.
	var order := _order(g, s)
	var z := _nearest_zombie(s)
	if z:
		var d := s.plane_pos().distance_to(z.plane_pos())
		var engage := s.weapon_stat("range", "gun", 15.0) * 0.6 if _may_shoot(s) else 4.5
		if z.type == "stinker" and s.has_ammo("gun"):
			engage = s.weapon_stat("range", "gun", 15.0) * 0.8
		engage *= g.bot_skill.notice if g.bot_skill else 1.0
		var leashed := order != "" and not TeamCall.may_engage(order, _anchor(g), z.plane_pos(), g.balance.f("bots.call_leash", 7.0))
		if d <= engage and (not leashed or d <= 2.2) and (sees(s, z.global_position) or d <= 2.2):
			_fight = z
			doing = "싸우는 중"
			_call_out(s)
			return
	# 3b. Infected with no antidote: go to the nurse (by day).
	if s.stats.infected and g.supplies.have(s, "antidote") == 0 and not g.cycle.is_dusk() \
			and g.cycle.phase == DayNightCycle.Phase.DAY:
		var nurse := _nurse(s)
		if nurse and g.supplies.have(nurse, "med") > 0:
			_goal = nurse.plane_pos()
			return
	# 3c. Hand out what teammates nearby are short of; ask a person for help.
	_share(s)
	# 4. Team call.
	if order != "":
		doing = {"follow": "따라가는 중", "hold": "기다리는 중", "help": "가는 중", "heal": "가는 중"}.get(order, "부른 곳으로 가는 중")
		_follow_order(s, order)
		return
	# 4b. A heavy shutter: help whoever is lifting one, or start one by day.
	if _lift_shutter(s):
		doing = "셔터 드는 중"
		return
	# 5. Day loot or night defence.
	var night := g.cycle.phase == DayNightCycle.Phase.NIGHT or g.cycle.is_dusk()
	var crafting_time := night or g.cycle.phase_progress() >= g.balance.f("bots.craft_after_day_progress", 0.6)
	_home = g.night_shelter_for(s)
	# 5a. Bag and box: empty a full bag, settle the night's supplies in the
	# box, fill the kit before going out.
	if _box_errand(s, night):
		doing = "보관함 정리하는 중"
		return
	if crafting_time and _is_crafter(s) and not _board_needed(s, _home) and _home.bench_pos != Vector2.INF:
		var rid := pick_recipe(s)
		if rid != "":
			_release_spot()
			s.craft_choice = rid
			doing = "%s 만드는 중" % Game.ITEM_NAMES.get(rid, rid)
			_goal = _home.bench_pos + Vector2(0, 0.9)
			_interact = s.plane_pos().distance_to(_home.bench_pos) <= g.balance.f("survivor.interact_range", 1.5)
			return
	if not night:
		var body := _near_body(s)
		if body:
			doing = "좀비 몸 뒤지는 중"
			_release_spot()
			_goal = body.plane_pos()
			_interact = s.plane_pos().distance_to(body.plane_pos()) <= g.balance.f("survivor.interact_range", 48.0) * 0.8
			return
		if _spot == null or not _spot.has_loot():
			_release_spot()
			_spot = _claim_spot(s)
		if _spot:
			doing = "%s 뒤지는 중" % _spot.label if _spot.label != "" else "물건 찾는 중"
			_goal = _spot.plane_pos()
			_interact = s.plane_pos().distance_to(_spot.plane_pos()) <= g.balance.f("survivor.interact_range", 48.0) * 0.8
			return
		_goal = g.world.safehouse_rect.get_center()
		return
	_release_spot()
	var worst: Barricade = null
	if s.bag.count("planks") + g.stash.count("planks") > 0:
		for b in _home.barricades:
			if b.state.can_repair(RoleDuty.extra_planks(s.profession)) and (worst == null or b.state.hp < worst.state.hp):
				worst = b
	if worst:
		doing = "%s 막는 중" % worst.label
		_goal = worst.inner_point()
		_interact = worst.rect.grow(g.balance.f("survivor.interact_range", 48.0) * 0.8).has_point(s.plane_pos())
		return
	# 밤 자리: stand on the post this bot was given ([PostDirector]).
	var post := g.posts.target_for(s)
	if post != Vector2.INF:
		doing = "밤 자리 지키는 중"
		_goal = post
		return
	doing = "%s 지키는 중" % _home.name
	if _guard == null or not _home.owns(_guard):
		_guard = _home.barricades[s.index % _home.barricades.size()]
	_goal = _guard.inner_point() - _guard.normal * 0.9


## A zombie fight starts after a calm spell: call it out ("spot"), with how
## many are close; say so when the gun is empty ("no_ammo").
func _call_out(s: Survivor) -> void:
	var g := s.game
	var calm := _calm
	_calm = 0.0
	if s.loadout.gun != "" and not s.has_ammo("gun"):
		g.voice.event(s, "no_ammo")
	if calm < float(g.voice.defs.get("spot_after_calm", 8.0)):
		return
	var n := 0
	var r := float(g.voice.defs.get("spot_count_radius", 12.0))
	for z in g.zombies:
		if z.plane_pos().distance_to(s.plane_pos()) <= r:
			n += 1
	g.voice.event(s, "spot", {"n": maxi(n, 1)})


## The team call bots follow now, or "" (none, 각자 움직여, or a call this
## bot never heard: too far and the caller's radio was flat).
func _order(g: Game, s: Survivor = null) -> String:
	if g.ping_time_left <= 0.0 or g.ping_kind == "free":
		return ""
	if s and g.ping_heard & (1 << s.index) == 0:
		return ""
	return g.ping_kind


## Where a leashed call is anchored: the caller for 따라와/이리 와줘, the
## called spot otherwise.
func _anchor(g: Game) -> Vector2:
	if g.ping_kind in TeamCall.WITH_CALLER and g.ping_by and is_instance_valid(g.ping_by):
		return g.ping_by.plane_pos()
	return g.ping_pos


## Sets the goal for team call [param order] (see [TeamCall]).
func _follow_order(s: Survivor, order: String) -> void:
	var g := s.game
	var slot := _slot(s)
	var leader := g.ping_by if g.ping_by and is_instance_valid(g.ping_by) else null
	match order:
		"follow", "help":
			if leader == null or leader == s:
				_goal = g.ping_pos
				return
			var gap := g.balance.f("bots.follow_gap", 1.8)
			_goal = TeamCall.follow_spot(leader.plane_pos(), leader.aim_dir, slot, gap) if order == "follow" \
				else TeamCall.around(leader.plane_pos(), slot + 1, gap)
			if g.world.shelter_at(_goal) == null and g.world.is_blocked(_goal):
				_goal = leader.plane_pos()
			# Sneak along when the leader sneaks (or walks dark at night).
			_quiet = leader.walking or (g.is_night() and not leader.flashlight_on and leader.motion != "sprint")
		"hold", "here":
			_goal = TeamCall.around(g.ping_pos, slot)
			_quiet = g.is_night() and leader != null and not leader.flashlight_on
		"ammo":
			var best: LootSpot = null
			for spot in g.all_loot_spots():
				if spot.has_loot() and spot.plane_pos().distance_to(g.ping_pos) <= 3.0 \
						and (best == null or spot.plane_pos().distance_to(g.ping_pos) < best.plane_pos().distance_to(g.ping_pos)):
					best = spot
			if best:
				_goal = best.plane_pos()
				_interact = s.plane_pos().distance_to(best.plane_pos()) <= g.balance.f("survivor.interact_range", 1.5) * 0.8
			else:
				_goal = TeamCall.around(g.ping_pos, slot)
		_:
			_goal = g.ping_pos


## This bot's place among the standing bots (0, 1, 2), for spreading out.
func _slot(s: Survivor) -> int:
	var k := 0
	for o in s.game.survivors:
		if o == s:
			return k
		if o.is_bot and o != s.game.ping_by:
			k += 1
	return k


## A zombie body with belongings close by (daytime, no zombie near it).
func _near_body(s: Survivor) -> BodyLoot:
	var g := s.game
	var r := g.balance.f("bots.body_search_radius", 6.0)
	var best: BodyLoot = null
	for b in g.bodies:
		if not is_instance_valid(b) or not b.has_loot():
			continue
		var d := s.plane_pos().distance_to(b.plane_pos())
		if d > r or (best and d >= s.plane_pos().distance_to(best.plane_pos())):
			continue
		var z := _nearest_zombie_to(g, b.plane_pos())
		if z and z.plane_pos().distance_to(b.plane_pos()) < 4.0:
			continue
		best = b
	return best


func _nearest_zombie_to(g: Game, p: Vector2) -> Zombie:
	var best: Zombie = null
	var best_d := INF
	for z in g.zombies:
		var d := p.distance_squared_to(z.plane_pos())
		if d < best_d:
			best_d = d
			best = z
	return best


## Flashlight: on indoors, in a fight or when spotted; outdoors at night it
## follows the closest person, so a sneaking team stays dark.
func _pick_light(s: Survivor) -> void:
	var g := s.game
	if g.world.shelter_at(s.plane_pos()) != null or s.stealth.spotted:
		s.flashlight_on = true
		return
	var z := _nearest_zombie(s)
	if z and z.plane_pos().distance_to(s.plane_pos()) <= 3.0 and z.state != Zombie.State.WANDER:
		s.flashlight_on = true
		return
	var person: Survivor = null
	for o in g.survivors:
		if not o.is_bot and o != s and (person == null or o.plane_pos().distance_to(s.plane_pos()) < person.plane_pos().distance_to(s.plane_pos())):
			person = o
	s.flashlight_on = person.flashlight_on if person else true


## True when planks are in the stash and some opening of [param home]
## could take one.
func _boss_tactics(s: Survivor) -> bool:
	var g := s.game
	var b := g.boss
	if b == null or not is_instance_valid(b) or b.hp <= 0.0 or _interact:
		return false
	var me := s.plane_pos()
	var bp := b.plane_pos()
	var d := me.distance_to(bp)
	if d > g.balance.f("bots.boss_engage_distance", 16.0):
		return false
	if b.threatens(me):
		# Roll sideways out of the slam circle or the charge lane.
		var away := (me - (b.slam_at if b.mode == "slam" else bp)).normalized()
		if b.mode != "slam":
			away = b.charge_dir.orthogonal() * (1.0 if b.charge_dir.orthogonal().dot(me - bp) >= 0.0 else -1.0)
		s.move_dir = away
		s.want_sprint = true
		if s.stamina.can_roll():
			s.want_roll = true
		return true
	s.aim_dir = me.direction_to(bp)
	if b.target_survivor() == s:
		# Hunted: keep it at arm's length and shoot; others get its back.
		var want := g.balance.f("bots.boss_kite_distance", 6.0)
		s.move_dir = (me - bp).normalized() if d < want else Vector2.ZERO
		if _may_shoot(s) and s.has_ammo("gun"):
			s.set_weapon("gun")
			s.want_attack = true
		elif d <= s.weapon_stat("range", "melee", 1.6) + b.radius:
			s.set_weapon("melee")
			s.want_attack = true
		return true
	# Not hunted: circle round to its back and hit the weak spot.
	var behind := bp - b.facing() * (b.radius + 1.0)
	if me.distance_to(behind) > 0.8:
		s.move_dir = me.direction_to(behind)
		s.want_sprint = me.distance_to(behind) > 3.0 and s.stamina.ratio() > 0.3
	if d <= s.weapon_stat("range", "melee", 1.6) + b.radius:
		s.set_weapon("melee")
		s.want_attack = true
	elif _may_shoot(s) and b.is_from_behind(me.direction_to(bp)) and d < 10.0:
		s.set_weapon("gun")
		s.want_attack = true
	return true


func _board_needed(s: Survivor, home: Shelter) -> bool:
	if s.bag.count("planks") + s.game.stash.count("planks") <= 0:
		return false
	for b in home.barricades:
		if b.state.planks() < 2:
			return true
	return false


## True for the one bot that does the team's crafting: the standing bot whose
## profession crafts fastest (lowest index on ties).
func _is_crafter(s: Survivor) -> bool:
	var best: Survivor = null
	for o in s.game.survivors:
		if not (o.controller is BotBrain) or o.stats.is_downed:
			continue
		if best == null or o.profession.mul("craft_speed") > best.profession.mul("craft_speed"):
			best = o
	return best == s


## Recipe the crafter bot should make now, or "" for none. Priority: a nail
## trap while an opening has room, planks when low, an adrenaline shot when
## the team has none, barbed wire, a cheap melee weapon someone can use,
## bolts for a crossbow, bandages when meds are low, ammo when low. Bots leave
## the big projects (전기톱, 화염방사기, 투척물) to the player.
func pick_recipe(s: Survivor) -> String:
	var g := s.game
	var wants: Array[String] = ["trap"]
	var st := g.supplies.pool(s, true)
	if st.count("planks") < 4:
		wants.append("plate")
	if st.count("adrenaline") == 0 and st.count("med") >= 4:
		wants.append("adrenaline")
	wants.append("wire")
	wants.append_array(["pipe", "nail_bat", "spear"])
	var crossbows := 0
	for o in g.survivors:
		if o.loadout.gun == "crossbow":
			crossbows += 1
	if crossbows > 0 and st.count("bolts") < 6 * crossbows:
		wants.append("bolts")
	if st.count("med") < 3:
		wants.append("bandage")
	if st.count("ammo") < 20:
		wants.append("shells")
	for id in wants:
		if g.craft_blocker(s, id, true) == "":
			return id
	return ""


## At night (and dusk) a bot inside a shelter stays in to fight unless the
## zombie is in there too; by day it goes out after it.
func _may_leave_to_fight(g: Game, s: Survivor) -> bool:
	if g.cycle.phase == DayNightCycle.Phase.DAY and not g.cycle.is_dusk():
		return true
	var mine := g.world.shelter_at(s.plane_pos())
	return mine == null or mine == g.world.shelter_at(_fight.plane_pos())


## The standing teammate whose ordinary med cures infection, or null.
func _nurse(s: Survivor) -> Survivor:
	for o in s.game.survivors:
		if o != s and not o.stats.is_downed and o.cures_with_med():
			return o
	return null


## Bots save bullets for the night: in daylight they shoot only above the
## reserve, and not with a loud gun while the noise meter is filling up.
## Other ammo (화살, 기름) is used whenever there is some.
func _may_shoot(s: Survivor) -> bool:
	var g := s.game
	var item := s.loadout.ammo_of("gun")
	if not s.has_ammo("gun"):
		return false
	if g.cycle.phase == DayNightCycle.Phase.NIGHT:
		return true
	# By day a loud gun is put away once the noise meter is getting full.
	if s.loadout.stat("gun", "noise", 0.0) >= 1.0 and g.noise.ratio() >= g.balance.f("bots.day_noise_limit", 0.6):
		return false
	if item != "ammo":
		return true
	return g.supplies.have(s, "ammo") > g.balance.i("bots.day_ammo_reserve", 10)


func _nearest_downed(s: Survivor) -> Survivor:
	var best: Survivor = null
	var best_d := 28.0
	for o in s.game.survivors:
		if o != s and o.stats.is_downed and not o.stats.is_dead and o.carried_by == null:
			var d := s.plane_pos().distance_to(o.plane_pos())
			if d < best_d:
				best_d = d
				best = o
	return best


## The closest teammate (within "bots.rescue_radius") a zombie is holding.
func _nearest_grabbed(s: Survivor) -> Survivor:
	var best: Survivor = null
	var best_d := s.game.balance.f("bots.rescue_radius", 12.0)
	for o in s.game.survivors:
		if o == s or o.grabbed_by == null or not is_instance_valid(o.grabbed_by):
			continue
		var d := s.plane_pos().distance_to(o.plane_pos())
		if d < best_d:
			best_d = d
			best = o
	return best


## True if nothing solid (a wall, a building, a shut gate) stands between
## [param s] and [param at] at chest height: bots shoot only what they see.
static func sees(s: Survivor, at: Vector3) -> bool:
	var space := s.get_world_3d().direct_space_state
	var from := s.global_position + Vector3(0, 1.1, 0)
	var q := PhysicsRayQueryParameters3D.create(from, Vector3(at.x, 1.1, at.z), World.LAYER_WALL | World.LAYER_GATE)
	return space.intersect_ray(q).is_empty()


## The nearest zombie, preferring one this bot can see (a zombie behind a
## wall wins only when none is in sight).
func _nearest_zombie(s: Survivor) -> Zombie:
	var seen := _nearest_zombie_where(s, true)
	return seen if seen else _nearest_zombie_where(s, false)


func _nearest_zombie_where(s: Survivor, visible_only: bool) -> Zombie:
	var best: Zombie = null
	var best_d := INF
	for z in s.game.zombies:
		if visible_only and s.plane_pos().distance_to(z.plane_pos()) > s.game.balance.f("bots.sight_check_range", 25.0) * (s.game.bot_skill.notice if s.game.bot_skill else 1.0):
			continue
		if visible_only and not sees(s, z.global_position):
			continue
		var d := s.plane_pos().distance_squared_to(z.plane_pos())
		if d < best_d:
			best_d = d
			best = z
	return best


func _claim_spot(s: Survivor) -> LootSpot:
	var best: LootSpot = null
	var best_d := INF
	for spot in s.game.all_loot_spots():
		if not spot.has_loot() or (spot.claimed_by != null and spot.claimed_by != s) or _behind_shutter(s, spot):
			continue
		var d := s.plane_pos().distance_to(spot.plane_pos())
		if d < best_d:
			best_d = d
			best = spot
	if best:
		best.claimed_by = s
	return best


func _release_spot() -> void:
	if _spot and _spot.claimed_by != null:
		_spot.claimed_by = null
	_spot = null


# --- Co-op (see CoopDirector) --------------------------------------------------

## Carrying someone, or answering a boost/climb request. Returns true when
## that is what this bot does now.
func _coop(s: Survivor) -> bool:
	var g := s.game
	var c := g.coop
	if s.carrying:
		var sh := _nearest_shelter(g, s.plane_pos())
		if sh == null:
			c.put_down(s)
			return false
		var inside := sh.rect.grow(-0.9).has_point(s.plane_pos())
		if inside:
			c.put_down(s)
			s.say("여기서 살릴게!", Color("7dff8a"), 2.0)
			return false
		# Through the nearest way in, then to the middle.
		_goal = sh.rect.get_center()
		return true
	if c.boost_helper == s and c.boost_for and is_instance_valid(c.boost_for):
		var who := c.boost_for
		var side := Vector2(-who.aim_dir.y, who.aim_dir.x).normalized() * 0.7
		var spot := who.plane_pos() + side
		if not c.free_spot(spot):
			spot = who.plane_pos() - side
		_goal = spot
		if s.plane_pos().distance_to(spot) <= 0.5:
			s.boosting = true
			_boost_wait = 0.0
		return true
	if c.climb_helper == s and c.climb_by and is_instance_valid(c.climb_by):
		_goal = c.climb_by.plane_pos() + Vector2(-c.climb_by.aim_dir.y, c.climb_by.aim_dir.x).normalized() * 0.6
		if s.plane_pos().distance_to(c.climb_by.plane_pos()) <= g.balance.f("coop.boost_range", 1.7) * 0.9:
			s.want_climb = true
		return true
	return false


## Called while boosting (from [method update] each think): gives up after
## a while with nobody climbing.
func _tick_boost(s: Survivor) -> void:
	_boost_wait += THINK_INTERVAL
	var c := s.game.coop
	if c.boost_helper != s or _boost_wait > 6.0:
		s.boosting = false
		if c.boost_helper == s:
			c.boost_helper = null


## The building to carry [param downed] into, or null to revive where they lie:
## only when they are out in the open, zombies are near them or it is night,
## and the trip fits in their bleed-out time.
func _carry_to(s: Survivor, downed: Survivor) -> Shelter:
	var g := s.game
	if g.world.shelter_at(downed.plane_pos()) != null:
		return null
	var danger := g.is_night() or g.cycle.is_dusk()
	var z := _nearest_zombie_to(g, downed.plane_pos())
	if z and z.plane_pos().distance_to(downed.plane_pos()) <= g.balance.f("bots.carry_if_zombie_within", 9.0):
		danger = true
	if not danger:
		return null
	var sh := _nearest_shelter(g, downed.plane_pos())
	if sh == null:
		return null
	var trip := s.plane_pos().distance_to(downed.plane_pos()) / maxf(g.balance.f("survivor.move_speed", 5.0), 0.1)
	var haul := downed.plane_pos().distance_to(sh.rect.get_center())
	if haul > g.balance.f("bots.carry_max_distance", 28.0):
		return null
	var speed := g.balance.f("survivor.move_speed", 5.0) * g.coop.carry_mul()
	var bleed_use := trip + haul / maxf(speed, 0.1) * g.balance.f("coop.bleed_carried_mul", 0.5)
	if downed.stats.bleed_seconds > 0.0 and bleed_use > downed.stats.bleed_left - 3.0:
		return null
	return sh


func _nearest_shelter(g: Game, p: Vector2) -> Shelter:
	var best: Shelter = null
	for sh in g.world.shelters:
		if best == null or sh.rect.get_center().distance_to(p) < best.rect.get_center().distance_to(p):
			best = sh
	return best


# --- bag and box ([Supplies]) ----------------------------------------------------

## Errands at a storage box. Returns true while on one (the goal is set).
## - A bag past "bag.bot_deposit_ratio" full: to the nearest box, empty it
##   down to the kit.
## - Dusk and night: put everything beyond the kit in the box of the night
##   shelter (the team defends with it).
## - By day, once a morning, inside a building: fill the kit from the box.
func _box_errand(s: Survivor, night: bool) -> bool:
	var g := s.game
	var sup := g.supplies
	var kit := sup.kit_of(s)
	var full := s.bag.ratio() >= g.balance.f("bag.bot_deposit_ratio", 0.55)
	var extra := SupplyShare.surplus(s.bag.contents(), kit)
	var here := sup.building_of(s)
	if not night:
		_stocked = _stocked and g.cycle.phase == DayNightCycle.Phase.DAY
	else:
		_stocked = false
	var target: Shelter = null
	var want := ""
	if full and not extra.is_empty():
		target = here if here and here.box_pos != Vector2.INF else _nearest_box(s)
		want = "put"
	elif night and not extra.is_empty() and here and here == _home and here.box_pos != Vector2.INF:
		target = here
		want = "put"
	elif not night and not _stocked and here and here.box_pos != Vector2.INF:
		var plan := SupplyShare.withdraw_plan(s.bag.contents(), g.stash.counts, kit, _team_size(g))
		if plan.is_empty() and extra.is_empty():
			_stocked = true
			return false
		target = here
		want = "stock"
	if target == null:
		return false
	_release_spot()
	_goal = target.box_pos + target.box_pos.direction_to(target.center()) * 0.7
	if s.plane_pos().distance_to(target.box_pos) > g.balance.f("bag.box_range", 2.4) * 0.8:
		return true
	# At the box.
	sup.deposit_all(s, kit)
	if want == "stock":
		var plan := SupplyShare.withdraw_plan(s.bag.contents(), g.stash.counts, kit, _team_size(g))
		for item in plan:
			sup.withdraw(s, str(item), int(plan[item]))
		_stocked = true
	return false


func _nearest_box(s: Survivor) -> Shelter:
	var best: Shelter = null
	for sh in s.game.world.shelters:
		if sh.box_pos == Vector2.INF:
			continue
		if best == null or s.plane_pos().distance_to(sh.box_pos) < s.plane_pos().distance_to(best.box_pos):
			best = sh
	return best


## Opening a locked building's steel shutter ([ShutterGate]):
## - inside a sealed building (boosted over the wall): unlatch the nearest
##   gate from the inside, alone and quietly;
## - join anyone already lifting one from outside within
##   "bots.shutter_help_radius";
## - the team's night shelter is sealed: go lift its gate;
## - by day start on one within "bots.shutter_start_radius" when a teammate
##   is close enough to help. Gives up after waiting alone a while.
func _lift_shutter(s: Survivor) -> bool:
	var g := s.game
	var me := s.plane_pos()
	var target: ShutterGate = null
	var inside := false
	var here := g.world.shelter_at(me)
	if here and g.coop.sealed(here):
		target = g.coop.gate_of(here, me)
		inside = target != null and target.is_inside(me)
	var help_r := g.balance.f("bots.shutter_help_radius", 22.0)
	if target == null:
		for gt in g.coop.gates:
			if gt.locked and gt.holders() > 0 and gt != _shutter and gt.plane_pos().distance_to(me) <= help_r:
				target = gt
	if target == null and _shutter and _shutter.locked:
		target = _shutter
	if target == null:
		var home := g.night_shelter_for(s)
		if home and home != here and g.coop.sealed(home):
			target = g.coop.gate_of(home, me)
	var day := g.cycle.phase == DayNightCycle.Phase.DAY and not g.cycle.is_dusk()
	if target == null and day:
		var start_r := g.balance.f("bots.shutter_start_radius", 12.0)
		for gt in g.coop.gates:
			if not gt.locked or _shutter_skip.has(gt) or gt.plane_pos().distance_to(me) > start_r:
				continue
			for o in g.survivors:
				if o != s and not o.stats.is_downed and o.plane_pos().distance_to(gt.plane_pos()) <= start_r:
					target = gt
					break
			if target:
				break
	if target == null:
		_shutter = null
		return false
	if target != _shutter:
		_shutter = target
		_shutter_alone = 0.0
		if not inside and target.holders() == 0:
			s.say("셔터 같이 들자!", Color("8fb4ff"), 2.0)
		elif inside:
			s.say("안에서 걸쇠 풀게", Color("8fb4ff"), 2.0)
	_release_spot()
	_quiet = inside
	_goal = target.barricade.inner_point() if inside else target.barricade.outer_point()
	_interact = me.distance_to(target.plane_pos()) <= g.balance.f("survivor.interact_range", 1.5) * 1.2
	if not inside and _interact and target.holders() < target.need:
		_shutter_alone += THINK_INTERVAL
		if _shutter_alone > 9.0:
			_shutter_skip[target] = 40.0
			_shutter = null
			_interact = false
			return false
	return true


## True when [param spot] sits in a sealed building [param s] is not inside.
static func _behind_shutter(s: Survivor, spot: LootSpot) -> bool:
	var sh := s.game.world.shelter_at(spot.plane_pos())
	return sh != null and s.game.coop.sealed(sh) and s.game.world.shelter_at(s.plane_pos()) != sh


func _team_size(g: Game) -> int:
	var n := 0
	for o in g.survivors:
		if not o.stats.is_downed:
			n += 1
	return maxi(n, 1)


## What [param o] can use of each item in [param kit] right now.
static func _usable(o: Survivor, kit: Dictionary) -> Dictionary:
	var out := {}
	for item in kit:
		out[item] = o.game.supplies.have(o, str(item))
	return out


## Tosses a teammate within reach what they have nearly run out of (their
## kit's ammo, meds, food...) from this bot's spare, and now and then asks a
## person close by for something this bot badly lacks.
func _share(s: Survivor) -> void:
	var g := s.game
	var sup := g.supplies
	var now := g._run_time
	if now >= _gift_cd:
		var mine := s.bag.contents()
		var my_kit := sup.kit_of(s)
		for o in g.survivors:
			if o == s or o.stats.is_downed or sup.pass_mode(s, o) == "":
				continue
			var gift := SupplyShare.gift_for(mine, my_kit, _usable(o, sup.kit_of(o)), sup.kit_of(o))
			for item in gift:
				if sup.give(s, o, str(item), int(gift[item])) > 0:
					_gift_cd = now + g.balance.f("bag.bot_gift_cooldown", 6.0)
					return
	if now < _ask_cd:
		return
	var need := _usable(s, sup.kit_of(s))
	var my_kit2 := sup.kit_of(s)
	for o in g.survivors:
		if o.is_bot or o == s or o.stats.is_downed or o.plane_pos().distance_to(s.plane_pos()) > g.balance.f("bag.bot_ask_range", 14.0):
			continue
		var ask := SupplyShare.gift_for(o.bag.contents(), sup.kit_of(o), need, my_kit2)
		if ask.is_empty():
			continue
		_ask_cd = now + g.balance.f("bag.bot_ask_cooldown", 45.0)
		var item := str(ask.keys()[0])
		var one := {item: int(ask[item])}
		if sup.offer(s, o, {}, one) == "":
			s.say("%s 좀 나눠 줄래?" % Game.ITEM_NAMES.get(item, item), Color("ffe28a"), 3.0)
		return
