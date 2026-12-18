class_name MusicComposer
extends RefCounted
## Writes the game's music in code (no audio files, nothing to license): a
## few small synthesized instruments placed on a timeline by note lists and
## rendered into seamless stereo loops. Notes running past the end wrap to
## the start, so each loop joins without a click.
##
## The sound is "dead air": almost no beat, a dark low hum on A and D, a
## rumble of low noise that is never quite still, and thin high tones that
## swell out of it a half step or a tritone away from the hum and fade again.
## Danger brings a throbbing low pulse (144 BPM) on D and B-flat.
##
## Instruments: [method rumble] (wide low noise), [method hum] (beating sine
## drone), [method glass] (high drifting tone), [method boom] (deep hit with
## a long tail), [method throb] (short growling low note), [method pad]
## (detuned saws, optional tremolo), [method brass], [method tick],
## [method swell], [method sweep].
##
## Beds ([method build_all]):
## [br]- music_day: a thin hum and a few far-off tones (32 s)
## [br]- music_night: the full hum, rumble, booms and glass tones (16 bars at
##   144 BPM)
## [br]- music_hunt: the throbbing pulse, tremolo cluster and ticks for the
##   same 16 bars, layered on top of music_night as zombies close in (same
##   length, so they stay in step)
## [br]- music_boss: pulse in 16ths, booms on the beat, braams and screaming
##   tones for the 거인 (8 bars at 144 BPM)
## [br]Stingers: sting_boss (the 거인 appears), sting_horde (a group arrives),
## sting_spotted (I was seen at night).
##
## Usage: `var streams := MusicComposer.build_all()` (a few seconds of work:
## run it on a worker thread, see [Sfx]).

const RATE := 22050
## Tempo of the night, hunt layer and boss.
const BPM := 144.0

var _l: PackedFloat32Array
var _r: PackedFloat32Array
var _len := 0
var _loop := true
var _gl := 1.0
var _gr := 1.0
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
	_l = PackedFloat32Array()
	_l.resize(_len)
	_r = PackedFloat32Array()
	_r.resize(_len)
	_loop = loop
	_rng.seed = 11
	pan(0.0)


## Where the next notes sit: -1 left, 0 centre, 1 right (equal power).
func pan(p: float) -> void:
	var a := (clampf(p, -1.0, 1.0) + 1.0) * PI * 0.25
	_gl = cos(a) * sqrt(2.0)
	_gr = sin(a) * sqrt(2.0)


func _put(i: int, v: float) -> void:
	_put2(i, v * _gl, v * _gr)


func _put2(i: int, vl: float, vr: float) -> void:
	if _loop:
		i = i % _len
	elif i >= _len:
		return
	_l[i] += vl
	_r[i] += vr


