class_name Zombie
extends CharacterBody3D
## A zombie of one of five types (normal, runner, brute, screamer, stinker).
##
## Each zombie also wears an outfit (회사원, 학생, 환자, 경찰, 소방관, 아주머니...)
## and is male or female, so a crowd never looks cloned. Zombies spawned in a
## building wear its theme (police in the 경찰서) and lurk inside until they
## see someone; their bodies carry belongings by outfit ("zombie_loot", [ZombieLoot]).
## The stinker (악취 좀비) hurts every survivor within "gas_radius" each
## second, so it is best shot from range (a 소방복 ignores the gas).
##
## States (re-evaluated every [constant THINK_INTERVAL] seconds):
## [br]- WANDER: no survivor in sight → stroll to a random point.
## [br]- CHASE: walk toward the target survivor, routing through a shelter
##   opening when the target is in a different shelter.
## [br]- BREACH: the opening on the route is boarded → hit the planks (from
##   outside, or from inside when the zombie is shut in a building).
## [br]Transitions: WANDER→CHASE on sight/noise/scream or at night;
## CHASE→BREACH at a boarded opening; BREACH→CHASE when it breaks;
## CHASE→WANDER when the target is lost in daylight.
## [br]Fear (PR "좀비를 무섭게"): normal zombies and runners lunge ([ZombieLunge]:
## a crouch and a hiss, then a dive — roll through it) and a lunge that lands
## may grab ([method Game.start_grab], [GrabHold]) until the survivor
## struggles free or a teammate hits this zombie. A zombie that first sees
## someone snarls and pulls in the wanderers around it ("pursuit"), and closes
## the last few metres faster. Some zombies in roofed buildings lie
## [member dormant] over a body and rise screaming when someone comes close
## ("ambush").
## Type stats come from game_balance.json "zombies" (metres).

signal died(zombie: Zombie)

enum State { WANDER, CHASE, BREACH }

const THINK_INTERVAL := 0.3
## Off screen, the body is posed once every this many physics ticks.
const OFFSCREEN_POSE_EVERY := 8

var type := "normal"
var radius := 0.34
var hp := 60.0
var max_hp := 60.0
var speed := 1.7
var damage := 8.0
var barricade_damage := 6.0
var attack_cooldown := 1.0
var sight := 8.0
var body_color := Color("6f8f66")
## Look theme ("office", "police"...). Decides drops on death.
var outfit := ""
## Building this zombie lurks in by day (wanders inside it), or null.
var lurk_in: Shelter = null
## At night every zombie hunts the nearest survivor regardless of sight.
var aggressive := false
var state := State.WANDER
var target: Survivor = null
var game: Game

var _data: Dictionary
var _think := 0.0
var _attack_cd := 0.0
var _wander_to := Vector2.ZERO
var _via: Barricade = null
var _breach: Barricade = null
var _breach_inside := false
## Corner to walk around a block in the way (re-checked each think), or INF.
var _detour_to := Vector2.INF
var _sidestep := 0.0
var _sidestep_sign := 1.0
var _scream_cd := 0.0
var _hit_flash := 0.0
var _knock := Vector2.ZERO
## Seconds left of the hit stun (barely moves, cannot start an attack).
var _stun := 0.0
## Plane direction of the last blow, in the zombie's own frame (x right,
## y forward), for the directional stagger.
var _hit_local := Vector2(0, -1)
## World plane angle of the last blow (sent to friends).
var _hit_angle := 0.0
## How hard the last blow was (1 = ordinary).
var _hit_force := 1.0
var _groan_cd := 0.0
var _wobble := 0.0
var _lunge := 0.0
var _facing := 0.0
var _slow_time := 0.0
var _slow_mul := 1.0
var _lure_pos := Vector2.ZERO
var _lure_time := 0.0
var _burn_fx := 0.0
## Seconds this zombie keeps burning after a 화염방사기 or 화염병 set it
## alight (0 = not burning). It takes "fire.burn_dps", lurches faster
## ("fire.speed_mul"), flails, and scorches survivors it touches
## ("fire.contact_dps"), so lighting a crowd is not free. Friends only get
## whether it burns.
var burning := 0.0
## Who set it alight (gets the kill if the fire finishes it).
var _burn_by: Survivor = null
var _burn_puff := 0.0
var _burn_crackle := 0.0
var _burn_mat: StandardMaterial3D

var _rig: Node3D
var _body: Humanoid
var _limp := 0.0
var _phase_off := 0.0
var _stagger := 0.0
var _swipe_right := true
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _parts: Array[MeshInstance3D] = []
var _flash_mat: StandardMaterial3D
## Whether the hit-flash overlay is on (set only when it changes: setting a
## material every tick costs a rendering-server call per body part).
var _flash_on := false
## Which overlay the body parts show: 0 none, 1 hit flash, 2 burning glow.
var _overlay := 0
## Physics ticks since the body was last posed while off screen.
var _offscreen_ticks := 0
var _hp_bar: MeshInstance3D
## Damage multiplier of the last hit (a boss's weak back shows bigger numbers).
var last_hit_mul := 1.0
## Survivor who hit this zombie last (who gets the kill in the records).
var last_hit_by: Survivor = null
## When true, [method _decide] keeps [member target] (a boss's aggro picks it).
var target_locked := false
## "!" over the head while this zombie hunts the player, "?" when it lost them.
var _mark: Label3D
var _mark_pop := 0.0
var _lost_t := 0.0
var _was_on_player := false
## Online: id shared by host and friends ([NetSync]); -1 offline.
var net_id := -1
## Lying over a body in a building, silent, until someone comes close ("ambush").
var dormant := false
## The survivor this zombie is holding ([method Game.start_grab]), or null.
var grabbing: Survivor = null
var _lunger: ZombieLunge
var _lunge_dir := Vector2.ZERO
var _lunge_hit := false
var _spot_cd := 0.0
var _breath_cd := 0.0
var _rise := 0.0
## Online pose shown on friends' screens: 0 none, 1 crouch, 2 dive, 3 grab, 4 dormant.
var _net_pose := 0
## Online: seeds the look so host and friends dress it the same; -1 = game rng.
var look_seed := -1
## The outfit asked for at spawn ("" = random), sent to friends.
var spawn_outfit := ""
## Plane direction of the killing blow (corpse fall), set when it dies.
var death_dir := Vector2.DOWN
var _net_to := Vector3.ZERO
var _net_vel := Vector3.ZERO
var _net_facing := 0.0


