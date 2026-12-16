extends GdUnitTestSuite
## Tests for the personal bag (개인 가방) and the sharing rules bots use:
## weight limits, kits, what goes in the box, fair withdrawals, gifts and
## trade answers.

const WEIGHTS := {"planks": 3.0, "ammo": 0.1, "med": 1.0, "food": 1.0}
const DEFS := {"kit": {"med": 2, "food": 2, "antidote": 1}, "kit_ammo": {"ammo": 20, "bolts": 10}}


func _bag(cap: float) -> Bag:
	var b := Bag.new()
	b.capacity = cap
	b.weights = WEIGHTS
	return b


func test_put_stops_at_capacity() -> void:
	var b := _bag(10.0)
	assert_int(b.put("planks", 5)).is_equal(3)
	assert_int(b.count("planks")).is_equal(3)
	assert_float(b.weight()).is_equal_approx(9.0, 0.001)
	assert_int(b.room_for("med")).is_equal(1)
	assert_int(b.room_for("ammo")).is_equal(10)


func test_unknown_item_does_not_fit() -> void:
	assert_int(_bag(10.0).put("pizza", 1)).is_equal(0)


func test_contents_skips_zeros() -> void:
	var b := _bag(10.0)
	b.put("med", 2)
	assert_dict(b.contents()).is_equal({"med": 2})
	b.take("med", 2)
	assert_bool(b.is_empty()).is_true()


func test_kit_adds_ammo_for_the_gun() -> void:
	var k := SupplyShare.kit(DEFS, "ammo")
	assert_int(int(k["ammo"])).is_equal(20)
	assert_int(int(k["med"])).is_equal(2)
	assert_bool(SupplyShare.kit(DEFS, "").has("ammo")).is_false()


func test_surplus_is_everything_above_the_kit() -> void:
	var s := SupplyShare.surplus({"med": 5, "planks": 2, "food": 1}, {"med": 2, "food": 2})
	assert_dict(s).is_equal({"med": 3, "planks": 2})


func test_withdraw_takes_only_a_fair_share() -> void:
	var plan := SupplyShare.withdraw_plan({"med": 0}, {"med": 4, "food": 1}, {"med": 2, "food": 2}, 4)
	assert_dict(plan).is_equal({"med": 1, "food": 1})


func test_gift_only_when_teammate_runs_low_and_giver_has_spare() -> void:
	var kit := {"ammo": 20, "med": 2}
	assert_dict(SupplyShare.gift_for({"ammo": 30, "med": 2}, kit, {"ammo": 2, "med": 2}, kit)).is_equal({"ammo": 18})
	# The giver keeps half their own kit.
	assert_dict(SupplyShare.gift_for({"ammo": 12}, kit, {"ammo": 0}, kit)).is_equal({"ammo": 2})
	assert_dict(SupplyShare.gift_for({"ammo": 30}, kit, {"ammo": 15}, kit)).is_empty()


func test_trade_answers() -> void:
	var kit := {"ammo": 20, "med": 2}
	assert_str(SupplyShare.refuse_reason({}, {"med": 1}, {"med": 0}, kit)).is_equal("없어")
	assert_str(SupplyShare.refuse_reason({}, {"ammo": 15}, {"ammo": 20}, kit)).is_equal("나도 모자라")
	assert_str(SupplyShare.refuse_reason({}, {"ammo": 5}, {"ammo": 20}, kit)).is_equal("")
	# Like for like is fine even when short.
	assert_str(SupplyShare.refuse_reason({"med": 1}, {"med": 1}, {"med": 1}, kit)).is_equal("")
	assert_bool(SupplyShare.is_none({"ammo": 0})).is_true()
