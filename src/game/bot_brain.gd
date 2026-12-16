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
##    board up its most damaged opening, then guard an opening.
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
## or climb when a person asks (Y by a wall); it lifts a heavy shutter with
## whoever is holding one, and starts one itself by day when a teammate is
## close enough to help. Calls only reach a bot within shouting range or
## over the caller's radio ([member Game.ping_heard]).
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
var _shutter: ShutterStore = null
var _shutter_alone := 0.0
var _shutter_skip: Dictionary = {}
## Seconds spent crouched boosting with nobody climbing.
var _boost_wait := 0.0


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng


## Called by [Survivor] every physics frame.
func update(s: Survivor, delta: float) -> void:
	_think -= delta
	if _think <= 0.0:
		_think = THINK_INTERVAL
		_decide(s)
	var g := s.game
	s.want_interact = _interact
	s.want_attack = false
	s.want_sprint = false
	s.want_walk = false
	s.move_dir = Vector2.ZERO
	if s.boosting:
		return
	if s.carrying:
		_fight = null
	if _boss_tactics(s):
		return
	if _fight and is_instance_valid(_fight):
		var to := _fight.plane_pos() - s.plane_pos()
		var err := deg_to_rad(g.balance.f("bots.aim_error_degrees", 10.0) * s.profession.mul("aim_error"))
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
	if s.stats.hunger < g.balance.f("bots.eat_below_hunger", 35.0):
		s.eat()
	if s.stats.infected:
		s.use_antidote()
	if s.stats.hp < g.balance.f("bots.heal_below_hp", 40.0) or (s.stats.infected and s.cures_with_med()):
		s.use_med()
	else:
		for o in s.aura_targets():
			if o.stats.hp < g.balance.f("bots.heal_below_hp", 40.0) or o.stats.infected:
				s.use_med()
				break
	# 2b. 치료해줘: bring the caller a med.
	if g.heal_healer == s and g.heal_time_left > 0.0 and g.heal_by and is_instance_valid(g.heal_by):
		var pt := g.heal_by
		if g.stash.count("med") <= 0:
			s.say(str(g.balance.get_value("calls.no_med_reply", "약이 없어!")), Color("ff9a8a"), 2.0)
			g.heal_healer = null
		elif s.plane_pos().distance_to(pt.plane_pos()) <= g.balance.f("survivor.interact_range", 1.5) + 0.3:
			s.treat(pt)
		else:
			_goal = pt.plane_pos()
			var near := _nearest_zombie(s)
			if near == null or near.plane_pos().distance_to(s.plane_pos()) > 2.2:
				return
	# 2c. A teammate held by a zombie: run in and hit it off them.
	var held := _nearest_grabbed(s)
	if held:
		_fight = held.grabbed_by
		_rescue = true
		return
	# 3. Fight.
	var order := _order(g, s)
	var z := _nearest_zombie(s)
	if z:
		var d := s.plane_pos().distance_to(z.plane_pos())
		var engage := s.weapon_stat("range", "gun", 15.0) * 0.6 if _may_shoot(s) else 4.5
		if z.type == "stinker" and s.has_ammo("gun"):
			engage = s.weapon_stat("range", "gun", 15.0) * 0.8
		var leashed := order != "" and not TeamCall.may_engage(order, _anchor(g), z.plane_pos(), g.balance.f("bots.call_leash", 7.0))
		if d <= engage and (not leashed or d <= 2.2):
			_fight = z
			return
	# 3b. Infected with no antidote: go to the nurse (by day).
	if s.stats.infected and g.stash.count("antidote") == 0 and not g.cycle.is_dusk() \
			and g.cycle.phase == DayNightCycle.Phase.DAY:
		var nurse := _nurse(s)
		if nurse and g.stash.count("med") > 0:
			_goal = nurse.plane_pos()
			return
	# 4. Team call.
	if order != "":
		_follow_order(s, order)
		return
	# 4b. A heavy shutter: help whoever is lifting one, or start one by day.
	if _lift_shutter(s):
		return
	# 5. Day loot or night defence.
	var night := g.cycle.phase == DayNightCycle.Phase.NIGHT or g.cycle.is_dusk()
	var crafting_time := night or g.cycle.phase_progress() >= g.balance.f("bots.craft_after_day_progress", 0.6)
	_home = g.night_shelter_for(s)
	if crafting_time and _is_crafter(s) and _home.is_safehouse and not _board_needed(g, _home):
		var rid := pick_recipe(s)
		if rid != "":
			_release_spot()
			s.craft_choice = rid
			_goal = g.world.workbench_pos + Vector2(0, 0.9)
			_interact = s.plane_pos().distance_to(g.world.workbench_pos) <= g.balance.f("survivor.interact_range", 1.5)
			return
	if not night:
		var body := _near_body(s)
		if body:
			_release_spot()
			_goal = body.plane_pos()
			_interact = s.plane_pos().distance_to(body.plane_pos()) <= g.balance.f("survivor.interact_range", 48.0) * 0.8
			return
		if _spot == null or not _spot.has_loot():
			_release_spot()
			_spot = _claim_spot(s)
		if _spot:
			_goal = _spot.plane_pos()
			_interact = s.plane_pos().distance_to(_spot.plane_pos()) <= g.balance.f("survivor.interact_range", 48.0) * 0.8
			return
		_goal = g.world.safehouse_rect.get_center()
		return
	_release_spot()
	var worst: Barricade = null
	if g.stash.count("planks") > 0:
		for b in _home.barricades:
			if b.state.can_repair() and (worst == null or b.state.hp < worst.state.hp):
				worst = b
	if worst:
		_goal = worst.inner_point()
		_interact = worst.rect.grow(g.balance.f("survivor.interact_range", 48.0) * 0.8).has_point(s.plane_pos())
		return
	if _guard == null or not _home.owns(_guard):
		_guard = _home.barricades[s.index % _home.barricades.size()]
	_goal = _guard.inner_point() - _guard.normal * 0.9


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


