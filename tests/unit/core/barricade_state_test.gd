extends GdUnitTestSuite
## Tests for BarricadeState: planks, damage, breaking.

func test_new_barricade_is_open() -> void:
	var b := BarricadeState.new(60.0, 4)
	assert_bool(b.is_intact()).is_false()
	assert_int(b.planks()).is_equal(0)


func test_planks_add_hp_up_to_max() -> void:
	var b := BarricadeState.new(60.0, 2)
	assert_bool(b.add_plank()).is_true()
	assert_bool(b.add_plank()).is_true()
	assert_bool(b.add_plank()).is_false()
	assert_float(b.hp).is_equal(120.0)


func test_damage_breaks_at_zero() -> void:
	var b := BarricadeState.new(60.0, 4)
	b.add_plank()
	assert_bool(b.damage(30.0)).is_false()
	assert_int(b.planks()).is_equal(1)
	assert_bool(b.damage(40.0)).is_true()
	assert_bool(b.is_intact()).is_false()


func test_repair_tops_up_cracked_plank() -> void:
	var b := BarricadeState.new(60.0, 2)
	b.add_plank()
	b.add_plank()
	b.damage(10.0)
	assert_bool(b.add_plank()).is_true()
	assert_float(b.hp).is_equal(120.0)


func test_stronger_plank_adds_more_hp_but_caps_at_max() -> void:
	var b := BarricadeState.new(60.0, 2)
	b.add_plank(1.5)
	assert_float(b.hp).is_equal(90.0)
	b.add_plank(1.5)
	assert_float(b.hp).is_equal(120.0)


func test_carpenter_reinforces_past_the_cap() -> void:
	var st := BarricadeState.new(60.0, 2)
	st.add_plank()
	st.add_plank()
	assert_bool(st.can_repair()).is_false()
	assert_bool(st.reinforced()).is_false()
	assert_bool(st.can_repair(1)).is_true()
	assert_bool(st.add_plank(1.0, 1)).is_true()
	assert_bool(st.reinforced()).is_true()
	assert_int(st.planks()).is_equal(3)
	assert_bool(st.add_plank(1.0, 1)).is_false()
	assert_bool(st.add_plank()).is_false()
