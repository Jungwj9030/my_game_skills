class_name Survivor
extends CharacterBody2D
## One of the four survivors. Human and bot survivors are the same node; only
## the controller differs ([PlayerController] or [BotBrain]).
##
## Controllers write intent each frame ([member move_dir], [member aim_dir],
## [member want_attack], [member want_interact]); the survivor applies it.
## This split is deliberate: the future listen-server build replaces the
## controller with networked input without touching this script.
## Design: design/game-brief.md (Core loop, Features).

signal went_down(survivor: Survivor)
signal stood_up(survivor: Survivor)

var display_name := ""
var vest_color := Color.RED
var is_bot := false
var index := 0
var game: Game
var stats: SurvivorStats
var controller: RefCounted

# Intent written by the controller.
var move_dir := Vector2.ZERO
var aim_dir := Vector2.RIGHT
var want_attack := false
var want_interact := false

var weapon := "bat"
var _cooldown := 0.0
var _speed := 160.0
var _interact_range := 48.0
var _interact_target: Object = null
var _interact_kind := ""
var _interact_progress := 0.0
var _tracer_to := Vector2.ZERO
var _tracer_time := 0.0
var _swing_time := 0.0
var _recoil := 0.0
var _walk := 0.0
var _light: PointLight2D

static var _cone_texture: Texture2D


## Configures the survivor. Call before adding to the tree.
func setup(p_game: Game, p_index: int, p_name: String, p_color: Color, p_is_bot: bool) -> void:
	game = p_game
	index = p_index
	display_name = p_name
	vest_color = p_color
	is_bot = p_is_bot
	stats = SurvivorStats.from_balance(game.balance)
	_speed = game.balance.f("survivor.move_speed", 160.0)
	_interact_range = game.balance.f("survivor.interact_range", 48.0)
	collision_layer = World.LAYER_SURVIVOR
	collision_mask = World.LAYER_WALL
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 11.0
	shape.shape = circle
	add_child(shape)
	_light = PointLight2D.new()
	_light.texture = _get_cone_texture()
	_light.texture_scale = 1.0
	_light.offset = Vector2(150, 0)
	_light.energy = 0.0
	_light.color = Color("fff2c8")
	add_child(_light)
	stats.downed.connect(func() -> void: went_down.emit(self))
	stats.revived.connect(func() -> void: stood_up.emit(self))


static func _get_cone_texture() -> Texture2D:
	if _cone_texture:
		return _cone_texture
	var img := Image.create(320, 220, false, Image.FORMAT_RGBA8)
	for y in 220:
		for x in 320:
			# Cone pointing +x from the left-centre of the image.
			var p := Vector2(x, y - 110)
			var ang := absf(p.angle())
			var d := p.length()
			var a := 0.0
			if ang < 0.42 and d < 320:
				a = (1.0 - d / 320.0) * clampf((0.42 - ang) / 0.15, 0.0, 1.0)
			a = maxf(a, clampf(1.0 - d / 60.0, 0.0, 1.0) * 0.6)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_cone_texture = ImageTexture.create_from_image(img)
	return _cone_texture


## Name and kind of what holding interact would act on now ("" if nothing).
func interact_label() -> String:
	var t := _find_interact_target()
	match t.get("kind", ""):
		"revive": return "E 길게: %s 살리기" % (t["node"] as Survivor).display_name
		"repair": return "E 길게: %s 판자 막기 (판자 %d개)" % [(t["node"] as Barricade).label, game.stash.count("planks")]
		"search": return "E 길게: %s 뒤지기 (남은 %d번)" % [(t["node"] as LootSpot).label, (t["node"] as LootSpot).searches_left]
	return ""


## 0..1 progress of the current hold-interact.
func interact_ratio() -> float:
	match _interact_kind:
		"revive": return (_interact_target as Survivor).stats.revive_progress / stats.revive_seconds
		"repair": return _interact_progress / game.balance.f("survivor.repair_seconds", 1.2)
		"search": return _interact_progress / game.balance.f("survivor.search_seconds", 1.6)
	return 0.0


## Sets night lighting: the flashlight is on at night.
func set_flashlight(on: bool) -> void:
	_light.energy = 0.65 if on else 0.0


func _physics_process(delta: float) -> void:
	if game == null or game.ended:
		return
	stats.tick(delta)
	_cooldown = maxf(_cooldown - delta, 0.0)
	_tracer_time = maxf(_tracer_time - delta, 0.0)
	_swing_time = maxf(_swing_time - delta, 0.0)
	_recoil = maxf(_recoil - delta, 0.0)
	if stats.is_downed:
		velocity = Vector2.ZERO
		_clear_interact()
		queue_redraw()
		return
	if controller:
		controller.call("update", self, delta)
	if aim_dir.length_squared() > 0.0:
		_light.rotation = aim_dir.angle()
	var interacting := want_interact and _handle_interact(delta)
	if not want_interact:
		_clear_interact()
	velocity = Vector2.ZERO if interacting else move_dir.limit_length(1.0) * _speed
	move_and_slide()
	_walk += get_real_velocity().length() * delta * 0.09
	if want_attack and _cooldown <= 0.0 and not interacting:
		_attack()
	queue_redraw()


