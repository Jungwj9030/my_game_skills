class_name Sfx
extends Node
## Procedural sound: every effect is synthesized at startup into an
## AudioStreamWAV, so the build needs no audio files yet. Replace a sound by
## dropping a file at res://assets/audio/sfx/<name>.wav or .ogg; it wins over
## the synthesized one.
##
## Usage: `game.sfx.play("gun", global_position)` (3D positional) or
## `game.sfx.play_ui("pickup")`. Loops: [method set_loop_volume]. Music
## stingers: [method play_sting].
##
## Effects play on the "SFX" bus and music on the "Music" bus, so the settings
## screen can turn each down ([SettingsApply]). The music itself is written
## by [MusicComposer] on a worker thread the first time (about 3 s); its
## loops fade in once ready. Everything synthesized is kept for the rest of
## the session, so restarting a run does not synthesize again.

const RATE := 22050
const POOL_SIZE := 32
## Looping beds, faded with [method set_loop_volume].
const LOOPS := ["rain", "drone", "heartbeat", "music_day", "music_night", "music_hunt", "music_boss", "generator"]
## Loops that are music (Music bus); the rest are effects.
const MUSIC := ["drone", "music_day", "music_night", "music_hunt", "music_boss"]

## Sounds synthesized this session (shared by every run).
static var _cache: Dictionary = {}
## Music from [MusicComposer] once its worker thread is done.
static var _music: Dictionary = {}
static var _music_task := -1

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _ui: Array[AudioStreamPlayer] = []
var _loops: Dictionary = {}
var _next := 0
var _rng := RandomNumberGenerator.new()
var _volume_db := 0.0
var _sting: AudioStreamPlayer
var _music_ready := false
## Online host: called as relay(method, args) for every sound friends should
## also hear (see [NetSync]). Empty offline.
var relay: Callable


func _ready() -> void:
	SettingsApply.ensure_buses()
	_rng.seed = 7
	if _cache.is_empty():
		_build_all()
		_cache = _streams
	else:
		_streams = _cache.duplicate()
	for k in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.max_distance = 45.0
		p.unit_size = 8.0
		p.bus = SettingsApply.SFX_BUS
		add_child(p)
		_pool.append(p)
	for k in 6:
		var u := AudioStreamPlayer.new()
		u.bus = SettingsApply.SFX_BUS
		add_child(u)
		_ui.append(u)
	_sting = AudioStreamPlayer.new()
	_sting.bus = SettingsApply.MUSIC_BUS
	add_child(_sting)
	for loop_name in LOOPS:
		var lp := AudioStreamPlayer.new()
		lp.volume_db = -80.0
		lp.bus = SettingsApply.MUSIC_BUS if MUSIC.has(loop_name) else SettingsApply.SFX_BUS
		add_child(lp)
		_loops[loop_name] = lp
		if _streams.has(loop_name):
			lp.stream = _streams[loop_name]
			lp.play()
	if _music.is_empty() and _music_task < 0:
		_music_task = WorkerThreadPool.add_task(_compose)
	_take_music()


static func _compose() -> void:
	var made := MusicComposer.build_all()
	for key in made:
		_music[key] = made[key]


func _process(_delta: float) -> void:
	if not _music_ready:
		_take_music()


## Starts the composed music once the worker thread has finished. The
## night, hunt and boss beds start together so they stay in step.
func _take_music() -> void:
	if _music_ready:
		return
	if _music_task >= 0:
		if not WorkerThreadPool.is_task_completed(_music_task):
			return
		WorkerThreadPool.wait_for_task_completion(_music_task)
		_music_task = -2
	if _music.is_empty():
		return
	_music_ready = true
	for key in _music:
		_streams[key] = _music[key]
	_load_overrides()
	for loop_name in ["music_day", "music_night", "music_hunt", "music_boss"]:
		var lp: AudioStreamPlayer = _loops[loop_name]
		lp.stream = _streams.get(loop_name)
		if lp.stream:
			lp.play()


## Current level (dB) of every loop that is not silent, for [PerfProbe].
func loop_levels() -> Dictionary:
	var out := {}
	for k in _loops:
		var lp: AudioStreamPlayer = _loops[k]
		if lp.volume_db > -79.0 and lp.playing:
			out[k] = snappedf(lp.volume_db, 0.1)
	return out


## True once the composed music can be heard.
func music_ready() -> bool:
	return _music_ready


