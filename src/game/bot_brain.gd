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
		var to := _fight.global_position - s.global_position
		var err := deg_to_rad(g.balance.f("bots.aim_error_degrees", 10.0))
		s.aim_dir = to.normalized().rotated(_rng.randf_range(-err, err))
		var bat_reach := g.balance.f("weapons.bat.range", 50.0) + _fight.radius
		if to.length() <= bat_reach:
			s.set_weapon("bat")
			s.want_attack = true
		elif _may_shoot(g) and to.length() <= g.balance.f("weapons.pistol.range", 500.0) * 0.7:
			s.set_weapon("pistol")
			s.want_attack = true
		elif not g.world.is_inside(s.global_position) or g.world.is_inside(_fight.global_position):
			s.set_weapon("bat")
			s.move_dir = to.normalized()
		return
	if _interact:
		return
	if s.global_position.distance_to(_goal) > 10.0:
		var wp := g.world.next_waypoint(s.global_position, _goal)
		s.move_dir = s.global_position.direction_to(wp)
		s.aim_dir = s.move_dir


func _decide(s: Survivor) -> void:
	var g := s.game
	_interact = false
	_fight = null
	# 1. Revive.
	var downed := _nearest_downed(s)
	if downed:
		_goal = downed.global_position
		_interact = s.global_position.distance_to(downed.global_position) <= g.balance.f("survivor.interact_range", 48.0)
		return
	# 2. Self-care.
	if s.stats.hunger < g.balance.f("bots.eat_below_hunger", 35.0):
		s.eat()
	if s.stats.hp < g.balance.f("bots.heal_below_hp", 40.0):
		s.use_med()
	# 3. Fight.
	var z := _nearest_zombie(s)
	if z:
		var d := s.global_position.distance_to(z.global_position)
		var engage := g.balance.f("weapons.pistol.range", 500.0) * 0.6 if _may_shoot(g) else 140.0
		if d <= engage:
			_fight = z
			return
	# 4. Ping.
	if g.ping_time_left > 0.0:
		_goal = g.ping_pos
		return
	# 5. Day loot or night defence.
	var night := g.cycle.phase == DayNightCycle.Phase.NIGHT or g.cycle.is_dusk()
	if not night:
		if _spot == null or not _spot.has_loot():
			_release_spot()
			_spot = _claim_spot(s)
		if _spot:
			_goal = _spot.global_position
			_interact = s.global_position.distance_to(_spot.global_position) <= g.balance.f("survivor.interact_range", 48.0) * 0.8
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
		_interact = worst.rect.grow(g.balance.f("survivor.interact_range", 48.0) * 0.8).has_point(s.global_position)
		return
	if _guard == null:
		_guard = g.world.barricades[s.index % g.world.barricades.size()]
	_goal = _guard.inner_point() - _guard.normal * 30.0


## Bots save ammo for the night: in daylight they shoot only above the reserve.
func _may_shoot(g: Game) -> bool:
	var ammo := g.stash.count("ammo")
	if g.cycle.phase == DayNightCycle.Phase.NIGHT:
		return ammo > 0
	return ammo > g.balance.i("bots.day_ammo_reserve", 10)


func _nearest_downed(s: Survivor) -> Survivor:
	var best: Survivor = null
	var best_d := 900.0
	for o in s.game.survivors:
		if o != s and o.stats.is_downed:
			var d := s.global_position.distance_to(o.global_position)
			if d < best_d:
				best_d = d
				best = o
	return best


func _nearest_zombie(s: Survivor) -> Zombie:
	var best: Zombie = null
	var best_d := INF
	for z in s.game.zombies:
		var d := s.global_position.distance_squared_to(z.global_position)
		if d < best_d:
			best_d = d
			best = z
	return best


func _claim_spot(s: Survivor) -> LootSpot:
	var best: LootSpot = null
	var best_d := INF
	for spot in s.game.world.loot_spots:
		if not spot.has_loot() or (spot.claimed_by != null and spot.claimed_by != s):
			continue
		var d := s.global_position.distance_to(spot.global_position)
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
