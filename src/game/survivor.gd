class_name Survivor
extends CharacterBody3D
## One of the four survivors. Human and bot survivors are the same node; only
## the controller differs ([PlayerController] or [BotBrain]).
##
## Controllers write intent each frame on the ground plane ([member move_dir],
## [member aim_dir], [member want_attack], [member want_interact]); the
## survivor applies it. The future listen-server build replaces the controller
## with networked input without touching this script.
## Design: design/game-brief.md (Core loop, Features).

signal went_down(survivor: Survivor)
signal stood_up(survivor: Survivor)

const RADIUS := 0.34

var display_name := ""
var vest_color := Color.RED
var is_bot := false
var index := 0
var game: Game
var stats: SurvivorStats
var loadout: Loadout
## Job before the outbreak; changes how well this survivor does each task.
var profession: Profession
var controller: RefCounted

# Intent written by the controller (plane vectors).
var move_dir := Vector2.ZERO
var aim_dir := Vector2.DOWN
var want_attack := false
var want_interact := false
## Workbench recipe this survivor makes when holding interact at the bench.
var craft_choice := ""

## Active slot: "melee" or "gun".
var weapon := "melee"
var _cooldown := 0.0
var _speed := 5.0
var _base_speed := 5.0
var _interact_range := 1.5
var _interact_target: Object = null
var _interact_kind := ""
var _interact_progress := 0.0
var _swing := 0.0
var _recoil := 0.0
var _walk := 0.0

var _rig: Node3D
var _arm_r: Node3D
var _arm_l: Node3D
var _leg_r: Node3D
var _leg_l: Node3D
var _melee_mesh: MeshInstance3D
var _gun_mesh: MeshInstance3D
var _light: SpotLight3D
var _name_label: Label3D
var _down_label: Label3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _shown_melee := ""
var _shown_gun := ""


## Configures the survivor. Call before adding to the tree.
func setup(p_game: Game, p_index: int, p_name: String, p_color: Color, p_is_bot: bool) -> void:
	game = p_game
	index = p_index
	display_name = p_name
	vest_color = p_color
	is_bot = p_is_bot
	stats = SurvivorStats.from_balance(game.balance)
	loadout = Loadout.new(game.balance.dict("weapons"))
	profession = Profession.from_defs({}, "")
	_base_speed = game.balance.f("survivor.move_speed", 5.0)
	_speed = _base_speed
	_interact_range = game.balance.f("survivor.interact_range", 1.5)
	collision_layer = World.LAYER_SURVIVOR
	collision_mask = World.LAYER_WALL
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = 1.7
	shape.shape = cap
	shape.position.y = 0.85
	add_child(shape)
	_build_model()
	stats.downed.connect(func() -> void: went_down.emit(self))
	stats.revived.connect(func() -> void: stood_up.emit(self))


