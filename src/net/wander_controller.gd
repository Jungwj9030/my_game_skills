class_name WanderController
extends RefCounted
## Test stand-in for a friend at the keyboard (`--net-wander`): walks a new
## way every couple of seconds, swings at anything close, runs now and then.
## Lets two headless games check the online loop with nobody playing.

var _t := 0.0
var _dir := Vector2.RIGHT
var _rng := RandomNumberGenerator.new()


## Called by [Survivor] every physics frame (like [PlayerController]).
func update(s: Survivor, delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = _rng.randf_range(1.0, 2.5)
		var home := s.game.world.safehouse_rect.get_center()
		_dir = Vector2.from_angle(_rng.randf() * TAU)
		if s.plane_pos().distance_to(home) > 12.0:
			_dir = s.plane_pos().direction_to(home)
	s.move_dir = _dir
	s.aim_dir = _dir
	s.want_sprint = _rng.randf() < 0.02 or s.want_sprint and _rng.randf() < 0.97
	s.want_walk = false
	s.want_interact = false
	s.want_attack = false
	for z in s.game.zombies:
		if is_instance_valid(z) and z.plane_pos().distance_to(s.plane_pos()) < 2.2:
			s.aim_dir = s.plane_pos().direction_to(z.plane_pos())
			s.want_attack = true
			break
	if _rng.randf() < 0.004:
		s.game.do_action(s, "roll")
