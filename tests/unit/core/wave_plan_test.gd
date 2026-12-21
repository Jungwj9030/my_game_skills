extends GdUnitTestSuite
## Tests for WavePlan: counts, timing window, popping due spawns.

func test_plan_contains_every_requested_zombie() -> void:
	var p := WavePlan.build({"normal": 5, "runner": 3, "brute": 0}, 90.0, 0.75)
	assert_int(p.count()).is_equal(8)
	assert_int(p.count("normal")).is_equal(5)
	assert_int(p.count("runner")).is_equal(3)
	assert_int(p.count("brute")).is_equal(0)


func test_spawns_fit_inside_window() -> void:
	var p := WavePlan.build({"normal": 10}, 100.0, 0.5)
	for e in p.entries:
		assert_float(float(e["time"])).is_less(50.0)


func test_lead_keeps_the_start_of_the_night_quiet() -> void:
	var p := WavePlan.build({"normal": 10}, 90.0, 0.5, 20.0)
	assert_float(float(p.entries[0]["time"])).is_equal(20.0)
	for e in p.entries:
		assert_float(float(e["time"])).is_greater_equal(20.0)
		assert_float(float(e["time"])).is_less(65.0)


func test_lead_is_clamped_so_the_window_fits_before_dawn() -> void:
	var p := WavePlan.build({"normal": 4}, 40.0, 0.75, 30.0)
	assert_float(float(p.entries[0]["time"])).is_equal(10.0)
	assert_float(float(p.entries[-1]["time"])).is_less(40.0)


func test_pop_due_returns_only_past_entries() -> void:
	var p := WavePlan.build({"normal": 4}, 40.0, 1.0)
	assert_int(p.pop_due(0.0).size()).is_equal(1)
	assert_int(p.pop_due(15.0).size()).is_equal(1)
	assert_int(p.pop_due(100.0).size()).is_equal(2)
	assert_int(p.count()).is_equal(0)


func test_types_are_interleaved() -> void:
	var p := WavePlan.build({"normal": 2, "runner": 2}, 40.0, 1.0)
	assert_str(p.entries[0]["type"]).is_not_equal(p.entries[1]["type"])


func test_balance_file_nights_are_valid() -> void:
	var b := Balance.load_file()
	var nights: Array = b.get_value("nights", [])
	assert_int(nights.size()).is_equal(b.i("cycle.nights_to_win"))
	for n in nights:
		var p := WavePlan.build(n, b.f("cycle.night_seconds"), b.f("night_spawn_fraction"))
		assert_int(p.count()).is_greater(0)


func test_soften_scales_counts_and_keeps_at_least_one() -> void:
	var c := WavePlan.soften({"normal": 30, "runner": 6, "brute": 0, "screamer": 1},
		{"zombies": 0.75, "types": {"runner": 0.5}})
	assert_int(int(c["normal"])).is_equal(23)
	assert_int(int(c["runner"])).is_equal(2)
	assert_int(int(c["brute"])).is_equal(0)
	assert_int(int(c["screamer"])).is_equal(1)