## Configures the zombie from its [param p_type] block in the balance file.
## [param p_outfit] forces a look theme ("" picks one at random).
func setup(p_game: Game, p_type: String, p_outfit: String = "") -> void:
	game = p_game
	type = p_type
	outfit = p_outfit
	spawn_outfit = p_outfit
	_data = game.balance.dict("zombies." + type) if type != "boss" else game.balance.dict("boss")
	max_hp = float(_data.get("hp", 60.0))
	hp = max_hp
	speed = float(_data.get("speed", 1.7))
	damage = float(_data.get("damage", 8.0))
	barricade_damage = float(_data.get("barricade_damage", 6.0))
	attack_cooldown = float(_data.get("attack_cooldown", 1.0))
	sight = float(_data.get("sight", 8.0))
	radius = float(_data.get("radius", 0.34))
	body_color = Color(str(_data.get("color", "6f8f66")))
	_scream_cd = float(_data.get("scream_cooldown", 0.0)) * 0.5
	collision_layer = World.LAYER_ZOMBIE
	collision_mask = World.LAYER_WALL | World.LAYER_BARRICADE | World.LAYER_ZOMBIE | World.LAYER_GATE
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = maxf(1.7 * _scale(), radius * 2.0 + 0.1)
	shape.shape = cap
	shape.position.y = cap.height * 0.5
	add_child(shape)
	_think = game.rng.randf() * THINK_INTERVAL
	_sidestep_sign = 1.0 if game.rng.randf() < 0.5 else -1.0
	_groan_cd = game.rng.randf_range(1.0, 8.0)
	_wobble = game.rng.randf() * TAU
	_lunger = ZombieLunge.from_defs(_data.get("lunge"))
	if _lunger:
		_lunger.hold_off(game.rng.randf_range(0.6, 2.4))
	_breath_cd = game.rng.randf_range(0.5, 2.0)
	_build_model()


func _scale() -> float:
	match type:
		"boss": return 2.0
		"brute": return 1.35
		"stinker": return 1.12
		"runner": return 0.95
	return 1.0


func _build_model() -> void:
	var rng := game.rng
	if look_seed >= 0:
		rng = RandomNumberGenerator.new()
		rng.seed = look_seed * 7919 + 17
	var o := _pick_look(rng)
	var body := Humanoid.new()
	body.build(game.world, o)
	body.scale = body.scale * _scale()
	body.hunch = 0.35 if type != "runner" else 0.55
	add_child(body)
	_rig = body
	_body = body
	_arm_l = body.arm_l
	_arm_r = body.arm_r
	_leg_l = body.leg_l
	_leg_r = body.leg_r
	_parts = body.meshes
	# Wounds and torn clothes.
	var blood := Color("5a1010")
	body.box(body.spine, Vector3(0.16, 0.14, 0.02), Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.15, 0.4), 0.13), blood)
	body.box(body.spine, Vector3(0.12, 0.06, 0.24), Vector3(0.18, 0.02, 0), o["shirt"].darkened(0.3))
	if rng.randf() < 0.5:
		body.box(body.head, Vector3(0.08, 0.1, 0.02), Vector3(0.09, 0.2, 0.14), blood)
	if type == "screamer":
		body.box(body.head, Vector3(0.1, 0.1, 0.02), Vector3(0, 0.05, 0.15), Color("1a0508"))
	if type == "brute":
		body.box(body.spine, Vector3(0.5, 0.26, 0.12), Vector3(0, 0.14, 0.14), o["skin"].darkened(0.1))
	if type == "stinker":
		# Bloated belly and boils; a gas cloud follows it (see _physics_process).
		body.box(body.spine, Vector3(0.52, 0.36, 0.2), Vector3(0, 0.16, 0.12), Color("a8a860"))
		for k in 5:
			var bp := Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.05, 0.45), 0.2 + rng.randf() * 0.04)
			body.box(body.spine, Vector3(0.07, 0.07, 0.05), bp, Color("c8c050"))
		body.box(body.head, Vector3(0.12, 0.08, 0.03), Vector3(0.04, 0.22, 0.13), Color("c8c050"))
		_build_gas_cloud()
	_dress(body, o)
	if type != "boss":
		body.bake()
	_limp = rng.randf_range(0.0, 0.35)
	_phase_off = rng.randf() * TAU
	var s := _scale()
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.92, 0.88, 0.55)
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.85, 0.8)
	_flash_mat.emission_energy_multiplier = 0.6
	_hp_bar = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.06, 0.06)
	_hp_bar.mesh = bm
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.albedo_color = Color("d84a4a")
	hm.no_depth_test = true
	_hp_bar.material_override = hm
	_hp_bar.position.y = 2.1 * s
	_hp_bar.visible = false
	add_child(_hp_bar)
	_mark = Label3D.new()
	_mark.text = "!"
	_mark.font_size = 96
	_mark.pixel_size = 0.006
	_mark.outline_size = 22
	_mark.modulate = Color("ff3b2f")
	_mark.outline_modulate = Color(0, 0, 0, 0.9)
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.fixed_size = false
	if game.font:
		_mark.font = game.font
	_mark.position.y = 2.45 * s
	_mark.visible = false
	add_child(_mark)


## Outfit palettes: shirt, pants, and an accent used by [method _dress].
const OUTFITS := {
	"office": {"shirt": "d8d8d0", "pants": "2c2a28", "accent": "6a2a3a"},
	"student": {"shirt": "2a3550", "pants": "3a3a48", "accent": "e8e8e0"},
	"patient": {"shirt": "9ac0d0", "pants": "9ac0d0", "accent": "7aa0b0"},
	"doctor": {"shirt": "e8e8e2", "pants": "4a5a6a", "accent": "3a7ab8"},
	"construction": {"shirt": "5a6a7a", "pants": "3a4048", "accent": "f08a20"},
	"police": {"shirt": "2a3a5a", "pants": "1e2a40", "accent": "c8e040"},
	"firefighter": {"shirt": "c8a050", "pants": "c8a050", "accent": "e8e8a0"},
	"ajumma": {"shirt": "c86a8a", "pants": "5a4a6a", "accent": "e8c040"},
	"jogger": {"shirt": "3a5a8a", "pants": "3a5a8a", "accent": "f0f0f0"},
	"soldier": {"shirt": "4f5a3a", "pants": "4f5a3a", "accent": "3a4428"},
	"mart": {"shirt": "e8e8e0", "pants": "2c2a28", "accent": "2fa84f"},
	"hiker": {"shirt": "d8402a", "pants": "3a3e46", "accent": "f2c42a"},
	"delivery": {"shirt": "2a2c30", "pants": "2a2c30", "accent": "2fb4c8"},
	"casual": {"shirt": "", "pants": "", "accent": "8a8478"},
}
## Street outfits a zombie of each type may wear when no theme is forced.
const STREET_LOOKS := {
	"normal": ["office", "office", "student", "casual", "casual", "casual", "ajumma", "construction", "patient", "jogger", "soldier", "police", "mart", "doctor", "hiker", "delivery"],
	"runner": ["jogger", "student", "casual", "soldier", "delivery"],
	"brute": ["construction", "soldier", "casual", "hiker"],
	"screamer": ["ajumma", "patient", "casual", "student"],
	"stinker": ["patient", "casual", "construction"],
}


