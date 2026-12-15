class_name Trap
extends Node3D
## A trap made at the workbench and laid just outside one safehouse opening:
## a nail trap (못 함정, "nail") or barbed wire (철조망, "wire"). Zombies
## standing on it are hurt every "hit_interval" seconds and slowed; it breaks
## after "uses" hits. [Game] ticks every trap; numbers come from
## "traps.<kind>" in game_balance.json.

var barricade: Barricade
var kind := "nail"
var uses_left := 10
var radius := 1.1
var _game: Game
var _data: Dictionary
var _cd := 0.0


## Places the trap at plane point [param p] outside [param b].
func setup(game: Game, p: Vector2, b: Barricade, p_kind: String = "nail") -> void:
	_game = game
	barricade = b
	kind = p_kind
	_data = game.balance.dict("traps." + kind)
	uses_left = int(_data.get("uses", 10))
	radius = float(_data.get("radius", 1.1))
	position = World.to3(p)
	var w := game.world
	var along := b.normal.orthogonal()
	rotation.y = atan2(along.x, along.y)
	if kind == "wire":
		# Coils of barbed wire on little stakes.
		for i in 3:
			var x := -0.8 + i * 0.8
			w.box(Vector3(0.06, 0.5, 0.06), Vector3(x, 0.25, 0), Color("6a5236"), 0.9, self)
		for k in 9:
			var x := -1.0 + k * 0.25
			var ring := w.box(Vector3(0.03, 0.34, 0.34), Vector3(x, 0.24, 0), Color("8e959c"), 0.25, self)
			ring.rotation.x = k * 0.5
	else:
		w.box(Vector3(1.6, 0.06, 1.0), Vector3(0, 0.03, 0), Color("4a3a28"), 0.9, self)
		for i in 5:
			for j in 3:
				w.box(Vector3(0.04, 0.22, 0.04), Vector3(-0.64 + i * 0.32, 0.14, -0.3 + j * 0.3), Color("9aa0a8"), 0.3, self)


## Plane position (x, z).
func plane_pos() -> Vector2:
	return World.to2(global_position)


## Hurts and slows zombies on the trap. Returns false once the trap is used up.
func tick(delta: float) -> bool:
	_cd = maxf(_cd - delta, 0.0)
	if _cd > 0.0:
		return true
	var hit := false
	for z: Zombie in _game.zombies.duplicate():
		if uses_left <= 0:
			break
		if z.plane_pos().distance_to(plane_pos()) <= radius + z.radius:
			hit = true
			uses_left -= 1
			z.slow(float(_data.get("slow", 0.5)), float(_data.get("hit_interval", 0.6)) + 0.2)
			z.take_hit(float(_data.get("damage", 25.0)), z.plane_pos().direction_to(plane_pos()))
	if hit:
		_cd = float(_data.get("hit_interval", 0.6))
		_game.fx.splinters(global_position + Vector3(0, 0.2, 0), 3)
		_game.sfx.play("trap", global_position, -4.0, 0.15)
	return uses_left > 0
