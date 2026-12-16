extends GdUnitTestSuite
## Tests for the controls overview and key layout: every rebindable key is
## on the sheet, no two gameplay actions share a default key, key tokens
## follow rebinding, and the context hints pick the urgent keys first.


func _label(a: String) -> String:
	return SettingsApply.key_name(GameSettings.new().key_for(a))


func test_every_rebindable_action_is_on_the_sheet() -> void:
	var shown := ControlsSheet.actions()
	for row in GameSettings.REBINDABLE:
		assert_array(shown).contains([row[0]])


func test_every_sheet_action_has_a_key() -> void:
	for a in ControlsSheet.actions():
		assert_bool(InputSetup.KEYS.has(a)).override_failure_message("no key for " + a).is_true()


func test_default_keys_do_not_clash() -> void:
	# "restart" only works on the results screen, so it may share R with coop.
	var seen := {}
	for a: String in InputSetup.KEYS:
		if a == "restart":
			continue
		for k in InputSetup.KEYS[a]:
			assert_bool(seen.has(k)).override_failure_message("%s and %s share a key" % [a, seen.get(k, "")]).is_false()
			seen[k] = a


func test_rebindable_defaults_are_not_reserved() -> void:
	for row in GameSettings.REBINDABLE:
		assert_bool(GameSettings.RESERVED.has(InputSetup.KEYS[row[0]][0])).is_false()


func test_fill_swaps_tokens_for_keys() -> void:
	var lab := func(a: String) -> String: return {"eat": "3", "coop": "R"}.get(a, "?")
	assert_str(ControlsSheet.fill("{k:eat} 키로 먹고 {k:coop} 키로 업자", lab)).is_equal("3 키로 먹고 R 키로 업자")
	assert_str(ControlsSheet.fill("키 없음 3밤", lab)).is_equal("키 없음 3밤")


func test_fill_follows_a_rebind() -> void:
	var s := GameSettings.new()
	s.set_key("eat", KEY_K)
	var lab := func(a: String) -> String: return SettingsApply.key_name(s.key_for(a))
	assert_str(ControlsSheet.fill("{k:eat} 먹기", lab)).is_equal("K 먹기")


func test_key_text_kinds() -> void:
	var lab := func(a: String) -> String: return a.substr(5, 1).to_upper()
	assert_str(ControlsSheet.key_text("@move", lab)).is_equal("ULDR")
	assert_str(ControlsSheet.key_text("#클릭", lab)).is_equal("클릭")


func test_context_hints_urgent_first_and_always_help() -> void:
	var h := ControlsSheet.context_hints({"infected": true, "has_antidote": true, "hungry": true, "has_food": true,
		"night": true, "has_decoy": true, "has_molotov": true}, 3)
	assert_int(h.size()).is_equal(4)
	assert_str(h[0][0]).is_equal("use_antidote")
	assert_str(h[1][0]).is_equal("eat")
	assert_str(h[3][0]).is_equal("help")


func test_context_hints_skip_what_you_cannot_use() -> void:
	var h := ControlsSheet.context_hints({"infected": true, "low_hp": true, "hungry": true})
	assert_int(h.size()).is_equal(1)
	assert_str(h[0][0]).is_equal("help")


func test_balance_texts_name_keys_by_token() -> void:
	# Player-facing texts must not spell keys like "F로": rebinding would
	# leave them wrong. Every token must name a real action.
	var txt := FileAccess.get_file_as_string("res://assets/data/game_balance.json")
	var re := RegEx.create_from_string("\\{k:([a-z_]+)\\}")
	for m in re.search_all(txt):
		assert_bool(InputSetup.KEYS.has(m.get_string(1))).override_failure_message("unknown token " + m.get_string()).is_true()