## Plays music stinger [param sound] (sting_boss, sting_horde, sting_spotted)
## on the Music bus, cutting off any stinger already playing.
func play_sting(sound: String, volume_db: float = 0.0) -> void:
	if relay.is_valid():
		relay.call("play_sting", [sound, volume_db])
	if not _streams.has(sound):
		return
	_sting.stream = _streams[sound]
	_sting.volume_db = volume_db
	_sting.play()


## Plays [param sound] at 3D world position [param pos]. [param volume_db] is added
## to the sound's level; pitch is randomized by ±[param pitch_jitter].
func play(sound: String, pos: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.08) -> void:
	if relay.is_valid():
		relay.call("play", [sound, pos, volume_db, pitch_jitter])
	if not _streams.has(sound):
		return
	# Variants ("hit", "hit_2", "hit_3") are picked at random so repeats differ.
	var pick := sound
	var n := 1
	while _streams.has("%s_%d" % [sound, n + 1]):
		n += 1
	if n > 1:
		var k := _rng.randi_range(1, n)
		pick = sound if k == 1 else "%s_%d" % [sound, k]
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[pick]
	p.global_position = pos
	p.volume_db = volume_db + _volume_db
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	p.play()


## Plays [param sound] at [param pos] on this computer only (never sent to
## friends): for effects every player's game makes by itself, like a body
## hitting the ground.
func play_local(sound: String, pos: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.08) -> void:
	var rs := relay
	relay = Callable()
	play(sound, pos, volume_db, pitch_jitter)
	relay = rs


## Plays [param sound] without position (UI, stingers).
func play_ui(sound: String, volume_db: float = 0.0) -> void:
	if relay.is_valid() and sound != "click":
		relay.call("play_ui", [sound, volume_db])
	if not _streams.has(sound):
		return
	for u in _ui:
		if not u.playing:
			u.stream = _streams[sound]
			u.volume_db = volume_db
			u.play()
			return


## Fades loop [param loop_name] (one of [constant LOOPS]) toward
## [param volume_db]; -80 is silent.
func set_loop_volume(loop_name: String, volume_db: float, delta: float) -> void:
	var lp: AudioStreamPlayer = _loops.get(loop_name)
	if lp:
		lp.volume_db = move_toward(lp.volume_db, volume_db, 40.0 * delta)


## Sets loop [param loop_name]'s playback speed (the heartbeat quickens with fear).
func set_loop_pitch(loop_name: String, pitch: float) -> void:
	var lp: AudioStreamPlayer = _loops.get(loop_name)
	if lp:
		lp.pitch_scale = clampf(pitch, 0.3, 3.0)


# --- Synthesis -------------------------------------------------------------