func _part(parent: Node3D, sz: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	return game.world.box(sz, pos, col, 0.8, parent)


func _make_label(text: String, col: Color, y: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = game.font
	l.font_size = 40
	l.pixel_size = 0.01
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = col
	l.outline_size = 8
	l.position = Vector3(0, y, 0)
	add_child(l)
	return l


func _build_model() -> void:
	var skin := Color("e0b896")
	var pants := Color("30343c")
	_rig = Node3D.new()
	add_child(_rig)
	# Legs pivot at the hip so they can swing.
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.12, 0.8, 0)
	_rig.add_child(_leg_l)
	_part(_leg_l, Vector3(0.16, 0.8, 0.18), Vector3(0, -0.4, 0), pants)
	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.12, 0.8, 0)
	_rig.add_child(_leg_r)
	_part(_leg_r, Vector3(0.16, 0.8, 0.18), Vector3(0, -0.4, 0), pants)
	_part(_rig, Vector3(0.48, 0.6, 0.3), Vector3(0, 1.1, 0), vest_color)
	_part(_rig, Vector3(0.5, 0.12, 0.32), Vector3(0, 0.86, 0), Color("3a3a3a"))
	_part(_rig, Vector3(0.36, 0.42, 0.16), Vector3(0, 1.12, -0.22), Color("4a3f30"))
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.17
	sm.height = 0.34
	sm.radial_segments = 8
	sm.rings = 5
	head.mesh = sm
	head.material_override = game.world.mat(skin, 0.8)
	head.position = Vector3(0, 1.58, 0)
	_rig.add_child(head)
	_part(_rig, Vector3(0.34, 0.1, 0.34), Vector3(0, 1.72, -0.02), Color("2a221c"))
	# Arms pivot at the shoulder.
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.31, 1.35, 0)
	_rig.add_child(_arm_l)
	_part(_arm_l, Vector3(0.13, 0.55, 0.13), Vector3(0, -0.27, 0), skin)
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.31, 1.35, 0)
	_rig.add_child(_arm_r)
	_part(_arm_r, Vector3(0.13, 0.55, 0.13), Vector3(0, -0.27, 0), skin)
	_melee_mesh = _part(_arm_r, Vector3(0.08, 0.8, 0.08), Vector3(0, -0.85, 0), Color("c9a26b"))
	_gun_mesh = _part(_arm_r, Vector3(0.09, 0.4, 0.12), Vector3(0, -0.7, 0), Color("1e1e1e"))
	# Flashlight: a SpotLight3D shines along its local -Z; the rig faces +Z.
	_light = SpotLight3D.new()
	_light.position = Vector3(0, 1.3, 0.25)
	_light.rotation.y = PI
	_light.rotation.x = deg_to_rad(-12.0)
	_light.spot_range = 16.0
	_light.spot_angle = 28.0
	_light.spot_attenuation = 0.8
	_light.light_color = Color("fff2c8")
	_light.light_energy = 0.0
	_light.shadow_enabled = true
	_rig.add_child(_light)
	_name_label = _make_label(display_name + (" [BOT]" if is_bot else ""), vest_color.lightened(0.45), 2.2)
	_down_label = _make_label("쓰러짐! E로 살리기", Color("ff6b6b"), 1.2)
	_down_label.visible = false
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5
	tm.outer_radius = 0.58
	_ring.mesh = tm
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = _ring_mat
	_ring.scale = Vector3(1, 0.1, 1)
	_ring.position.y = 0.05
	add_child(_ring)


## Gives this survivor profession [param id] (see [Profession]).
func set_profession(id: String) -> void:
	profession = Profession.from_defs(game.balance.dict("professions"), id)
	_speed = _base_speed * profession.mul("move_speed")
	if _name_label:
		_name_label.text = "%s · %s%s" % [display_name, profession.display_name(), " [BOT]" if is_bot else ""]


## Plane position (x, z).
func plane_pos() -> Vector2:
	return World.to2(global_position)


## Name and kind of what holding interact would act on now ("" if nothing).
func interact_label() -> String:
	var t := _find_interact_target()
	match t.get("kind", ""):
		"revive": return "E 길게: %s 살리기" % (t["node"] as Survivor).display_name
		"repair": return "E 길게: %s 판자 막기 (판자 %d개)" % [(t["node"] as Barricade).label, game.stash.count("planks")]
		"search":
			var spot := t["node"] as LootSpot
			if spot is SupplyCrate:
				return "E 길게: 보급 상자 열기"
			return "E 길게: %s 뒤지기 (남은 %d번)" % [spot.label, spot.searches_left]
		"craft":
			var why := game.craft_blocker(self, craft_choice)
			var rname := game.recipes.display_name(craft_choice)
			if why != "":
				return "작업대: %s — %s · Tab 다른 것" % [rname, why]
			return "E 길게: %s 만들기 · Tab 다른 것" % rname
	return ""


## 0..1 progress of the current hold-interact.
func interact_ratio() -> float:
	match _interact_kind:
		"revive": return (_interact_target as Survivor).stats.revive_progress / stats.revive_seconds
		"repair": return _interact_progress / _repair_seconds()
		"search": return _interact_progress / _search_seconds(_interact_target as LootSpot)
		"craft": return _interact_progress / _craft_seconds()
	return 0.0


