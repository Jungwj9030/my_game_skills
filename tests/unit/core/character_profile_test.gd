extends GdUnitTestSuite
## Tests for CharacterProfile and CharacterRoster: XP and levels, job perks,
## save round-trips and the slot limit.

const PROG := {
	"levels": [0, 50, 120, 220],
	"per_level": {"max_hp": 2.0, "stamina": 3.0},
	"xp": {"kill": 1, "night": 20, "death": 10},
	"perks": {"nurse": [
		{"level": 2, "text": "약 +1", "start": {"med": 1}},
		{"level": 3, "text": "약 효과", "mul": {"med_heal": 1.5}, "add": {"heal_aura_radius": 1.0}},
	]},
}


func test_levels_from_xp() -> void:
	assert_int(CharacterProfile.level_for(0, PROG["levels"])).is_equal(1)
	assert_int(CharacterProfile.level_for(50, PROG["levels"])).is_equal(2)
	assert_int(CharacterProfile.level_for(999, PROG["levels"])).is_equal(4)
	var c := CharacterProfile.create("c1", "김하나", "nurse")
	assert_int(c.add_xp(130, PROG)).is_equal(2)
	assert_int(c.level(PROG)).is_equal(3)
	assert_float(c.level_progress(PROG)).is_equal_approx(0.1, 0.001)


func test_perks_apply_to_job_data() -> void:
	var c := CharacterProfile.create("c1", "김하나", "nurse")
	c.xp = 120
	var d := c.profession_data({"nurse": {"med_heal": 1.6, "heal_aura_radius": 4.0}}, PROG)
	assert_float(float(d["med_heal"])).is_equal_approx(2.4, 0.001)
	assert_float(float(d["heal_aura_radius"])).is_equal_approx(5.0, 0.001)
	assert_float(float(d["bonus_max_hp"])).is_equal_approx(4.0, 0.001)
	assert_float(float(d["bonus_stamina"])).is_equal_approx(6.0, 0.001)
	assert_dict(c.start_items(PROG)).is_equal({"med": 1})


func test_level_one_has_no_perks() -> void:
	var c := CharacterProfile.create("c1", "김하나", "nurse")
	var d := c.profession_data({"nurse": {"med_heal": 1.6}}, PROG)
	assert_float(float(d["med_heal"])).is_equal_approx(1.6, 0.001)
	assert_float(float(d["bonus_max_hp"])).is_equal(0.0)
	assert_dict(c.start_items(PROG)).is_empty()


func test_run_xp_counts_death_too() -> void:
	assert_int(CharacterProfile.run_xp({"kill": 12, "night": 2, "death": 1, "unknown": 5}, PROG)).is_equal(62)


func test_roster_round_trip_and_slots() -> void:
	var r := CharacterRoster.new()
	r.max_slots = 2
	var a := r.add("김하나", "nurse")
	a.xp = 77
	r.add("박둘", "carpenter")
	assert_object(r.add("이셋", "courier")).is_null()
	var back := CharacterRoster.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	assert_int(back.characters.size()).is_equal(2)
	assert_int(back.find(a.id).xp).is_equal(77)
	assert_str(back.last_id).is_equal(r.last_id)
	back.max_slots = 3
	var c := back.add("이셋", "courier")
	assert_str(c.id).is_not_equal(a.id)
	assert_bool(back.remove(a.id)).is_true()
	assert_object(back.find(a.id)).is_null()


func test_balance_file_progression_is_well_formed() -> void:
	var prog := Balance.load_file().dict("progression")
	var levels: Array = prog.get("levels", [])
	assert_int(levels.size()).is_greater_equal(5)
	for k in range(1, levels.size()):
		assert_int(int(levels[k])).is_greater(int(levels[k - 1]))
	for id in Profession.IDS:
		assert_bool(prog.get("perks", {}).has(id)).is_true()


func test_roster_keeps_tutorial_progress() -> void:
	var r := CharacterRoster.new()
	r.tutorial_done = true
	r.tips_seen.append("first_night")
	var back := CharacterRoster.from_dict(r.to_dict())
	assert_bool(back.tutorial_done).is_true()
	assert_array(back.tips_seen).contains_exactly(["first_night"])
	assert_bool(CharacterRoster.from_dict({}).tutorial_done).is_false()


func test_gender_saves_and_old_saves_load_as_male() -> void:
	var r := CharacterRoster.new()
	var c := r.add("이수진", "nurse", CharacterProfile.FEMALE)
	assert_bool(c.is_female()).is_true()
	var back := CharacterRoster.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	assert_str(back.characters[0].gender).is_equal(CharacterProfile.FEMALE)
	var old := CharacterProfile.from_dict({"id": "c1", "name": "김하나", "profession": "nurse"})
	assert_str(old.gender).is_equal(CharacterProfile.MALE)
	assert_bool(old.is_female()).is_false()


func test_gender_cleaning_and_toggle() -> void:
	assert_str(CharacterProfile.clean_gender("female")).is_equal(CharacterProfile.FEMALE)
	assert_str(CharacterProfile.clean_gender("???")).is_equal(CharacterProfile.MALE)
	assert_str(CharacterProfile.clean_gender(null)).is_equal(CharacterProfile.MALE)
	assert_str(CharacterProfile.other_gender(CharacterProfile.MALE)).is_equal(CharacterProfile.FEMALE)
	assert_str(CharacterProfile.other_gender(CharacterProfile.FEMALE)).is_equal(CharacterProfile.MALE)
	# Gender is looks only: the same job's numbers either way.
	var m := CharacterProfile.create("a", "가", "nurse", CharacterProfile.MALE)
	var f := CharacterProfile.create("b", "나", "nurse", CharacterProfile.FEMALE)
	var defs := {"nurse": {"med_heal": 1.6}}
	assert_dict(f.profession_data(defs, PROG)).is_equal(m.profession_data(defs, PROG))