func _build_all() -> void:
	_streams["swing"] = _make(0.16, func(t: float, _i: int) -> float:
		return _noise() * _env(t, 0.03, 0.16) * 0.5, 0.25)
	# Swing whooshes: band-passed noise that rises then falls (two variants
	# so repeats differ), a deeper slower one for heavy weapons.
	for v in 2:
		var top := 2.2 if v == 0 else 1.8
		_streams["whoosh" if v == 0 else "whoosh_2"] = _make(0.2, func(t: float, _i: int) -> float:
			var k := t / 0.2
			var amp := sin(clampf(k, 0.0, 1.0) * PI)
			return _noise() * amp * amp * 0.55 * (0.7 + 0.3 * sin(TAU * (top * 40.0) * t)), 0.18 + 0.1 * v)
	_streams["whoosh_heavy"] = _make(0.32, func(t: float, _i: int) -> float:
		var k := t / 0.32
		var amp := sin(clampf(k, 0.0, 1.0) * PI)
		return (_noise() * 0.6 + sin(TAU * 70.0 * t) * 0.3) * amp * amp * 0.7, 0.09)
	# Flesh: a short wet slap (noise burst with a falling low body).
	for v in 3:
		var f0 := 180.0 + v * 35.0
		_streams["flesh" if v == 0 else "flesh_%d" % (v + 1)] = _make(0.14, func(t: float, _i: int) -> float:
			var body := sin(TAU * lerpf(f0, 60.0, t / 0.14) * t) * _env(t, 0.001, 0.12)
			var wet := _noise() * _env(t, 0.001, 0.05) * (0.6 + 0.4 * sin(TAU * 330.0 * t))
			return clampf(body * 0.7 + wet * 0.8, -1.0, 1.0), 0.45)
	# Crack: a dry snap for heavy blows and kills (bone).
	_streams["crack"] = _make(0.12, func(t: float, _i: int) -> float:
		var snap := _noise() * _env(t, 0.0005, 0.03)
		var knock := sin(TAU * 900.0 * t) * _env(t, 0.0005, 0.05) * 0.4
		return clampf(snap * 1.2 + knock, -1.0, 1.0), 0.8)
	# A body hitting the ground.
	_streams["bodyfall"] = _make(0.3, func(t: float, _i: int) -> float:
		var thump := sin(TAU * lerpf(85.0, 40.0, t / 0.3) * t) * _env(t, 0.004, 0.28)
		var scuff := _noise() * _env(t, 0.002, 0.12) * 0.35
		return clampf(thump + scuff, -1.0, 1.0), 0.25)
	_streams["hit"] = _make(0.16, func(t: float, _i: int) -> float:
		var f := lerpf(140.0, 50.0, t / 0.16)
		return (sin(TAU * f * t) * 0.9 + _noise() * 0.35 * _env(t, 0.002, 0.04)) * _env(t, 0.002, 0.16), 0.5)
	_streams["kill"] = _make(0.35, func(t: float, _i: int) -> float:
		var f := lerpf(110.0, 40.0, t / 0.35)
		return (sin(TAU * f * t) + _noise() * 0.5) * _env(t, 0.003, 0.35) * 0.8, 0.35)
	_streams["gun"] = _make(0.45, func(t: float, _i: int) -> float:
		var crack := _noise() * _env(t, 0.001, 0.09)
		var boom := sin(TAU * lerpf(90.0, 35.0, t / 0.45) * t) * _env(t, 0.002, 0.45)
		return clampf(crack * 1.2 + boom * 0.9, -1.0, 1.0), 0.7)
	_streams["empty"] = _make(0.06, func(t: float, _i: int) -> float:
		return sin(TAU * 1800.0 * t) * _env(t, 0.001, 0.05) * 0.4, 1.0)
	_streams["groan"] = _make(0.9, func(t: float, _i: int) -> float:
		var f := 85.0 + 12.0 * sin(TAU * 5.0 * t) + 20.0 * t
		return _saw(f * t) * _env(t, 0.15, 0.9) * 0.45, 0.12)
	_streams["groan2"] = _make(1.1, func(t: float, _i: int) -> float:
		var f := 120.0 - 30.0 * t + 8.0 * sin(TAU * 7.0 * t)
		return (_saw(f * t) * 0.7 + _noise() * 0.15) * _env(t, 0.2, 1.1) * 0.45, 0.1)
	_streams["groan_2"] = _make(1.3, func(t: float, _i: int) -> float:
		var f := 70.0 + 18.0 * sin(TAU * 3.0 * t) + 10.0 * sin(TAU * 17.0 * t)
		var gurgle := 0.55 + 0.45 * sin(TAU * 29.0 * t + sin(TAU * 7.0 * t) * 3.0)
		return (_saw(f * t) * 0.7 + _noise() * 0.25) * gurgle * _env(t, 0.25, 1.3) * 0.5, 0.1)
	_streams["scream"] = _make(1.2, func(t: float, _i: int) -> float:
		var f := 620.0 + 260.0 * t + 40.0 * sin(TAU * 9.0 * t)
		return (_saw(f * t) * 0.6 + _noise() * 0.4) * _env(t, 0.05, 1.2) * 0.7, 0.45)
	_streams["hammer"] = _make(0.12, func(t: float, _i: int) -> float:
		return (sin(TAU * 230.0 * t) * 0.8 + _noise() * 0.6) * _env(t, 0.001, 0.1), 0.6)
	_streams["thud"] = _make(0.2, func(t: float, _i: int) -> float:
		return (sin(TAU * lerpf(120.0, 60.0, t / 0.2) * t) + _noise() * 0.3) * _env(t, 0.002, 0.2) * 0.9, 0.3)
	_streams["break"] = _make(0.6, func(t: float, _i: int) -> float:
		var crack := _noise() * _env(t, 0.001, 0.25) * (0.6 + 0.4 * sin(TAU * 31.0 * t))
		var thud := sin(TAU * lerpf(100.0, 40.0, t / 0.6) * t) * _env(t, 0.003, 0.6)
		return clampf(crack + thud, -1.0, 1.0), 0.5)
	_streams["pickup"] = _make(0.22, func(t: float, _i: int) -> float:
		var f := 880.0 if t < 0.09 else 1320.0
		return sin(TAU * f * t) * _env(fmod(t, 0.11), 0.004, 0.11) * 0.35, 1.0)
	_streams["search"] = _make(0.3, func(t: float, _i: int) -> float:
		return _noise() * _env(t, 0.02, 0.3) * 0.25 * (0.5 + 0.5 * sin(TAU * 18.0 * t)), 0.3)
	_streams["hurt"] = _make(0.22, func(t: float, _i: int) -> float:
		var f := lerpf(220.0, 150.0, t / 0.22)
		return (_saw(f * t) * 0.6 + _noise() * 0.3) * _env(t, 0.005, 0.22) * 0.6, 0.35)
	_streams["down"] = _make(0.9, func(t: float, _i: int) -> float:
		var f := lerpf(330.0, 110.0, t / 0.9)
		return sin(TAU * f * t) * _env(t, 0.01, 0.9) * 0.5, 1.0)
	# Female takes of the survivor voice (Survivor.voice): same shape, higher.
	_streams["hurt_f"] = _make(0.22, func(t: float, _i: int) -> float:
		var f := lerpf(360.0, 250.0, t / 0.22)
		return (_saw(f * t) * 0.5 + sin(TAU * f * 2.0 * t) * 0.15 + _noise() * 0.22) * _env(t, 0.005, 0.22) * 0.6, 0.45)
	_streams["down_f"] = _make(0.9, func(t: float, _i: int) -> float:
		var f := lerpf(520.0, 190.0, t / 0.9)
		return sin(TAU * f * t) * _env(t, 0.01, 0.9) * 0.5, 1.0)
	_streams["revive"] = _make(0.6, func(t: float, _i: int) -> float:
		var n := [523.0, 659.0, 784.0]
		var k := mini(int(t / 0.15), 2)
		return sin(TAU * n[k] * t) * _env(t - k * 0.15, 0.005, 0.3) * 0.35, 1.0)
	_streams["night"] = _make(3.0, func(t: float, _i: int) -> float:
		var s := 0.0
		for f in [65.0, 98.5, 131.7, 174.3]:
			s += sin(TAU * f * t) / 4.0
		return s * _env(t, 0.01, 3.0) * 0.9, 1.0)
	_streams["dawn"] = _make(2.5, func(t: float, _i: int) -> float:
		var s := 0.0
		for f in [261.6, 329.6, 392.0, 523.3]:
			s += sin(TAU * f * t) / 4.0
		return s * _env(t, 0.4, 2.5) * 0.7, 1.0)
	_streams["warning"] = _make(0.8, func(t: float, _i: int) -> float:
		var f := 440.0 if fmod(t, 0.4) < 0.2 else 349.0
		return sin(TAU * f * t) * _env(fmod(t, 0.4), 0.01, 0.38) * 0.3, 1.0)
	_streams["rain"] = _make_loop(2.0, func(_t: float, _i: int) -> float:
		return _noise() * 0.35, 0.18)
	# Dread bed: a low beating minor second, a tritone above it breathing in
	# and out, and a dark rumble of noise (every partial fits the 4 s loop).
	_streams["drone"] = _make_loop(4.0, func(t: float, _i: int) -> float:
		var swell := 0.6 + 0.4 * sin(TAU * 0.25 * t)
		var low := sin(TAU * 55.0 * t) + sin(TAU * 58.25 * t) * 0.8
		var tri := sin(TAU * 77.75 * t) * 0.35 * swell
		return (low * 0.24 + tri * 0.3 + _noise() * 0.12) * 0.9, 0.35)
	_streams["heartbeat"] = _make_loop(0.8, func(t: float, _i: int) -> float:
		var a := _env(t, 0.005, 0.12) + _env(t - 0.22, 0.005, 0.12) * 0.7
		return sin(TAU * 52.0 * t) * a * 0.9, 1.0)
	_streams["generator"] = _make_loop(1.0, func(t: float, _i: int) -> float:
		var chug := 0.6 + 0.4 * sin(TAU * 12.0 * t)
		return (_saw(48.0 * t) * 0.5 + sin(TAU * 96.0 * t) * 0.3 + _noise() * 0.1) * chug * 0.5, 0.3)
	_streams["thunder"] = _make(3.2, func(t: float, _i: int) -> float:
		var crack := _noise() * _env(t, 0.005, 0.25) * 0.8
		var roll := _noise() * _env(t - 0.15, 0.3, 3.0) * (0.75 + 0.25 * sin(TAU * 3.0 * t))
		return crack + roll, 0.05)
	_streams["radio"] = _make(0.9, func(t: float, _i: int) -> float:
		var hiss := _noise() * 0.4 * (0.6 + 0.4 * sin(TAU * 13.0 * t))
		return (hiss + sin(TAU * 1250.0 * t) * 0.15 * _env(t, 0.0, 0.08)) * _env(t, 0.02, 0.9), 0.6)
	_build_extra()
	_build_fear()
	_build_korea()
	_load_overrides()


