extends GdUnitTestSuite
## Tests for CharacterName: typed names are cleaned (spaces, control and
## unsafe characters), counted in characters (한글 = 1), and refused when
## empty, too long or already used.


func test_clean_trims_and_collapses_spaces() -> void:
	assert_str(CharacterName.clean("  김   민수  ")).is_equal("김 민수")
	assert_str(CharacterName.clean("\t정　타치\n")).is_equal("정 타치")


func test_clean_drops_unsafe_characters() -> void:
	assert_str(CharacterName.clean("<b>철수</b>")).is_equal("b철수b")
	assert_str(CharacterName.clean("a\"b\\c/d[e]")).is_equal("abcde")


func test_clean_cuts_to_max_length_in_characters() -> void:
	assert_str(CharacterName.clean("가나다라마바사아자차", 8)).is_equal("가나다라마바사아")
	assert_int(CharacterName.clean("가나다라마바사아자차", 8).length()).is_equal(8)


func test_problem_empty_and_spaces_only() -> void:
	assert_str(CharacterName.problem("")).is_not_empty()
	assert_str(CharacterName.problem("   ")).is_not_empty()


func test_problem_too_long() -> void:
	assert_str(CharacterName.problem("가나다라마바사아자", [], 1, 8)).contains("8글자")
	assert_str(CharacterName.problem("가나다라마바사아", [], 1, 8)).is_empty()


func test_problem_taken_after_cleaning() -> void:
	assert_str(CharacterName.problem(" 김민수 ", ["김민수"])).contains("이미")
	assert_str(CharacterName.problem("김민수2", ["김민수"])).is_empty()


func test_problem_min_length() -> void:
	assert_str(CharacterName.problem("정", [], 2, 8)).contains("2글자")
	assert_str(CharacterName.problem("Jo", [], 2, 8)).is_empty()
