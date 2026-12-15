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
## 4. Follow a ping (Q) for "bots.ping_follow_seconds".
## 5. Day: claim a loot spot (outside or inside a building) and search it.
##    Dusk/night: go to the night shelter ([method Game.night_shelter_for]),
##    board up its most damaged opening, then guard an opening.
## The team's crafter (the bot that crafts fastest, usually the 목수) also
## makes things at the workbench late in the day and at night
## (see [method pick_recipe]); the 간호사 uses a med when a nearby teammate is hurt.
## The boss 거인 changes everything near it ([method _boss_tactics]): roll out
## of a slam circle or charge lane, kite it when it hunts you, otherwise get
## behind it and hit its weak back. Bots run (Shift) on long trips.
## Thresholds come from game_balance.json "bots".

const THINK_INTERVAL := 0.25

var _think := 0.0
var _goal := Vector2.ZERO
var _interact := false
var _fight: Zombie = null
var _spot: LootSpot = null
var _guard: Barricade = null
var _home: Shelter = null
var _rng: RandomNumberGenerator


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
	s.move_dir = Vector2.ZERO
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
		elif _may_leave_to_fight(g, s):
			s.set_weapon("melee")
			s.move_dir = to.normalized()
		return
	if _interact:
		return
	if s.plane_pos().distance_to(_goal) > 0.3:
		var wp := g.world.detour(s.plane_pos(), g.world.next_waypoint(s.plane_pos(), _goal))
		s.move_dir = s.plane_pos().direction_to(wp)
		s.aim_dir = s.move_dir
		var far := s.plane_pos().distance_to(_goal) > g.balance.f("bots.sprint_beyond", 10.0)
		s.want_sprint = far and s.stamina.ratio() > g.balance.f("bots.sprint_min_stamina", 0.5)


func _decide(s: Survivor) -> void:
	var g := s.game
	_interact = false
	_fight = null
	# 1. Revive.
	var downed := _nearest_downed(s)
	if downed:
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
	# 3. Fight.
	var z := _nearest_zombie(s)
	if z:
		var d := s.plane_pos().distance_to(z.plane_pos())
		var engage := s.weapon_stat("range", "gun", 15.0) * 0.6 if _may_shoot(s) else 4.5
		if z.type == "stinker" and s.has_ammo("gun"):
			engage = s.weapon_stat("range", "gun", 15.0) * 0.8
		if d <= engage:
			_fight = z
			return
	# 3b. Infected with no antidote: go to the nurse (by day).
	if s.stats.infected and g.stash.count("antidote") == 0 and not g.cycle.is_dusk() \
			and g.cycle.phase == DayNightCycle.Phase.DAY:
		var nurse := _nurse(s)
		if nurse and g.stash.count("med") > 0:
			_goal = nurse.plane_pos()
			return
	# 4. Ping.
	if g.ping_time_left > 0.0:
		_goal = g.ping_pos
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
		if o != s and o.stats.is_downed:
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
