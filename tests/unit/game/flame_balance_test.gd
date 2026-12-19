extends GdUnitTestSuite
## Balance rules for fire (화염방사기 sets zombies alight): the burn must not
## make the flamethrower stronger than it was, and a burning zombie must cost
## the team something (it comes faster and scorches whoever it touches).

## The flamethrower before burning existed: 10 damage every 0.1 s (100 a second).
const OLD_DPS := 100.0


func _balance() -> Dictionary:
	var f := FileAccess.open("res://assets/data/game_balance.json", FileAccess.READ)
	return JSON.parse_string(f.get_as_text())


func test_flamethrower_sets_zombies_alight() -> void:
	var w: Dictionary = _balance()["weapons"]["flamethrower"]
	assert_float(float(w.get("ignite_seconds", 0.0))).is_greater(0.0)


func test_one_second_of_spray_plus_its_burn_is_not_stronger_than_before() -> void:
	var b := _balance()
	var w: Dictionary = b["weapons"]["flamethrower"]
	var fire: Dictionary = b["fire"]
	var direct := float(w["damage"]) / float(w["cooldown"])
	var after_burn := float(fire["burn_dps"]) * float(w["ignite_seconds"])
	# Plus a second walking through the fire it leaves on the ground.
	var ground := float(fire["ground_zombie_dps"])
	assert_float(direct + after_burn + ground).is_less_equal(OLD_DPS)


func test_burning_zombies_are_a_danger_too() -> void:
	var fire: Dictionary = _balance()["fire"]
	assert_float(float(fire["speed_mul"])).is_greater(1.0)
	assert_float(float(fire["contact_dps"])).is_greater(0.0)


func test_burning_alone_does_not_kill_a_fresh_zombie() -> void:
	# Lighting a zombie and walking away must not be a free kill.
	var b := _balance()
	var hp := float(b["zombies"]["normal"]["hp"])
	var most := float(b["fire"]["burn_dps"]) * maxf(float(b["weapons"]["flamethrower"]["ignite_seconds"]),
		float(b["throwables"]["molotov"].get("ignite_seconds", 0.0)))
	assert_float(most).is_less(hp)


func test_catching_fire_hurts_but_is_not_a_death_sentence() -> void:
	# Burning on your own body (after you leave the flames) costs a little;
	# rolling puts it out sooner. It must stay well under a quarter of health.
	var fire: Dictionary = _balance()["fire"]
	var whole := float(fire["survivor_burn_seconds"]) * float(fire["survivor_burn_dps"])
	assert_float(whole).is_greater(0.0)
	assert_float(whole).is_less(100.0 * 0.25)


func test_friendly_fire_hurts_less_than_it_hurts_zombies() -> void:
	var fire: Dictionary = _balance()["fire"]
	assert_float(float(fire["friendly_mul"])).is_greater(0.0)
	assert_float(float(fire["friendly_mul"])).is_less_equal(0.5)
	assert_float(float(fire["ground_survivor_dps"])).is_less(float(fire["ground_zombie_dps"]))


func test_rain_weakens_fire() -> void:
	var rain: Dictionary = _balance()["weather"]["kinds"]["rain"]
	assert_float(float(rain.get("fire", 1.0))).is_less(1.0)
	var w := Weather.of("rain", _balance()["weather"]["kinds"])
	assert_float(w.mul("fire")).is_less(1.0)
	assert_float(Weather.of("clear", _balance()["weather"]["kinds"]).mul("fire")).is_equal(1.0)