func _pick_look(rng: RandomNumberGenerator) -> Dictionary:
	if outfit == "":
		var pool: Array = STREET_LOOKS.get(type, STREET_LOOKS["normal"])
		outfit = str(pool[rng.randi_range(0, pool.size() - 1)])
	var female := rng.randf() < 0.5 and type != "brute"
	if outfit == "ajumma":
		female = true
	var def: Dictionary = OUTFITS.get(outfit, OUTFITS["casual"])
	var shirts := [Color("4a4f55"), Color("5a5048"), Color("4f5547"), Color("615a52"), Color("3e4144"), Color("6b6258"),
		Color("7a7468"), Color("3c4a5c"), Color("8a8478"), Color("8a3a3a"), Color("3a6a5a")]
	var pants := [Color("2c2a28"), Color("353b48"), Color("3a3026"), Color("44403a")]
	var hairs := [Color("161412"), Color("2a221c"), Color("4a4038"), Color("6a6460")]
	var styles := ["long", "bun", "long"] if female else ["short", "short", "bald", "short"]
	var shirt: Color = Color(str(def["shirt"])) if str(def["shirt"]) != "" else shirts[rng.randi_range(0, shirts.size() - 1)]
	var pant: Color = Color(str(def["pants"])) if str(def["pants"]) != "" else pants[rng.randi_range(0, pants.size() - 1)]
	# Grime: every outfit is a little dirtier than new.
	shirt = shirt.lerp(Color("4a4438"), rng.randf_range(0.1, 0.3))
	var skin := body_color.lerp(Color("8a9a80"), rng.randf() * 0.3)
	if type == "stinker":
		skin = body_color.lerp(Color("b0b060"), rng.randf() * 0.3)
	var o := {
		"skin": skin,
		"shirt": shirt,
		"pants": pant,
		"hair": hairs[rng.randi_range(0, hairs.size() - 1)],
		"hair_style": styles[rng.randi_range(0, styles.size() - 1)],
		"zombie": true,
		"female": female,
		"barefoot": rng.randf() < 0.35,
		"accent": Color(str(def["accent"])),
		"skirt": female and outfit in ["office", "student"] and rng.randf() < 0.7,
	}
	if outfit == "ajumma":
		o["hair_style"] = "bun"
		o["hair"] = Color("2a1a14")
	match type:
		"brute":
			o["frame"] = "big"
			o["bare_arms"] = true
			o["hair_style"] = "bald"
		"runner":
			o["frame"] = "thin"
		"stinker":
			o["frame"] = "big"
		"screamer":
			o["hair_style"] = "long"
	if o["skirt"]:
		o["pants"] = skin.darkened(0.15)
	return o


## Outfit details on top of the coloured base body.
func _dress(body: Humanoid, o: Dictionary) -> void:
	var acc: Color = o["accent"]
	if o.get("skirt", false):
		body.box(body.hips, Vector3(0.4, 0.3, 0.28), Vector3(0, -0.14, 0), Color(str(OUTFITS[outfit]["pants"])))
	match outfit:
		"office":
			body.box(body.spine, Vector3(0.06, 0.3, 0.02), Vector3(0, 0.34, 0.13), acc)
		"student":
			body.box(body.spine, Vector3(0.14, 0.22, 0.02), Vector3(0, 0.38, 0.13), acc)
			body.box(body.spine, Vector3(0.3, 0.34, 0.12), Vector3(0, 0.32, -0.18), Color("2a2a30"))
		"patient":
			body.box(body.fore_l, Vector3(0.08, 0.04, 0.08), Vector3(0, -0.2, 0), Color("f4f4f0"))
		"doctor":
			body.box(body.spine, Vector3(0.46, 0.5, 0.26), Vector3(0, 0.15, 0), Color("ecece6"))
			body.box(body.spine, Vector3(0.04, 0.2, 0.02), Vector3(-0.08, 0.36, 0.14), acc)
		"construction":
			body.box(body.spine, Vector3(0.47, 0.32, 0.27), Vector3(0, 0.33, 0), acc)
			body.box(body.spine, Vector3(0.48, 0.04, 0.28), Vector3(0, 0.3, 0), Color("e8e8d0"))
			if type != "brute":
				body.dome(0.18, Vector3(0, 0.21, 0), Color("f2c230"))
		"police":
			body.box(body.spine, Vector3(0.47, 0.3, 0.27), Vector3(0, 0.34, 0), acc)
			body.box(body.head, Vector3(0.31, 0.1, 0.31), Vector3(0, 0.3, 0), Color("1e2a40"))
			body.box(body.head, Vector3(0.28, 0.025, 0.12), Vector3(0, 0.26, 0.19), Color("101418"))
		"firefighter":
			for y in [0.18, 0.42]:
				body.box(body.spine, Vector3(0.46, 0.05, 0.26), Vector3(0, y, 0), acc)
			body.dome(0.19, Vector3(0, 0.2, 0), Color("c8281e"))
		"ajumma":
			body.box(body.spine, Vector3(0.4, 0.06, 0.24), Vector3(0, 0.22, 0.01), acc)
			body.box(body.head, Vector3(0.34, 0.03, 0.3), Vector3(0, 0.26, 0.08), Color("e8e8e0"))
		"jogger":
			body.box(body.spine, Vector3(0.04, 0.5, 0.26), Vector3(0.22, 0.25, 0), acc)
		"soldier":
			body.dome(0.19, Vector3(0, 0.2, 0), Color("3f4a2e"))
			body.box(body.spine, Vector3(0.1, 0.1, 0.02), Vector3(0.1, 0.3, 0.13), acc)
		"mart":
			body.box(body.spine, Vector3(0.4, 0.5, 0.02), Vector3(0, 0.22, 0.13), acc)
		"hiker":
			# 등산복: loud windbreaker, sun visor, a small pack with a mat roll.
			body.box(body.spine, Vector3(0.47, 0.08, 0.27), Vector3(0, 0.42, 0), acc)
			body.box(body.head, Vector3(0.32, 0.03, 0.2), Vector3(0, 0.2, 0.14), Color("2a2c30"))
			body.box(body.spine, Vector3(0.3, 0.36, 0.14), Vector3(0, 0.26, -0.2), Color("2f6a8a"))
			body.box(body.spine, Vector3(0.34, 0.1, 0.1), Vector3(0, 0.48, -0.22), Color("8ab04a"))
		"delivery":
			# 배달기사: open-face helmet and the insulated box still on his back.
			if type != "brute":
				body.dome(0.2, Vector3(0, 0.18, 0), Color("e8e8e0"))
			body.box(body.spine, Vector3(0.42, 0.42, 0.34), Vector3(0, 0.3, -0.32), acc)
			body.box(body.spine, Vector3(0.44, 0.06, 0.36), Vector3(0, 0.5, -0.32), Color("e8e8e0"))


## Plane position (x, z).
func plane_pos() -> Vector2:
	return World.to2(global_position)


## Applies [param amount] damage pushed along plane [param dir]. Returns true on kill.
## [param _by] is the survivor who hit (a boss tracks aggro with it).
## [param force] is how hard the blow was (1 = ordinary, heavy weapons more):
## it scales the knockback, the stun ("combat.hit_stun_seconds"), the
## blood and how far the body is thrown.
func take_hit(amount: float, dir: Vector2, _by: Survivor = null, force: float = 1.0) -> bool:
	if hp <= 0.0:
		return false
	if _by:
		last_hit_by = _by
	if dormant:
		wake(_by)
	if grabbing:
		# A teammate's blow tears it off the one it holds.
		game.end_grab(grabbing, "helped", _by)
	if _lunger and _lunger.phase == ZombieLunge.Phase.WINDUP:
		_lunger.cancel()
	var c := game.balance.dict("combat")
	var heavy := force >= 1.75
	game.sfx.play("hit", global_position, -2.0)
	game.sfx.play("flesh", global_position, -3.0 + 2.0 * minf(force, 2.0), 0.12)
	if heavy:
		game.sfx.play("crack", global_position, -2.0, 0.1)
	hp -= amount
	_hit_flash = 0.12
	_stagger = 1.0
	_hit_force = force
	_set_hit_dir(dir)
	var stun_mul := float((c.get("stun_mul", {}) as Dictionary).get(type, 1.0))
	_stun = maxf(_stun, float(c.get("hit_stun_seconds", 0.2)) * minf(force, 2.0) * stun_mul)
	_attack_cd = maxf(_attack_cd, _stun)
	var chest := global_position + Vector3(0, 1.1 * _scale(), 0)
	game.fx.impact(chest, World.to3(dir), force)
	var weight := 1.0 if type != "brute" else 0.25
	if type == "boss":
		weight = 0.025
	_knock = dir * float(c.get("knockback", 4.5)) * minf(force, 2.2) * weight
	if state == State.WANDER:
		state = State.CHASE
	if hp <= 0.0:
		game.sfx.play("crack", global_position, 0.0, 0.1)
		_die(dir * force, chest)
		return true
	return false


