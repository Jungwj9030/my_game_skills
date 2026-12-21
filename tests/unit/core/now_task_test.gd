extends GdUnitTestSuite
## Tests for NowTask: the one "지금 할 일" line picks the most urgent thing
## (downed teammate, infection, hunger), then what the time of day asks for.

const TEXTS := {"downed": "버티자", "mate_downed": "{name} 살리기", "infected": "감염 치료",
	"infected_antidote": "R 해독제", "starving": "F 먹기", "night_out": "밤: {shelter}로",
	"night_board": "{weakest} 막기", "night_hold": "버텨라", "dusk_go": "{shelter}로 가자",
	"dusk_board": "{opening}에 판자", "dusk_ready": "밤 준비", "day_goal": "{goal}", "day_free": "물자",
	"night_calm": "{calm}초 뒤 무리"}


func test_downed_teammate_beats_everything_but_me_downed() -> void:
	var f := {"mate_downed": "천정환", "infected": true, "phase": "night"}
	assert_str(str(NowTask.pick(f, TEXTS)["text"])).is_equal("천정환 살리기")
	f["me_downed"] = true
	assert_str(str(NowTask.pick(f, TEXTS)["key"])).is_equal("downed")


func test_infection_mentions_antidote_only_when_we_have_one() -> void:
	assert_str(str(NowTask.pick({"infected": true}, TEXTS)["key"])).is_equal("infected")
	assert_str(str(NowTask.pick({"infected": true, "antidote": 1}, TEXTS)["key"])).is_equal("infected_antidote")


func test_hunger_only_when_there_is_food() -> void:
	assert_str(str(NowTask.pick({"starving": true, "food": 0, "goal": "판자"}, TEXTS)["key"])).is_equal("day_goal")
	assert_str(str(NowTask.pick({"starving": true, "food": 2}, TEXTS)["key"])).is_equal("starving")


func test_dusk_outside_points_to_the_shelter() -> void:
	var r := NowTask.pick({"phase": "dusk", "in_shelter": false, "shelter": "행복상가"}, TEXTS)
	assert_str(str(r["kind"])).is_equal("shelter")
	assert_str(str(r["text"])).is_equal("행복상가로 가자")


func test_dusk_inside_boards_bare_openings_when_we_have_planks() -> void:
	var f := {"phase": "dusk", "in_shelter": true, "bare": "정문", "planks": 2}
	assert_str(str(NowTask.pick(f, TEXTS)["text"])).is_equal("정문에 판자")
	f["planks"] = 0
	assert_str(str(NowTask.pick(f, TEXTS)["key"])).is_equal("dusk_ready")


func test_night_outside_and_inside() -> void:
	assert_str(str(NowTask.pick({"phase": "night", "shelter": "약국"}, TEXTS)["kind"])).is_equal("shelter")
	var f := {"phase": "night", "in_shelter": true, "weakest": "북쪽 창", "planks": 1}
	assert_str(str(NowTask.pick(f, TEXTS)["text"])).is_equal("북쪽 창 막기")
	f["planks"] = 0
	assert_str(str(NowTask.pick(f, TEXTS)["key"])).is_equal("night_hold")


func test_quiet_start_of_night_counts_down_inside_only() -> void:
	var f := {"phase": "night", "in_shelter": true, "weakest": "북쪽 창", "planks": 1, "calm": 17}
	assert_str(str(NowTask.pick(f, TEXTS)["text"])).is_equal("17초 뒤 무리")
	f["in_shelter"] = false
	assert_str(str(NowTask.pick(f, TEXTS)["kind"])).is_equal("shelter")
	f["in_shelter"] = true
	f["calm"] = 0
	assert_str(str(NowTask.pick(f, TEXTS)["key"])).is_equal("night_board")


func test_day_shows_first_goal_or_a_default() -> void:
	assert_str(str(NowTask.pick({"phase": "day", "goal": "판자 4개 모으기"}, TEXTS)["text"])).is_equal("판자 4개 모으기")
	assert_str(str(NowTask.pick({"phase": "day"}, TEXTS)["key"])).is_equal("day_free")
