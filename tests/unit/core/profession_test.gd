extends GdUnitTestSuite
## Tests for Profession: multipliers, bonuses and team assignment.

const DEFS := {
	"nurse": {"name": "간호사", "revive_speed": 2.0, "med_heal": 1.6},
	"carpenter": {"name": "목수", "repair_speed": 1.8},
	"reservist": {"name": "예비군", "start_ammo": 8},
}


func test_listed_multiplier_is_read() -> void:
	var p := Profession.from_defs(DEFS, "nurse")
	assert_float(p.mul("med_heal")).is_equal(1.6)
	assert_str(p.display_name()).is_equal("간호사")


func test_unlisted_keys_have_no_effect() -> void:
	var p := Profession.from_defs(DEFS, "nurse")
	assert_float(p.mul("move_speed")).is_equal(1.0)
	assert_float(p.bonus("start_ammo")).is_equal(0.0)


func test_bonus_is_read() -> void:
	assert_float(Profession.from_defs(DEFS, "reservist").bonus("start_ammo")).is_equal(8.0)


func test_speed_multiplier_shortens_task() -> void:
	var p := Profession.from_defs(DEFS, "nurse")
	assert_float(p.task_seconds(3.0, "revive_speed")).is_equal(1.5)
	assert_float(p.task_seconds(3.0, "repair_speed")).is_equal(3.0)


func test_assign_puts_choice_first_and_covers_all() -> void:
	var a := Profession.assign("carpenter")
	assert_str(a[0]).is_equal("carpenter")
	assert_int(a.size()).is_equal(4)
	for id in Profession.IDS:
		assert_bool(a.has(id)).is_true()


func test_assign_unknown_choice_uses_default_order() -> void:
	assert_array(Profession.assign("wizard")).is_equal(["nurse", "courier", "carpenter", "reservist"])


func test_assign_mix_same_and_random() -> void:
	assert_array(Profession.assign_mix("reservist", 3, "same")).is_equal(["reservist", "reservist", "reservist"])
	assert_array(Profession.assign_mix("nurse", 4, "balanced")).is_equal(Profession.assign("nurse", 4))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var r := Profession.assign_mix("carpenter", 4, "random", rng)
	assert_int(r.size()).is_equal(4)
	assert_str(r[0]).is_equal("carpenter")
	for id in r:
		assert_bool(Profession.IDS.has(id)).is_true()