## Normalises to [param peak] and packs into a 16-bit stereo WAV.
## [param drive] above 1 squeezes the loudest moments through a soft clip
## first (tanh), so the piece sits denser at the same peak.
func _finish(peak: float = 0.85, drive: float = 1.0) -> AudioStreamWAV:
	var top := 0.0001
	for i in _len:
		top = maxf(top, maxf(absf(_l[i]), absf(_r[i])))
	var g := 1.0 / top
	var shape := 1.0 / tanh(drive) if drive > 1.0 else 1.0
	var data := PackedByteArray()
	data.resize(_len * 4)
	for i in _len:
		var a := _l[i] * g
		var b := _r[i] * g
		if drive > 1.0:
			a = tanh(a * drive) * shape
			b = tanh(b * drive) * shape
		data.encode_s16(i * 4, int(clampf(a * peak, -1.0, 1.0) * 30000.0))
		data.encode_s16(i * 4 + 2, int(clampf(b * peak, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = true
	w.data = data
	if _loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = _len
	return w


# --- Instruments ---------------------------------------------------------------

## Wide low rumble: dark noise, different in each ear, breathing slowly.
## [param cut] 0.005…0.1 = deeper…brighter. Fades in and out over
## [param fade] seconds, so two overlapping rumbles join without a dip.
func rumble(t: float, dur: float, vol: float, cut: float = 0.02, fade: float = 2.0) -> void:
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var fd := maxf(fade * RATE, 1.0)
	var la := 0.0
	var lb := 0.0
	var ra := 0.0
	var rb := 0.0
	for i in total:
		var tt := float(i) / RATE
		la += (_rng.randf_range(-1.0, 1.0) - la) * cut
		lb += (la - lb) * cut * 2.0
		ra += (_rng.randf_range(-1.0, 1.0) - ra) * cut
		rb += (ra - rb) * cut * 2.0
		var env := minf(minf(i / fd, (total - i) / fd), 1.0)
		env *= 0.75 + 0.25 * sin(TAU * 0.11 * tt) * sin(TAU * 0.037 * tt + 1.0)
		var k := vol * env / sqrt(cut)
		_put2(start + i, lb * k, rb * k)


## Drone: two sines a hair apart (slow beating) with a soft octave above.
func hum(t: float, m: float, dur: float, vol: float, attack: float = 3.0) -> void:
	var f := freq(m)
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var att := maxf(attack * RATE, 1.0)
	var p0 := 0.0
	var p1 := 0.25
	var p2 := 0.5
	for i in total:
		p0 += f / RATE
		p1 += f * 1.0035 / RATE
		p2 += f * 2.002 / RATE
		p0 -= floorf(p0)
		p1 -= floorf(p1)
		p2 -= floorf(p2)
		var env := minf(minf(i / att, (total - i) / att), 1.0)
		var v := sin(TAU * p0) + sin(TAU * p1) + 0.35 * sin(TAU * p2)
		_put(start + i, v * env * vol * 0.45)


## Thin high tone that swells in and out, wavering and sliding by
## [param drift] semitones on the way (a ghost of a melody).
func glass(t: float, m: float, dur: float, vol: float, drift: float = 0.0) -> void:
	var f0 := freq(m)
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var ph := 0.0
	for i in total:
		var k := float(i) / total
		var tt := float(i) / RATE
		var f := f0 * pow(2.0, (drift * k * k) / 12.0) * (1.0 + 0.003 * sin(TAU * 5.0 * tt))
		ph += f / RATE
		ph -= floorf(ph)
		var e := sin(PI * k)
		var v := sin(TAU * ph) + 0.35 * sin(TAU * ph * 2.0) + 0.1 * sin(TAU * ph * 3.0)
		_put(start + i, v * e * e * vol)


## Deep hit: a sine falling from 60 Hz to [param low] with a long tail, and a
## burst of rumble under it.
func boom(t: float, vol: float, low: float = 28.0, tail: float = 2.5) -> void:
	var start := int(t * RATE)
	var ph := 0.0
	var y := 0.0
	for i in int(tail * RATE):
		var tt := float(i) / RATE
		var f := low + (60.0 - low) * exp(-tt * 6.0)
		ph += f / RATE
		y += (_rng.randf_range(-1.0, 1.0) - y) * 0.04
		var body := sin(TAU * ph) * exp(-tt * 2.2 / tail * 2.5)
		var grit := y * 4.0 * exp(-tt * 3.0)
		var a := minf(tt / 0.005, 1.0)
		_put(start + i, (body + grit) * a * vol)


## Short growling low note: a saturated sine with a saw edge that closes
## fast. Played in runs, it is the pulse of danger.
func throb(t: float, m: float, dur: float, vol: float, edge: float = 0.4) -> void:
	var f := freq(m) / RATE
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var ph := 0.0
	var y := 0.0
	for i in total:
		var tt := float(i) / RATE
		ph += f
		ph -= floorf(ph)
		y += (ph * 2.0 - 1.0 - y) * (0.02 + edge * 0.2 * exp(-tt * 25.0))
		var v := tanh(sin(TAU * ph) * 2.5) * 0.7 + y * edge
		var env := minf(tt / 0.006, 1.0) * pow(maxf(1.0 - tt / dur, 0.0), 1.5)
		_put(start + i, v * env * vol)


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


## Brass-like braam: stacked saws whose filter opens then closes.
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


## Tick: a short burst of bright noise (a loose wire, a ticking meter).
func tick(t: float, vol: float, length: float = 0.04) -> void:
	var start := int(t * RATE)
	var prev := 0.0
	for i in int(length * RATE):
		var n := _rng.randf_range(-1.0, 1.0)
		_put(start + i, (n - prev) * 0.5 * exp(-float(i) / RATE / length * 4.0) * vol)
		prev = n


## Rising noise "whoosh" that ends at [param t] + [param dur].
func swell(t: float, dur: float, vol: float) -> void:
	var start := int(t * RATE)
	var total := int(dur * RATE)
	var y := 0.0
	for i in total:
		var k := float(i) / total
		y += (_rng.randf_range(-1.0, 1.0) - y) * lerpf(0.02, 0.4, k)
		_put(start + i, y * k * k * vol)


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

## Lays the always-there bed: the rumble and the drones on [param notes]
## ([note, level] pairs). Everything here is low, so it is worked out at an
## eighth of the sample rate in one pass and stretched back up (about eight
## times cheaper); [param air] mixes in a brighter band of the same noise
## (the hiss of a dead channel). The tail past the loop is folded over the start, so the
## loop point never clicks or dips.
func _bed(length: float, notes: Array, hum_vol: float, rumble_vol: float, cut: float, air: float = 0.0) -> void:
	const DOWN := 8
	var lr := float(RATE) / DOWN
	var n := int(length * lr)
	var fold := int(3.0 * lr)
	var total := n + fold
	var lo_l := PackedFloat32Array()
	var lo_r := PackedFloat32Array()
	lo_l.resize(total)
	lo_r.resize(total)
	var fs := PackedFloat32Array()
	var amps := PackedFloat32Array()
	for nt in notes:
		var f := freq(float(nt[0])) / lr
		var a := hum_vol * float(nt[1]) * 0.45
		fs.append_array([f, f * 1.0035, f * 2.002])
		amps.append_array([a, a, a * 0.35])
	var ph := PackedFloat32Array()
	ph.resize(fs.size())
	for k in ph.size():
		ph[k] = 0.25 * k
	var c := minf(cut * DOWN, 0.9)
	var gain := rumble_vol / sqrt(cut)
	var la := 0.0
	var lb := 0.0
	var ra := 0.0
	var rb := 0.0
	for i in total:
		var tt := float(i) / lr
		var d := 0.0
		for k in fs.size():
			var p := ph[k] + fs[k]
			p -= floorf(p)
			ph[k] = p
			d += sin(TAU * p) * amps[k]
		la += (_rng.randf_range(-1.0, 1.0) - la) * c
		lb += (la - lb) * minf(c * 2.0, 0.95)
		ra += (_rng.randf_range(-1.0, 1.0) - ra) * c
		rb += (ra - rb) * minf(c * 2.0, 0.95)
		var wob := (0.75 + 0.25 * sin(TAU * 0.11 * tt) * sin(TAU * 0.037 * tt + 1.0)) * gain
		lo_l[i] = d + (lb + la * air) * wob
		lo_r[i] = d + (rb + ra * air) * wob
	# Fold the tail over the start.
	for i in fold:
		var k := float(i) / fold
		lo_l[i] = lo_l[i] * k + lo_l[n + i] * (1.0 - k)
		lo_r[i] = lo_r[i] * k + lo_r[n + i] * (1.0 - k)
	# Stretch back up to the full rate.
	var step := 1.0 / DOWN
	for i in _len:
		var x := i * step
		var j := int(x)
		var fr := x - j
		var j0 := j % n
		var j1 := (j + 1) % n
		_l[i] += lerpf(lo_l[j0], lo_l[j1], fr)
		_r[i] += lerpf(lo_r[j0], lo_r[j1], fr)


## Plays glass tones from [param list] of [start s, note, length s, pan, vol, drift].
func _tones(list: Array, vol: float) -> void:
	for g in list:
		pan(float(g[3]))
		glass(float(g[0]), float(g[1]), float(g[2]), vol * float(g[4]), float(g[5]) if g.size() > 5 else 0.0)
	pan(0.0)


func _day() -> AudioStreamWAV:
	var length := 32.0
	_begin(length, true)
	# A thin hum on A and E, the rumble far away.
	_bed(length, [[33, 1.0], [45, 0.5], [52, 0.3], [57, 0.2]], 0.22, 0.05, 0.012, 0.4)
	_tones([[1.0, 81, 5.0, -0.5, 1.0], [7.5, 77, 4.5, 0.6, 0.8, -0.3],
		[13.0, 76, 5.0, -0.2, 0.9], [19.0, 75, 4.0, 0.7, 0.7], [20.5, 81, 4.0, -0.7, 0.5],
		[26.0, 72, 5.5, 0.3, 0.8, -0.5]], 0.07)
	pan(0.3)
	boom(16.0, 0.18, 30.0, 3.0)
	pan(0.0)
	return _finish(0.75, 1.5)


## Night: 16 bars of 144 BPM (26.7 s), so the hunt layer can lock to it.
func _night() -> AudioStreamWAV:
	var beat := 60.0 / BPM
	var bar := beat * 4.0
	var length := bar * 16.0
	_begin(length, true)
	# D and A underneath, felt more than heard; the rumble right up close.
	_bed(length, [[26, 1.0], [33, 0.6], [45, 0.7], [57, 0.6], [62, 0.3], [69, 0.12]], 0.3, 0.12, 0.02, 0.5)
	# Tones a half step or a tritone off the hum, never resolving.
	_tones([[0.8, 75, 4.0, -0.4, 1.0], [2.5, 86, 3.0, 0.5, 0.6],
		[5.0, 81, 4.5, 0.2, 0.9, 0.5], [8.5, 75, 4.0, -0.6, 1.0, -0.4], [10.0, 76, 3.0, 0.6, 0.6],
		[12.5, 81, 3.5, -0.2, 0.9], [13.0, 87, 3.0, 0.7, 0.5], [16.0, 77, 4.0, 0.4, 0.9],
		[18.5, 75, 4.5, -0.5, 1.0, 0.3], [21.5, 80, 3.5, 0.5, 0.8], [23.5, 86, 3.0, -0.6, 0.6, -0.5]], 0.12)
	# Something heavy, somewhere, every eight bars, and once closer.
	pan(-0.3)
	boom(0.0, 0.5)
	pan(0.4)
	boom(bar * 8.0, 0.45)
	pan(0.0)
	boom(bar * 12.0 + beat * 2.0, 0.25, 32.0, 2.0)
	swell(length - bar, bar, 0.08)
	return _finish(0.8, 1.8)


func _hunt() -> AudioStreamWAV:
	var beat := 60.0 / BPM
	var bar := beat * 4.0
	var e8 := beat * 0.5
	_begin(bar * 16.0, true)
	# The pulse: D and B-flat in eighths, accents on 3-3-2; a half step up in
	# bars 9–12 so it climbs before it falls back.
	var cell := [38, 38, 46, 38, 38, 46, 38, 46]
	var acc := [1.0, 0.55, 0.8, 0.9, 0.55, 0.8, 0.9, 0.7]
	for b in 16:
		var t0 := b * bar
		var up := 1 if b >= 8 and b < 12 else 0
		for e in 8:
			pan(-0.25 if e % 2 == 0 else 0.25)
			throb(t0 + e * e8, float(cell[e] + up), e8 * 0.95, 0.35 * acc[e], 0.35 + 0.25 * acc[e])
		boom(t0, 0.35, 34.0, 1.2)
		for s in 16:
			pan(-0.6 if s % 2 == 0 else 0.6)
			tick(t0 + s * beat * 0.25, 0.06 if s % 4 == 2 else 0.03, 0.02)
		pan(0.0)
	# A shivering cluster high above (D and E-flat), and a rise into the loop.
	pan(-0.4)
	pad(0.0, 62.0, bar * 16.0, 0.05, bar * 2.0, 0.05, BPM / 15.0)
	pan(0.4)
	pad(0.0, 75.0, bar * 16.0, 0.035, bar * 2.0, 0.06, BPM / 15.0)
	pan(0.0)
	sweep(bar * 15.0, bar, 50.0, 63.0, 0.08)
	return _finish(0.85, 2.0)


func _boss() -> AudioStreamWAV:
	var beat := 60.0 / BPM
	var bar := beat * 4.0
	var s16 := beat * 0.25
	var length := bar * 8.0
	_begin(length, true)
	_bed(length, [[26, 1.0], [27, 0.5], [38, 0.6], [50, 0.4]], 0.3, 0.14, 0.03, 0.5)
	# The pulse doubles to 16ths, booms land on every beat.
	var cell := [26, 26, 38, 26, 26, 38, 26, 27, 26, 26, 38, 26, 34, 33, 26, 25]
	var shift := [0, 0, 0, 0, 1, 1, -2, 3]
	for b in 8:
		var t0 := b * bar
		for e in 16:
			var accent := 1.0 if e % 4 == 0 else (0.8 if e == 6 or e == 10 else 0.55)
			throb(t0 + e * s16, float(cell[e] + shift[b] + 12), s16 * 0.95, 0.3 * accent, 0.5 * accent)
		for q in 4:
			boom(t0 + q * beat, 0.55 if q % 2 == 0 else 0.4, 30.0, 0.6)
		for e in 8:
			tick(t0 + e * beat * 0.5, 0.06, 0.03)
	# Braams at the top of each half, tones screaming above.
	for h in 2:
		brass(h * bar * 4.0, [26, 33, 38, 39], bar * 1.5, 0.4)
	_tones([[0.0, 86, bar * 4.0, -0.6, 1.0, 0.5], [0.3, 87, bar * 4.0, 0.6, 0.8, -0.5],
		[bar * 4.0, 81, bar * 4.0, -0.3, 1.0, 1.0], [bar * 4.0 + 0.4, 87, bar * 4.0, 0.5, 0.7]], 0.08)
	sweep(bar * 7.0, bar, 38.0, 62.0, 0.08)
	return _finish(0.9, 2.5)


func _sting_boss() -> AudioStreamWAV:
	_begin(5.0, false)
	rumble(0.0, 1.4, 0.2, 0.04, 1.2)
	sweep(0.0, 1.3, 38.0, 62.0, 0.2)
	boom(1.3, 1.0, 26.0, 3.5)
	brass(1.3, [26, 33, 38, 39], 3.4, 0.6)
	pan(-0.5)
	glass(1.3, 86.0, 3.5, 0.12, -1.0)
	pan(0.5)
	glass(1.35, 87.0, 3.5, 0.1, 1.0)
	return _finish(0.95)


func _sting_horde() -> AudioStreamWAV:
	_begin(3.6, false)
	pan(-0.4)
	glass(0.0, 75.0, 2.2, 0.12, 0.5)
	pan(0.4)
	glass(0.1, 76.0, 2.2, 0.1, -0.5)
	pan(0.0)
	rumble(0.0, 2.0, 0.15, 0.03, 1.8)
	swell(0.4, 1.5, 0.2)
	boom(1.9, 0.9, 30.0, 1.7)
	throb(1.9, 38.0, 0.35, 0.5)
	throb(2.2, 46.0, 0.35, 0.4)
	return _finish(0.9)


func _sting_spotted() -> AudioStreamWAV:
	_begin(1.6, false)
	pan(-0.5)
	glass(0.0, 86.0, 0.9, 0.2, 0.6)
	pan(0.5)
	glass(0.0, 87.0, 0.9, 0.18, -0.6)
	pan(0.0)
	boom(0.0, 0.6, 34.0, 1.4)
	tick(0.0, 0.3, 0.05)
	return _finish(0.75)
