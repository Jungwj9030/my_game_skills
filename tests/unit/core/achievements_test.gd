extends GdUnitTestSuite
## Tests for records and achievements: run counters add up (best_* keep the
## max), achievements unlock once, and the codex survives a save round trip.

const DEFS := [
	{"id": "first", "name": "첫 피", "stat": "kills", "goal": 1},
	{"id": "hundred", "name": "백", "stat": "kills", "goal": 100},
	{"id": "ghost", "name": "그림자", "stat": "ghost_nights", "goal": 1},
	{"id": "busan", "name": "부산", "stat": "best_region", "goal": 3},
]
const PROG := {"levels": [0, 100, 300]}


func test_records_add_and_best_keeps_max() -> void:
	var c := CharacterProfile.create("c1", "가", "nurse")
	c.add_records({"kills": 10, "best_run_nights": 4})
	c.add_records({"kills": 5, "best_run_nights": 2})
	assert_int(int(c.records["kills"])).is_equal(15)
	assert_int(int(c.records["best_run_nights"])).is_equal(4)


func test_check_returns_only_new_reached() -> void:
	var got := Achievements.check(DEFS, {"kills": 120, "ghost_nights": 0}, ["first"])
	assert_array(got).contains_exactly(["hundred"])


func test_progress_is_clamped_ratio() -> void:
	assert_float(Achievements.progress(DEFS[1], {"kills": 25})).is_equal_approx(0.25, 0.001)
	assert_float(Achievements.progress(DEFS[1], {"kills": 900})).is_equal(1.0)
	assert_float(Achievements.progress(DEFS[2], {})).is_equal(0.0)


func test_profile_earns_once_using_totals() -> void:
	var c := CharacterProfile.create("c1", "가", "nurse")
	c.best_region = 3
	c.add_records({"kills": 1})
	var first := c.earn_achievements(DEFS, PROG)
	assert_array(first).contains_exactly(["first", "busan"])
	assert_array(c.earn_achievements(DEFS, PROG)).is_empty()


func test_records_and_codex_round_trip() -> void:
	var r := CharacterRoster.new()
	var c := r.add("가", "nurse")
	c.add_records({"kills_runner": 3})
	c.achievements.append("first")
	r.add_codex({"runner": 3, "boss": 1})
	r.add_codex({"runner": 2})
	var back := CharacterRoster.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	assert_int(int(back.codex["runner"])).is_equal(5)
	assert_int(int(back.characters[0].records["kills_runner"])).is_equal(3)
	assert_array(back.characters[0].achievements).contains_exactly(["first"])
