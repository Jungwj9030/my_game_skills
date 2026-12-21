extends GdUnitTestSuite
## Tests for RoleDuty: what only each job does, and the job's task line.

const DEFS := {
	"nurse": {"treat_anyone": 1, "first_aid_heal": 20, "first_aid_cooldown": 25},
	"carpenter": {"reinforce_planks": 2},
	"courier": {},
}
const TEXTS := {
	"nurse_treat": "{name} HP {hp}% 치료",
	"nurse_treat_infected": "{name} 감염",
	"nurse_first_aid": "{name} 응급처치",
	"nurse_no_med_hurt": "{name} 대기",
	"nurse_find_med": "약 찾기",
	"nurse_ready": "약 {n}개",
	"courier_short": "{item} 없음 {place}",
	"courier_loot": "{place} {count}곳",
	"courier_far": "멀리",
	"carpenter_board": "{place} {n}장",
	"carpenter_no_planks": "판자 없음",
	"carpenter_reinforce": "{place} 보강",
	"carpenter_craft": "제작",
	"reservist_cover": "{name} {count}마리",
	"reservist_ammo": "탄약 {n}",
	"reservist_lead": "앞장",
}


func test_only_nurse_treats_anyone() -> void:
	assert_bool(RoleDuty.treats_anyone(Profession.from_defs(DEFS, "nurse"))).is_true()
	assert_bool(RoleDuty.treats_anyone(Profession.from_defs(DEFS, "courier"))).is_false()


func test_only_carpenter_has_extra_planks() -> void:
	assert_int(RoleDuty.extra_planks(Profession.from_defs(DEFS, "carpenter"))).is_equal(2)
	assert_int(RoleDuty.extra_planks(Profession.from_defs(DEFS, "nurse"))).is_equal(0)


func test_first_aid_waits_for_cooldown() -> void:
	var p := Profession.from_defs(DEFS, "nurse")
	assert_float(RoleDuty.first_aid_amount(p, 0.0)).is_equal(20.0)
	assert_float(RoleDuty.first_aid_amount(p, 3.0)).is_equal(0.0)
	assert_float(RoleDuty.first_aid_amount(Profession.from_defs(DEFS, "courier"), 0.0)).is_equal(0.0)


func test_scratch_does_not_need_a_nurse() -> void:
	assert_bool(RoleDuty.needs_care(90.0, 100.0, false, true, 0.85)).is_false()
	assert_bool(RoleDuty.needs_care(80.0, 100.0, false, true, 0.85)).is_true()
	assert_bool(RoleDuty.needs_care(99.0, 100.0, true, true, 0.85)).is_true()
	assert_bool(RoleDuty.needs_care(99.0, 100.0, true, false, 0.85)).is_false()


func test_nurse_goes_to_the_worst_hurt() -> void:
	var f := {"hurt": [{"name": "가", "hp": 0.7}, {"name": "나", "hp": 0.3}], "med": 2}
	assert_str(RoleDuty.pick("nurse", f, TEXTS)["text"]).is_equal("나 HP 30% 치료")


func test_nurse_without_med_uses_first_aid() -> void:
	var f := {"hurt": [{"name": "가", "hp": 0.4}], "med": 0, "first_aid_ready": true}
	assert_str(RoleDuty.pick("nurse", f, TEXTS)["key"]).is_equal("nurse_first_aid")
	f["first_aid_ready"] = false
	assert_str(RoleDuty.pick("nurse", f, TEXTS)["key"]).is_equal("nurse_no_med_hurt")


func test_nurse_with_nobody_hurt() -> void:
	assert_str(RoleDuty.pick("nurse", {"med": 0}, TEXTS)["key"]).is_equal("nurse_find_med")
	assert_str(RoleDuty.pick("nurse", {"med": 3}, TEXTS)["text"]).is_equal("약 3개")


func test_courier_points_at_what_team_lacks() -> void:
	assert_str(RoleDuty.pick("courier", {"team_short": "약", "loot_place": "약국"}, TEXTS)["text"]).is_equal("약 없음 약국")
	assert_str(RoleDuty.pick("courier", {"loot_place": "상가", "loot_count": 3}, TEXTS)["text"]).is_equal("상가 3곳")
	assert_str(RoleDuty.pick("courier", {}, TEXTS)["key"]).is_equal("courier_far")


func test_carpenter_boards_then_reinforces() -> void:
	assert_str(RoleDuty.pick("carpenter", {"weak": "창문", "weak_planks": 1, "planks": 2}, TEXTS)["text"]).is_equal("창문 1장")
	assert_str(RoleDuty.pick("carpenter", {"weak": "창문", "planks": 0}, TEXTS)["key"]).is_equal("carpenter_no_planks")
	assert_str(RoleDuty.pick("carpenter", {"can_reinforce": "정문", "planks": 1}, TEXTS)["text"]).is_equal("정문 보강")
	assert_str(RoleDuty.pick("carpenter", {"planks": 1}, TEXTS)["key"]).is_equal("carpenter_craft")


func test_reservist_covers_then_ammo() -> void:
	assert_str(RoleDuty.pick("reservist", {"threat_mate": "김태우", "threat_count": 3, "ammo": 20}, TEXTS)["text"]).is_equal("김태우 3마리")
	assert_str(RoleDuty.pick("reservist", {"ammo": 2, "ammo_low": 6}, TEXTS)["text"]).is_equal("탄약 2")
	assert_str(RoleDuty.pick("reservist", {"ammo": 20, "ammo_low": 6}, TEXTS)["key"]).is_equal("reservist_lead")


func test_unknown_job_shows_nothing() -> void:
	assert_str(RoleDuty.pick("", {}, TEXTS)["key"]).is_equal("")


func test_infection_counts_but_does_not_beat_a_dying_mate() -> void:
	var f := {"hurt": [{"name": "가", "hp": 0.34}, {"name": "나", "hp": 0.7, "infected": true}, {"name": "다", "hp": 0.4}], "med": 1}
	assert_str(RoleDuty.pick("nurse", f, TEXTS)["text"]).is_equal("가 HP 34% 치료")
	f["hurt"] = [{"name": "가", "hp": 0.6}, {"name": "나", "hp": 0.7, "infected": true}]
	assert_str(RoleDuty.pick("nurse", f, TEXTS)["text"]).is_equal("나 감염")
