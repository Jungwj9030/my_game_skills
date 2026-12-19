extends GdUnitTestSuite
## Tests for the game language ([Lang]): exact lines, templates built from
## the code's own format strings (holes filled in order, reordered with {1},
## arguments translated too), lines split into pieces, spaces kept, Korean
## passed through untouched, and the shipped English catalogue loading.

const CAT := {
	"해가 진다!": "The sun is going down!",
	"음식": "Food",
	"나": "Me",
	"행복마트": "Haengbok Mart",
	"%d번째 밤이 왔다": "Night %d has come",
	"%s: %s에서 %s": "%s: from %s %s",
	"%s 맡음: %s": "%s taken: %s",
	"지붕 망보기": "Roof lookout",
	"%s에게 %s %s": "{3} {2} to {1}",
	"건넸다": "handed over",
	"%s %d": "%s %d",
	"감염 %d%%": "Infection %d%%",
	"체력": "Health",
	"_note": "skipped",
}


func before_test() -> void:
	Lang.load_catalog(CAT)
	Lang.locale = "en"


func after_test() -> void:
	Lang.locale = "ko"
	Lang.load_catalog({})


func test_exact_line() -> void:
	assert_str(Lang.t("해가 진다!")).is_equal("The sun is going down!")


func test_template_fills_numbers() -> void:
	assert_str(Lang.t("3번째 밤이 왔다")).is_equal("Night 3 has come")


func test_template_translates_its_arguments() -> void:
	assert_str(Lang.t("나: 행복마트에서 음식 2")).is_equal("Me: from Haengbok Mart Food 2")


func test_template_reorders_with_indexes() -> void:
	assert_str(Lang.t("나에게 음식 건넸다")).is_equal("handed over Food to Me")


func test_more_fixed_text_wins_then_fewer_holes() -> void:
	# Both templates have five fixed characters here; the two-hole one is tighter.
	assert_str(Lang.t("지붕 망보기 맡음: 행복마트에서 기다린다")).starts_with("Roof lookout taken: ")


func test_percent_sign_in_template() -> void:
	assert_str(Lang.t("감염 40%")).is_equal("Infection 40%")


func test_lines_and_pieces_are_split() -> void:
	assert_str(Lang.t("해가 진다!\n음식")).is_equal("The sun is going down!\nFood")
	assert_str(Lang.t("체력 · 음식")).is_equal("Health · Food")


func test_surrounding_spaces_are_kept() -> void:
	assert_str(Lang.t("  체력 ")).is_equal("  Health ")


func test_unknown_korean_is_kept_and_remembered() -> void:
	assert_str(Lang.t("처음 보는 문장")).is_equal("처음 보는 문장")
	assert_bool(Lang.missing.has("처음 보는 문장")).is_true()


func test_korean_locale_passes_through() -> void:
	Lang.locale = "ko"
	assert_str(Lang.t("해가 진다!")).is_equal("해가 진다!")


func test_text_without_hangul_is_untouched() -> void:
	assert_str(Lang.t("Lv3 · 12m")).is_equal("Lv3 · 12m")


func test_pick_follows_saved_then_system() -> void:
	assert_str(Lang.pick("ko", "en")).is_equal("ko")
	assert_str(Lang.pick("en", "ko")).is_equal("en")
	assert_str(Lang.pick("", "ko")).is_equal("ko")
	assert_str(Lang.pick("", "de")).is_equal("en")


func test_shipped_english_catalogue_loads() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(Lang.PATH % "en"))
	assert_bool(parsed is Dictionary).is_true()
	Lang.load_catalog(parsed)
	assert_str(Lang.t("[재난문자] 일몰 임박. 야간 감염자 활동 증가. 외출을 삼가십시오.")).starts_with("[Emergency Alert]")
	assert_str(Lang.t("%s 쓰러짐! %d초 안에 {k:interact} 길게 눌러 살리거나 {k:coop} 키로 업어 건물 안으로!" % ["김태우", 30])) \
		.is_equal("Tae-woo is down! Hold {k:interact} within 30s to revive, or {k:coop} to carry them inside!")
	assert_bool(Lang.has_korean(Lang.t("나: 좋은 기관단총 획득!"))).is_false()


func test_language_setting_round_trips() -> void:
	assert_str(GameSettings.from_dict({"language": "en"}).language).is_equal("en")
	assert_str(GameSettings.from_dict({"language": "xx"}).language).is_equal("")
	assert_str(str(GameSettings.from_dict({"language": "ko"}).to_dict()["language"])).is_equal("ko")
