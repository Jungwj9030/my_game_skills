class_name RemoteController
extends RefCounted
## Host side: drives a friend's survivor from the input their game sends
## ([method NetSession.send_input]). Held buttons arrive every frame; one-off
## actions (roll, eat, throw…) go through [method Game.apply_action].
## Design: design/gdd/online-coop.md.

## Seconds without input before the survivor stops (lag spike, dropped friend).
const STALE := 0.5

var _input: Dictionary = NetCodec.unpack_input(PackedFloat32Array())
var _age := 99.0


## Stores the newest packed input from the friend.
func receive(data: PackedFloat32Array) -> void:
	_input = NetCodec.unpack_input(data)
	_age = 0.0


## Called by [Survivor] every physics frame.
func update(s: Survivor, delta: float) -> void:
	_age += delta
	if _age > STALE:
		s.move_dir = Vector2.ZERO
		s.want_attack = false
		s.want_interact = false
		s.want_sprint = false
		s.want_walk = false
		return
	s.move_dir = _input["move"]
	s.aim_dir = _input["aim"]
	s.want_attack = _input["attack"]
	s.want_interact = _input["interact"]
	s.want_sprint = _input["sprint"]
	s.want_walk = _input["walk"]