func _set_hit_dir(dir: Vector2) -> void:
	_hit_angle = dir.angle()
	# Plane (x, z) into the body frame that faces +z after yaw _facing.
	var l3 := Basis(Vector3.UP, -_facing) * Vector3(dir.x, 0.0, dir.y)
	var local := Vector2(l3.x, l3.z)
	_hit_local = local.normalized() if local != Vector2.ZERO else Vector2(0, -1)


## Fire damage (화염병, 화염방사기): no knockback. [param ignite] seconds
## (if more than now) of burning afterwards, credited to [param by].
## Returns true on kill.
func burn(amount: float, ignite: float = 0.0, by: Survivor = null) -> bool:
	if hp <= 0.0:
		return false
	if by:
		last_hit_by = by
	if ignite > 0.0:
		if burning <= 0.0:
			_burn_puff = 0.0
		burning = maxf(burning, ignite)
		if by:
			_burn_by = by
	hp -= amount
	# No white hit flash: the body glows with the fire instead.
	if burning <= 0.0:
		_hit_flash = 0.05
	_burn_fx -= amount
	if _burn_fx <= 0.0:
		_burn_fx = 12.0
		game.fx.flame(global_position + Vector3(0, 1.0 * _scale(), 0), Vector3(0, 2.0, 0))
	if hp <= 0.0:
		_die(Vector2.from_angle(game.rng.randf() * TAU), global_position + Vector3(0, 1.1 * _scale(), 0))
		return true
	return false


## Host: one tick of burning. Returns true when the fire killed it.
func _tick_burning(delta: float) -> bool:
	if hp <= 0.0:
		# Already killed this frame (it is being freed): don't die twice.
		return true
	burning = maxf(burning - delta, 0.0)
	var me := plane_pos()
	var touch := radius + game.balance.f("fire.contact_range", 0.45)
	var cdps := game.balance.f("fire.contact_dps", 6.0)
	for s in game.survivors:
		if not s.stats.is_downed and s.plane_pos().distance_to(me) <= touch + Survivor.RADIUS:
			s.take_fire(cdps * delta)
	hp -= game.balance.f("fire.burn_dps", 5.0) * delta
	if hp > 0.0:
		return false
	# Keep the flag up so the body falls charred (see Fx.corpse).
	burning = maxf(burning, 0.01)
	if _burn_by and is_instance_valid(_burn_by):
		last_hit_by = _burn_by
		_burn_by.stats.kills += 1
		game.on_kill(_burn_by)
	_die(Vector2.from_angle(game.rng.randf() * TAU), global_position + Vector3(0, 1.1 * _scale(), 0))
	return true


## Every screen: flames licking off a burning body, its glow and crackle.
func _tick_fire_fx(delta: float) -> void:
	if burning <= 0.0 or not visible:
		return
	_burn_puff -= delta
	if _burn_puff <= 0.0:
		_burn_puff = 0.05
		var s := _scale()
		var off := Vector3(randf_range(-0.25, 0.25), randf_range(0.5, 1.6), randf_range(-0.25, 0.25)) * s
		var v := Vector3(0, 1.2, 0) - velocity * 0.4
		game.fx.flame_local(global_position + off, v, 1.1 * s)
	_burn_crackle -= delta
	if _burn_crackle <= 0.0:
		_burn_crackle = randf_range(0.9, 1.5)
		game.sfx.play_local("fire", global_position, -12.0)
	if _burn_mat:
		_burn_mat.emission_energy_multiplier = 0.7 + 0.4 * sin(Time.get_ticks_msec() * 0.025 + _phase_off * 5.0)


## Makes the zombie walk to plane point [param p] for [param seconds] (폭죽
## 미끼), ignoring survivors that are not right next to it.
func lure(p: Vector2, seconds: float) -> void:
	_lure_pos = p
	_lure_time = maxf(_lure_time, seconds)


## [param dir]'s length is the killing blow's force (the body is thrown
## further by heavy blows).
func _die(dir: Vector2, chest: Vector3) -> void:
	death_dir = dir
	if grabbing:
		game.end_grab(grabbing, "helped", last_hit_by)
	game.fx.corpse(self, World.to3(dir))
	# Burned bodies bleed little: the fire seared them.
	game.fx.blood(chest, World.to3(dir.normalized()), 4 if burning > 0.0 else 16, Color("3a1208") if burning > 0.0 else Color("7a1010"))
	game.sfx.play("kill", global_position, 0.0)
	game.shake_at(global_position, 0.12)
	died.emit(self)
	queue_free()


## Slows movement to [param mul] of normal for [param seconds] (traps).
func slow(mul: float, seconds: float) -> void:
	_slow_mul = clampf(mul, 0.0, 1.0)
	_slow_time = maxf(_slow_time, seconds)


## Makes the zombie hunt [param s] (noise, scream).
func alert(s: Survivor) -> void:
	if dormant:
		wake(s)
		return
	if s and not s.stats.is_downed:
		target = s
		state = State.CHASE


## Thrown off by someone breaking its hold: pushed along [param dir] at
## [param push] m/s and staggering for [param stun] seconds; no lunge for a while.
func shove(dir: Vector2, push: float, stun: float) -> void:
	_knock = dir * push
	_stun = maxf(_stun, stun)
	_attack_cd = maxf(_attack_cd, stun)
	_stagger = 1.0
	_hit_force = 1.5
	_set_hit_dir(dir)
	if _lunger:
		_lunger.cancel()


## Lays this zombie down over a body (silent, eyes dark) until someone comes
## close, it is hit or a loud noise wakes it.
func make_dormant() -> void:
	dormant = true
	_groan_cd = 9999.0


## Rises from a [member dormant] crouch with a shriek and goes for [param s]
## (or the nearest survivor), lunging at once.
func wake(s: Survivor = null) -> void:
	if not dormant:
		return
	dormant = false
	_groan_cd = game.rng.randf_range(4.0, 9.0)
	_rise = 0.5
	if s == null or s.stats.is_downed:
		var best := INF
		for o in game.survivors:
			var d := plane_pos().distance_to(o.plane_pos())
			if not o.stats.is_downed and d < best:
				best = d
				s = o
	if s:
		target = s
		state = State.CHASE
		_face(plane_pos().direction_to(s.plane_pos()))
	if _lunger:
		_lunger.phase = ZombieLunge.Phase.READY
	game.on_ambush(self, s)


