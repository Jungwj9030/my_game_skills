class_name BotBrain
extends RefCounted
## Bot teammate AI. Fills empty seats until real players join over the network.
##
## Priorities, highest first, re-checked every [constant THINK_INTERVAL]:
## 1. Revive a downed teammate.
## 2. Eat / use med below the thresholds in "bots".
## 3. Fight a zombie that is close (bat when adjacent, pistol otherwise;
##    by day only above "bots.day_ammo_reserve" ammo).
## 4. Follow a ping (Q) for "bots.ping_follow_seconds".
## 5. Day: claim a loot spot and search it. Dusk/night: go inside, board up
##    the most damaged opening, then guard an opening.
## The team's crafter (the bot that crafts fastest, usually the 목수) also
## makes things at the workbench late in the day and at night
## (see [method pick_recipe]); the 간호사 uses a med when a nearby teammate is hurt.
## Thresholds come from game_balance.json "bots".

const THINK_INTERVAL := 0.25

var _think := 0.0
var _goal := Vector2.ZERO
var _interact := false
var _fight: Zombie = null
var _spot: LootSpot = null
var _guard: Barricade = null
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
	s.move_dir = Vector2.ZERO
	if _fight and is_instance_valid(_fight):
		var to := _fight.plane_pos() - s.plane_pos()
		var err := deg_to_rad(g.balance.f("bots.aim_error_degrees", 10.0) * s.profession.mul("aim_error"))
		s.aim_dir = to.normalized().rotated(_rng.randf_range(-err, err))
		var reach := s.weapon_stat("range", "melee", 1.6) + _fight.radius
		if to.length() <= reach:
			s.set_weapon("melee")
			s.want_attack = true
		elif _may_shoot(g) and to.length() <= s.weapon_stat("range", "gun", 15.0) * 0.7:
			s.set_weapon("gun")
			s.want_attack = true
		elif not g.world.is_inside(s.plane_pos()) or g.world.is_inside(_fight.plane_pos()):
			s.set_weapon("melee")
			s.move_dir = to.normalized()
		return
	if _interact:
		return
	if s.plane_pos().distance_to(_goal) > 0.3:
		var wp := g.world.next_waypoint(s.plane_pos(), _goal)
		s.move_dir = s.plane_pos().direction_to(wp)
		s.aim_dir = s.move_dir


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
	if s.stats.hp < g.balance.f("bots.heal_below_hp", 40.0):
		s.use_med()
	else:
		for o in s.aura_targets():
			if o.stats.hp < g.balance.f("bots.heal_below_hp", 40.0):
				s.use_med()
				break
	# 3. Fight.
	var z := _nearest_zombie(s)
	if z:
		var d := s.plane_pos().distance_to(z.plane_pos())
		var engage := s.weapon_stat("range", "gun", 15.0) * 0.6 if _may_shoot(g) else 4.5
		if d <= engage:
			_fight = z
			return
	# 4. Ping.
	if g.ping_time_left > 0.0:
		_goal = g.ping_pos
		return
	# 5. Day loot or night defence.
	var night := g.cycle.phase == DayNightCycle.Phase.NIGHT or g.cycle.is_dusk()
	var crafting_time := night or g.cycle.phase_progress() >= g.balance.f("bots.craft_after_day_progress", 0.6)
	if crafting_time and _is_crafter(s) and not _board_needed(g):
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
		for b in g.world.barricades:
			if b.state.can_repair() and (worst == null or b.state.hp < worst.state.hp):
				worst = b
	if worst:
		_goal = worst.inner_point()
		_interact = worst.rect.grow(g.balance.f("survivor.interact_range", 48.0) * 0.8).has_point(s.plane_pos())
		return
	if _guard == null:
		_guard = g.world.barricades[s.index % g.world.barricades.size()]
	_goal = _guard.inner_point() - _guard.normal * 0.9


## True when planks are in the stash and some opening could take one.
func _board_needed(g: Game) -> bool:
	if g.stash.count("planks") <= 0:
		return false
	for b in g.world.barricades:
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


## Recipe the crafter bot should make now, or "" for none. Priority: a trap
## while an opening has room, planks when low, a pipe someone can use,
## bandages when meds are low, ammo when low.
func pick_recipe(s: Survivor) -> String:
	var g := s.game
	var wants: Array[String] = ["trap"]
	if g.stash.count("planks") < 4:
		wants.append("plate")
	wants.append("pipe")
	if g.stash.count("med") < 3:
		wants.append("bandage")
	if g.stash.count("ammo") < 20:
		wants.append("shells")
	for id in wants:
		if g.craft_blocker(s, id) == "":
			return id
	return ""


## Bots save ammo for the night: in daylight they shoot only above the reserve.
func _may_shoot(g: Game) -> bool:
	var ammo := g.stash.count("ammo")
	if g.cycle.phase == DayNightCycle.Phase.NIGHT:
		return ammo > 0
	return ammo > g.balance.i("bots.day_ammo_reserve", 10)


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
