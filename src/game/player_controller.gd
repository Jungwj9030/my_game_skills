class_name PlayerController
extends RefCounted
## Turns keyboard and mouse input into survivor intent.
##
## WASD move · Shift run · Space dodge roll · mouse aim · left click attack · hold E interact ·
## 1/2 weapon · F eat · H med · R antidote · Q ping · Tab/C next and X previous
## workbench recipe · T throw a 폭죽 미끼 · V throw a 화염병 (at the mouse).


## Called by [Survivor] every physics frame.
func update(s: Survivor, _delta: float) -> void:
	s.move_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var mouse := s.game.mouse_plane_point()
	if mouse.distance_to(s.plane_pos()) > 0.15:
		s.aim_dir = s.plane_pos().direction_to(mouse)
	s.want_attack = Input.is_action_pressed("attack")
	s.want_interact = Input.is_action_pressed("interact")
	s.want_sprint = Input.is_action_pressed("sprint")
	if Input.is_action_just_pressed("roll"):
		s.want_roll = true
	if Input.is_action_just_pressed("weapon_melee"):
		s.set_weapon("melee")
	if Input.is_action_just_pressed("weapon_gun"):
		s.set_weapon("gun")
	if Input.is_action_just_pressed("eat"):
		if not s.eat():
			s.game.toast("먹을 게 없거나 배부르다")
	if Input.is_action_just_pressed("use_med"):
		if not s.use_med():
			s.game.toast("약이 없거나 다치지 않았다")
	if Input.is_action_just_pressed("use_antidote") and not s.game.ended:
		if not s.stats.infected:
			s.game.toast("감염되지 않았다")
		elif not s.use_antidote():
			s.game.toast("해독제가 없다! 병원·약국을 뒤지거나 간호사에게 가라")
	var step := 0
	if Input.is_action_just_pressed("craft_next"):
		step = -1 if Input.is_key_pressed(KEY_SHIFT) else 1
	if Input.is_action_just_pressed("craft_prev"):
		step = -1
	if step != 0:
		var order := s.game.recipes.order
		if not order.is_empty():
			s.craft_choice = order[posmod(order.find(s.craft_choice) + step, order.size())]
			s.game.sfx.play_ui("click")
	for kind in ["decoy", "molotov"]:
		if Input.is_action_just_pressed("throw_" + kind) and not s.game.ended:
			if not s.game.throw_item(s, kind, mouse):
				s.game.toast("%s이(가) 없다! 작업대에서 만들자" % Game.ITEM_NAMES[kind])
	if Input.is_action_just_pressed("ping"):
		s.game.set_ping(mouse)