func _search_seconds(spot: LootSpot) -> float:
	if spot is SupplyCrate:
		return game.balance.f("supply_drop.search_seconds", 2.5)
	return profession.task_seconds(game.balance.f("survivor.search_seconds", 1.6), "search_speed")


func _repair_seconds() -> float:
	return profession.task_seconds(game.balance.f("survivor.repair_seconds", 1.2), "repair_speed")


func _craft_seconds() -> float:
	var base := float(game.recipes.get_recipe(craft_choice).get("seconds", 2.5))
	return profession.task_seconds(base, "craft_speed")


## Night lighting: the flashlight is on at night.
func set_flashlight(on: bool) -> void:
	_light.light_energy = 3.0 if on else 0.0


func _physics_process(delta: float) -> void:
	if game == null or game.ended:
		return
	stats.tick(delta)
	_cooldown = maxf(_cooldown - delta, 0.0)
	_swing = maxf(_swing - delta, 0.0)
	_recoil = maxf(_recoil - delta, 0.0)
	if stats.is_downed:
		velocity = Vector3.ZERO
		_clear_interact()
		_animate()
		return
	if controller:
		controller.call("update", self, delta)
	var interacting := want_interact and _handle_interact(delta)
	if not want_interact:
		_clear_interact()
	var mv := Vector2.ZERO if interacting else move_dir.limit_length(1.0) * _speed
	velocity = Vector3(mv.x, 0.0, mv.y)
	move_and_slide()
	global_position.y = 0.0
	_walk += get_real_velocity().length() * delta * 2.2
	if want_attack and _cooldown <= 0.0 and not interacting:
		_attack()
	_animate()


func _animate() -> void:
	if loadout.melee != _shown_melee:
		_shown_melee = loadout.melee
		var col := Color(str(game.balance.dict("weapons." + loadout.melee).get("color", "c9a26b")))
		_melee_mesh.material_override = game.world.mat(col, 0.6)
		_melee_mesh.scale = Vector3(1.8, 1.1, 1.8) if loadout.melee == "axe" else Vector3.ONE
	if loadout.gun != _shown_gun:
		_shown_gun = loadout.gun
		_gun_mesh.scale = Vector3(1, 2.2, 1) if loadout.gun == "shotgun" else Vector3.ONE
	_down_label.visible = stats.is_downed
	_name_label.visible = not stats.is_downed
	if stats.is_downed:
		_rig.rotation = Vector3(-PI / 2, _rig.rotation.y, 0)
		_rig.position = Vector3(0, 0.2, 0)
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		_ring.scale = Vector3(1.4 + pulse * 0.2, 0.1, 1.4 + pulse * 0.2)
		_ring_mat.albedo_color = Color(1, 0.3, 0.3).lerp(Color("7cf07c"), stats.revive_progress / stats.revive_seconds)
		return
	_ring.scale = Vector3(1, 0.1, 1)
	_ring_mat.albedo_color = Color(vest_color.lightened(0.3), 0.9 if not is_bot else 0.45)
	_rig.position = Vector3(0, absf(sin(_walk)) * 0.05, 0)
	# Face the aim direction: plane (x, z) → yaw, with the rig's front on +Z.
	_rig.rotation = Vector3(0, atan2(aim_dir.x, aim_dir.y), 0)
	var stride := sin(_walk) * 0.6
	_leg_l.rotation.x = stride
	_leg_r.rotation.x = -stride
	_melee_mesh.visible = weapon == "melee"
	_gun_mesh.visible = weapon == "gun"
	if weapon == "gun":
		# Arms forward (rotate about x so the arm points along +Z).
		_arm_r.rotation = Vector3(-PI / 2 + _recoil * 4.0, 0, 0)
		_arm_l.rotation = Vector3(-PI / 2 + _recoil * 3.0, 0.5, 0)
	elif _swing > 0.0:
		var k := 1.0 - _swing / 0.18
		_arm_r.rotation = Vector3(-PI / 2, lerpf(1.3, -1.3, k), 0)
		_arm_l.rotation = Vector3(-stride * 0.6, 0, 0)
	else:
		_arm_r.rotation = Vector3(-0.9 + stride * 0.3, 0, 0)
		_arm_l.rotation = Vector3(-stride * 0.6, 0, 0)


