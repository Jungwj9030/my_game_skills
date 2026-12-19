extends GdUnitTestSuite
## Tests for the Korean street props' data side: footprints turn with
## facing (so a map generator can find room), unknown kinds are not ours,
## and every prop placed in the shipped maps is a known kind. Also checks
## that the broadcast chimes pick the right sound for a shown line.


func test_footprint_is_centred_and_turns_with_facing() -> void:
	var r := KoreaProps.footprint({"kind": "subway_entrance", "pos": [10, 20]})
	assert_vector(r.size).is_equal(Vector2(2.6, 4.0))
	assert_vector(r.get_center()).is_equal(Vector2(10, 20))
	var turned := KoreaProps.footprint({"kind": "subway_entrance", "pos": [10, 20], "facing": "east"})
	assert_vector(turned.size).is_equal(Vector2(4.0, 2.6))


func test_kinds_are_known() -> void:
	assert_bool(KoreaProps.has("pojangmacha")).is_true()
	assert_bool(KoreaProps.has("trash")).is_false()
	assert_bool(KoreaProps.draws("sangga")).is_true()


func test_props_in_maps_are_drawable() -> void:
	var builtin := ["trash", "cone", "manhole", "crack", "bike", "crate", "counter"]
	for path in ["res://assets/data/map_block.json", "res://assets/data/map_pyeongtaek.json",
			"res://assets/data/map_daejeon.json", "res://assets/data/map_busan.json"]:
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for p in map.get("props", []):
			var kind := str(p.get("kind", ""))
			assert_bool(KoreaProps.has(kind) or builtin.has(kind)).override_failure_message("%s: %s" % [path, kind]).is_true()


func test_broadcast_sound_for_a_line() -> void:
	var b := Balance.from_dict({"broadcasts": {"alarm_sound": "cbs_alert",
		"pa": {"seoul": {"prefix": "[관리사무소]", "sound": "pa_apartment"}}}})
	assert_str(Broadcasts.sound_for("[재난문자] 일몰 임박", b)).is_equal("cbs_alert")
	assert_str(Broadcasts.sound_for("[관리사무소] 아, 아.", b)).is_equal("pa_apartment")
	assert_str(Broadcasts.sound_for("음식 2", b)).is_equal("")
