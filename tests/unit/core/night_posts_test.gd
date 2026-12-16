extends GdUnitTestSuite
## Tests for NightPosts: building posts, who holds what, horde side bias,
## door damage, the bot plan and the network copy.

const DEFS := {"door": {"radius": 2.0, "held_damage_mul": 0.7, "empty_damage_mul": 1.25},
	"watch": {"radius": 1.5}, "power": {"radius": 1.5}}


func _posts(with_power: bool = false) -> NightPosts:
	var doors := [
		{"id": "north", "label": "북쪽 창", "side": 0, "pos": Vector2(5, 1)},
		{"id": "door", "label": "정문", "side": 1, "pos": Vector2(5, 9)},
		{"id": "west", "label": "서쪽 창", "side": 2, "pos": Vector2(1, 5)},
	]
	return NightPosts.build(doors, Vector2(9, 9), Vector2(9, 1) if with_power else Vector2.INF, DEFS)


func test_build_makes_a_door_post_each_opening_plus_watch() -> void:
	var np := _posts()
	assert_int(np.posts.size()).is_equal(4)
	assert_str(str(np.post("door:north")["kind"])).is_equal("door")
	assert_str(str(np.post("watch")["kind"])).is_equal("watch")
	assert_bool(np.post("power").is_empty()).is_true()
	assert_float(float(np.post("door:west")["radius"])).is_equal(2.0)


func test_power_post_only_with_a_generator() -> void:
	assert_bool(_posts(true).post("power").is_empty()).is_false()


func test_occupy_gives_each_post_the_closest_person() -> void:
	var np := _posts()
	var h := np.occupy([Vector2(5, 1.5), Vector2(5, 2.5), Vector2(30, 30), Vector2.INF])
	assert_int(np.holder("door:north")).is_equal(0)
	assert_bool(np.is_held("door:door")).is_false()
	assert_int(h.size()).is_equal(1)
	assert_str(np.post_of(0)).is_equal("door:north")
	assert_str(np.post_of(1)).is_equal("")


func test_occupy_one_post_per_person() -> void:
	var np := NightPosts.build([{"id": "a", "label": "A", "side": 0, "pos": Vector2(0, 0)},
		{"id": "b", "label": "B", "side": 1, "pos": Vector2(1, 0)}], Vector2(50, 50), Vector2.INF, DEFS)
	np.occupy([Vector2(0.4, 0)])
	assert_int(np.holders.size()).is_equal(1)
	assert_int(np.holder("door:a")).is_equal(0)


func test_empty_door_sides_lists_unheld_doors() -> void:
	var np := _posts()
	np.occupy([Vector2(5, 9)])
	assert_array(np.empty_door_sides()).contains_exactly([0, 2])


func test_horde_side_bias_picks_an_empty_side() -> void:
	assert_int(NightPosts.horde_side([0, 2], 0.1, 0.5, 3)).is_equal(0)
	assert_int(NightPosts.horde_side([0, 2], 0.4, 0.5, 3)).is_equal(2)
	assert_int(NightPosts.horde_side([0, 2], 0.6, 0.5, 3)).is_equal(3)
	assert_int(NightPosts.horde_side([], 0.1, 0.5, 3)).is_equal(3)
	assert_int(NightPosts.horde_side([0], 0.0, 0.0, 1)).is_equal(1)


func test_door_damage_held_braces_empty_gives_way() -> void:
	var np := _posts()
	np.occupy([Vector2(5, 1)])
	assert_float(np.door_damage_mul("north", DEFS)).is_equal(0.7)
	assert_float(np.door_damage_mul("west", DEFS)).is_equal(1.25)
	assert_float(np.door_damage_mul("nowhere", DEFS)).is_equal(1.0)


func test_plan_fills_priority_posts_with_nearest_bot() -> void:
	var np := _posts()
	np.occupy([Vector2(5, 9)])
	var bots := {1: Vector2(8, 8), 2: Vector2(2, 5)}
	var p := np.plan(bots, [0], ["watch", "door:door", "door:west", "door:north"])
	assert_str(str(p[1])).is_equal("watch")
	# 정문 is the person's: the next free post goes to the remaining bot.
	assert_str(str(p[2])).is_equal("door:west")


func test_plan_honours_orders_and_keeps_last_plan() -> void:
	var np := _posts()
	np.occupy([])
	np.order(1, "door:north")
	var prev := {2: "door:west"}
	var p := np.plan({1: Vector2(9, 9), 2: Vector2(9, 9), 3: Vector2(9, 9)}, [], ["watch", "door:north", "door:west", "door:door"], prev)
	assert_str(str(p[1])).is_equal("door:north")
	assert_str(str(p[2])).is_equal("door:west")
	assert_str(str(p[3])).is_equal("watch")


func test_plan_leaves_extra_bots_without_post() -> void:
	var np := NightPosts.build([], Vector2.ZERO, Vector2.INF, DEFS)
	var p := np.plan({1: Vector2.ZERO, 2: Vector2.ONE}, [], ["watch"])
	assert_int(p.size()).is_equal(1)


func test_order_moves_post_between_bots() -> void:
	var np := _posts()
	assert_bool(np.order(1, "watch")).is_true()
	assert_bool(np.order(2, "watch")).is_true()
	assert_bool(np.orders.has(1)).is_false()
	assert_bool(np.order(2, "attic")).is_false()


func test_post_at_finds_post_near_point() -> void:
	var np := _posts()
	assert_str(np.post_at(Vector2(9.5, 9))).is_equal("watch")
	assert_str(np.post_at(Vector2(30, 30))).is_equal("")


func test_round_trip_dict() -> void:
	var np := _posts(true)
	np.occupy([Vector2(9, 1)])
	var back := NightPosts.from_dict(np.to_dict())
	assert_int(back.posts.size()).is_equal(np.posts.size())
	assert_int(back.holder("power")).is_equal(0)
	assert_str(str(back.post("door:west")["label"])).is_equal("서쪽 창")
	assert_vector(back.post("watch")["pos"]).is_equal(Vector2(9, 9))
