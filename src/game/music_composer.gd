class_name MusicComposer
extends RefCounted
## Writes the game's music in code (no audio files, nothing to license): a
## few small synthesized instruments (Karplus-Strong pluck, detuned-saw pad
## with optional tremolo, short bowed-string strokes, sine bass, drums, brass)
## placed on a timeline by note lists, rendered into seamless loops. Notes
## running past the end wrap to the start, so each loop joins without a click.
##
## The score is written to feel hunted: a running ostinato on 3-3-2 accents,
## a heartbeat kick, a ticking clock and minor-second clusters that never
## resolve. Night and boss beds rise through their last bar into the loop.
##
## Beds ([method build_all]):
## [br]- music_day: A-minor guitar ostinato with a heartbeat and a clock tick,
##   strings creeping in over the second half (100 BPM, 8 bars)
## [br]- music_night: D-minor running strings, heartbeat and tremolo clusters
##   (120 BPM, 8 bars)
## [br]- music_hunt: taiko, snare and brass for the same 8 night bars, layered
##   on top of music_night as zombies close in (same length, so they stay in step)
## [br]- music_boss: double kick, a 16th-note riff and braams for the 거인
##   (138 BPM, 8 bars)
## [br]Stingers: sting_boss (the 거인 appears), sting_horde (a group arrives),
## sting_spotted (I was seen at night).
##
## Usage: `var streams := MusicComposer.build_all()` (a few seconds of work:
## run it on a worker thread, see [Sfx]).

const RATE := 22050

var _buf: PackedFloat32Array
var _len := 0
var _loop := true
var _rng := RandomNumberGenerator.new()


## Every bed and stinger by name.
static func build_all() -> Dictionary:
	var out := {}
	var c := MusicComposer.new()
	out["music_day"] = c._day()
	out["music_night"] = c._night()
	out["music_hunt"] = c._hunt()
	out["music_boss"] = c._boss()
	out["sting_boss"] = c._sting_boss()
	out["sting_horde"] = c._sting_horde()
	out["sting_spotted"] = c._sting_spotted()
	return out


## Frequency of MIDI note [param m] (69 = A4 = 440 Hz).
static func freq(m: float) -> float:
	return 440.0 * pow(2.0, (m - 69.0) / 12.0)


func _begin(seconds: float, loop: bool) -> void:
	_len = int(seconds * RATE)
	_buf = PackedFloat32Array()
	_buf.resize(_len)
	_loop = loop
	_rng.seed = 11


func _put(i: int, v: float) -> void:
	if _loop:
		_buf[i % _len] += v
	elif i < _len:
		_buf[i] += v


