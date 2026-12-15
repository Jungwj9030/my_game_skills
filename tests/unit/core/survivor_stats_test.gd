extends GdUnitTestSuite
## Tests for SurvivorStats: damage, downed, revive, hunger.

func _stats() -> SurvivorStats:
	return SurvivorStats.new(100.0, 100.0, 1.0, 2.0, 3.0, 0.4)


func test_damage_to_zero_downs_survivor() -> void:
	var s := _stats()
	assert_bool(s.take_damage(60.0)).is_false()
	assert_bool(s.take_damage(60.0)).is_true()
	assert_bool(s.is_downed).is_true()
	assert_float(s.hp).is_equal(0.0)


func test_downed_survivor_ignores_damage_and_heal() -> void:
	var s := _stats()
	s.take_damage(100.0)
	assert_bool(s.take_damage(10.0)).is_false()
	s.heal(50.0)
	assert_float(s.hp).is_equal(0.0)


func test_revive_needs_full_duration_and_restores_ratio_hp() -> void:
	var s := _stats()
	s.take_damage(100.0)
	assert_bool(s.add_revive(2.9)).is_false()
	assert_bool(s.add_revive(0.2)).is_true()
	assert_bool(s.is_downed).is_false()
	assert_float(s.hp).is_equal_approx(40.0, 0.001)


func test_reset_revive_clears_progress() -> void:
	var s := _stats()
	s.take_damage(100.0)
	s.add_revive(2.0)
	s.reset_revive()
	assert_bool(s.add_revive(2.0)).is_false()


func test_hunger_drains_then_starving_costs_hp() -> void:
	var s := _stats()
	s.tick(40.0)
	assert_float(s.hunger).is_equal_approx(60.0, 0.001)
	assert_float(s.hp).is_equal(100.0)
	s.hunger = 0.0
	s.tick(1.0)
	assert_float(s.hp).is_equal_approx(98.0, 0.001)


func test_eat_and_heal_cap_at_max() -> void:
	var s := _stats()
	s.take_damage(10.0)
	s.heal(50.0)
	s.eat(50.0)
	assert_float(s.hp).is_equal(100.0)
	assert_float(s.hunger).is_equal(100.0)


# --- Infection (감염) -------------------------------------------------------

func _infectable() -> SurvivorStats:
	return _stats().with_infection({"below_hp_ratio": 0.5, "chance": 1.0, "hp_per_second": 1.0,
		"speed_min": 0.6, "ramp_seconds": 10.0})


func test_hit_above_half_hp_does_not_infect() -> void:
	var s := _infectable()
	assert_bool(s.zombie_hit(10.0, 0.0)).is_false()
	assert_bool(s.infected).is_false()
	assert_float(s.hp).is_equal(90.0)


func test_hit_below_half_hp_infects() -> void:
	var s := _infectable()
	s.take_damage(55.0)
	assert_bool(s.zombie_hit(5.0, 0.0)).is_true()
	assert_bool(s.infected).is_true()


func test_hit_that_drops_below_half_does_not_infect_yet() -> void:
	# The threshold is checked before the hit: 60 → 40 is not "under half".
	var s := _infectable()
	s.take_damage(40.0)
	assert_bool(s.zombie_hit(20.0, 0.0)).is_false()


func test_infection_chance_and_armor_multiplier_use_the_roll() -> void:
	var s := _stats().with_infection({"chance": 0.6})
	s.take_damage(60.0)
	assert_bool(s.zombie_hit(1.0, 0.7)).is_false()
	assert_bool(s.zombie_hit(1.0, 0.5, 0.5)).is_false()
	assert_bool(s.zombie_hit(1.0, 0.29, 0.5)).is_true()


func test_infection_drains_hp_and_slows_over_time() -> void:
	var s := _infectable()
	s.hunger_per_second = 0.0
	s.take_damage(60.0)
	s.zombie_hit(0.0001, 0.0)
	assert_float(s.speed_multiplier()).is_equal_approx(1.0, 0.001)
	s.tick(5.0)
	assert_float(s.hp).is_equal_approx(35.0, 0.01)
	assert_float(s.speed_multiplier()).is_equal_approx(0.8, 0.001)
	s.tick(20.0)
	assert_float(s.speed_multiplier()).is_equal_approx(0.6, 0.001)


func test_cure_stops_infection() -> void:
	var s := _infectable()
	s.hunger_per_second = 0.0
	s.take_damage(60.0)
	s.zombie_hit(1.0, 0.0)
	assert_bool(s.cure()).is_true()
	assert_bool(s.cure()).is_false()
	var hp := s.hp
	s.tick(5.0)
	assert_float(s.hp).is_equal(hp)
	assert_float(s.speed_multiplier()).is_equal(1.0)


func test_downed_survivor_is_not_drained_by_infection() -> void:
	var s := _infectable()
	s.take_damage(60.0)
	s.zombie_hit(1.0, 0.0)
	s.take_damage(100.0)
	s.tick(5.0)
	assert_bool(s.is_downed).is_true()
	assert_float(s.infected_time).is_equal(0.0)
