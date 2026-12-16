extends GdUnitTestSuite
## Tests for TeamCall: the eight-slice wheel, call info, where followers and
## waiters stand, who answers a heal call, and the leash on fighting.


func test_wheel_has_eight_slices_clockwise_from_top() -> void:
	assert_str(TeamCall.wheel_choice(Vector2(0, -50))).is_equal("help")
	assert_str(TeamCall.wheel_choice(Vector2(40, -40))).is_equal("heal")
	assert_str(TeamCall.wheel_choice(Vector2(50, 0))).is_equal("danger")
	assert_str(TeamCall.wheel_choice(Vector2(40, 40))).is_equal("ammo")
	assert_str(TeamCall.wheel_choice(Vector2(0, 50))).is_equal("hold")
	assert_str(TeamCall.wheel_choice(Vector2(-40, 40))).is_equal("follow")
	assert_str(TeamCall.wheel_choice(Vector2(-50, 0))).is_equal("here")
	assert_str(TeamCall.wheel_choice(Vector2(-40, -40))).is_equal("free")


func test_wheel_dead_zone_picks_nothing() -> void:
	assert_str(TeamCall.wheel_choice(Vector2(5, 5))).is_equal("")


func test_wheel_dir_matches_choice() -> void:
	for k in TeamCall.WHEEL.size():
		assert_str(TeamCall.wheel_choice(TeamCall.wheel_dir(k) * 60.0)).is_equal(TeamCall.WHEEL[k])


func test_info_overrides_defaults_per_field() -> void:
	var i := TeamCall.info({"heal": {"seconds": 7.0}}, "heal")
	assert_float(float(i["seconds"])).is_equal(7.0)
	assert_str(str(i["text"])).is_equal("치료해줘!")
	assert_bool(TeamCall.is_call("follow")).is_true()
	assert_bool(TeamCall.is_call("dance")).is_false()


func test_followers_stand_behind_the_leader_apart() -> void:
	var leader := Vector2(10, 10)
	var facing := Vector2.RIGHT
	var spots: Array[Vector2] = []
	for k in 3:
		var p := TeamCall.follow_spot(leader, facing, k)
		assert_float(p.x).is_less(leader.x)
		spots.append(p)
	assert_float(spots[0].distance_to(spots[1])).is_greater(0.9)
	assert_float(spots[1].distance_to(spots[2])).is_greater(0.9)


func test_waiters_spread_around_the_spot() -> void:
	var at := Vector2(3, 4)
	assert_vector(TeamCall.around(at, 0)).is_equal(at)
	assert_float(TeamCall.around(at, 1).distance_to(TeamCall.around(at, 2))).is_greater(1.0)


func test_closest_bot_answers_heal_when_there_are_meds() -> void:
	var bots := [Vector2(10, 0), Vector2(2, 0), Vector2(5, 5)]
	assert_int(TeamCall.pick_healer(Vector2.ZERO, bots, 2)).is_equal(1)
	assert_int(TeamCall.pick_healer(Vector2.ZERO, bots, 0)).is_equal(-1)
	assert_int(TeamCall.pick_healer(Vector2.ZERO, [], 3)).is_equal(-1)


func test_hold_and_follow_leash_fighting() -> void:
	var anchor := Vector2.ZERO
	assert_bool(TeamCall.may_engage("hold", anchor, Vector2(3, 0), 6.0)).is_true()
	assert_bool(TeamCall.may_engage("hold", anchor, Vector2(9, 0), 6.0)).is_false()
	assert_bool(TeamCall.may_engage("follow", anchor, Vector2(9, 0), 6.0)).is_false()
	assert_bool(TeamCall.may_engage("here", anchor, Vector2(30, 0), 6.0)).is_true()