## Variants, footsteps, shotgun, trap, crafting and UI click.
func _build_extra() -> void:
	_streams["hit_2"] = _make(0.14, func(t: float, _i: int) -> float:
		var f := lerpf(180.0, 70.0, t / 0.14)
		return (sin(TAU * f * t) * 0.7 + _noise() * 0.5 * _env(t, 0.001, 0.05)) * _env(t, 0.002, 0.14), 0.45)
	_streams["hit_3"] = _make(0.18, func(t: float, _i: int) -> float:
		var f := lerpf(120.0, 45.0, t / 0.18)
		return (sin(TAU * f * t) + _noise() * 0.25) * _env(t, 0.003, 0.18) * 0.9, 0.4)
	_streams["kill_2"] = _make(0.4, func(t: float, _i: int) -> float:
		var splat := _noise() * _env(t, 0.002, 0.18) * 0.8
		return (splat + sin(TAU * lerpf(90.0, 35.0, t / 0.4) * t) * _env(t, 0.004, 0.4) * 0.7), 0.3)
	_streams["swing_2"] = _make(0.2, func(t: float, _i: int) -> float:
		return _noise() * _env(t, 0.05, 0.2) * 0.45, 0.18)
	_streams["shotgun"] = _make(0.7, func(t: float, _i: int) -> float:
		var crack := _noise() * _env(t, 0.001, 0.14)
		var boom := sin(TAU * lerpf(70.0, 28.0, t / 0.7) * t) * _env(t, 0.002, 0.7)
		var tail := _noise() * _env(t, 0.05, 0.7) * 0.2
		return clampf(crack * 1.4 + boom * 1.1 + tail, -1.0, 1.0), 0.6)
	_streams["step"] = _make(0.12, func(t: float, _i: int) -> float:
		return (_noise() * 0.6 * _env(t, 0.002, 0.08) + sin(TAU * 70.0 * t) * _env(t, 0.002, 0.1) * 0.5), 0.35)
	_streams["step_2"] = _make(0.13, func(t: float, _i: int) -> float:
		return (_noise() * 0.5 * _env(t, 0.004, 0.1) + sin(TAU * 60.0 * t) * _env(t, 0.003, 0.12) * 0.5), 0.3)
	_streams["trap"] = _make(0.3, func(t: float, _i: int) -> float:
		var ring := sin(TAU * 1250.0 * t) * 0.4 + sin(TAU * 1870.0 * t) * 0.25
		return (ring * _env(t, 0.001, 0.3) + _noise() * _env(t, 0.001, 0.05)), 0.8)
	_streams["craft"] = _make(0.5, func(t: float, _i: int) -> float:
		var k := fmod(t, 0.12)
		return (sin(TAU * 900.0 * t) * 0.3 + _noise() * 0.5) * _env(k, 0.001, 0.08) * (1.0 if t < 0.36 else 0.0), 0.7)
	_streams["chainsaw"] = _make(0.14, func(t: float, _i: int) -> float:
		var buzz := signf(sin(TAU * 95.0 * t)) * 0.4 + sin(TAU * 190.0 * t) * 0.3
		return (buzz + _noise() * 0.35) * _env(t, 0.005, 0.14) * 0.7, 0.2)
	_streams["crossbow"] = _make(0.22, func(t: float, _i: int) -> float:
		var twang := sin(TAU * lerpf(320.0, 180.0, t / 0.22) * t) * _env(t, 0.001, 0.22)
		return twang * 0.6 + _noise() * _env(t, 0.001, 0.03) * 0.4, 0.4)
	_streams["flame"] = _make(0.2, func(t: float, _i: int) -> float:
		return _noise() * _env(t, 0.02, 0.2) * 0.45, 0.06)
	_streams["fire"] = _make(1.2, func(t: float, _i: int) -> float:
		var crackle := _noise() * (0.3 + 0.7 * float(_rng.randf() < 0.04))
		return crackle * _env(t, 0.05, 1.2) * 0.5, 0.1)
	_streams["glass"] = _make(0.4, func(t: float, _i: int) -> float:
		var ring := sin(TAU * 2600.0 * t) * 0.3 + sin(TAU * 3900.0 * t) * 0.2
		return (ring * _env(t, 0.001, 0.25) + _noise() * _env(t, 0.001, 0.1) * 0.8), 0.9)
	_streams["pop"] = _make(0.18, func(t: float, _i: int) -> float:
		return (_noise() * _env(t, 0.001, 0.06) * 1.2 + sin(TAU * 160.0 * t) * _env(t, 0.001, 0.18) * 0.5), 0.6)
	_streams["horde"] = _make(1.6, func(t: float, _i: int) -> float:
		var a := sin(TAU * (80.0 + 12.0 * sin(TAU * 3.0 * t)) * t) * 0.5 + sin(TAU * 123.0 * t) * 0.25
		return (a + _noise() * 0.25) * _env(t, 0.3, 1.6) * 0.8, 0.3)
	_streams["ping"] = _make(0.35, func(t: float, _i: int) -> float:
		var f := 880.0 if t < 0.12 else 1320.0
		return sin(TAU * f * t) * _env(fmod(t, 0.12), 0.002, 0.2) * 0.4, 1.0)
	_streams["click"] = _make(0.05, func(t: float, _i: int) -> float:
		return sin(TAU * 1400.0 * t) * _env(t, 0.001, 0.04) * 0.35, 1.0)


