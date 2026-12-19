extends GdUnitTestSuite
## Tests for BotTalk: cooldowns, voices, line filling, status lines and
## which ask a bot puts to the player.

const DEFS := {"gap_seconds": 3.0, "events": {
	"spot": {"cooldown": 20.0, "lines": ["좀비 {n}!"], "lines_rookie": ["으악!", "무서워!"]},
}, "asks": {"heal_below_ratio": 0.45, "go_in_beyond": 18.0, "regroup_beyond": 30.0, "regroup_after_seconds": 25.0}}


func test_team_gap_and_own_cooldown() -> void:
	var t := BotTalk.new()
	assert_bool(t.allow(DEFS, "spot", 1, 0.0)).is_true()
	assert_bool(t.allow(DEFS, "spot", 2, 1.0)).is_false()  # someone just spoke
	assert_bool(t.allow(DEFS, "spot", 2, 3.5)).is_true()
	assert_bool(t.allow(DEFS, "spot", 1, 10.0)).is_false()  # own cooldown
	assert_bool(t.allow(DEFS, "spot", 1, 20.5)).is_true()


func test_urgent_skips_team_gap_only() -> void:
	var t := BotTalk.new()
	assert_bool(t.allow(DEFS, "spot", 1, 0.0)).is_true()
	assert_bool(t.allow(DEFS, "save", 2, 0.5, true)).is_true()
	assert_bool(t.allow(DEFS, "save", 2, 1.0, true)).is_false()


func test_voice_lines_and_fallbacks() -> void:
	assert_array(BotTalk.lines(DEFS, "spot", "rookie")).contains(["으악!"])
	assert_array(BotTalk.lines(DEFS, "spot", "veteran")).is_equal(["좀비 {n}!"])
	assert_array(BotTalk.lines(DEFS, "dusk", "normal")).is_not_empty()


func test_line_fills_and_does_not_repeat() -> void:
	var t := BotTalk.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	assert_str(t.line(DEFS, "spot", "normal", rng, {"n": 3})).is_equal("좀비 3!")
	var a := t.line(DEFS, "spot", "rookie", rng)
	for k in 6:
		var b := t.line(DEFS, "spot", "rookie", rng)
		assert_str(b).is_not_equal(a)
		a = b


func test_status_line() -> void:
	var s := BotTalk.status_line({"hp_ratio": 0.3, "meds": 2, "ammo": 0, "doing": "상가 뒤지는 중", "lacking": "탄약"})
	assert_str(s).is_equal("많이 다쳤어! · 약 2 · 탄 0 · 상가 뒤지는 중 · 탄약 필요해")
	assert_str(BotTalk.status_line({"hp_ratio": 0.9})).starts_with("멀쩡해")


func test_asks_in_priority_order() -> void:
	var hurt := {"player_hp_ratio": 0.3, "bot_has_med": true, "zombies_near": 0, "day": true}
	assert_str(BotTalk.pick_ask(DEFS, hurt)).is_equal("heal")
	hurt["zombies_near"] = 2
	assert_str(BotTalk.pick_ask(DEFS, hurt)).is_equal("")
	var dusk := {"dusk": true, "day": true, "player_outside": true, "shelter_dist": 25.0}
	assert_str(BotTalk.pick_ask(DEFS, dusk)).is_equal("go_in")
	dusk["shelter_dist"] = 10.0
	assert_str(BotTalk.pick_ask(DEFS, dusk)).is_equal("")
	var alone := {"day": true, "alone_dist": 40.0, "alone_seconds": 30.0}
	assert_str(BotTalk.pick_ask(DEFS, alone)).is_equal("regroup")
	alone["alone_seconds"] = 5.0
	assert_str(BotTalk.pick_ask(DEFS, alone)).is_equal("")
	assert_str(BotTalk.pick_ask(DEFS, {"day": true, "rich_spot": true})).is_equal("loot")
	assert_str(BotTalk.pick_ask(DEFS, {"day": false, "rich_spot": true})).is_equal("")
