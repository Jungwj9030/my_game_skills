extends GdUnitTestSuite
## Tests for DeathReport: the first matching rule explains a death; flags
## must all match; the killer's name and codex tip fill the text.

const NAMES := {"runner": "달리는 좀비", "normal": "걷는 좀비"}
const TIPS := {"runner": "구르기로 피하자"}
const RULES := [
	{"when": {"by": "infection", "had_antidote": true}, "cause": "해독제를 안 씀", "tip": "R"},
	{"when": {"by": "infection"}, "cause": "감염", "tip": "치료"},
	{"when": {"night": true, "outside": true, "spotted": true}, "cause": "밤에 들킨 뒤 {killer}에게", "tip": "Ctrl"},
	{"when": {"alone": true}, "cause": "혼자 {killer}에게", "tip": "붙어 다니자"},
	{"when": {}, "cause": "{killer}에게 쓰러졌다", "tip": "{killer_tip}"},
]


func test_first_matching_rule_wins() -> void:
	var r := DeathReport.explain({"by": "infection", "had_antidote": true}, RULES, NAMES, TIPS)
	assert_str(str(r["cause"])).is_equal("해독제를 안 씀")
	r = DeathReport.explain({"by": "infection"}, RULES, NAMES, TIPS)
	assert_str(str(r["cause"])).is_equal("감염")


func test_all_flags_must_match() -> void:
	var r := DeathReport.explain({"by": "runner", "night": true, "outside": true, "spotted": false}, RULES, NAMES, TIPS)
	assert_str(str(r["cause"])).is_equal("runner에게 쓰러졌다".replace("runner", "달리는 좀비"))
	r = DeathReport.explain({"by": "runner", "night": true, "outside": true, "spotted": true}, RULES, NAMES, TIPS)
	assert_str(str(r["cause"])).is_equal("밤에 들킨 뒤 달리는 좀비에게")


func test_default_uses_codex_tip() -> void:
	var r := DeathReport.explain({"by": "runner"}, RULES, NAMES, TIPS)
	assert_str(str(r["tip"])).is_equal("구르기로 피하자")


func test_no_rules_still_names_the_killer() -> void:
	var r := DeathReport.explain({"by": "normal", "alone": true}, [], NAMES, TIPS)
	assert_str(str(r["cause"])).is_equal("걷는 좀비에게 쓰러졌다")
