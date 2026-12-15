class_name Stranded
extends Node3D
## Survivors calling for help: crouched and waving among zombies (생존자 구출
## 요청), a 편의점 알바 holed up in a store with a deadline, or a group on an
## apartment roof (옥상 방송). Hold E next to the spot for the event's
## "hold_seconds" to rescue them (reward items and XP); if nobody comes in
## time (by dusk, or the event's "deadline"), they turn.
## Event data keys used here: hold_seconds, label, people, deadline, look.
## Design: random events, project threads "보스·여정·캐릭터 육성" and "사건".

var game: Game
## True once rescued (they run off to safety).
var rescued := false
var progress := 0.0
var hold_seconds := 3.0
## Seconds left before they give up (0 = wait until dusk).
var time_left := 0.0
var _bodies: Array[Humanoid] = []
var _body: Humanoid
var _base_label := ""
## Height the people stand at (a roof), metres.
var raise := 0.0
var _label: Label3D
var _t := 0.0
var _leave_t := 0.0
var _flare: OmniLight3D


## Places the survivor. Call before adding to the tree.
func setup(p_game: Game, data: Dictionary) -> void:
	game = p_game
	hold_seconds = float(data.get("hold_seconds", 3.0))
	time_left = float(data.get("deadline", 0.0))
	var look: Dictionary = {"skin": Color("e0b896"), "shirt": Color("e8e0c8"), "pants": Color("4a5a78"),
		"shoes": Color("2a2622"), "hair": Color("2a1e18"), "hair_style": "long"}
	var over: Dictionary = data.get("look", {})
	for k in over:
		look[k] = Color(str(over[k])) if k != "hair_style" else str(over[k])
	var styles := ["long", "short", "bun"]
	for i in int(data.get("people", 1)):
		var b := Humanoid.new()
		var o := look.duplicate()
		if i > 0:
			o["shirt"] = Color.from_hsv(fmod(0.13 * i + 0.55, 1.0), 0.35, 0.75)
			o["hair_style"] = styles[i % styles.size()]
		b.build(game.world, o)
		b.position = Vector3((i - (int(data.get("people", 1)) - 1) * 0.5) * 0.8, raise, -0.3 * float(i % 2) - (0.5 if raise > 0.0 else 0.0))
		add_child(b)
		_bodies.append(b)
	_body = _bodies[0]
	_label = Label3D.new()
	_base_label = str(data.get("label", "살려주세요!"))
	_label.text = _base_label
	_label.font = game.font
	_label.font_size = 44
	_label.pixel_size = 0.01
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.modulate = Color("8fe0ff")
	_label.outline_size = 8
	_label.position = Vector3(0, 2.3 + raise, -0.5 if raise > 0.0 else 0.0)
	add_child(_label)
	_flare = OmniLight3D.new()
	_flare.light_color = Color("8fe0ff")
	_flare.omni_range = 5.0
	_flare.light_energy = 1.5
	_flare.position = Vector3(0, 1.5 + raise, -0.5 if raise > 0.0 else 0.0)
	add_child(_flare)


## Plane position (x, z).
func plane_pos() -> Vector2:
	return World.to2(global_position)


## True while waiting to be rescued.
func waiting() -> bool:
	return not rescued


## True once the deadline ran out with nobody there.
func expired() -> bool:
	return not rescued and time_left < 0.0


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
	if not rescued and time_left > 0.0:
		time_left -= delta
		_label.text = "%s %d:%02d" % [_base_label, int(time_left) / 60, int(time_left) % 60]
		if time_left <= 0.0:
			time_left = -1.0
	if rescued and raise > 0.0:
		# Rooftop people stay up there, waving thanks, until they are gone.
		_leave_t -= delta
		for b in _bodies:
			b.arm_r.rotation = Vector3(-2.6 + 0.6 * sin(_t * 8.0), 0, 0.3)
		if _leave_t <= 0.0:
			queue_free()
		return
	if rescued:
		# Runs off toward the safehouse, then is gone.
		var to := game.world.safehouse_rect.get_center() - plane_pos()
		if to.length() > 0.5:
			var step := to.normalized() * delta * 4.0
			global_position += Vector3(step.x, 0, step.y)
			for b in _bodies:
				b.rotation.y = atan2(to.x, to.y)
		for b in _bodies:
			b.pose_walk(_t * 9.0, 1.0, _t)
		_leave_t -= delta
		if _leave_t <= 0.0:
			queue_free()
		return
	# Crouched (on a roof: standing), waving an arm over the head.
	for i in _bodies.size():
		var b := _bodies[i]
		b.pose_walk(0.0, 0.0, _t)
		b.position.y = raise + (-0.25 if raise <= 0.0 else 0.0)
		b.spine.rotation.x = 0.3 if raise <= 0.0 else 0.0
		b.arm_r.rotation = Vector3(-2.6 + 0.4 * sin(_t * 6.0 + i * 1.7), 0, 0.3)
	_label.position.y = 2.3 + raise + 0.1 * sin(_t * 3.0)
