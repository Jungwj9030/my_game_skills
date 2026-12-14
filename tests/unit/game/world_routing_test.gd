extends GdUnitTestSuite
## Tests for World routing through safehouse openings and LootSpot restock.

func _world() -> World:
	var w: World = auto_free(World.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	w.build(World.load_map(), Balance.load_file(), rng, null)
	return w


func _east(w: World) -> Barricade:
	for b in w.barricades:
		if b.id == "east":
			return b
	return null


func test_walker_lined_up_outside_window_heads_inside() -> void:
	# Regression: a zombie 19 px outside a broken window flipped between the
	# outer and inner points every frame and never got in.
	var w := _world()
	var b := _east(w)
	var target := w.safehouse_rect.get_center()
	var from := b.center() + b.normal * 19.0
	assert_vector(w.next_waypoint(from, target, b)).is_equal(b.inner_point())
	from = b.center() + b.normal * 12.0
	assert_vector(w.next_waypoint(from, target, b)).is_equal(b.inner_point())


func test_walker_off_to_the_side_lines_up_first() -> void:
	var w := _world()
	var b := _east(w)
	var from := b.center() + b.normal * 60.0 + b.normal.orthogonal() * 90.0
	assert_vector(w.next_waypoint(from, w.safehouse_rect.get_center(), b)).is_equal(b.outer_point())


func test_same_side_goes_straight_to_target() -> void:
	var w := _world()
	var to := Vector2(100, 100)
	assert_vector(w.next_waypoint(Vector2(200, 150), to)).is_equal(to)


func test_restock_refills_up_to_original_count() -> void:
	var spot: LootSpot = auto_free(LootSpot.new())
	var rng := RandomNumberGenerator.new()
	spot.setup("편의점", LootTable.new({"food": 1}, rng), 3, 1)
	spot.search()
	spot.search()
	spot.search()
	assert_bool(spot.has_loot()).is_false()
	spot.restock(2)
	assert_int(spot.searches_left).is_equal(2)
	spot.restock(5)
	assert_int(spot.searches_left).is_equal(3)
