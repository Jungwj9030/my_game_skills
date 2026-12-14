class_name Fx
extends Node2D
## Hit feel: screen shake, hit-stop, blood spray, blood decals, corpses and
## muzzle flashes. Drawn under the characters (decals) and over them
## (particles, via the child [member _top] layer).
##
## Usage: `game.fx.blood(pos, dir, 8)`, `game.fx.shake(6.0)`,
## `game.fx.hitstop(0.05)`.

const MAX_DECALS := 260
const MAX_CORPSES := 60
const CORPSE_SECONDS := 25.0

var trauma := 0.0
var _hitstop := 0.0
var _particles: Array[Dictionary] = []
var _decals: Array[Dictionary] = []
var _corpses: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []
var _top: Node2D
var _rng := RandomNumberGenerator.new()
## Engine.time_scale outside hit-stop (smoke runs speed the game up).
var base_time_scale := 1.0


func _ready() -> void:
	_rng.seed = 3
	_top = Node2D.new()
	_top.z_index = 10
	_top.z_as_relative = false
	_top.draw.connect(_draw_top)
	add_child(_top)


## Adds screen-shake trauma (0..1 scale is clamped; 0.3 is a solid hit).
func shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


## Freezes the game for [param seconds] of real time.
func hitstop(seconds: float) -> void:
	_hitstop = maxf(_hitstop, seconds)


## Current camera offset from shake.
func shake_offset() -> Vector2:
	var s := trauma * trauma * 14.0
	return Vector2(_rng.randf_range(-s, s), _rng.randf_range(-s, s))


## Sprays [param count] blood droplets from [param pos] along [param dir] and
## leaves a stain.
func blood(pos: Vector2, dir: Vector2, count: int, color: Color = Color("6e1414")) -> void:
	for k in count:
		var v := dir.rotated(_rng.randf_range(-0.7, 0.7)) * _rng.randf_range(60.0, 260.0)
		_particles.append({"p": pos, "v": v, "t": _rng.randf_range(0.25, 0.5), "c": color, "r": _rng.randf_range(1.5, 3.2)})
	_add_decal(pos + dir * _rng.randf_range(6, 20), _rng.randf_range(5, 11), color.darkened(0.2))


## Leaves a body where a zombie died.
func corpse(pos: Vector2, rot: float, radius: float, color: Color) -> void:
	_corpses.append({"p": pos, "rot": rot, "r": radius, "c": color, "t": CORPSE_SECONDS})
	if _corpses.size() > MAX_CORPSES:
		_corpses.pop_front()
	for k in 3:
		_add_decal(pos + Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-14, 14)), _rng.randf_range(8, 16), Color("4a0d0d"))
	queue_redraw()


## Bright flash at a gun muzzle.
func muzzle(pos: Vector2, dir: Vector2) -> void:
	_flashes.append({"p": pos + dir * 18.0, "d": dir, "t": 0.06})


## Wood splinters (barricade hits).
func splinters(pos: Vector2, count: int) -> void:
	for k in count:
		var v := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(40.0, 180.0)
		_particles.append({"p": pos, "v": v, "t": _rng.randf_range(0.3, 0.6), "c": Color("a0703c"), "r": _rng.randf_range(1.5, 2.5)})


func _add_decal(pos: Vector2, r: float, c: Color) -> void:
	_decals.append({"p": pos, "r": r, "c": Color(c, _rng.randf_range(0.55, 0.85)), "s": _rng.randf_range(0.6, 1.4)})
	if _decals.size() > MAX_DECALS:
		_decals.pop_front()
	queue_redraw()


func _process(delta: float) -> void:
	# Real-time delta, so hit-stop and fast-forward don't distort effects.
	var real := delta / maxf(Engine.time_scale, 0.001)
	if _hitstop > 0.0:
		_hitstop -= real
		Engine.time_scale = 0.05 * base_time_scale if _hitstop > 0.0 else base_time_scale
	trauma = maxf(trauma - delta * 1.8, 0.0)
	for p in _particles:
		p["t"] = float(p["t"]) - delta
		p["p"] = (p["p"] as Vector2) + (p["v"] as Vector2) * delta
		p["v"] = (p["v"] as Vector2) * (1.0 - 6.0 * delta)
		if float(p["t"]) <= 0.0:
			_add_decal(p["p"], float(p["r"]) * 0.8, p["c"])
	_particles = _particles.filter(func(p: Dictionary) -> bool: return float(p["t"]) > 0.0)
	for f in _flashes:
		f["t"] = float(f["t"]) - delta
	_flashes = _flashes.filter(func(f: Dictionary) -> bool: return float(f["t"]) > 0.0)
	var fade := false
	for c in _corpses:
		c["t"] = float(c["t"]) - delta
		fade = fade or float(c["t"]) < 3.0
	if fade:
		_corpses = _corpses.filter(func(c: Dictionary) -> bool: return float(c["t"]) > 0.0)
		queue_redraw()
	_top.queue_redraw()


func _draw() -> void:
	for d in _decals:
		var p: Vector2 = d["p"]
		draw_set_transform(p, 0.0, Vector2(float(d["s"]), 1.0 / float(d["s"])))
		draw_circle(Vector2.ZERO, float(d["r"]), d["c"])
	draw_set_transform(Vector2.ZERO)
	for c in _corpses:
		var a := clampf(float(c["t"]) / 3.0, 0.0, 1.0)
		var col: Color = (c["c"] as Color).darkened(0.55).lerp(Color("3a3430"), 0.4)
		col.a = a * 0.8
		var r := float(c["r"])
		draw_set_transform(c["p"], float(c["rot"]), Vector2.ONE)
		draw_circle(Vector2.ZERO, r * 1.05, Color(0.08, 0.06, 0.05, a * 0.8))
		draw_circle(Vector2.ZERO, r, col)
		draw_line(Vector2(0, -r * 0.6), Vector2(r * 1.7, -r * 1.1), col, 4.0)
		draw_line(Vector2(0, r * 0.6), Vector2(-r * 0.4, r * 1.8), col, 4.0)
		draw_circle(Vector2(r * 1.2, 0), r * 0.5, col.darkened(0.2))
	draw_set_transform(Vector2.ZERO)


func _draw_top() -> void:
	for p in _particles:
		_top.draw_circle(p["p"], float(p["r"]), p["c"])
	for f in _flashes:
		var pos: Vector2 = f["p"]
		var d: Vector2 = f["d"]
		_top.draw_circle(pos, 9.0, Color(1.0, 0.85, 0.4, 0.9))
		_top.draw_line(pos, pos + d * 22.0, Color(1.0, 0.95, 0.7), 4.0)
		_top.draw_circle(pos, 4.0, Color.WHITE)