func _find_interact_target() -> Dictionary:
	var r2 := _interact_range * _interact_range
	for s in game.survivors:
		if s != self and s.stats.is_downed and global_position.distance_squared_to(s.global_position) <= r2 * 1.2:
			return {"kind": "revive", "node": s}
	if game.stash.count("planks") > 0:
		for b in game.world.barricades:
			if b.state.can_repair() and b.rect.grow(_interact_range).has_point(global_position):
				return {"kind": "repair", "node": b}
	for spot in game.world.loot_spots:
		if spot.has_loot() and global_position.distance_squared_to(spot.global_position) <= r2:
			return {"kind": "search", "node": spot}
	return {}


func _handle_interact(delta: float) -> bool:
	var t := _find_interact_target()
	if t.is_empty():
		_clear_interact()
		return false
	if t["node"] != _interact_target:
		_clear_interact()
		_interact_target = t["node"]
		_interact_kind = t["kind"]
	match _interact_kind:
		"revive":
			var other := _interact_target as Survivor
			if other.stats.add_revive(delta):
				stats.revives_given += 1
				game.sfx.play("revive", other.global_position)
				game.toast("%s → %s 부활!" % [display_name, other.display_name])
				_clear_interact()
		"repair":
			_interact_progress += delta
			if _interact_progress >= game.balance.f("survivor.repair_seconds", 1.2):
				_interact_progress = 0.0
				var b := _interact_target as Barricade
				if b.state.can_repair() and game.stash.take("planks"):
					b.state.add_plank()
					game.sfx.play("hammer", b.center(), 0.0, 0.15)
					game.fx.splinters(b.center(), 4)
		"search":
			if fmod(_interact_progress, 0.5) + delta >= 0.5:
				game.sfx.play("search", global_position, -6.0 if not is_bot else -14.0, 0.2)
			_interact_progress += delta
			if _interact_progress >= game.balance.f("survivor.search_seconds", 1.6):
				_interact_progress = 0.0
				var spot := _interact_target as LootSpot
				var found := spot.search()
				for item in found:
					game.stash.add(item)
				stats.items_found += found.size()
				game.sfx.play("pickup", global_position, -2.0 if not is_bot else -10.0)
				game.toast("%s: %s에서 %s" % [display_name, spot.label, Game.items_text(found)])
	return true


func _clear_interact() -> void:
	if _interact_kind == "revive" and _interact_target:
		(_interact_target as Survivor).stats.reset_revive()
	_interact_target = null
	_interact_kind = ""
	_interact_progress = 0.0


## Eats one food from the stash. Returns true if eaten.
func eat() -> bool:
	if stats.is_downed or stats.hunger >= stats.max_hunger - 5.0:
		return false
	if game.stash.take("food"):
		stats.eat(game.balance.f("survivor.food_hunger", 45.0))
		return true
	return false


## Uses one med from the stash. Returns true if used.
func use_med() -> bool:
	if stats.is_downed or stats.hp >= stats.max_hp - 5.0:
		return false
	if game.stash.take("med"):
		stats.heal(game.balance.f("survivor.med_heal", 50.0))
		return true
	return false


## Switches weapon ("bat" or "pistol").
func set_weapon(w: String) -> void:
	weapon = w


func _damage_mul() -> float:
	return game.balance.f("bots.damage_multiplier", 1.0) if is_bot else 1.0


func _attack() -> void:
	var wb := "weapons." + weapon
	_cooldown = game.balance.f(wb + ".cooldown", 0.4)
	var dmg := game.balance.f(wb + ".damage", 30.0) * _damage_mul()
	var dir := aim_dir.normalized()
	if weapon == "pistol":
		if not game.stash.take("ammo"):
			weapon = "bat"
			game.sfx.play("empty", global_position)
			if not is_bot:
				game.toast("탄약이 없다! 방망이로 바꿈")
			return
		game.sfx.play("gun", global_position, 0.0 if not is_bot else -3.0)
		game.fx.muzzle(global_position, dir)
		_recoil = 0.12
		if not is_bot:
			game.fx.shake(0.18)
		var rng := game.balance.f(wb + ".range", 500.0)
		var end := global_position + dir * rng
		var space := get_world_2d().direct_space_state
		var q := PhysicsRayQueryParameters2D.create(global_position, end, World.LAYER_WALL)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			end = hit["position"]
		var best: Zombie = null
		var best_t := INF
		for z in game.zombies:
			var closest := Geometry2D.get_closest_point_to_segment(z.global_position, global_position, end)
			if closest.distance_to(z.global_position) <= z.radius + 3.0:
				var t := global_position.distance_to(closest)
				if t < best_t:
					best_t = t
					best = z
		if best:
			end = global_position + dir * best_t
			_on_hit(best.take_hit(dmg, dir))
		_tracer_to = end - global_position
		_tracer_time = 0.07
		game.make_noise(global_position)
	else:
		_swing_time = 0.15
		game.sfx.play("swing", global_position, -4.0, 0.15)
		var reach := game.balance.f(wb + ".range", 50.0)
		var half_arc := deg_to_rad(game.balance.f(wb + ".arc_degrees", 100.0)) * 0.5
		for z: Zombie in game.zombies.duplicate():
			var to := z.global_position - global_position
			if to.length() <= reach + z.radius and absf(dir.angle_to(to)) <= half_arc:
				_on_hit(z.take_hit(dmg, dir))
				if not is_bot:
					game.fx.hitstop(0.035)
					game.fx.shake(0.12)


