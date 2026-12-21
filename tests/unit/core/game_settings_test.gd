extends GdUnitTestSuite
## Tests for the settings: bad saves fall back to defaults, volumes clamp,
## rebinding swaps keys instead of leaving two actions on one key, reserved
## keys are refused, and a save round trip keeps everything.

const TMP := "user://test_settings.json"


func after_test() -> void:
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(TMP)


func test_defaults_when_dict_is_garbage() -> void:
	var s := GameSettings.from_dict({"master": "loud", "quality": "ultra", "fps_limit": 77, "binds": "x"})
	assert_float(s.master).is_equal(0.8)
	assert_str(s.quality).is_equal("high")
	assert_int(s.fps_limit).is_equal(0)
	assert_dict(s.binds).is_empty()


func test_volumes_and_render_scale_clamp() -> void:
	var s := GameSettings.from_dict({"music": 3.0, "sfx": -1, "render_scale": 0.1})
	assert_float(s.music).is_equal(1.0)
	assert_float(s.sfx).is_equal(0.0)
	assert_float(s.render_scale).is_equal(GameSettings.RENDER_SCALES[0])


func test_to_db_silence_and_full() -> void:
	assert_float(GameSettings.to_db(0.0)).is_equal(-80.0)
	assert_float(GameSettings.to_db(1.0)).is_equal_approx(0.0, 0.001)


func test_key_for_falls_back_to_default() -> void:
	var s := GameSettings.new()
	assert_int(s.key_for("interact")).is_equal(InputSetup.KEYS["interact"][0])


func test_set_key_swaps_with_the_action_that_had_it() -> void:
	var s := GameSettings.new()
	var eat_key := s.key_for("eat")
	var old := s.key_for("interact")
	var swapped := s.set_key("interact", eat_key)
	assert_str(swapped).is_equal("eat")
	assert_int(s.key_for("interact")).is_equal(eat_key)
	assert_int(s.key_for("eat")).is_equal(old)


func test_set_key_back_to_default_clears_override() -> void:
	var s := GameSettings.new()
	s.set_key("ping", KEY_Z)
	assert_bool(s.binds.has("ping")).is_true()
	s.set_key("ping", InputSetup.KEYS["ping"][0])
	assert_bool(s.binds.has("ping")).is_false()


func test_reserved_and_unknown_are_refused() -> void:
	var s := GameSettings.new()
	assert_str(s.set_key("interact", KEY_ESCAPE)).is_equal("!")
	assert_str(s.set_key("pause", KEY_Z)).is_equal("!")
	assert_dict(s.binds).is_empty()


func test_extra_keys_drop_ones_taken_by_another_action() -> void:
	var s := GameSettings.new()
	assert_array(s.extra_keys("move_up")).contains_exactly([KEY_UP])
	s.set_key("ping", KEY_UP)
	assert_array(s.extra_keys("move_up")).is_empty()


func test_duplicate_keys_in_a_save_keep_only_the_first() -> void:
	var s := GameSettings.from_dict({"binds": {"interact": KEY_Z, "eat": KEY_Z}, "keys_version": GameSettings.KEYS_VERSION})
	assert_int(s.key_for("interact")).is_equal(KEY_Z)
	assert_int(s.key_for("eat")).is_equal(InputSetup.KEYS["eat"][0])


func test_save_round_trip() -> void:
	var s := GameSettings.new()
	s.music = 0.25
	s.quality = "low"
	s.fps_limit = 60
	s.shake = 0.0
	s.set_key("roll", KEY_Z)
	assert_bool(s.save_file(TMP)).is_true()
	var back := GameSettings.load_file(TMP)
	assert_float(back.music).is_equal(0.25)
	assert_str(back.quality).is_equal("low")
	assert_int(back.fps_limit).is_equal(60)
	assert_float(back.shake).is_equal(0.0)
	assert_int(back.key_for("roll")).is_equal(KEY_Z)


func test_every_preset_has_the_same_keys() -> void:
	var keys: Array = GameSettings.PRESETS["high"].keys()
	for q in GameSettings.QUALITIES:
		assert_array((GameSettings.PRESETS[q] as Dictionary).keys()).contains_exactly_in_any_order(keys)


func test_presets_edge_smoothing_is_a_known_kind() -> void:
	for q in GameSettings.QUALITIES:
		assert_array(["fxaa", "smaa"]).contains([str(GameSettings.PRESETS[q]["aa"])])
	# The slow-PC level keeps the costly extras off.
	assert_bool(bool(GameSettings.PRESETS["low"]["bounce"])).is_false()
	assert_bool(bool(GameSettings.PRESETS["low"]["contact_shadows"])).is_false()


func test_show_goals_round_trips_and_defaults_on() -> void:
	assert_bool(GameSettings.new().show_goals).is_true()
	var s := GameSettings.new()
	s.show_goals = false
	assert_bool(GameSettings.from_dict(s.to_dict()).show_goals).is_false()


func test_a_rebind_onto_a_default_key_does_not_leave_two_on_one_key() -> void:
	# interact saved on F, which is now the flashlight's default.
	var s := GameSettings.from_dict({"binds": {"interact": KEY_F}, "keys_version": GameSettings.KEYS_VERSION})
	assert_int(s.key_for("interact")).is_not_equal(s.key_for("flashlight"))


func test_saves_from_the_old_layout_drop_rebinds_and_say_so() -> void:
	var old := GameSettings.from_dict({"music": 0.3, "binds": {"roll": KEY_Z}})
	assert_dict(old.binds).is_empty()
	assert_bool(old.layout_changed).is_true()
	assert_float(old.music).is_equal(0.3)
	var now := GameSettings.from_dict(GameSettings.new().to_dict())
	assert_bool(now.layout_changed).is_false()
	assert_bool(GameSettings.new().layout_changed).is_false()


func test_rebinds_survive_a_save_round_trip_in_the_new_layout() -> void:
	var s := GameSettings.new()
	s.set_key("roll", KEY_Z)
	assert_int(GameSettings.from_dict(s.to_dict()).key_for("roll")).is_equal(KEY_Z)


func test_task_panel_toggle_is_k_and_m_still_works() -> void:
	# "지금 할 일·오늘의 목표" panel: K by default (Q is the call wheel); the old M stays as a second key.
	var s := GameSettings.from_dict({})
	assert_int(s.key_for("toggle_goals")).is_equal(KEY_K)
	assert_array(s.extra_keys("toggle_goals")).contains([KEY_M])
