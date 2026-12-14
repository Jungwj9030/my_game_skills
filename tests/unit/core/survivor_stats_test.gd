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
