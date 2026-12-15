class_name Stranded
extends Node3D
## A survivor calling for help (생존자 구출 요청 event): crouched and waving
## among zombies. Hold E next to them for "events.rescue.hold_seconds" to
## rescue them (reward items and XP); if nobody comes by dusk, they turn.
## Design: random events (생존자 구출 요청), project thread "보스·여정·캐릭터 육성".

var game: Game
## True once rescued (they run off to safety).
var rescued := false
var progress := 0.0
var hold_seconds := 3.0
var _body: Humanoid
var _label: Label3D
var _t := 0.0
var _leave_t := 0.0
var _flare: OmniLight3D


## Places the survivor. Call before adding to the tree.
func setup(p_game: Game, data: Dictionary) -> void:
	game = p_game
	hold_seconds = float(data.get("hold_seconds", 3.0))
	_body = Humanoid.new()
	_body.build(game.world, {"skin": Color("e0b896"), "shirt": Color("e8e0c8"), "pants": Color("4a5a78"),
		"shoes": Color("2a2622"), "hair": Color("2a1e18"), "hair_style": "long"})
	add_child(_body)
	_label = Label3D.new()
	_label.text = "살려주세요!"
	_label.font = game.font
	_label.font_size = 44
	_label.pixel_size = 0.01
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.modulate = Color("8fe0ff")
	_label.outline_size = 8
	_label.position = Vector3(0, 2.3, 0)
	add_child(_label)
	_flare = OmniLight3D.new()
	_flare.light_color = Color("8fe0ff")
	_flare.omni_range = 5.0
	_flare.light_energy = 1.5
	_flare.position = Vector3(0, 1.5, 0)
	add_child(_flare)


## Plane position (x, z).
func plane_pos() -> Vector2:
	return World.to2(global_position)


## True while waiting to be rescued.
func waiting() -> bool:
	return not rescued


## Adds [param delta] seconds of rescue. Returns true when it completes.
func hold(delta: float) -> bool:
	if rescued:
		return false
	progress += delta
	if progress >= hold_seconds:
		rescued = true
		_label.text = "고마워요!"
		_label.modulate = Color("9dff9d")
		_flare.light_energy = 0.0
		_leave_t = 3.0
		return true
	return false


## The helper let go.
func reset() -> void:
	progress = 0.0


func _process(delta: float) -> void:
	_t += delta
	if rescued:
		# Runs off toward the safehouse, then is gone.
		var to := game.world.safehouse_rect.get_center() - plane_pos()
		if to.length() > 0.5:
			var step := to.normalized() * delta * 4.0
			global_position += Vector3(step.x, 0, step.y)
			_body.rotation.y = atan2(to.x, to.y)
		_body.pose_walk(_t * 9.0, 1.0, _t)
		_leave_t -= delta
		if _leave_t <= 0.0:
			queue_free()
		return
	# Crouched, waving an arm over the head.
	_body.pose_walk(0.0, 0.0, _t)
	_body.position.y = -0.25
	_body.spine.rotation.x = 0.3
	_body.arm_r.rotation = Vector3(-2.6 + 0.4 * sin(_t * 6.0), 0, 0.3)
	_label.position.y = 2.3 + 0.1 * sin(_t * 3.0)