func _on_hit(killed: bool) -> void:
	if killed:
		stats.kills += 1
		if not is_bot:
			game.fx.hitstop(0.06)


func _draw() -> void:
	var skin := Color("e0b896")
	if stats.is_downed:
		draw_set_transform(Vector2(3, 5), 0.0, Vector2(1.6, 0.9))
		draw_circle(Vector2.ZERO, 12, Color(0, 0, 0, 0.3))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.4, 0.8))
		draw_circle(Vector2.ZERO, 12, vest_color.darkened(0.45))
		draw_set_transform(Vector2.ZERO)
		draw_circle(Vector2(12, -2), 6, skin.darkened(0.3))
		draw_circle(Vector2(-4, 6), 6, Color(0.45, 0.05, 0.05, 0.8))
		var ratio := stats.revive_progress / stats.revive_seconds
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		draw_arc(Vector2.ZERO, 24, 0, TAU, 32, Color(1, 0.3, 0.3, 0.4 + 0.5 * pulse), 2.0)
		draw_arc(Vector2.ZERO, 24, -PI / 2, -PI / 2 + TAU * ratio, 32, Color("7cf07c"), 4.0)
	else:
		var a := aim_dir.angle()
		var bob := sin(_walk) * 1.5
		var kick := -aim_dir * _recoil * 30.0
		draw_set_transform(Vector2(3, 5), 0.0, Vector2(1.0, 0.8))
		draw_circle(Vector2.ZERO, 13, Color(0, 0, 0, 0.3))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.7))
		draw_arc(Vector2(0, 8), 17, 0, TAU, 28, Color(vest_color.lightened(0.35), 0.85 if not is_bot else 0.45), 2.5)
		draw_set_transform(kick, a, Vector2.ONE)
		# Backpack, shoulders (vest), arms and weapon, head with hair.
		draw_rect(Rect2(-14, -7, 7, 14), Color("4a3f30"))
		if weapon == "pistol":
			draw_line(Vector2(2, 6), Vector2(16, 2), skin, 4.0)
			draw_line(Vector2(2, -6), Vector2(16, 0), skin, 4.0)
			draw_line(Vector2(14, 1), Vector2(26, 1), Color("1e1e1e"), 5.0)
		else:
			var swing := 1.3 if _swing_time > 0.0 else -0.7
			var hand := Vector2.from_angle(swing) * 14
			draw_line(Vector2(0, 7), hand, skin, 4.0)
			draw_line(hand, hand + Vector2.from_angle(swing) * 24, Color("b98d55"), 5.0)
			draw_line(hand + Vector2.from_angle(swing) * 14, hand + Vector2.from_angle(swing) * 24, Color("8e6a3c"), 6.0)
			draw_line(Vector2(0, -7), Vector2(10, -4 + bob), skin, 4.0)
		draw_set_transform(kick, a, Vector2(0.8, 1.25))
		draw_circle(Vector2.ZERO, 11.5, Color("1f1f1f"))
		draw_circle(Vector2.ZERO, 10, vest_color)
		draw_circle(Vector2(-2, 0), 6, vest_color.darkened(0.2))
		draw_set_transform(kick, a, Vector2.ONE)
		draw_circle(Vector2(2, 0), 6.5, Color("1f1f1f"))
		draw_circle(Vector2(2, 0), 5.5, skin)
		draw_circle(Vector2(0, 0), 5.2, Color("2a221c"))
		draw_set_transform(Vector2.ZERO)
		if _tracer_time > 0.0:
			draw_line(aim_dir * 24, _tracer_to, Color(1, 0.95, 0.6, 0.9), 2.0)
		if _interact_kind != "" and _interact_kind != "revive":
			draw_arc(Vector2.ZERO, 22, -PI / 2, -PI / 2 + TAU * interact_ratio(), 24, Color("f2d14b"), 3.0)
	var font := game.font
	if font:
		var tag := display_name + (" [BOT]" if is_bot else "")
		draw_string_outline(font, Vector2(-60, -24), tag, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, 3, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(-60, -24), tag, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, vest_color.lightened(0.5))
		if stats.is_downed:
			draw_string_outline(font, Vector2(-60, 40), "쓰러짐! E로 살리기", HORIZONTAL_ALIGNMENT_CENTER, 120, 13, 3, Color(0, 0, 0, 0.7))
			draw_string(font, Vector2(-60, 40), "쓰러짐! E로 살리기", HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Color("ff6b6b"))