func _physics_process(delta: float) -> void:
	if game == null or game.ended:
		return
	if game.net_puppet:
		net_tick(delta)
		return
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_hit_flash = maxf(_hit_flash - delta, 0.0)
	_stun = maxf(_stun - delta, 0.0)
	_scream_cd = maxf(_scream_cd - delta, 0.0)
	_sidestep = maxf(_sidestep - delta, 0.0)
	_lunge = maxf(_lunge - delta, 0.0)
	_slow_time = maxf(_slow_time - delta, 0.0)
	_lure_time = maxf(_lure_time - delta, 0.0)
	_spot_cd = maxf(_spot_cd - delta, 0.0)
	_rise = maxf(_rise - delta, 0.0)
	if burning > 0.0 and _tick_burning(delta):
		return
	if dormant:
		_tick_dormant()
		_animate()
		return
	if grabbing:
		_tick_grab()
		_animate()
		return
	if _lunger:
		var entered := _lunger.tick(delta)
		if entered == ZombieLunge.Phase.DASH:
			_lunge_hit = false
			if target:
				_lunge_dir = plane_pos().direction_to(target.plane_pos())
			game.sfx.play("lunge", global_position, 3.0, 0.12)
	_breathe(delta)
	_wobble += delta * speed * 2.5
	_groan_cd -= delta
	if _groan_cd <= 0.0:
		_groan_cd = game.rng.randf_range(5.0, 12.0)
		game.sfx.play("groan" if game.rng.randf() < 0.5 else "groan2", global_position,
			-4.0 if type != "brute" else 2.0, 0.2)
	_think -= delta
	if _think <= 0.0:
		_think = THINK_INTERVAL
		_decide()
		_detour_to = Vector2.INF
		if target and state == State.CHASE:
			var wp := game.world.next_waypoint(plane_pos(), target.plane_pos(), _via)
			var d := game.world.detour(plane_pos(), wp)
			if d != wp:
				_detour_to = d
	if type == "stinker":
		_gas(delta)
	var me := plane_pos()
	var dir := Vector2.ZERO
	match state:
		State.BREACH:
			if _breach and _breach.state.is_intact():
				var stand := _breach.inner_point() if _breach_inside else _breach.outer_point()
				if me.distance_to(stand) > radius + 0.6:
					dir = me.direction_to(stand)
				elif _attack_cd <= 0.0:
					_attack_cd = attack_cooldown
					_lunge = 0.25
					_swipe_right = not _swipe_right
					_face(me.direction_to(_breach.center()))
					_breach.state.damage(barricade_damage * game.posts.damage_mul(_breach))
					game.on_barricade_struck(self, _breach)
					var bpos := World.to3(_breach.center(), 0.8)
					game.sfx.play("thud", bpos, -4.0 if type != "brute" else 2.0)
					game.fx.splinters(bpos, 3 if type != "brute" else 9)
					if type == "brute":
						game.shake_at(bpos, 0.15)
					if not _breach.state.is_intact():
						game.sfx.play("break", bpos, 4.0)
						game.shake_at(bpos, 0.4)
						game.toast("%s이(가) 뚫렸다!" % _breach.label)
			else:
				state = State.CHASE
		State.CHASE:
			if target:
				var dist := me.distance_to(target.plane_pos())
				if _lunger and _lunger.phase == ZombieLunge.Phase.WINDUP:
					# The tell: crouched, eyes on the target, about to dive.
					_face(me.direction_to(target.plane_pos()))
					_lunge_dir = me.direction_to(target.plane_pos())
				elif _lunger and _lunger.phase == ZombieLunge.Phase.DASH:
					dir = _lunge_dir
					if not _lunge_hit and dist <= radius + 0.6:
						_lunge_hit = true
						_lunger.cancel()
						_land_lunge()
				elif _lunger and _stun <= 0.0 and _via == null and target.grabbed_by == null \
						and not target.stats.is_downed and _lunger.can_start(dist):
					_lunger.start()
					game.fear_stats["lunges"] += 1
					_face(me.direction_to(target.plane_pos()))
					game.sfx.play("hiss", global_position, 0.0, 0.1)
					if target == game.player:
						game.show_tip("lunge")
				elif dist <= radius + 0.55 and not target.stats.is_downed:
					_face(me.direction_to(target.plane_pos()))
					if _attack_cd <= 0.0:
						_attack_cd = attack_cooldown
						_lunge = 0.25
						_swipe_right = not _swipe_right
						target.take_zombie_hit(damage * _phase_mul("damage"), me.direction_to(target.plane_pos()), type)
				else:
					dir = me.direction_to(_goal_point())
				if type == "screamer" and _scream_cd <= 0.0 and dist <= sight:
					_scream_cd = float(_data.get("scream_cooldown", 9.0))
					game.sfx.play("scream", global_position, 4.0)
					game.fx.scream_ring(global_position)
					game.on_scream(self)
		State.WANDER:
			if _lure_time > 0.0:
				_wander_to = _lure_pos
				if me.distance_to(_lure_pos) < 1.2:
					_wander_to = _lure_pos + Vector2.from_angle(game.rng.randf() * TAU) * 1.5
			elif me.distance_to(_wander_to) < 0.8 or _wander_to == Vector2.ZERO:
				if lurk_in:
					var r := lurk_in.rect.grow(-1.0)
					_wander_to = Vector2(game.rng.randf_range(r.position.x, r.end.x), game.rng.randf_range(r.position.y, r.end.y))
				else:
					_wander_to = game.world.random_open_point(game.rng, 0.0)
			dir = me.direction_to(game.world.next_waypoint(me, _wander_to))
	var move_speed := speed if (state != State.WANDER or _lure_time > 0.0) else speed * 0.5
	move_speed *= _phase_mul("speed")
	if state == State.CHASE and target and _via == null \
			and me.distance_to(target.plane_pos()) <= game.balance.f("pursuit.burst_radius", 4.0):
		# The last few steps: it lurches in faster.
		move_speed *= game.balance.f("pursuit.burst_mul", 1.2)
	if _lunger and _lunger.phase == ZombieLunge.Phase.DASH:
		move_speed = speed * _phase_mul("speed") * _lunger.speed_mul
	elif _lunger and _lunger.phase == ZombieLunge.Phase.WINDUP:
		move_speed = 0.0
	if _slow_time > 0.0:
		move_speed *= _slow_mul
	if burning > 0.0:
		move_speed *= game.balance.f("fire.speed_mul", 1.15)
	if _stun > 0.0:
		move_speed *= 0.15
		if _lunger and _lunger.phase == ZombieLunge.Phase.DASH:
			_lunger.cancel()
	if _sidestep > 0.0 and not (_lunger and _lunger.phase == ZombieLunge.Phase.DASH):
		dir = (dir + dir.orthogonal() * _sidestep_sign * 1.5).normalized()
	var v := dir * move_speed + _knock
	velocity = Vector3(v.x, 0.0, v.y)
	_knock = _knock.move_toward(Vector2.ZERO, 20.0 * delta)
	move_and_slide()
	global_position.y = 0.0
	if dir != Vector2.ZERO and get_slide_collision_count() > 0 and get_real_velocity().length() < move_speed * 0.35:
		_sidestep = 0.6
	if dir != Vector2.ZERO:
		_face(dir)
	_animate()


