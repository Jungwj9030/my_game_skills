extends GdUnitTestSuite
## Tests the shared map materials: matte surfaces carry the grime texture,
## glass and gloss stay clean, models get grime that moves with them, and
## rain turns the matte street glossy and back.


func _world() -> World:
	return auto_free(World.new())


func test_matte_material_gets_world_grime() -> void:
	var m := _world().mat(Color("8b8b86"), 0.9)
	assert_object(m.albedo_texture).is_not_null()
	assert_bool(m.uv1_world_triplanar).is_true()


func test_glass_and_glowing_materials_stay_clean() -> void:
	var w := _world()
	assert_object(w.mat(Color("2c3a48"), 0.2).albedo_texture).is_null()
	assert_object(w.mat(Color("ffcf7a"), 0.9, Color("ffb050")).albedo_texture).is_null()


func test_actor_grime_is_fixed_to_the_model() -> void:
	var m := _world().actor_mat(Color("d9443c"))
	assert_object(m.albedo_texture).is_not_null()
	assert_bool(m.uv1_triplanar).is_true()
	assert_bool(m.uv1_world_triplanar).is_false()


func test_rain_makes_matte_street_glossy_and_dry_again() -> void:
	var w := _world()
	var m := w.mat(Color("2f3134"), 0.9)
	w.set_wet(1.0)
	assert_float(m.roughness).is_less(0.5)
	w.set_wet(0.0)
	assert_float(m.roughness).is_equal_approx(0.9, 0.001)
