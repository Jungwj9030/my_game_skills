class_name MusicComposer
extends RefCounted
## Writes the game's music in code (no audio files, nothing to license): a
## few small synthesized instruments (Karplus-Strong pluck, detuned-saw pad,
## sine bass, drums, brass stab) placed on a timeline by note lists, rendered
## into seamless loops. Notes running past the end wrap to the start, so each
## loop joins without a click.
##
## Beds ([method build_all]):
## [br]- music_day: lonely A-minor guitar over a soft pad (72 BPM, 8 bars)
## [br]- music_night: D-minor pulse with a slow dissonant swell (92 BPM, 8 bars)
## [br]- music_hunt: taiko drums and brass for the same 8 night bars, layered
##   on top of music_night as zombies close in (same length, so they stay in step)
## [br]- music_boss: driving drums and a heavy riff for the 거인 (110 BPM, 8 bars)
## [br]Stingers: sting_boss (the 거인 appears), sting_horde (a group arrives),
## sting_spotted (I was seen at night).
##
## Usage: `var streams := MusicComposer.build_all()` (≈1 s of work: run it on
## a worker thread, see [Sfx]).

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


## Normalises to [param peak] and packs into a 16-bit WAV.
func _finish(peak: float = 0.85) -> AudioStreamWAV:
	var top := 0.0001
	for v in _buf:
		top = maxf(top, absf(v))
	var g := peak / top
	var data := PackedByteArray()
	data.resize(_len * 2)
	for i in _len:
		data.encode_s16(i * 2, int(clampf(_buf[i] * g, -1.0, 1.0) * 30000.0))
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
func pad(t: float, m: float, dur: float, vol: float, attack: float = 0.8, cutoff: float = 0.08) -> void:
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


# --- Pieces ------------------------------------------------------------------

func _day() -> AudioStreamWAV:
	var beat := 60.0 / 72.0
	var bar := beat * 4.0
	_begin(bar * 8.0, true)
	# Am | Am | F | F | C | C | G | E  (chord tones as MIDI notes)
	var chords := [[57, 60, 64], [57, 60, 64], [53, 57, 60], [53, 57, 60], [48, 55, 60], [48, 55, 60], [55, 59, 62], [52, 56, 59]]
	var roots := [45, 45, 41, 41, 48, 48, 43, 40]
	for b in 8:
		for m in chords[b]:
			pad(b * bar, float(m), bar + 0.6, 0.18, 1.0, 0.05)
		bass(b * bar, roots[b], beat * 2.0, 0.35)
		bass(b * bar + beat * 2.0, roots[b], beat * 2.0, 0.22)
		# A quiet broken chord on the guitar under the tune.
		for k in 3:
			pluck(b * bar + beat * (0.5 + k), float(chords[b][k]) + 12.0, beat * 2.0, 0.12, 0.3)
	# The tune: [beat, note, length in beats]. Sparse, with room to breathe.
	var tune := [[0, 76, 1], [1, 72, 1], [2, 69, 2], [6, 72, 0.5], [6.5, 74, 1.5],
		[8, 77, 1], [9, 76, 1], [10, 72, 2], [14, 69, 2],
		[16, 67, 1], [17, 72, 1], [18, 76, 2], [21, 74, 1], [22, 72, 2],
		[24, 74, 1], [25, 71, 1], [26, 67, 2], [28, 68, 2], [30, 71, 2]]
	for n in tune:
		pluck(float(n[0]) * beat, float(n[1]), float(n[2]) * beat + 1.2, 0.3, 0.6)
	return _finish(0.8)