## Normalises to [param peak] and packs into a 16-bit WAV. [param drive]
## above 1 squeezes the loudest hits through a soft clip first (tanh), so the
## whole piece sits louder and denser at the same peak.
func _finish(peak: float = 0.85, drive: float = 1.0) -> AudioStreamWAV:
	var top := 0.0001
	for v in _buf:
		top = maxf(top, absf(v))
	var g := 1.0 / top
	var shape := 1.0 / tanh(drive) if drive > 1.0 else 1.0
	var data := PackedByteArray()
	data.resize(_len * 2)
	for i in _len:
		var x := _buf[i] * g
		if drive > 1.0:
			x = tanh(x * drive) * shape
		data.encode_s16(i * 2, int(clampf(x * peak, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if _loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = _len
	return w


# --- Instruments ---------------------------------------------------------------

## Plucked string (Karplus-Strong): a noise burst ringing through a delay
## line tuned to the note. [param bright] 0…1 = darker…brighter.
func pluck(t: float, m: float, dur: float, vol: float, bright: float = 0.5) -> void:
	var n := maxi(int(RATE / freq(m)), 2)
	var line := PackedFloat32Array()
	line.resize(n)
	for k in n:
		line[k] = _rng.randf_range(-1.0, 1.0)
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var damp := lerpf(0.4, 0.5, bright)
	var decay := 0.996
	var idx := 0
	for i in total:
		var a := line[idx]
		var b := line[(idx + 1) % n]
		line[idx] = (a * (1.0 - damp) + b * damp) * decay
		var fade := 1.0 if i < total - 2000 else float(total - i) / 2000.0
		_put(start + i, a * vol * fade)
		idx = (idx + 1) % n


## Soft pad: three detuned saws through a low-pass, slow swell in and out.
## [param trem_hz] above 0 chops it into bowed tremolo at that many strokes a
## second (strings shivering).
func pad(t: float, m: float, dur: float, vol: float, attack: float = 0.8, cutoff: float = 0.08, trem_hz: float = 0.0) -> void:
	var f := freq(m) / RATE
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var y := 0.0
	var p0 := 0.0
	var p1 := 0.3
	var p2 := 0.6
	var att := attack * RATE
	for i in total:
		p0 += f
		p1 += f * 1.006
		p2 += f * 0.994
		p0 -= floorf(p0)
		p1 -= floorf(p1)
		p2 -= floorf(p2)
		y += ((p0 + p1 + p2) * 0.6667 - 1.0 - y) * cutoff
		var env := minf(minf(i / att, (total - i) / att), 1.0)
		if trem_hz > 0.0:
			env *= 0.3 + 0.7 * absf(sin(PI * trem_hz * float(i) / RATE))
		_put(start + i, y * vol * env)


## Sine bass with a short pluck of harmonics at the start.
func bass(t: float, m: float, dur: float, vol: float) -> void:
	var f := freq(m)
	var start := int(t * RATE)
	var total := int(dur * RATE)
	for i in total:
		var tt := float(i) / RATE
		var env := minf(tt / 0.01, 1.0) * pow(maxf(1.0 - tt / dur, 0.0), 1.5)
		var v := sin(TAU * f * tt) + 0.3 * sin(TAU * f * 2.0 * tt) * exp(-tt * 12.0)
		_put(start + i, v * env * vol)


## Bass drum: a sine sweeping down fast.
func kick(t: float, vol: float, low: float = 45.0) -> void:
	var start := int(t * RATE)
	var ph := 0.0
	for i in int(0.45 * RATE):
		var tt := float(i) / RATE
		var f := low + 90.0 * exp(-tt * 30.0)
		ph += f / RATE
		_put(start + i, sin(TAU * ph) * exp(-tt * 7.0) * vol)


## Taiko-like drum: a lower, longer tom with a slap of noise.
func taiko(t: float, vol: float, pitch: float = 70.0) -> void:
	var start := int(t * RATE)
	var ph := 0.0
	var y := 0.0
	for i in int(0.8 * RATE):
		var tt := float(i) / RATE
		var f := pitch + 60.0 * exp(-tt * 18.0)
		ph += f / RATE
		y += (_rng.randf_range(-1.0, 1.0) - y) * 0.3
		_put(start + i, (sin(TAU * ph) * exp(-tt * 4.5) + y * exp(-tt * 40.0) * 0.6) * vol)


## Tick / closed hat: a short burst of bright noise.
func tick(t: float, vol: float, length: float = 0.04) -> void:
	var start := int(t * RATE)
	var prev := 0.0
	for i in int(length * RATE):
		var n := _rng.randf_range(-1.0, 1.0)
		_put(start + i, (n - prev) * 0.5 * exp(-float(i) / RATE / length * 4.0) * vol)
		prev = n


## Brass-like stab: stacked saws whose filter opens then closes.
func brass(t: float, notes: Array, dur: float, vol: float) -> void:
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var n := notes.size()
	var fs := PackedFloat32Array()
	var ph := PackedFloat32Array()
	for k in n:
		fs.append(freq(float(notes[k])) / RATE)
		ph.append(0.0)
	var y := 0.0
	var inv_n := 2.0 / n
	for i in total:
		var tt := float(i) / RATE
		var s := 0.0
		for k in n:
			var p := ph[k] + fs[k]
			p -= floorf(p)
			ph[k] = p
			s += p
		var open := 0.05 + 0.25 * exp(-tt * 5.0)
		y += (s * inv_n - 1.0 - y) * open
		var env := minf(tt / 0.02, 1.0) * pow(maxf(1.0 - tt / dur, 0.0), 0.8)
		_put(start + i, y * env * vol)


## Rising noise "whoosh" that ends at [param t] + [param dur].
func swell(t: float, dur: float, vol: float) -> void:
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var y := 0.0
	for i in total:
		var k := float(i) / total
		y += (_rng.randf_range(-1.0, 1.0) - y) * lerpf(0.02, 0.4, k)
		_put(start + i, y * k * k * vol)


## Short bowed-string stroke (spiccato): two detuned saws with a bright bite
## that closes fast. Played in runs, it drives the night bed.
func spic(t: float, m: float, dur: float, vol: float, bright: float = 0.3) -> void:
	var f := freq(m) / RATE
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var p0 := 0.0
	var p1 := 0.5
	var y := 0.0
	for i in total:
		var tt := float(i) / RATE
		p0 += f
		p1 += f * 1.007
		p0 -= floorf(p0)
		p1 -= floorf(p1)
		y += (p0 + p1 - 1.0 - y) * (0.04 + bright * exp(-tt * 30.0))
		var env := minf(tt / 0.004, 1.0) * pow(maxf(1.0 - tt / dur, 0.0), 2.0)
		_put(start + i, y * env * vol)


## Snare: a crack of filtered noise over a short tone.
func snare(t: float, vol: float, length: float = 0.2) -> void:
	var start := int(t * RATE)
	var y := 0.0
	for i in int(length * RATE):
		var tt := float(i) / RATE
		y += (_rng.randf_range(-1.0, 1.0) - y) * 0.55
		var tone := sin(TAU * 185.0 * tt) * exp(-tt * 35.0)
		_put(start + i, (y * exp(-tt * 18.0) + tone * 0.6) * vol)


## A saw sliding from note [param m0] to [param m1] while it grows louder:
## the rise that pulls a loop back to its start.
func sweep(t: float, dur: float, m0: float, m1: float, vol: float) -> void:
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var ph := 0.0
	var y := 0.0
	for i in total:
		var k := float(i) / total
		ph += freq(lerpf(m0, m1, k)) / RATE
		ph -= floorf(ph)
		y += (ph * 2.0 - 1.0 - y) * lerpf(0.03, 0.2, k)
		_put(start + i, y * k * k * vol)


# --- Pieces ------------------------------------------------------------------

## 3-3-2 accents for a bar of 16ths: strong on 1, the "and" of 2, and 4.
const ACCENT := [1.0, 0.45, 0.55, 0.9, 0.45, 0.55, 0.9, 0.45, 0.55, 0.45, 0.6, 0.9, 0.45, 0.55, 0.9, 0.5]


## A heartbeat: lub-dub on the kick.
func _heart(t: float, vol: float) -> void:
	kick(t, vol, 42.0)
	kick(t + 0.17, vol * 0.7, 46.0)


func _day() -> AudioStreamWAV:
	var beat := 60.0 / 100.0
	var bar := beat * 4.0
	_begin(bar * 8.0, true)
	# Am | Am | F | F | Dm | Dm | E | E  — roots, and the guitar's 8-note cell
	# over each (a flat second on the 5th eighth keeps it from settling).
	var roots := [45, 45, 41, 41, 38, 38, 40, 40]
	var cell := [12, 12, 15, 12, 13, 12, 19, 12]
	for b in 8:
		var t0 := b * bar
		var r: int = roots[b]
		for e in 8:
			var acc := 1.0 if e == 0 or e == 3 or e == 6 else 0.6
			pluck(t0 + e * beat * 0.5, float(r + cell[e]), beat * 0.7, 0.16 * acc, 0.2)
		bass(t0, r - 12, beat * 1.4, 0.38)
		bass(t0 + beat * 1.5, r - 12, beat * 1.0, 0.22)
		bass(t0 + beat * 3.0, r - 12, beat * 1.0, 0.25)
		_heart(t0, 0.32 if b < 4 else 0.42)
		for q in 4:
			tick(t0 + q * beat, 0.06 if q % 2 == 0 else 0.1, 0.025)
		if b >= 4:
			tick(t0 + beat * 2.5, 0.05, 0.02)
			tick(t0 + beat * 3.5, 0.05, 0.02)
	# A low A that never lets go, two halves overlapping through the loop.
	for half in 2:
		for m in [33, 45]:
			pad(half * bar * 4.0, float(m), bar * 4.0 + 1.5, 0.14, 1.2, 0.04)
	# Strings creep in: a minor-second shiver over the second half.
	pad(bar * 4.0, 69.0, bar * 2.0, 0.08, bar, 0.06, 6.67)
	pad(bar * 4.0, 70.0, bar * 2.0, 0.07, bar, 0.06, 6.67)
	pad(bar * 6.0, 68.0, bar * 2.0, 0.09, bar * 0.5, 0.07, 6.67)
	pad(bar * 6.0, 71.0, bar * 2.0, 0.08, bar * 0.5, 0.07, 6.67)
	# The tune: [beat, note, length in beats]. Few notes, each one leaning.
	var tune := [[0, 76, 2], [2.5, 77, 1.5], [4, 76, 3], [8, 72, 1.5], [9.5, 73, 2.5],
		[16, 74, 2], [18.5, 75, 1.5], [20, 74, 3], [24, 71, 1], [25, 72, 1], [26, 68, 4]]
	for n in tune:
		pluck(float(n[0]) * beat, float(n[1]), float(n[2]) * beat + 1.0, 0.24, 0.6)
	swell(bar * 7.0 + beat * 2.0, beat * 2.0, 0.12)
	return _finish(0.8, 2.0)


## Night: D | D | Bb | Bb | G | G | A | A, in 16ths at 120 BPM.
const NIGHT_BPM := 120.0
const NIGHT_ROOTS := [50, 50, 46, 46, 43, 43, 45, 45]


func _night() -> AudioStreamWAV:
	var beat := 60.0 / NIGHT_BPM
	var bar := beat * 4.0
	var s16 := beat * 0.25
	_begin(bar * 8.0, true)
	# Running strings: the root, its octave and the flat second on a 3-3-2 grid.
	var cell := [0, 0, 12, 0, 0, 12, 0, 0, 1, 0, 12, 0, 0, 10, 0, 7]
	for b in 8:
		var t0 := b * bar
		var r: int = NIGHT_ROOTS[b]
		for e in 16:
			spic(t0 + e * s16, float(r + cell[e]), s16 * 1.6, 0.2 * ACCENT[e], 0.25 + 0.2 * ACCENT[e])
		bass(t0, r - 12, beat * 1.4, 0.42)
		bass(t0 + beat * 1.5, r - 12, beat * 1.4, 0.32)
		bass(t0 + beat * 3.0, r - 12, beat * 0.9, 0.3)
		_heart(t0, 0.5)
		if b >= 4:
			_heart(t0 + beat * 2.0, 0.4)
		for e in 8:
			tick(t0 + (e + 0.5) * beat * 0.5, 0.09, 0.025)
	# Dark low clusters underneath, and high strings shivering a half step apart.
	for half in 2:
		var lo: Array = [38, 39, 45] if half == 0 else [31, 32, 38]
		for m in lo:
			pad(half * bar * 4.0, float(m), bar * 4.0 + 1.0, 0.12, bar, 0.04)
		var hi: Array = [74, 75] if half == 0 else [79, 80]
		for m in hi:
			pad(half * bar * 4.0, float(m), bar * 4.0, 0.06 + 0.02 * half, bar * 1.5, 0.05, 8.0)
	sweep(bar * 7.0, bar, 50.0, 62.0, 0.12)
	swell(bar * 7.0, bar, 0.18)
	return _finish(0.8, 2.0)


func _hunt() -> AudioStreamWAV:
	var beat := 60.0 / NIGHT_BPM
	var bar := beat * 4.0
	var s16 := beat * 0.25
	_begin(bar * 8.0, true)
	for b in 8:
		var t0 := b * bar
		# Taiko on the 3-3-2 grid, a snare on 2 and 4, hats running in 16ths.
		taiko(t0, 1.0, 58.0)
		taiko(t0 + s16 * 6.0, 0.7, 66.0)
		taiko(t0 + s16 * 11.0, 0.75, 62.0)
		taiko(t0 + s16 * 14.0, 0.6, 72.0)
		snare(t0 + beat, 0.4)
		snare(t0 + beat * 3.0, 0.45)
		for e in 16:
			tick(t0 + e * s16, 0.1 if e % 4 == 2 else 0.05, 0.02)
		if b % 4 == 3:
			for s in 8:
				snare(t0 + beat * 2.0 + s * s16, 0.15 + s * 0.05, 0.12)
	# Brass hits on every chord change, and a scream of strings above.
	var stabs := [[38, 45, 50, 51], [34, 41, 46, 47], [31, 38, 43, 44], [33, 40, 45, 46]]
	for k in 4:
		brass(k * bar * 2.0, stabs[k], beat * 1.5, 0.4)
		brass(k * bar * 2.0 + bar + beat * 2.5, stabs[k].slice(0, 3), beat * 0.5, 0.3)
	for m in [86, 87]:
		pad(0.0, float(m), bar * 8.0, 0.05, bar * 2.0, 0.06, 12.0)
	return _finish(0.85, 2.0)


func _boss() -> AudioStreamWAV:
	var beat := 60.0 / 138.0
	var bar := beat * 4.0
	var s16 := beat * 0.25
	_begin(bar * 8.0, true)
	var riff := [0, 0, 12, 0, 0, 13, 0, 0, 12, 0, 0, 13, 3, 1, 0, -1]
	var shift := [0, 0, 0, 0, 1, 1, -2, 3]
	for b in 8:
		var t0 := b * bar
		var r: int = 38 + shift[b]
		# Double kick in eighths (16ths in the last two bars), snare on 2 and 4.
		var kicks := 8 if b < 6 else 16
		for e in kicks:
			kick(t0 + e * bar / kicks, 0.75 if e % 2 == 0 else 0.55, 38.0)
		snare(t0 + beat, 0.55)
		snare(t0 + beat * 3.0, 0.6)
		taiko(t0, 0.7, 60.0)
		for e in 8:
			tick(t0 + e * beat * 0.5, 0.09, 0.03)
		# The riff: 16th notes in octaves on a dirty saw.
		for e in 16:
			var m := float(r + riff[e])
			brass(t0 + e * s16, [m, m + 12.0], s16 * 0.9, 0.24 * ACCENT[e] + 0.06)
		if b == 7:
			for s in 8:
				snare(t0 + beat * 2.0 + s * s16, 0.2 + s * 0.06, 0.1)
	# Braams at the top of each half, strings screaming above.
	for half in 2:
		brass(half * bar * 4.0, [26, 33, 38, 39], bar * 1.5, 0.45)
		for m in [74, 75, 81]:
			pad(half * bar * 4.0, float(m), bar * 4.0 + 0.5, 0.05, bar * 0.5, 0.1, 9.2)
	sweep(bar * 7.0, bar, 38.0, 62.0, 0.1)
	return _finish(0.9, 2.5)


func _sting_boss() -> AudioStreamWAV:
	_begin(4.5, false)
	swell(0.0, 1.2, 0.4)
	sweep(0.0, 1.2, 38.0, 62.0, 0.2)
	kick(1.2, 1.0, 30.0)
	taiko(1.2, 0.9, 50.0)
	snare(1.2, 0.5, 0.3)
	brass(1.2, [26, 33, 38, 39], 3.2, 0.75)
	for m in [86, 87]:
		pad(1.2, float(m), 2.6, 0.08, 0.05, 0.08, 12.0)
	return _finish(0.95)


func _sting_horde() -> AudioStreamWAV:
	_begin(3.2, false)
	for m in [62, 63, 69]:
		pad(0.0, float(m), 1.9, 0.14, 1.4, 0.06, 10.0)
	sweep(0.2, 1.6, 45.0, 63.0, 0.2)
	swell(0.4, 1.4, 0.25)
	taiko(1.8, 1.0, 56.0)
	taiko(2.05, 0.7, 64.0)
	brass(1.8, [38, 45, 50, 51], 1.2, 0.45)
	return _finish(0.9)


func _sting_spotted() -> AudioStreamWAV:
	_begin(1.4, false)
	brass(0.0, [74, 75, 80], 0.45, 0.4)
	snare(0.0, 0.4, 0.15)
	taiko(0.0, 0.6, 70.0)
	for m in [86, 87]:
		pad(0.0, float(m), 1.2, 0.08, 0.02, 0.1, 14.0)
	pluck(0.0, 86.0, 1.2, 0.2, 0.9)
	return _finish(0.75)
