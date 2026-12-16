extends GdUnitTestSuite
## Tests for Stamina: running drains it, rolls cost a chunk, it refills after
## a pause, and running dry leaves the survivor winded for a while.


func _st() -> Stamina:
	return Stamina.from_defs({"stamina_max": 100.0, "sprint_drain_per_second": 20.0,
		"stamina_regen_per_second": 10.0, "stamina_regen_delay": 1.0, "roll_cost": 30.0, "winded_until": 0.5})


func test_sprint_drains_and_roll_costs() -> void:
	var s := _st()
	assert_bool(s.sprint(1.0)).is_true()
	assert_float(s.value).is_equal_approx(80.0, 0.001)
	assert_bool(s.roll()).is_true()
	assert_float(s.value).is_equal_approx(50.0, 0.001)


func test_refills_only_after_delay() -> void:
	var s := _st()
	s.roll()
	s.tick(0.5)
	assert_float(s.value).is_equal_approx(70.0, 0.001)
	s.tick(0.6)
	s.tick(1.0)
	assert_float(s.value).is_greater(70.0)
	s.tick(100.0)
	assert_float(s.value).is_equal(100.0)


func test_running_dry_winds_until_threshold() -> void:
	var s := _st()
	s.sprint(10.0)
	assert_float(s.value).is_equal(0.0)
	assert_bool(s.winded).is_true()
	assert_bool(s.can_sprint()).is_false()
	assert_bool(s.roll()).is_false()
	s.tick(1.0)
	s.tick(3.0)
	assert_bool(s.winded).is_true()
	s.tick(1.0)
	assert_bool(s.winded).is_false()
	assert_bool(s.can_sprint()).is_true()


func test_bonus_and_multipliers() -> void:
	var s := Stamina.from_defs({"stamina_max": 100.0, "roll_cost": 30.0}, 20.0, 1.0, 0.5)
	assert_float(s.max_value).is_equal(120.0)
	assert_float(s.roll_cost).is_equal(15.0)


func test_attack_spends_cost_and_holds_refill() -> void:
	var s := _st()
	assert_bool(s.attack(10.0)).is_true()
	assert_float(s.value).is_equal_approx(90.0, 0.001)
	s.tick(0.5)
	assert_float(s.value).is_equal_approx(90.0, 0.001)


func test_free_attack_is_always_fresh() -> void:
	var s := _st()
	s.sprint(10.0)
	assert_bool(s.attack(0.0)).is_true()


func test_tired_attack_spends_nothing_and_does_not_block_refill() -> void:
	var s := _st()
	s.value = 5.0
	assert_bool(s.attack(10.0)).is_false()
	assert_float(s.value).is_equal_approx(5.0, 0.001)
	s.tick(1.1)
	s.tick(1.0)
	assert_float(s.value).is_greater(5.0)


func test_last_swing_winds_and_winded_swings_are_tired() -> void:
	var s := _st()
	s.value = 10.0
	assert_bool(s.attack(10.0)).is_true()
	assert_bool(s.winded).is_true()
	s.value = 40.0
	assert_bool(s.attack(10.0)).is_false()


func test_tired_multipliers_from_defs() -> void:
	var s := Stamina.from_defs({"tired_damage_mul": 0.6, "tired_cooldown_mul": 1.8})
	assert_float(s.tired_damage_mul).is_equal_approx(0.6, 0.001)
	assert_float(s.tired_cooldown_mul).is_equal_approx(1.8, 0.001)
