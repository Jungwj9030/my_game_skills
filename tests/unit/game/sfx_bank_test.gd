extends GdUnitTestSuite
## Tests that every synthesized sound exists and loops are marked as loops.
## (The music is written by [MusicComposer]: see music_composer_test.gd.)

const SOUNDS := ["swing", "hit", "kill", "gun", "empty", "groan", "groan2", "scream", "hammer", "thud",
	"break", "pickup", "search", "hurt", "down", "revive", "night", "dawn", "warning",
	"hit_2", "hit_3", "kill_2", "swing_2", "shotgun", "step", "step_2", "trap", "craft", "click",
	"chainsaw", "crossbow", "flame", "fire", "glass", "pop", "horde"]
const LOOPS := ["rain", "drone", "heartbeat", "generator"]


func test_every_sound_is_built_with_audio_data() -> void:
	var sfx: Sfx = auto_free(Sfx.new())
	sfx._build_all()
	for name in SOUNDS + LOOPS:
		assert_bool(sfx._streams.has(name)).override_failure_message("missing " + name).is_true()
		var w := sfx._streams[name] as AudioStreamWAV
		if w:
			assert_int(w.data.size()).is_greater(100)


func test_loops_loop_and_one_shots_do_not() -> void:
	var sfx: Sfx = auto_free(Sfx.new())
	sfx._build_all()
	for name in LOOPS:
		assert_int((sfx._streams[name] as AudioStreamWAV).loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
	assert_int((sfx._streams["gun"] as AudioStreamWAV).loop_mode).is_equal(AudioStreamWAV.LOOP_DISABLED)