## Zombie fear: the crouch hiss before a lunge, the dive, the grab and bites,
## a ragged breath close by, the snarl of a zombie that just saw you, the
## shriek of one rising from a body, two horror stings, and far-off sounds of
## a dying city (a scream, an air-raid siren, a crash, a dog, a wail).
func _build_fear() -> void:
	_streams["hiss"] = _make(0.5, func(t: float, _i: int) -> float:
		var rasp := _noise() * (0.7 + 0.3 * sin(TAU * 31.0 * t))
		return rasp * _env(t, 0.06, 0.5) * 0.7, 0.55)
	_streams["lunge"] = _make(0.55, func(t: float, _i: int) -> float:
		var f := 260.0 - 140.0 * t / 0.55 + 25.0 * sin(TAU * 11.0 * t)
		return clampf((_saw(f * t) * 0.8 + _noise() * 0.5) * _env(t, 0.02, 0.55), -1.0, 1.0), 0.3)
	_streams["snarl"] = _make(0.8, func(t: float, _i: int) -> float:
		var f := 95.0 + 30.0 * sin(TAU * 4.0 * t) + 60.0 * _env(t, 0.1, 0.8)
		var growl := _saw(f * t) * (0.6 + 0.4 * sin(TAU * 23.0 * t))
		return clampf((growl + _noise() * 0.35) * _env(t, 0.05, 0.8) * 0.85, -1.0, 1.0), 0.22)
	_streams["breath"] = _make(0.9, func(t: float, _i: int) -> float:
		var ins := _env(t, 0.25, 0.4)
		var outs := _env(t - 0.42, 0.08, 0.46)
		var rattle := 0.6 + 0.4 * sin(TAU * 38.0 * t)
		return _noise() * (ins * 0.35 + outs * 0.6) * rattle, 0.2)
	_streams["grab"] = _make(0.7, func(t: float, _i: int) -> float:
		var thump := sin(TAU * lerpf(110.0, 45.0, t / 0.3) * t) * _env(t, 0.002, 0.3)
		var roar := (_saw((140.0 + 40.0 * sin(TAU * 9.0 * t)) * t) * 0.6 + _noise() * 0.5) * _env(t - 0.05, 0.05, 0.65)
		return clampf(thump * 0.9 + roar * 0.8, -1.0, 1.0), 0.3)
	_streams["bite"] = _make(0.35, func(t: float, _i: int) -> float:
		var crunch := _noise() * _env(t, 0.001, 0.08) * 1.1
		var wet := _noise() * _env(t - 0.06, 0.01, 0.25) * (0.5 + 0.5 * sin(TAU * 60.0 * t)) * 0.6
		var body := sin(TAU * lerpf(160.0, 60.0, t / 0.35) * t) * _env(t, 0.002, 0.2) * 0.5
		return clampf(crunch + wet + body, -1.0, 1.0), 0.5)
	_streams["shove"] = _make(0.3, func(t: float, _i: int) -> float:
		return (sin(TAU * lerpf(150.0, 60.0, t / 0.3) * t) * 0.8 + _noise() * 0.4) * _env(t, 0.003, 0.3), 0.35)
	_streams["struggle"] = _make(0.18, func(t: float, _i: int) -> float:
		var grunt := _saw(lerpf(210.0, 170.0, t / 0.18) * t) * 0.5 + _noise() * 0.3
		return grunt * _env(t, 0.01, 0.18) * 0.7, 0.3)
	_streams["shriek"] = _make(1.0, func(t: float, _i: int) -> float:
		var f := 900.0 - 300.0 * t + 70.0 * sin(TAU * 13.0 * t)
		var f2 := f * 1.06
		return clampf((_saw(f * t) * 0.45 + _saw(f2 * t) * 0.35 + _noise() * 0.45) * _env(t, 0.01, 1.0) * 0.85, -1.0, 1.0), 0.5)
	# Stings: a stabbed cluster of close dissonant tones, then a low boom.
	_streams["sting_ambush"] = _make(1.8, func(t: float, _i: int) -> float:
		var cl := 0.0
		for f in [622.0, 659.0, 698.0, 932.0]:
			cl += _saw(f * t) * 0.18
		var boom := sin(TAU * lerpf(70.0, 30.0, minf(t / 1.2, 1.0)) * t) * _env(t, 0.004, 1.6)
		return clampf(cl * _env(t, 0.003, 1.1) + boom * 0.8 + _noise() * _env(t, 0.001, 0.1) * 0.6, -1.0, 1.0), 0.6)
	_streams["sting_grab"] = _make(1.2, func(t: float, _i: int) -> float:
		var cl := 0.0
		for f in [233.0, 247.0, 349.0]:
			cl += _saw(f * t * (1.0 + 0.04 * t)) * 0.22
		var boom := sin(TAU * lerpf(60.0, 28.0, minf(t, 1.0)) * t) * _env(t, 0.003, 1.1)
		return clampf(cl * _env(t, 0.002, 0.9) + boom * 0.9, -1.0, 1.0), 0.5)
	# Far away (heavily low-passed: distance swallows the top).
	_streams["far_scream"] = _make(2.0, func(t: float, _i: int) -> float:
		var f := 700.0 + 120.0 * sin(TAU * 0.8 * t) - 160.0 * t
		return (_saw(f * t) * 0.5 + _noise() * 0.3) * _env(t, 0.15, 2.0) * 0.6, 0.12)
	_streams["far_siren"] = _make(6.0, func(t: float, _i: int) -> float:
		# 민방위 사이렌: a slow rise and fall.
		# Pitch 410 - 80·cos(2πt/6) Hz; its phase is the integral of that.
		var ph := 410.0 * t - 80.0 * 6.0 / TAU * sin(TAU * t / 6.0)
		return (sin(TAU * ph) * 0.6 + sin(TAU * ph * 2.0) * 0.2) * _env(t, 1.0, 6.0) * 0.5, 0.25)
	_streams["far_bang"] = _make(2.4, func(t: float, _i: int) -> float:
		var crash := _noise() * _env(t, 0.002, 0.5)
		var metal := (sin(TAU * 410.0 * t) * 0.3 + sin(TAU * 587.0 * t) * 0.2) * _env(t, 0.002, 1.6)
		var rumble := sin(TAU * 42.0 * t) * _env(t, 0.01, 2.4) * 0.6
		return clampf(crash * 0.7 + metal + rumble, -1.0, 1.0), 0.15)
	_streams["far_dog"] = _make(1.6, func(t: float, _i: int) -> float:
		var k := fmod(t, 0.5)
		var f := 520.0 - 220.0 * k / 0.5
		return (_saw(f * t) * 0.5 + _noise() * 0.2) * _env(k, 0.01, 0.22) * (1.0 if t < 1.5 else 0.0) * 0.6, 0.15)
	_streams["far_wail"] = _make(3.0, func(t: float, _i: int) -> float:
		var f := 300.0 + 60.0 * sin(TAU * 0.5 * t) + 6.0 * sin(TAU * 6.0 * t)
		return (sin(TAU * f * t) * 0.5 + _saw(f * 0.5 * t) * 0.2) * _env(t, 0.6, 3.0) * 0.55, 0.2)


