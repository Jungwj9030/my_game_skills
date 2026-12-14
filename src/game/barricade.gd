class_name Barricade
extends StaticBody2D
## One safehouse opening (door or window) that survivors board up with planks.
##
## Blocks zombies only (layer [constant World.LAYER_BARRICADE]); survivors walk
## through so they can always get in and out. Rules live in [BarricadeState].

var id := ""
var label := ""
var rect := Rect2()
## Points away from the safehouse interior.
var normal := Vector2.DOWN
var state: BarricadeState
var _shape: CollisionShape2D


## Configures the opening. [param p_rect] is in world space.
func setup(p_id: String, p_label: String, p_rect: Rect2, p_normal: Vector2, p_state: BarricadeState) -> void:
	id = p_id
	label = p_label
	rect = p_rect
	normal = p_normal
	state = p_state
	collision_layer = World.LAYER_BARRICADE
	collision_mask = 0
	_shape = CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = rect.size
	_shape.shape = rs
	_shape.position = rect.get_center()
	_shape.disabled = true
	add_child(_shape)
	state.changed.connect(_on_changed)


## World-space centre of the opening.
func center() -> Vector2:
	return rect.get_center()


## Where an outside walker lines up before passing through.
func outer_point() -> Vector2:
	return center() + normal * 34.0


## Where an inside walker lines up before passing through.
func inner_point() -> Vector2:
	return center() - normal * 34.0


func _on_changed() -> void:
	_shape.set_deferred("disabled", not state.is_intact())
	queue_redraw()


func _draw() -> void:
	var planks := state.planks()
	if planks == 0:
		return
	var horizontal := absf(normal.y) > 0.5
	var ratio := state.hp / state.max_hp()
	var wood := Color("a0703c").lerp(Color("5a3c1e"), 1.0 - ratio)
	for k in planks:
		var t := (k + 0.5) / float(state.max_planks)
		if horizontal:
			var x := rect.position.x + rect.size.x * t
			draw_line(Vector2(x - 8, rect.position.y - 6), Vector2(x + 8, rect.end.y + 6), wood, 7.0)
		else:
			var y := rect.position.y + rect.size.y * t
			draw_line(Vector2(rect.position.x - 6, y - 8), Vector2(rect.end.x + 6, y + 8), wood, 7.0)
	# Plank count, so damage reads at a glance.
	draw_rect(Rect2(center() + normal * 22 - Vector2(16, 3), Vector2(32 * ratio, 6)), Color("e0b040"))