func _find_interact_target() -> Dictionary:
	var me := plane_pos()
	var r2 := _interact_range * _interact_range
	for s in game.survivors:
		if s != self and s.stats.is_downed and me.distance_squared_to(s.plane_pos()) <= r2 * 1.3:
			return {"kind": "revive", "node": s}
	if game.stash.count("planks") > 0:
		for b in game.world.barricades:
			if b.state.can_repair() and b.rect.grow(_interact_range).has_point(me):
				return {"kind": "repair", "node": b}
	for spot in game.all_loot_spots():
		if spot.has_loot() and me.distance_squared_to(spot.plane_pos()) <= r2:
			return {"kind": "search", "node": spot}
	if craft_choice != "" and me.distance_to(game.world.workbench_pos) <= _interact_range + 0.4:
		return {"kind": "craft", "node": game.world}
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
			if other.stats.add_revive(delta * profession.mul("revive_speed")):
				stats.revives_given += 1
				game.sfx.play("revive", other.global_position)
				game.toast("%s → %s 부활!" % [display_name, other.display_name])
				_clear_interact()
		"repair":
			if fmod(_interact_progress, 0.4) + delta >= 0.4:
				game.sfx.play("hammer", global_position, -8.0 if is_bot else -2.0, 0.2)
			_interact_progress += delta
			if _interact_progress >= _repair_seconds():
				_interact_progress = 0.0
				var b := _interact_target as Barricade
				if b.state.can_repair() and game.stash.take("planks"):
					b.state.add_plank(profession.mul("plank_strength"))
					game.sfx.play("hammer", World.to3(b.center(), 1.0), 2.0, 0.1)
					game.fx.splinters(World.to3(b.center(), 0.8), 5)
					game.on_barricade_changed()
		"search":
			if fmod(_interact_progress, 0.5) + delta >= 0.5:
				game.sfx.play("search", global_position, -6.0 if not is_bot else -14.0, 0.2)
			_interact_progress += delta
			var spot := _interact_target as LootSpot
			if _interact_progress >= _search_seconds(spot):
				_interact_progress = 0.0
				game.on_searched(self, spot)
		"craft":
			if game.craft_blocker(self, craft_choice) != "":
				_interact_progress = 0.0
				return false
			if fmod(_interact_progress, 0.45) + delta >= 0.45:
				game.sfx.play("hammer", global_position, -10.0 if is_bot else -4.0, 0.3)
			_interact_progress += delta
			if _interact_progress >= _craft_seconds():
				_interact_progress = 0.0
				game.on_crafted(self, craft_choice)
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


## Teammates (not downed, hurt) close enough to share a nurse's med.
func aura_targets() -> Array[Survivor]:
	var out: Array[Survivor] = []
	var r := profession.bonus("heal_aura_radius")
	if r <= 0.0:
		return out
	for o in game.survivors:
		if o != self and not o.stats.is_downed and o.stats.hp < o.stats.max_hp - 5.0 \
				and o.plane_pos().distance_to(plane_pos()) <= r:
			out.append(o)
	return out


## Uses one med from the stash. A nurse's med heals more and also heals
## teammates nearby. Returns true if used.
func use_med() -> bool:
	if stats.is_downed:
		return false
	var others := aura_targets()
	if stats.hp >= stats.max_hp - 5.0 and others.is_empty():
		return false
	if game.stash.take("med"):
		var amount := game.balance.f("survivor.med_heal", 50.0) * profession.mul("med_heal")
		stats.heal(amount)
		for o in others:
			o.stats.heal(amount * profession.bonus("heal_aura_ratio"))
			game.fx.heal_glow(o.global_position)
		game.fx.heal_glow(global_position)
		if not others.is_empty():
			game.toast("%s(간호사)가 %d명을 함께 치료했다" % [display_name, others.size()])
		return true
	return false