## A lunge reached its target: a blow, and maybe a grab (unless rolled through).
func _land_lunge() -> void:
	if target == null or target.stats.is_downed:
		return
	var me := plane_pos()
	var to := me.direction_to(target.plane_pos())
	_attack_cd = attack_cooldown
	_lunge = 0.25
	if target.is_dodging():
		target.take_zombie_hit(0.0, to, type)
		return
	target.take_zombie_hit(damage * _phase_mul("damage"), to, type)
	if not target.stats.is_downed and game.rng.randf() < _lunger.grab_chance:
		game.start_grab(self, target)


## Holding someone: stands on them, faces them; [Survivor] runs the hold.
func _tick_grab() -> void:
	if not is_instance_valid(grabbing) or grabbing.grabbed_by != self or grabbing.stats.is_downed:
		grabbing = null
		return
	var to := grabbing.plane_pos() - plane_pos()
	_face(to)
	var want := grabbing.plane_pos() - to.normalized() * (radius + 0.42)
	var v := (want - plane_pos()) * 8.0
	velocity = Vector3(v.x, 0.0, v.y)
	move_and_slide()
	global_position.y = 0.0


## Lying over a body: wakes when someone comes close (closer when walking).
func _tick_dormant() -> void:
	velocity = Vector3.ZERO
	var near := game.balance.f("ambush.wake_radius", 3.2)
	var quiet := game.balance.f("ambush.wake_radius_walk", 1.9)
	for s in game.survivors:
		if s.stats.is_downed:
			continue
		var d := plane_pos().distance_to(s.plane_pos())
		if d <= (quiet if s.walking else near):
			wake(s)
			return


## First sight of someone by day: a snarl that pulls in the wanderers near it.
func _spotted(s: Survivor) -> void:
	if s == null or _spot_cd > 0.0 or type == "boss":
		return
	var cd := game.balance.f("pursuit.spot_alert_cooldown", 8.0)
	_spot_cd = cd
	game.sfx.play("snarl", global_position, 2.0, 0.15)
	var r := game.balance.f("pursuit.spot_alert_radius", 5.5)
	for o in game.zombies:
		if o != self and o.state == State.WANDER and not o.dormant and o.type != "boss" \
				and o.plane_pos().distance_to(plane_pos()) <= r:
			o._spot_cd = cd
			o.alert(s)


## Hunting zombies close to the local player breathe raggedly now and then.
func _breathe(delta: float) -> void:
	_breath_cd -= delta
	if _breath_cd > 0.0:
		return
	var every := game.balance.f("fear.breath_every", 1.7)
	_breath_cd = every * game.rng.randf_range(0.8, 1.4)
	if state == State.WANDER or game.player == null:
		return
	var d := plane_pos().distance_to(game.player.plane_pos())
	var r := game.balance.f("fear.breath_radius", 6.0)
	if d <= r:
		game.sfx.play_local("breath", global_position + Vector3(0, 1.5, 0), lerpf(2.0, -8.0, d / r), 0.15)


func _face(d: Vector2) -> void:
	_facing = lerp_angle(_facing, atan2(d.x, d.y), 0.2)


func _animate() -> void:
	_rig.rotation.y = _facing
	var dt := get_physics_process_delta_time()
	_stagger = maxf(_stagger - dt * 3.0, 0.0)
	# Off screen nobody sees the limbs swing: pose them only now and then
	# (a crowded night has dozens of zombies outside the view).
	var seen := visible and _on_screen()
	if not seen:
		_offscreen_ticks += 1
		if _offscreen_ticks < OFFSCREEN_POSE_EVERY:
			return
	_offscreen_ticks = 0
	_animate_pose(dt)
	# Ease into the new pose on screen (spotting you, a hit, a lunge); off
	# screen just take it.
	_body.settle(dt, game.balance.f("look.pose_blend_rate", 18.0) if seen else 0.0)


func _animate_pose(dt: float) -> void:
	var v := _net_vel if game.net_puppet else get_real_velocity()
	var amount := clampf(Vector2(v.x, v.z).length() / maxf(speed, 0.1), 0.25, 1.0)
	_body.pose_walk(_wobble + _phase_off, amount, _wobble)
	# Shambling: a limp on one leg, the body swaying side to side.
	_body.shin_r.rotation.x += _limp * 0.6
	_rig.rotation.z = sin(_wobble + _phase_off) * (0.08 + _limp * 0.2)
	# Dead weight: the head lolls and the shoulders roll out of step.
	_body.head.rotation.z += sin(_wobble * 0.5 + _phase_off * 1.7) * 0.22
	_body.head.rotation.y += sin(_wobble * 0.31 + _phase_off) * 0.25
	_body.spine.rotation.z += sin(_wobble + _phase_off) * 0.08
	_body.spine.rotation.y += cos(_wobble * 0.5 + _phase_off) * 0.12
	if type == "runner":
		_body.spine.rotation.x += 0.3
	# Hit: the body bends along the blow (away from whoever hit it), the
	# head snaps, the knees give a little.
	var st := ease(_stagger, 0.7) * minf(_hit_force, 1.8)
	_body.spine.rotation.x += 0.6 * st * _hit_local.y
	_body.spine.rotation.z -= 0.5 * st * _hit_local.x
	_body.head.rotation.x += 0.55 * st * _hit_local.y
	_body.head.rotation.z -= 0.45 * st * _hit_local.x
	_body.hips.position.y -= 0.06 * st
	_body.shin_l.rotation.x += 0.4 * st
	_body.shin_r.rotation.x += 0.3 * st
	# Arms reach for the target; a lunge thrusts them forward.
	var reach := -PI / 2 + 0.35 - (0.5 * _lunge / 0.25)
	_arm_l.rotation = Vector3(reach + sin(_wobble * 1.3) * 0.2, 0, -0.1)
	_arm_r.rotation = Vector3(reach + cos(_wobble * 1.3) * 0.2 + _limp * 0.8, 0, 0.1)
	_body.fore_l.rotation.x = -0.2
	_body.fore_r.rotation.x = -0.2
	if type == "runner":
		_arm_l.rotation.x = -0.6 + sin(_wobble) * 0.9
		_arm_r.rotation.x = -0.6 - sin(_wobble) * 0.9
	if burning > 0.0:
		# On fire: arms thrash up around the head.
		var t := Time.get_ticks_msec() * 0.012 + _phase_off
		_arm_l.rotation = Vector3(-2.3 + sin(t * 1.7) * 0.7, 0, -0.5 + cos(t * 2.3) * 0.3)
		_arm_r.rotation = Vector3(-2.1 + cos(t * 1.9) * 0.7, 0, 0.5 + sin(t * 2.1) * 0.3)
		_body.head.rotation.x += sin(t * 2.6) * 0.25
		_body.spine.rotation.z += sin(t * 1.3) * 0.15
	if st > 0.0:
		# Arms fly up with the blow.
		_arm_l.rotation.x -= 0.7 * st
		_arm_r.rotation.x -= 0.5 * st
		_arm_l.rotation.z -= 0.4 * st
		_arm_r.rotation.z += 0.4 * st
	if _lunge > 0.0:
		# Attack: pound a barricade with both fists, or claw a survivor with
		# alternating arms, the body lurching into it.
		var k := 1.0 - _lunge / 0.25
		var slam := ease(k, 0.35)
		_body.spine.rotation.x += 0.35 * sin(k * PI)
		if state == State.BREACH:
			_arm_l.rotation = Vector3(lerpf(-2.8, -1.1, slam), 0, -0.15)
			_arm_r.rotation = Vector3(lerpf(-2.8, -1.1, slam), 0, 0.15)
		else:
			var arm := _arm_r if _swipe_right else _arm_l
			var side := 1.0 if _swipe_right else -1.0
			arm.rotation = Vector3(lerpf(-2.7, -0.9, slam), lerpf(0.6, -0.5, slam) * side, 0)
	_pose_fear()
	if type == "screamer" and _scream_cd > float(_data.get("scream_cooldown", 9.0)) - 1.0:
		_body.head.rotation.x = -0.6
		_arm_l.rotation = Vector3(-2.4, 0, -0.5)
		_arm_r.rotation = Vector3(-2.4, 0, 0.5)
	_tick_fire_fx(dt)
	var want := 1 if _hit_flash > 0.0 else (2 if burning > 0.0 else 0)
	if want != _overlay:
		_overlay = want
		_flash_on = want == 1
		if want == 2 and _burn_mat == null:
			_burn_mat = StandardMaterial3D.new()
			_burn_mat.albedo_color = Color(0.08, 0.03, 0.01, 0.6)
			_burn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_burn_mat.emission_enabled = true
			_burn_mat.emission = Color(1.0, 0.3, 0.04)
			_burn_mat.emission_energy_multiplier = 1.2
		var m: Material = [null, _flash_mat, _burn_mat][want]
		for p in _parts:
			p.material_overlay = m
	_hp_bar.visible = hp < max_hp
	if _hp_bar.visible:
		_hp_bar.scale.x = maxf(hp / max_hp, 0.02)
	_update_mark(dt)


