class_name PlayerController
extends RefCounted
## Turns keyboard and mouse input into survivor intent.
##
## WASD move · mouse aim · left click attack · hold E interact ·
## 1/2 weapon · F eat · H med · Q ping.


## Called by [Survivor] every physics frame.
func update(s: Survivor, _delta: float) -> void:
	s.move_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var mouse := s.get_global_mouse_position()
	if mouse.distance_to(s.global_position) > 4.0:
		s.aim_dir = s.global_position.direction_to(mouse)
	s.want_attack = Input.is_action_pressed("attack")
	s.want_interact = Input.is_action_pressed("interact")
	if Input.is_action_just_pressed("weapon_bat"):
		s.set_weapon("bat")
	if Input.is_action_just_pressed("weapon_pistol"):
		s.set_weapon("pistol")
	if Input.is_action_just_pressed("eat"):
		if not s.eat():
			s.game.toast("먹을 게 없거나 배부르다")
	if Input.is_action_just_pressed("use_med"):
		if not s.use_med():
			s.game.toast("약이 없거나 다치지 않았다")
	if Input.is_action_just_pressed("ping"):
		s.game.set_ping(mouse)
