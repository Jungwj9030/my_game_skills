extends GdUnitTestSuite
## Tests for the composed music: every bed loops and every stinger does not,
## the hunt layer is exactly as long as the night bed (so the two stay in
## step when layered), every piece is stereo, nothing is silent and nothing
## clips.

const BEDS := ["music_day", "music_night", "music_hunt", "music_boss"]
const STINGS := ["sting_boss", "sting_horde", "sting_spotted"]

static var _made: Dictionary = {}


func before() -> void:
	_made = MusicComposer.build_all()


func test_beds_loop_and_stingers_do_not() -> void:
	for k in BEDS:
		assert_int((_made[k] as AudioStreamWAV).loop_mode).override_failure_message(k).is_equal(AudioStreamWAV.LOOP_FORWARD)
	for k in STINGS:
		assert_int((_made[k] as AudioStreamWAV).loop_mode).override_failure_message(k).is_equal(AudioStreamWAV.LOOP_DISABLED)


func test_hunt_layer_matches_night_length() -> void:
	var night := _made["music_night"] as AudioStreamWAV
	var hunt := _made["music_hunt"] as AudioStreamWAV
	assert_int(hunt.data.size()).is_equal(night.data.size())
	assert_int(hunt.loop_end).is_equal(night.loop_end)


func test_every_piece_is_audible_and_does_not_clip() -> void:
	for k in BEDS + STINGS:
		var data := (_made[k] as AudioStreamWAV).data
		var peak := 0
		for i in range(0, data.size(), 2):
			peak = maxi(peak, absi(data.decode_s16(i)))
		assert_int(peak).override_failure_message("%s peak %d" % [k, peak]).is_between(8000, 31000)


func test_every_piece_is_stereo() -> void:
	for k in BEDS + STINGS:
		assert_bool((_made[k] as AudioStreamWAV).stereo).override_failure_message(k).is_true()


func test_freq_of_a4_is_440() -> void:
	assert_float(MusicComposer.freq(69)).is_equal_approx(440.0, 0.001)
	assert_float(MusicComposer.freq(57)).is_equal_approx(220.0, 0.001)
