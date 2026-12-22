extends GdUnitTestSuite
## Tests for the neon signs of a map: off by day and in a blackout, lit at
## night, only a few throw light, batching leaves them alone, and the signs
## in every shipped map use known patterns and stand clear of walls.

const MAPS := ["res://assets/data/map_block.json", "res://assets/data/map_pyeongtaek.json",
	"res://assets/data/map_daejeon.json", "res://assets/data/map_busan.json"]


func _signs(n: int, max_lights: int = 8) -> NeonSigns:
	var w: World = auto_free(World.new())
	w.neon = NeonSigns.new(w, {"max_lights": max_lights, "glow": 2.0})
	w.add_child(w.neon)
	for i in n:
		w.neon.add("", Vector3(i * 2.0, 2, 0), Vector2(1, 2), Color.RED, {"light": true})
	return w.neon


func _glow(s: NeonSigns, i: int) -> float:
	return (s.signs[i]["tubes"][0] as StandardMaterial3D).emission_energy_multiplier


func test_dark_by_day_and_in_a_blackout_lit_at_night() -> void:
	var s := _signs(1)
	s.update(0.0, 1.0, 0.0, 1.0)
	assert_float(_glow(s, 0)).is_equal(0.0)
	s.update(1.0, 1.0, 1.0, 1.0)
	assert_float(_glow(s, 0)).is_equal(2.0)
	s.update(1.0, 0.0, 1.0, 1.0)
	assert_float(_glow(s, 0)).is_equal(0.0)


func test_street_lights_are_capped_and_can_be_switched_off() -> void:
	var s := _signs(5, 2)
	s.update(1.0, 1.0, 1.0, 1.0)
	var lights := s.find_children("*", "OmniLight3D", true, false)
	assert_int(lights.size()).is_equal(2)
	assert_bool(lights[0].visible).is_true()
	s.set_lights(false)
	assert_bool(lights[0].visible).is_false()


func test_batching_keeps_the_tubes() -> void:
	var s := _signs(1)
	StaticBatcher.merge(s.get_parent())
	for m in s.find_children("*", "MeshInstance3D", true, false):
		assert_object((m as MeshInstance3D).mesh).is_not_null()


func test_dull_paint_becomes_a_strong_tube_colour() -> void:
	assert_float(NeonSigns.hue(Color("2f7a4a")).v).is_equal(1.0)
	assert_float(NeonSigns.hue(Color("2a2a30")).s).is_greater(0.5)


func test_map_signs_are_valid_and_clear_of_walls() -> void:
	var bal := Balance.load_file()
	for path in MAPS:
		for sd in 8:
			var rng := RandomNumberGenerator.new()
			rng.seed = sd
			var map := MapShuffle.apply(World.load_map(path), bal.dict("map_shuffle"), rng)
			var w: World = auto_free(World.new())
			w.build(map, bal, rng, null, false)
			var n := 0
			for p in map["props"]:
				if not str(p["kind"]) in ["neon_sign", "air_sign"]:
					continue
				n += 1
				var tag := "%s %s" % [path, p["text"]]
				assert_bool(NeonPattern.MODES.has(p["neon"])).override_failure_message(tag).is_true()
				var r := KoreaProps.footprint(p)
				for rect in w.building_rects:
					assert_bool(rect.intersects(r)).override_failure_message("%s in %s" % [tag, rect]).is_false()
				for sh in w.shelters:
					assert_bool(sh.rect.intersects(r)).override_failure_message("%s in %s" % [tag, sh.name]).is_false()
					for b in sh.barricades:
						assert_bool(r.grow(0.4).has_point(b.outer_point())).override_failure_message("%s blocks %s" % [tag, b.label]).is_false()
				for l in w.streetlights:
					assert_bool(r.grow(0.3).has_point(l)).override_failure_message("%s on a lamp" % tag).is_false()
			assert_int(n).is_greater_equal(5)