## Crouch before a lunge, the dive itself, the grab, and lying over a body.
func _pose_fear() -> void:
	var t := Time.get_ticks_msec() * 0.001 + _phase_off
	var pose := _net_pose if game.net_puppet else _fear_pose()
	var crouch := 0.0
	if pose == 4:
		crouch = 1.0
	elif _rise > 0.0:
		crouch = _rise / 0.5
	if crouch > 0.0:
		# Kneeling over a body, tearing at it.
		var k := ease(crouch, 0.6)
		_body.hips.position.y -= 0.52 * k
		_body.leg_l.rotation.x = lerpf(_body.leg_l.rotation.x, -1.45, k)
		_body.leg_r.rotation.x = lerpf(_body.leg_r.rotation.x, -1.3, k)
		_body.shin_l.rotation.x = lerpf(_body.shin_l.rotation.x, 2.35, k)
		_body.shin_r.rotation.x = lerpf(_body.shin_r.rotation.x, 2.2, k)
		_body.spine.rotation.x += 0.95 * k
		_body.head.rotation.x += (0.35 + 0.14 * sin(t * 9.0)) * k
		_arm_l.rotation = _arm_l.rotation.lerp(Vector3(-0.55 + 0.25 * sin(t * 9.0), 0, -0.2), k)
		_arm_r.rotation = _arm_r.rotation.lerp(Vector3(-0.7 - 0.25 * sin(t * 9.0 + 1.0), 0, 0.2), k)
		_rig.rotation.z *= 1.0 - k
		return
	match pose:
		1:
			# The tell: drops low, arms flung back like claws, trembling.
			var k := ease(_lunger.windup_ratio() if _lunger and not game.net_puppet else 0.8, 0.5)
			var shake := sin(t * 47.0) * 0.05 * k
			_body.hips.position.y -= 0.22 * k
			_body.spine.rotation.x += 0.55 * k + shake
			_body.leg_l.rotation.x -= 0.55 * k
			_body.leg_r.rotation.x -= 0.35 * k
			_body.shin_l.rotation.x += 0.9 * k
			_body.shin_r.rotation.x += 0.8 * k
			_body.head.rotation.x -= 0.5 * k
			_arm_l.rotation = Vector3(lerpf(_arm_l.rotation.x, -2.3, k), 0, -0.7 * k)
			_arm_r.rotation = Vector3(lerpf(_arm_r.rotation.x, -2.3, k), 0, 0.7 * k)
		2:
			# The dive: flat out, arms first.
			_body.spine.rotation.x += 0.75
			_body.head.rotation.x -= 0.6
			_body.leg_l.rotation.x = 0.7
			_body.leg_r.rotation.x = -0.4
			_arm_l.rotation = Vector3(-PI / 2 - 0.15, 0, 0.15)
			_arm_r.rotation = Vector3(-PI / 2 - 0.15, 0, -0.15)
		3:
			# Holding on and biting.
			_body.spine.rotation.x += 0.45
			_body.head.rotation.x += 0.35 + 0.25 * maxf(sin(t * 13.0), 0.0)
			_arm_l.rotation = Vector3(-1.4 + 0.12 * sin(t * 21.0), 0.35, -0.1)
			_arm_r.rotation = Vector3(-1.4 + 0.12 * cos(t * 19.0), -0.35, 0.1)
			_body.fore_l.rotation.x = -0.9
			_body.fore_r.rotation.x = -0.9
			_rig.rotation.z = sin(t * 23.0) * 0.06


func _fear_pose() -> int:
	if dormant:
		return 4
	if grabbing:
		return 3
	if _lunger and _lunger.phase == ZombieLunge.Phase.WINDUP:
		return 1
	if _lunger and _lunger.phase == ZombieLunge.Phase.DASH:
		return 2
	return 0


## True when this zombie is (about) inside the camera's view.
func _on_screen() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam == null or cam.is_position_in_frustum(global_position + Vector3(0, 0.9, 0)) \
			or cam.is_position_in_frustum(global_position + Vector3(0, 0.1, 0))


## Shows "!" while this zombie hunts the player (popping when it first
## notices them) and "?" for a moment after it loses them.
func _update_mark(dt: float) -> void:
	if type == "boss":
		return
	var on_player := state != State.WANDER and target != null and target == game.player
	if on_player and not _was_on_player:
		_mark_pop = 0.45
		_lost_t = 0.0
		if game.is_night():
			game.sfx.play("groan", global_position, 2.0, 0.2)
	elif _was_on_player and not on_player and state == State.WANDER and not game.player.stats.is_downed:
		_lost_t = 1.4
	_was_on_player = on_player
	_mark_pop = maxf(_mark_pop - dt, 0.0)
	_lost_t = maxf(_lost_t - dt, 0.0)
	_mark.visible = on_player or _lost_t > 0.0
	if not _mark.visible:
		return
	var crouching := (_net_pose if game.net_puppet else _fear_pose()) == 1
	_mark.text = ("!!" if crouching else "!") if on_player else "?"
	_mark.modulate = Color("ff3b2f") if on_player else Color("ffd24a")
	var k := 1.0 + 0.9 * sin(_mark_pop / 0.45 * PI) if _mark_pop > 0.0 else 1.0
	if crouching:
		k = 1.5 + 0.3 * sin(Time.get_ticks_msec() * 0.04)
	_mark.scale = Vector3.ONE * k