func _night() -> AudioStreamWAV:
	var beat := 60.0 / 92.0
	var bar := beat * 4.0
	_begin(bar * 8.0, true)
	for b in 8:
		var root := 38 if b < 4 else (34 if b < 6 else 37)
		for e in 8:
			var acc := 1.0 if e % 4 == 0 else (0.7 if e % 2 == 0 else 0.45)
			bass(b * bar + e * beat * 0.5, root, beat * 0.45, 0.32 * acc)
		tick(b * bar + beat * 1.5, 0.15)
		tick(b * bar + beat * 3.5, 0.12)
	# A slow dissonant swell: D–Eb–A, then Bb–B over the second half.
	for m in [50, 51, 57]:
		pad(0.0, m, bar * 4.0, 0.16, bar * 1.6, 0.04)
	for m in [46, 47, 53]:
		pad(bar * 4.0, m, bar * 4.0, 0.16, bar * 1.6, 0.04)
	# Glassy high notes, far apart.
	for pick in [[3, 86], [11, 85], [19, 81], [27, 87]]:
		pluck(float(pick[0]) * beat, float(pick[1]), 3.0, 0.08, 0.9)
	return _finish(0.75)


func _hunt() -> AudioStreamWAV:
	var beat := 60.0 / 92.0
	var bar := beat * 4.0
	_begin(bar * 8.0, true)
	for b in 8:
		var t0 := b * bar
		taiko(t0, 0.9, 62.0)
		taiko(t0 + beat * 2.5, 0.6, 70.0)
		taiko(t0 + beat * 3.0, 0.5, 80.0)
		for e in 8:
			tick(t0 + e * beat * 0.5, 0.12 if e % 2 == 0 else 0.07, 0.03)
		if b % 4 == 3:
			for s in 4:
				taiko(t0 + beat * (3.0 + s * 0.25), 0.35 + s * 0.12, 90.0 - s * 6.0)
	brass(0.0, [38, 45, 50], beat * 3.0, 0.45)
	brass(bar * 4.0, [34, 41, 46], beat * 3.0, 0.45)
	brass(bar * 6.0, [37, 44, 49], beat * 3.0, 0.5)
	return _finish(0.85)


func _boss() -> AudioStreamWAV:
	var beat := 60.0 / 110.0
	var bar := beat * 4.0
	_begin(bar * 8.0, true)
	var riff := [26, 26, 29, 26, 27, 26, 31, 30]
	for b in 8:
		var t0 := b * bar
		kick(t0, 0.9, 40.0)
		kick(t0 + beat * 1.5, 0.6, 40.0)
		kick(t0 + beat * 2.0, 0.8, 40.0)
		taiko(t0 + beat * 1.0, 0.55, 95.0)
		taiko(t0 + beat * 3.0, 0.65, 95.0)
		for e in 8:
			tick(t0 + e * beat * 0.5, 0.1, 0.03)
		# Heavy low riff: eighth notes on a dirty saw.
		for e in 8:
			var m: float = riff[e] + (0 if b < 6 else (1 if b == 6 else 3))
			brass(t0 + e * beat * 0.5, [m, m + 12.0], beat * 0.45, 0.32)
		if b % 2 == 1:
			brass(t0 + beat * 2.0, [50, 53, 57], beat * 1.5, 0.3)
	for b in [0, 4]:
		for m in [62, 63]:
			pad(b * bar, m, bar * 4.0, 0.1, bar, 0.12)
	return _finish(0.9)


func _sting_boss() -> AudioStreamWAV:
	_begin(4.0, false)
	swell(0.0, 1.0, 0.35)
	kick(1.0, 1.0, 32.0)
	taiko(1.0, 0.8, 55.0)
	brass(1.0, [26, 33, 38, 39], 2.8, 0.7)
	return _finish(0.95)


func _sting_horde() -> AudioStreamWAV:
	_begin(3.0, false)
	for m in [62, 63, 69]:
		pad(0.0, m, 2.0, 0.2, 1.6, 0.06)
	swell(0.4, 1.6, 0.25)
	taiko(2.0, 0.9, 60.0)
	brass(2.0, [38, 45], 0.9, 0.35)
	return _finish(0.85)


func _sting_spotted() -> AudioStreamWAV:
	_begin(1.4, false)
	brass(0.0, [74, 75], 0.5, 0.35)
	pluck(0.0, 86.0, 1.2, 0.25, 0.9)
	pluck(0.02, 87.0, 1.2, 0.2, 0.9)
	taiko(0.0, 0.5, 75.0)
	return _finish(0.7)
