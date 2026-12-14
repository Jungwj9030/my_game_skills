extends GdUnitTestSuite
## Tests for World routing through safehouse openings (plane metres) and
## LootSpot restock.

func _world() -> World:
	var w: World = auto_free(World.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	w.build(World.load_map(), Balance.load_file(), rng, null, false)
	return w


func _east(w: World) -> Barricade:
	for b in w.barricades:
		if b.id == "east":
			return b
	return null


func test_walker_lined_up_outside_window_heads_inside() -> void:
	# Regression: a zombie just outside a broken window flipped between the
	# outer and inner points every frame and never got in.
	var w := _world()
	var b := _east(w)
	var target := w.safehouse_rect.get_center()
	for out: float in [0.3, 0.6, 1.0]:
		var from := b.center() + b.normal * out
		assert_vector(w.next_waypoint(from, target, b)).is_equal(b.inner_point())


func test_walker_off_to_the_side_lines_up_first() -> void:
	var w := _world()
	var b := _east(w)
	var from := b.center() + b.normal * 2.0 + b.normal.orthogonal() * 3.0
	assert_vector(w.next_waypoint(from, w.safehouse_rect.get_center(), b)).is_equal(b.outer_point())


func test_same_side_goes_straight_to_target() -> void:
	var w := _world()
	var to := Vector2(3, 3)
	assert_vector(w.next_waypoint(Vector2(6, 5), to)).is_equal(to)


func test_open_points_avoid_buildings() -> void:
	var w := _world()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for _i in 30:
		assert_bool(w.is_blocked(w.random_open_point(rng, 10.0))).is_false()


func test_restock_refills_up_to_original_count() -> void:
	var spot: LootSpot = auto_free(LootSpot.new())
	spot.setup("편의점", "convenience", LootTable.new({"food": 1}, RandomNumberGenerator.new()), 3, 1)
	spot.search()
	spot.search()
	spot.search()
	assert_bool(spot.has_loot()).is_false()
	spot.restock(2)
	assert_int(spot.searches_left).is_equal(2)
	spot.restock(5)
	assert_int(spot.searches_left).is_equal(3)


func test_supply_crate_opens_once_with_fixed_contents() -> void:
	var c: SupplyCrate = auto_free(SupplyCrate.new())
	c.setup_crate({"contents": {"ammo": 2, "med": 1}, "weapon": "shotgun"})
	var got := c.search()
	got.sort()
	assert_array(got).is_equal(["ammo", "ammo", "med"])
	assert_array(c.search()).is_empty()
	assert_str(c.bonus_weapon).is_equal("shotgun")