## Switches the active slot ("melee" or "gun").
func set_weapon(slot: String) -> void:
	weapon = slot


## Stat [param key] of the weapon in [param slot] (active slot when empty).
func weapon_stat(key: String, slot: String = "", fallback: float = 0.0) -> float:
	return loadout.stat(slot if slot != "" else weapon, key, fallback)


func _damage_mul() -> float:
	return game.balance.f("bots.damage_multiplier", 1.0) if is_bot else 1.0


func _attack() -> void:
	_cooldown = weapon_stat("cooldown", "", 0.4)
	var dmg := weapon_stat("damage", "", 30.0) * _damage_mul()
	if weapon == "gun":
		_cooldown *= profession.mul("gun_cooldown")
		dmg *= profession.mul("gun_damage")
	var dir := aim_dir.normalized()
	var me := plane_pos()
	if weapon == "gun":
		if not game.stash.take("ammo"):
			weapon = "melee"
			game.sfx.play("empty", global_position)
			if not is_bot:
				game.toast("탄약이 없다! 근접 무기로 바꿈")
			return
		var shotgun := loadout.gun == "shotgun"
		game.sfx.play("gun", global_position, (3.0 if shotgun else 0.0) - (3.0 if is_bot else 0.0), 0.08)
		game.fx.muzzle(World.to3(me + dir * 0.7, 1.1), World.to3(dir))
		_recoil = 0.2 if shotgun else 0.12
		if not is_bot:
			game.fx.shake(0.32 if shotgun else 0.18)
		var pellets := maxi(int(weapon_stat("pellets", "", 1)), 1)
		var spread := deg_to_rad(weapon_stat("spread_degrees", "", 0.0))
		for k in pellets:
			var off := lerpf(-spread * 0.5, spread * 0.5, (k + 0.5) / pellets) if pellets > 1 else 0.0
			_fire_ray(me, dir.rotated(off), dmg)
		game.make_noise(me)
	else:
		_swing = 0.18
		game.sfx.play("swing", global_position, -4.0, 0.15)
		var reach := weapon_stat("range", "", 1.6)
		var half_arc := deg_to_rad(weapon_stat("arc_degrees", "", 100.0)) * 0.5
		var axe := loadout.melee == "axe"
		for z: Zombie in game.zombies.duplicate():
			var to := z.plane_pos() - me
			if to.length() <= reach + z.radius and absf(dir.angle_to(to)) <= half_arc:
				_on_hit(z.take_hit(dmg, dir))
				if not is_bot:
					game.fx.hitstop(0.07 if axe else 0.04)
					game.fx.shake(0.22 if axe else 0.12)


func _fire_ray(me: Vector2, dir: Vector2, dmg: float) -> void:
	var end := me + dir * weapon_stat("range", "", 15.0)
	var q := PhysicsRayQueryParameters3D.create(World.to3(me, 1.1), World.to3(end, 1.1), World.LAYER_WALL)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		end = World.to2(hit["position"])
	var best: Zombie = null
	var best_t := INF
	for z in game.zombies:
		var closest := Geometry2D.get_closest_point_to_segment(z.plane_pos(), me, end)
		if closest.distance_to(z.plane_pos()) <= z.radius + 0.1:
			var t := me.distance_to(closest)
			if t < best_t:
				best_t = t
				best = z
	if best:
		end = me + dir * best_t
		_on_hit(best.take_hit(dmg, dir))
	game.fx.tracer(World.to3(me + dir * 0.7, 1.1), World.to3(end, 1.1))


func _on_hit(killed: bool) -> void:
	if killed:
		stats.kills += 1
		game.on_kill(self)
		if not is_bot:
			game.fx.hitstop(0.06)
