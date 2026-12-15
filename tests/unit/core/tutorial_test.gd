extends GdUnitTestSuite
## Tests for Tutorial: steps complete in order on the matching action,
## skipping ends it, and tips show once.

const DEFS := {"steps": [{"id": "move", "text": "WASD"}, {"id": "attack", "text": "클릭"}, {"id": "search", "text": "E"}],
	"tips": {"first_night": "밤이다", "infected": "감염"}}


func test_steps_complete_in_order() -> void:
	var t := Tutorial.from_defs(DEFS)
	assert_bool(t.did("attack")).is_false()
	assert_bool(t.did("move")).is_true()
	assert_str(str(t.current()["id"])).is_equal("attack")
	t.did("attack")
	t.did("search")
	assert_bool(t.is_done()).is_true()
	assert_dict(t.current()).is_empty()


func test_finished_signal_on_last_step() -> void:
	var t := Tutorial.from_defs({"steps": [{"id": "move", "text": "a"}]})
	var got := [false]
	t.finished.connect(func() -> void: got[0] = true)
	t.did("move")
	assert_bool(got[0]).is_true()


func test_skip_ends_the_guide() -> void:
	var t := Tutorial.from_defs(DEFS)
	t.skip()
	assert_bool(t.is_done()).is_true()
	assert_bool(t.did("move")).is_false()


func test_tip_shows_once_and_fills_saved_list() -> void:
	var saved: Array[String] = []
	var t := Tutorial.from_defs(DEFS, saved)
	assert_str(t.tip("first_night")).is_equal("밤이다")
	assert_str(t.tip("first_night")).is_equal("")
	assert_str(t.tip("nope")).is_equal("")
	assert_array(saved).contains_exactly(["first_night"])


func test_saved_tips_do_not_repeat() -> void:
	var saved: Array[String] = ["infected"]
	var t := Tutorial.from_defs(DEFS, saved)
	assert_str(t.tip("infected")).is_equal("")
