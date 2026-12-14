class_name DayNightCycle
extends RefCounted
## Day → night clock for the three-night run.
##
## Starts on day 1. Each day lasts [member day_seconds], each night
## [member night_seconds]. Surviving night [member nights_to_win] emits
## [signal run_won]. Pure logic: call [method advance] with a delta.

signal phase_changed(phase: Phase, night_index: int)
signal dusk_started(night_index: int)
signal run_won

enum Phase { DAY, NIGHT, WON }

var day_seconds: float
var night_seconds: float
var dusk_warning_seconds: float
var nights_to_win: int

var phase: Phase = Phase.DAY
## 1-based number of the coming (during DAY) or current (during NIGHT) night.
var night_index: int = 1
var time_left: float
var _dusk_announced := false


func _init(p_day: float = 150.0, p_night: float = 90.0, p_dusk: float = 30.0, p_nights: int = 3) -> void:
	day_seconds = p_day
	night_seconds = p_night
	dusk_warning_seconds = p_dusk
	nights_to_win = p_nights
	time_left = day_seconds


## Builds a cycle from the "cycle" block of [param b].
static func from_balance(b: Balance) -> DayNightCycle:
	return DayNightCycle.new(
		b.f("cycle.day_seconds", 150.0),
		b.f("cycle.night_seconds", 90.0),
		b.f("cycle.dusk_warning_seconds", 30.0),
		b.i("cycle.nights_to_win", 3))


## True during the last [member dusk_warning_seconds] of a day.
func is_dusk() -> bool:
	return phase == Phase.DAY and time_left <= dusk_warning_seconds


## 0 at the start of the phase, 1 at its end.
func phase_progress() -> float:
	var total := day_seconds if phase == Phase.DAY else night_seconds
	if total <= 0.0:
		return 1.0
	return clampf(1.0 - time_left / total, 0.0, 1.0)


## Advances the clock by [param delta] seconds, crossing as many phase
## boundaries as the delta covers.
func advance(delta: float) -> void:
	var remaining := delta
	while remaining > 0.0 and phase != Phase.WON:
		if remaining < time_left:
			time_left -= remaining
			remaining = 0.0
		else:
			remaining -= time_left
			time_left = 0.0
			_end_phase()
		if phase == Phase.DAY and not _dusk_announced and is_dusk():
			_dusk_announced = true
			dusk_started.emit(night_index)


## Skips the rest of the current phase (debug / tests).
func skip_phase() -> void:
	advance(time_left)


func _end_phase() -> void:
	if phase == Phase.DAY:
		phase = Phase.NIGHT
		time_left = night_seconds
		phase_changed.emit(phase, night_index)
	elif phase == Phase.NIGHT:
		if night_index >= nights_to_win:
			phase = Phase.WON
			time_left = 0.0
			phase_changed.emit(phase, night_index)
			run_won.emit()
		else:
			night_index += 1
			phase = Phase.DAY
			time_left = day_seconds
			_dusk_announced = false
			phase_changed.emit(phase, night_index)