## Day/night multiplier for [param key] ("speed", "damage"); bosses keep theirs.
func _phase_mul(key: String) -> float:
	return 1.0 if type == "boss" else game.zombie_phase_mul(key)


## True when this zombie can tell where [param s] is, [param d] metres away.
## Night: only a survivor who is spotted or holed up in a building (or right
## in its face). Day: within sight (shorter in fog, and against a walker).
## A horde (aggressive by day) always knows.
func senses(s: Survivor, d: float) -> bool:
	if game.is_night():
		return s.exposed() or d <= radius + 0.6
	if aggressive:
		return true
	var mul := game.weather.mul("sight_mul")
	if s.walking:
		mul *= game.balance.f("stealth.day_walk_sight_mul", 0.6)
	return d <= sight * mul


func _decide() -> void:
	if target and target.stats.is_downed:
		target = null
	var me := plane_pos()
	if _lure_time > 0.0:
		# A decoy pulls it away unless a survivor is right in its face.
		var close := false
		for s in game.survivors:
			close = close or (not s.stats.is_downed and me.distance_to(s.plane_pos()) < 2.5)
		if not close:
			target = null
			_via = null
			state = State.WANDER
			return
	var nearest: Survivor = null
	var best := INF
	for s in game.survivors:
		if s.stats.is_downed:
			continue
		var d := me.distance_to(s.plane_pos())
		if d < best and senses(s, d):
			best = d
			nearest = s
	if target_locked:
		pass
	elif nearest:
		if target == null or best < me.distance_to(target.plane_pos()) - 1.2:
			target = nearest
	if target == null:
		state = State.WANDER
		return
	var td := me.distance_to(target.plane_pos())
	if not target_locked and game.is_night():
		# A hidden survivor who slipped far enough away is lost in the dark.
		if not senses(target, td) and td > game.balance.f("stealth.lose_radius", 7.0):
			target = null
			_via = null
			state = State.WANDER
			return
	elif not aggressive and state == State.CHASE and td > sight * game.balance.f("pursuit.day_lose_mul", 2.5):
		target = null
		state = State.WANDER
		return
	if state == State.WANDER:
		state = State.CHASE
		if not game.is_night() and _lure_time <= 0.0:
			_spotted(target)
	lurk_in = null
	var st := game.world.shelter_at(target.plane_pos())
	var sm := game.world.shelter_at(me)
	if st != sm:
		# Leave the shelter we are in first, else enter the target's.
		var sh := sm if sm != null else st
		if _via == null or sm == null or not sh.owns(_via):
			_via = sh.nearest_barricade(me)
		var stand := _via.inner_point() if sm != null else _via.outer_point()
		if _via.state.is_intact() and me.distance_to(stand) < radius + 2.0:
			state = State.BREACH
			_breach = _via
			_breach_inside = sm != null
		elif state == State.BREACH and not _via.state.is_intact():
			state = State.CHASE
	else:
		_via = null
		if state == State.BREACH:
			state = State.CHASE


func _goal_point() -> Vector2:
	if target == null:
		return _wander_to
	if _detour_to != Vector2.INF and plane_pos().distance_to(_detour_to) > 0.6:
		return _detour_to
	return game.world.next_waypoint(plane_pos(), target.plane_pos(), _via)


## Stinker: hurts every standing survivor in the gas cloud.
func _gas(delta: float) -> void:
	var r := float(_data.get("gas_radius", 2.5))
	var dps := float(_data.get("gas_dps", 6.0))
	for s in game.survivors:
		if not s.stats.is_downed and s.plane_pos().distance_to(plane_pos()) <= r:
			s.take_gas(dps * delta)


## Green gas cloud and a faint ground ring that shows how far the gas reaches.
func _build_gas_cloud() -> void:
	var r := float(_data.get("gas_radius", 2.5))
	var p := CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.6
	sm.radial_segments = 6
	sm.rings = 3
	p.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.62, 0.72, 0.2, 0.16)
	p.material_override = m
	p.amount = 36
	p.lifetime = 1.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = r * 0.7
	p.direction = Vector3.UP
	p.spread = 60.0
	p.gravity = Vector3(0, 0.25, 0)
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.4
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.0
	p.position.y = 0.6
	add_child(p)
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.02
	cm.radial_segments = 24
	ring.mesh = cm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.6, 0.7, 0.15, 0.13)
	ring.material_override = rm
	ring.position.y = 0.05
	add_child(ring)


# --- Online (see NetSync) ----------------------------------------------------

## Host: this zombie's state for a snapshot.
func net_state() -> Array:
	var seat := target.index if target and is_instance_valid(target) else -1
	return [net_id, snappedf(global_position.x, 0.01), snappedf(global_position.z, 0.01), snappedf(_facing, 0.01),
		int(state), snappedf(hp / maxf(max_hp, 0.01), 0.001), snappedf(_lunge, 0.01), seat, 1 if _swipe_right else 0,
		snappedf(_hit_angle, 0.01) + (100.0 if _hit_force >= 1.75 else 0.0), _fear_pose(), 1 if burning > 0.0 else 0]


## Friend: takes the host's state from [method net_state].
func net_apply(d: Array) -> void:
	_net_to = Vector3(float(d[1]), 0.0, float(d[2]))
	if _net_to.distance_to(global_position) > 4.0:
		global_position = _net_to
	_net_facing = float(d[3])
	state = int(d[4]) as State
	var new_hp := float(d[5]) * max_hp
	if new_hp < hp - 0.01:
		_hit_flash = 0.12
		_stagger = 1.0
		var ha := float(d[9])
		_hit_force = 2.0 if ha > 50.0 else 1.0
		_set_hit_dir(Vector2.from_angle(ha - (100.0 if ha > 50.0 else 0.0)))
	hp = new_hp
	var lunge := float(d[6])
	if lunge > _lunge + 0.05:
		_lunge = lunge
	var seat := int(d[7])
	target = game.survivors[seat] if seat >= 0 and seat < game.survivors.size() else null
	_swipe_right = int(d[8]) == 1
	if d.size() > 10:
		var pose := int(d[10])
		if _net_pose == 4 and pose != 4:
			_rise = 0.5
		_net_pose = pose
	if d.size() > 11:
		burning = 1.0 if int(d[11]) == 1 else 0.0


## Friend: moves toward the host's position and animates (no thinking).
func net_tick(delta: float) -> void:
	_hit_flash = maxf(_hit_flash - delta, 0.0)
	_lunge = maxf(_lunge - delta, 0.0)
	var before := global_position
	global_position = global_position.lerp(_net_to, clampf(delta * 12.0, 0.0, 1.0))
	_net_vel = (global_position - before) / maxf(delta, 0.001)
	_wobble += delta * speed * 2.5 * (game.zombie_phase_mul("speed") if type != "boss" else 1.0)
	_facing = lerp_angle(_facing, _net_facing, clampf(delta * 15.0, 0.0, 1.0))
	_rise = maxf(_rise - delta, 0.0)
	if _net_pose != 4:
		_breathe(delta)
	_animate()