## Sounds of Korean daily life turned eerie: the phone's 재난문자 alarm,
## the apartment office's 딩동댕동 before an announcement, a rest-stop
## chime, a subway arrival melody and a ship's horn over the harbour.
func _build_korea() -> void:
	# 재난문자 (wireless emergency alert): two harsh tones together,
	# pulsing, over a phone's buzz.
	_streams["cbs_alert"] = _make(2.4, func(t: float, _i: int) -> float:
		var gate := 1.0 if fmod(t, 0.6) < 0.45 else 0.0
		var tone := (signf(sin(TAU * 853.0 * t)) * 0.5 + signf(sin(TAU * 960.0 * t)) * 0.5) * 0.28
		var buzz := sin(TAU * 170.0 * t) * 0.15 * (0.5 + 0.5 * signf(sin(TAU * 4.0 * t)))
		return (tone * gate + buzz) * _env(t, 0.01, 2.4), 0.9)
	_streams["pa_apartment"] = _bells([392.0, 493.9, 587.3, 784.0], 0.42, 0.35)
	_streams["pa_chime"] = _bells([523.3, 659.3, 784.0], 0.36, 0.3)
	_streams["subway_chime"] = _bells([659.3, 784.0, 880.0, 784.0, 1046.5], 0.22, 0.28)
	_streams["ship_horn"] = _make(3.2, func(t: float, _i: int) -> float:
		var body := sin(TAU * 98.0 * t) * 0.6 + sin(TAU * 147.0 * t) * 0.35 + _saw(98.0 * t) * 0.2
		return body * _env(t, 0.25, 3.2) * 0.6, 0.12)


