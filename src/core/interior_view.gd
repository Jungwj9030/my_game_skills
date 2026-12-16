class_name InteriorView
extends RefCounted
## What one player can see of building interiors (실내 가림): every
## enterable building has a roof over it, so from outside you cannot see
## what waits inside. The roof of the building you are standing in fades
## away; the rest stay on. Zombies inside a building you are not in are not
## shown at all (their "!" marks and health bars would give them away).
##
## Each player's game keeps its own view, so online every friend sees only
## the building they are in. Numbers come from "interior" in
## game_balance.json. Pure rules, unit-tested.
## Usage: `view.add(rect)` per building, then each frame
## `view.update(my_pos, delta)`, `view.alpha(k)` for roof k and
## `view.hides(zombie_pos)`.

## Seconds for a roof to fade out (or back in).
var fade_seconds := 0.3
## Inset (m) of the inside area from a building's outer rectangle (walls).
var inset := 0.25
## When false, zombies inside are always shown (roofs still hide the room).
var hide_zombies := true
var _rects: Array[Rect2] = []
var _alpha: PackedFloat32Array = []
var _inside := -1


## Builds the view from the "interior" block.
static func from_defs(defs: Dictionary) -> InteriorView:
	var v := InteriorView.new()
	v.fade_seconds = maxf(float(defs.get("fade_seconds", 0.3)), 0.01)
	v.inset = float(defs.get("inset", 0.25))
	v.hide_zombies = bool(defs.get("hide_zombies", true))
	return v


## Adds a building with outer rectangle [param rect]. Returns its index.
func add(rect: Rect2) -> int:
	_rects.append(rect)
	_alpha.append(1.0)
	return _rects.size() - 1


## Number of buildings.
func size() -> int:
	return _rects.size()


## Index of the building whose inside holds plane point [param p], or -1.
func index_at(p: Vector2) -> int:
	for k in _rects.size():
		if _rects[k].grow(-inset).has_point(p):
			return k
	return -1


## Moves every roof's fade toward shown or hidden for a viewer at
## [param viewer] (the local player's plane position).
func update(viewer: Vector2, delta: float) -> void:
	_inside = index_at(viewer)
	var step := delta / fade_seconds
	for k in _rects.size():
		var want := 0.0 if k == _inside else 1.0
		_alpha[k] = move_toward(_alpha[k], want, step)


## Building the viewer is in (-1 = outdoors), as of the last [method update].
func inside() -> int:
	return _inside


## Roof [param k]'s opacity: 1 covers the room, 0 is gone.
func alpha(k: int) -> float:
	return _alpha[k] if k >= 0 and k < _alpha.size() else 1.0


## True when something at plane point [param p] is inside a building the
## viewer is not in (so it should not be drawn).
func hides(p: Vector2) -> bool:
	if not hide_zombies:
		return false
	var k := index_at(p)
	return k >= 0 and k != _inside
