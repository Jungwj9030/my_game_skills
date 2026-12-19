extends GdUnitTestSuite
## Tests for BotSkill: levels from the balance block, fallbacks, cycling, and
## the design rule that 베테랑 is about support, not raw damage.

const DEFS := {"levels": {
	"rookie": {"name": "신참", "aim_error": 1.8, "damage": 0.8, "think": 2.2, "heal_below_hp": 22.0, "xp": 1.25},
	"normal": {"name": "보통"},
	"veteran": {"name": "베테랑", "aim_error": 0.55, "damage": 1.05, "think": 0.6, "heal_below_hp": 55.0, "xp": 0.85},
}}


func test_reads_a_level() -> void:
	var b := BotSkill.from_defs(DEFS, "rookie")
	assert_str(b.id).is_equal("rookie")
	assert_str(b.display_name).is_equal("신참")
	assert_float(b.aim_error).is_equal(1.8)
	assert_float(b.think).is_equal(2.2)
	assert_float(b.heal_threshold(40.0)).is_equal(22.0)
	assert_str(b.voice).is_equal("rookie")


func test_missing_fields_are_normal() -> void:
	var b := BotSkill.from_defs(DEFS, "normal")
	assert_float(b.aim_error).is_equal(1.0)
	assert_float(b.damage).is_equal(1.0)
	assert_float(b.heal_threshold(40.0)).is_equal(40.0)
	assert_float(b.xp).is_equal(1.0)


func test_unknown_level_gives_normal() -> void:
	assert_str(BotSkill.from_defs(DEFS, "god").id).is_equal("normal")
	assert_str(BotSkill.from_defs({}, "veteran").id).is_equal("normal")


func test_cycles_rookie_normal_veteran() -> void:
	assert_str(BotSkill.next_id("rookie")).is_equal("normal")
	assert_str(BotSkill.next_id("normal")).is_equal("veteran")
	assert_str(BotSkill.next_id("veteran")).is_equal("rookie")
	assert_str(BotSkill.next_id("??")).is_equal("normal")


func test_balance_file_veteran_supports_more_than_it_kills() -> void:
	# Design rule: even the best bots must not clear a run alone, so 베테랑
	# gets most of its edge from reactions, aim and healing, not damage.
	var f := FileAccess.open("res://assets/data/game_balance.json", FileAccess.READ)
	var defs: Dictionary = JSON.parse_string(f.get_as_text())["bot_skill"]
	var vet := BotSkill.from_defs(defs, "veteran")
	var rookie := BotSkill.from_defs(defs, "rookie")
	assert_float(vet.damage).is_less_equal(1.1)
	assert_float(vet.think).is_less(1.0)
	assert_float(rookie.think).is_greater(1.0)
	assert_float(rookie.xp).is_greater(vet.xp)
