extends GdUnitTestSuite
## Tests for NetCodec: input packing survives the trip and rejects cheats,
## seats fill from 1, team size fits everyone, addresses parse.


func test_input_round_trip() -> void:
	var d := NetCodec.unpack_input(NetCodec.pack_input(Vector2(0.6, -0.8), Vector2(0, 2), true, false, true, false))
	assert_vector(d["move"]).is_equal_approx(Vector2(0.6, -0.8), Vector2(0.001, 0.001))
	assert_vector(d["aim"]).is_equal_approx(Vector2(0, 1), Vector2(0.001, 0.001))
	assert_bool(d["attack"]).is_true()
	assert_bool(d["interact"]).is_false()
	assert_bool(d["sprint"]).is_true()
	assert_bool(d["walk"]).is_false()


func test_long_move_vector_is_clamped() -> void:
	var d := NetCodec.unpack_input(PackedFloat32Array([30.0, 0.0, 1.0, 0.0, 0.0]))
	assert_float((d["move"] as Vector2).length()).is_equal_approx(1.0, 0.0001)


func test_short_or_broken_input_is_idle() -> void:
	var d := NetCodec.unpack_input(PackedFloat32Array([1.0]))
	assert_vector(d["move"]).is_equal(Vector2.ZERO)
	assert_bool(d["attack"]).is_false()
	var nan := NetCodec.unpack_input(PackedFloat32Array([NAN, 0.0, 0.0, 0.0, 15.0]))
	assert_vector(nan["move"]).is_equal(Vector2.ZERO)
	assert_vector(nan["aim"]).is_equal(Vector2.DOWN)
	assert_bool(nan["walk"]).is_true()


func test_free_seat_fills_gaps_and_stops_at_four() -> void:
	assert_int(NetCodec.free_seat([])).is_equal(1)
	assert_int(NetCodec.free_seat([1, 3])).is_equal(2)
	assert_int(NetCodec.free_seat([1, 2, 3])).is_equal(-1)


func test_team_size_grows_to_fit_people() -> void:
	assert_int(NetCodec.team_size(4, 2)).is_equal(4)
	assert_int(NetCodec.team_size(1, 3)).is_equal(3)
	assert_int(NetCodec.team_size(1, 1)).is_equal(1)
	assert_int(NetCodec.team_size(9, 1)).is_equal(4)


func test_parse_address() -> void:
	var a := NetCodec.parse_address(" 192.168.0.12:5000 ", 24680)
	assert_str(a["host"]).is_equal("192.168.0.12")
	assert_int(a["port"]).is_equal(5000)
	var b := NetCodec.parse_address("10.0.0.2", 24680)
	assert_int(b["port"]).is_equal(24680)
	var c := NetCodec.parse_address("host:99999", 24680)
	assert_str(c["host"]).is_equal("host")
	assert_int(c["port"]).is_equal(24680)
	assert_str(NetCodec.parse_address("", 1)["host"]).is_equal("127.0.0.1")


func test_address_text_skips_loopback_and_ipv6() -> void:
	assert_str(NetCodec.address_text(["127.0.0.1", "fe80::1", "192.168.0.5"], 24680)).is_equal("192.168.0.5:24680")
	assert_str(NetCodec.address_text(["127.0.0.1"], 7)).is_equal("127.0.0.1:7")


func test_connect_lobby_arg_reads_steam_launch_options() -> void:
	assert_int(NetCodec.connect_lobby_arg(PackedStringArray(["--foo", "+connect_lobby", "109775241021923456"]))).is_equal(109775241021923456)
	assert_int(NetCodec.connect_lobby_arg(PackedStringArray(["+connect_lobby"]))).is_equal(0)
	assert_int(NetCodec.connect_lobby_arg(PackedStringArray(["+connect_lobby", "abc"]))).is_equal(0)
	assert_int(NetCodec.connect_lobby_arg(PackedStringArray([]))).is_equal(0)


func test_pick_seat_gives_back_your_own_seat() -> void:
	# Host + me (seat 2, dropped) + friend in 1, bot in 3.
	var held := [true, true, false, false]
	assert_int(NetCodec.pick_seat("me", {"me": 2}, held)).is_equal(2)


func test_pick_seat_skips_seats_kept_for_others() -> void:
	var held := [true, false, false, true]
	# Seat 1 is kept for "gone", so a newcomer takes bot seat 2.
	assert_int(NetCodec.pick_seat("new", {"gone": 1}, held)).is_equal(2)


func test_pick_seat_adds_a_seat_before_taking_a_kept_one() -> void:
	# Solo host with one reserved bot seat: a stranger gets a new seat (2).
	assert_int(NetCodec.pick_seat("new", {"gone": 1}, [true, false])).is_equal(2)
	# Full team: the kept seat is better than turning someone away.
	assert_int(NetCodec.pick_seat("new", {"gone": 1}, [true, false, true, true])).is_equal(1)


func test_pick_seat_full_of_people_is_minus_one() -> void:
	assert_int(NetCodec.pick_seat("new", {}, [true, true, true, true])).is_equal(-1)
	# Own seat taken by someone else meanwhile: falls back to a free one.
	assert_int(NetCodec.pick_seat("me", {"me": 1}, [true, true, false])).is_equal(2)


func test_retry_delay_backs_off_and_stops() -> void:
	assert_float(NetCodec.retry_delay(1, 4)).is_equal_approx(1.5, 0.001)
	assert_float(NetCodec.retry_delay(2, 4)).is_equal_approx(3.0, 0.001)
	assert_float(NetCodec.retry_delay(4, 4)).is_equal_approx(8.0, 0.001)
	assert_float(NetCodec.retry_delay(5, 4)).is_equal(-1.0)
	assert_float(NetCodec.retry_delay(0, 4)).is_equal(-1.0)
