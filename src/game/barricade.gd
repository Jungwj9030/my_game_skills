class_name Barricade
extends Node3D
## One safehouse opening (door or window) that survivors board up with planks.
##
## Blocks zombies only (layer [constant World.LAYER_BARRICADE]); survivors walk
## through so they can always get in and out. Rules live in [BarricadeState].
## Geometry is on the ground plane: [member rect] and [member normal] are plane
## values (x, z).

var id := ""
var label := ""
var rect := Rect2()
## Points away from the safehouse interior (plane).
var normal := Vector2.DOWN
var state: BarricadeState
var _shape: CollisionShape3D
var _planks: Node3D
var _world: World
var _visuals := true


## Configures the opening. [param p_rect] is a plane rect.
func setup(p_id: String, p_label: String, p_rect: Rect2, p_normal: Vector2, p_state: BarricadeState,
		world: World, visuals: bool = true) -> void:
	id = p_id
	label = p_label
	rect = p_rect
	normal = p_normal
	state = p_state
	_world = world
	_visuals = visuals
	var body := StaticBody3D.new()
	body.collision_layer = World.LAYER_BARRICADE
	body.collision_mask = 0
	_shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(rect.size.x, 2.0, rect.size.y)
	_shape.shape = bs
	_shape.position = World.to3(rect.get_center(), 1.0)
	_shape.disabled = true
	body.add_child(_shape)
	add_child(body)
	_planks = Node3D.new()
	add_child(_planks)
	state.changed.connect(_on_changed)


## Plane centre of the opening.
func center() -> Vector2:
	return rect.get_center()


## Where an outside walker lines up before passing through.
func outer_point() -> Vector2:
	return center() + normal * 1.1


## Where an inside walker lines up before passing through.
func inner_point() -> Vector2:
	return center() - normal * 1.1


func _on_changed() -> void:
	_shape.set_deferred("disabled", not state.is_intact())
	if _visuals:
		_rebuild()


func _rebuild() -> void:
	for c in _planks.get_children():
		c.queue_free()
	var planks := state.planks()
	if planks == 0:
		return
	var ratio := minf(state.hp / state.max_hp(), 1.0)
	# 목수 보강: planks past the cap are fresh, pale wood.
	var wood := Color("d8a868") if state.reinforced() else Color("b07a40").lerp(Color("4a3018"), 1.0 - ratio)
	var horizontal := absf(normal.y) > 0.5
	var length := (rect.size.x if horizontal else rect.size.y) + 0.5
	for k in planks:
		var y := 0.35 + k * 0.32
		var mi := _world.box(Vector3(length if horizontal else 0.12, 0.22, 0.12 if horizontal else length),
			World.to3(center() + normal * 0.3, y), wood, 0.9, _planks)
		var tilt := 0.18 if k % 2 == 0 else -0.14
		if horizontal:
			mi.rotation.z = tilt
		else:
			mi.rotation.x = tilt