func _board_needed(g: Game, home: Shelter) -> bool:
	if g.stash.count("planks") <= 0:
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
	if g.stash.count("planks") < 4:
		wants.append("plate")
	if g.stash.count("adrenaline") == 0 and g.stash.count("med") >= 4:
		wants.append("adrenaline")
	wants.append("wire")
	wants.append_array(["pipe", "nail_bat", "spear"])
	var crossbows := 0
	for o in g.survivors:
		if o.loadout.gun == "crossbow":
			crossbows += 1
	if crossbows > 0 and g.stash.count("bolts") < 6 * crossbows:
		wants.append("bolts")
	if g.stash.count("med") < 3:
		wants.append("bandage")
	if g.stash.count("ammo") < 20:
		wants.append("shells")
	for id in wants:
		if g.craft_blocker(s, id) == "":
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
	return g.stash.count("ammo") > g.balance.i("bots.day_ammo_reserve", 10)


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


func _nearest_zombie(s: Survivor) -> Zombie:
	var best: Zombie = null
	var best_d := INF
	for z in s.game.zombies:
		var d := s.plane_pos().distance_squared_to(z.plane_pos())
		if d < best_d:
			best_d = d
			best = z
	return best


func _claim_spot(s: Survivor) -> LootSpot:
	var best: LootSpot = null
	var best_d := INF
	for spot in s.game.all_loot_spots():
		if not spot.has_loot() or (spot.claimed_by != null and spot.claimed_by != s):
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


## Lifting a heavy shutter: join anyone already holding one within
## "bots.shutter_help_radius"; by day start one within
## "bots.shutter_start_radius" when a teammate is close enough to help.
## Gives up after waiting alone a while.
func _lift_shutter(s: Survivor) -> bool:
	var g := s.game
	var target: ShutterStore = null
	var help_r := g.balance.f("bots.shutter_help_radius", 22.0)
	for sh in g.coop.shutters:
		if sh.locked and sh.holders() > 0 and sh != _shutter and sh.plane_pos().distance_to(s.plane_pos()) <= help_r:
			target = sh
	if target == null and _shutter and _shutter.locked:
		target = _shutter
	var day := g.cycle.phase == DayNightCycle.Phase.DAY and not g.cycle.is_dusk()
	if target == null and day:
		var start_r := g.balance.f("bots.shutter_start_radius", 12.0)
		for sh in g.coop.shutters:
			if not sh.locked or _shutter_skip.has(sh) or sh.plane_pos().distance_to(s.plane_pos()) > start_r:
				continue
			for o in g.survivors:
				if o != s and not o.stats.is_downed and o.plane_pos().distance_to(sh.plane_pos()) <= start_r:
					target = sh
					break
			if target:
				break
	if target == null:
		_shutter = null
		return false
	if target != _shutter:
		_shutter = target
		_shutter_alone = 0.0
		if target.holders() == 0:
			s.say("셔터 같이 들자!", Color("8fb4ff"), 2.0)
	_release_spot()
	_goal = target.plane_pos() + (s.plane_pos() - target.plane_pos()).normalized() * 0.6
	_interact = s.plane_pos().distance_to(target.plane_pos()) <= g.balance.f("survivor.interact_range", 1.5) * 0.9
	if _interact and target.holders() < target.need:
		_shutter_alone += THINK_INTERVAL
		if _shutter_alone > 9.0:
			_shutter_skip[target] = 40.0
			_shutter = null
			_interact = false
			return false
	return true
