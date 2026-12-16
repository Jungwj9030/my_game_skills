class_name PerfProbe
extends Node
## Frame-time probe for `--perf`: every [member every] real seconds prints one
## PERF line (average and worst frame, engine process and physics times, the
## time all scripts spend in _physics_process, draw calls, rendered objects,
## nodes, zombies) and one PERF-AUDIO line (which music loops are audible and
## how loud). Observations only; it judges nothing.
## Usage: `var p := PerfProbe.new(); p.game = game; add_child(p)`.

## Real seconds between lines.
var every := 5.0
var game: Game
var _acc := 0.0
var _frames := 0
var _sum_ms := 0.0
var _worst_ms := 0.0
var _phys_sum := 0.0
var _proc_sum := 0.0
var _phys_worst := 0.0
var _last_us := 0
## Microseconds all nodes' _physics_process took since the last line.
static var _scripts_us := 0
static var _tick_start := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_us = Time.get_ticks_usec()
	# Two markers run first and last in every physics tick; the time between
	# them is every script's physics work.
	var first := _Mark.new()
	first.first = true
	first.process_physics_priority = -100000
	add_child(first)
	var last := _Mark.new()
	last.process_physics_priority = 100000
	add_child(last)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0
	_last_us = now
	_frames += 1
	_sum_ms += ms
	_worst_ms = maxf(_worst_ms, ms)
	var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_phys_sum += phys
	_phys_worst = maxf(_phys_worst, phys)
	_proc_sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_acc += ms / 1000.0
	if _acc < every:
		return
	var n := maxf(_frames, 1)
	print("PERF fps=%.0f frame_avg=%.1fms frame_worst=%.1fms process=%.2fms physics=%.2fms physics_worst=%.1fms scripts_physics_per_s=%.0fms draws=%d objects=%d nodes=%d zombies=%d night=%s" % [
		_frames / _acc, _sum_ms / n, _worst_ms, _proc_sum / n, _phys_sum / n, _phys_worst,
		_scripts_us / 1000.0 / _acc,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		game.zombies.size() if game else 0, game.is_night() if game else false])
	if game and game.sfx:
		print("PERF-AUDIO music_ready=%s loops=%s" % [game.sfx.music_ready(), game.sfx.loop_levels()])
	_scripts_us = 0
	_acc = 0.0
	_frames = 0
	_sum_ms = 0.0
	_worst_ms = 0.0
	_phys_sum = 0.0
	_proc_sum = 0.0
	_phys_worst = 0.0


class _Mark extends Node:
	var first := false

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _physics_process(_d: float) -> void:
		if first:
			PerfProbe._tick_start = Time.get_ticks_usec()
		else:
			PerfProbe._scripts_us += Time.get_ticks_usec() - PerfProbe._tick_start
