extends GdUnitTestSuite
## Tests for InteriorView: roofs cover buildings until you step inside, the
## roof of your building fades away, and zombies inside other buildings are
## hidden.


func _view() -> InteriorView:
	var v := InteriorView.from_defs({"fade_seconds": 0.5, "inset": 0.25, "hide_zombies": true})
	v.add(Rect2(0, 0, 10, 10))
	v.add(Rect2(20, 0, 10, 10))
	return v


func test_outdoors_every_roof_stays_on() -> void:
	var v := _view()
	v.update(Vector2(15, 5), 1.0)
	assert_int(v.inside()).is_equal(-1)
	assert_float(v.alpha(0)).is_equal(1.0)
	assert_float(v.alpha(1)).is_equal(1.0)


func test_stepping_in_fades_only_that_roof_over_time() -> void:
	var v := _view()
	v.update(Vector2(5, 5), 0.25)
	assert_int(v.inside()).is_equal(0)
	assert_float(v.alpha(0)).is_equal_approx(0.5, 0.001)
	v.update(Vector2(5, 5), 0.25)
	assert_float(v.alpha(0)).is_equal(0.0)
	assert_float(v.alpha(1)).is_equal(1.0)


func test_leaving_brings_the_roof_back() -> void:
	var v := _view()
	v.update(Vector2(5, 5), 1.0)
	v.update(Vector2(15, 5), 1.0)
	assert_float(v.alpha(0)).is_equal(1.0)


func test_standing_in_the_doorway_is_still_outside() -> void:
	var v := _view()
	v.update(Vector2(5, 10.1), 1.0)
	assert_int(v.inside()).is_equal(-1)
	v.update(Vector2(5, 9.9), 1.0)
	assert_int(v.inside()).is_equal(-1)


func test_zombies_hidden_only_in_other_buildings() -> void:
	var v := _view()
	v.update(Vector2(5, 5), 1.0)
	assert_bool(v.hides(Vector2(3, 3))).is_false()
	assert_bool(v.hides(Vector2(25, 5))).is_true()
	assert_bool(v.hides(Vector2(15, 5))).is_false()


func test_hide_zombies_off_shows_everything() -> void:
	var v := InteriorView.from_defs({"hide_zombies": false})
	v.add(Rect2(0, 0, 10, 10))
	v.update(Vector2(50, 50), 1.0)
	assert_bool(v.hides(Vector2(5, 5))).is_false()