## Bell notes [param notes] (Hz) one after another every [param step] s.
func _bells(notes: Array, step: float, amp: float) -> AudioStreamWAV:
	var length := step * notes.size() + 1.2
	return _make(length, func(t: float, _i: int) -> float:
		var s := 0.0
		for k in notes.size():
			var dt := t - k * step
			if dt < 0.0:
				break
			var f: float = notes[k]
			s += (sin(TAU * f * dt) + sin(TAU * f * 2.01 * dt) * 0.3 + sin(TAU * f * 3.0 * dt) * 0.08) * exp(-dt * 2.6)
		return s * amp * minf(t * 200.0, 1.0), 1.0)


## A file at res://assets/audio/sfx/<name>.wav|ogg (or music/<name>.ogg for
## the music) replaces the synthesized sound.
func _load_overrides() -> void:
	for key in _streams.keys():
		for dir in ["sfx", "music"]:
			for ext in ["wav", "ogg"]:
				var path := "res://assets/audio/%s/%s.%s" % [dir, key, ext]
				if ResourceLoader.exists(path):
					_streams[key] = load(path)


func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


func _saw(phase: float) -> float:
	return 2.0 * (phase - floorf(phase + 0.5))


## Attack/decay envelope: 0 → 1 over [param attack], then down to 0 at [param length].
func _env(t: float, attack: float, length: float) -> float:
	if t < 0.0 or t > length:
		return 0.0
	if t < attack:
		return t / attack
	return pow(1.0 - (t - attack) / maxf(length - attack, 0.0001), 2.0)


## Renders [param gen](t, i) for [param seconds], through a one-pole low-pass
## with coefficient [param lp] (1 = no filtering).
func _render(seconds: float, gen: Callable, lp: float) -> PackedByteArray:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var y := 0.0
	for i in n:
		var x: float = gen.call(float(i) / RATE, i)
		y += (x - y) * lp
		data.encode_s16(i * 2, int(clampf(y, -1.0, 1.0) * 30000.0))
	return data


func _make(seconds: float, gen: Callable, lp: float) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = _render(seconds, gen, lp)
	return w


func _make_loop(seconds: float, gen: Callable, lp: float) -> AudioStreamWAV:
	var w := _make(seconds, gen, lp)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(seconds * RATE)
	return w
