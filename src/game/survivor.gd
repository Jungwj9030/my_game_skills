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
## Bled out or turned (see [SurvivorStats.died]): gone for this region.
signal died(survivor: Survivor, turned: bool)

const RADIUS := 0.34

var display_name := ""
var vest_color := Color.RED
var is_bot := false
var index := 0
var game: Game
var stats: SurvivorStats
var loadout: Loadout
## Own backpack (개인 가방): what this survivor picked up. Only what is put
## in a storage box is shared (see [Supplies]).
var bag: Bag
## Job before the outbreak; changes how well this survivor does each task.
var profession: Profession
var controller: RefCounted

# Intent written by the controller (plane vectors).
var move_dir := Vector2.ZERO
var aim_dir := Vector2.DOWN
var want_attack := false
var want_interact := false
## Hold to run (Shift); costs stamina, no attacking while running.
var want_sprint := false
## Set to roll once (Space); the survivor clears it.
var want_roll := false
## Running and rolling fuel (기력).
var stamina: Stamina
## True on frames the survivor is running.
var sprinting := false
## Hold to walk quietly (Ctrl): slow, but the night meter fills very slowly.
var want_walk := false
## True on frames the survivor is walking quietly.
var walking := false
## How the survivor moved this frame: "still", "walk", "move" or "sprint".
var motion := "still"
## Night "내 소음" meter: when it fills, nearby zombies notice this survivor.
var stealth: StealthMeter
## The player's choice: the flashlight lights up at night (and indoors) only
## while this is on. Off, you see less but are much harder to notice.
var flashlight_on := true
## What hurt this survivor last ("normal", "runner", "boss", "gas", "fire" ...)
## and when (seconds, real clock), for the "왜 쓰러졌나" report.
var last_hurt_by := ""
var _blocked_at := -100.0
var last_hurt_at := -100.0
## {cause, tip} from [DeathReport] the last time this survivor went down.
var down_report: Dictionary = {}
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
## Melee swing in progress: seconds since it started (< 0 = none), its
## timing ([SwingTimeline]), style ("sweep", "heavy_sweep", "thrust",
## "overhead", "saw"), side (+1 forehand, -1 backhand; sweeps alternate) and
## whether it is a tired swing. The blow lands when [member _atk_windup]
## runs out.
var _swing_t := -1.0
var _swing_tl: SwingTimeline
var _swing_style := "sweep"
var _swing_side := -1.0
var _swing_tired := false
## Counts swings, so a friend's game sees each new one (see [method net_state]).
var _swing_count := 0
var _atk_windup := 0.0
## Plane direction the last hit came from (directional flinch).
var _hurt_dir := Vector2.ZERO
var _combat: Dictionary = {}
var _recoil := 0.0
var _walk := 0.0

var _rig: Node3D
var _body: Humanoid
var _anim_t := 0.0
var _run_blend := 0.0
var _move_amount := 0.0
var _flinch := 0.0
var _down_anim := 0.0
var _arm_r: Node3D
var _arm_l: Node3D
var _leg_r: Node3D
var _leg_l: Node3D
var _melee_mesh: MeshInstance3D
var _gun_mesh: MeshInstance3D
## Whether the sickness overlay is on, and over how many parts (set only on change).
var _sick_on := false
var _sick_parts := 0
var _light: SpotLight3D
## Soft light around whoever holds a lit flashlight, so the ground at their
## feet and what stands right beside them can be seen.
var _glow: OmniLight3D
var _light_energy := 4.5
var _glow_energy := 0.5
## Faint cone of light in the air ahead of the flashlight (also shows on the
## Compatibility renderer, which has no volumetric fog).
var _beam: MeshInstance3D
var _name_label: Label3D
var _down_label: Label3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _shown_melee := ""
var _shown_gun := ""
var _shown_body := ""
var _armor_meshes: Array[MeshInstance3D] = []
var _sick_label: Label3D
## Small "기력 부족" over the local player's head while too winded to swing
## at full strength.
var _tired_label: Label3D
var _sick_mat: StandardMaterial3D
var _gas_flash := 0.0
## Seconds until an 아드레날린 주사 stands this downed survivor up (0 = none).
var self_revive_in := 0.0
## Fractional ammo used by weapons that fire many times per item (전기톱, 화염방사기).
var _ammo_credit := {}
var _fire_flash := 0.0
## Seconds this survivor keeps burning after fire caught them ("fire.
## survivor_burn_seconds"): flames on the body, "fire.survivor_burn_dps"
## damage, a scream. Rolling ({k:roll}) puts it out at once. Friends get
## only whether it burns.
var on_fire := 0.0
## Seconds until the 화염방사기 may leave another patch of ground fire.
var _patch_cd := 0.0
## Seconds until a 간호사's next 응급처치 (see [RoleDuty]).
var first_aid_left := 0.0
var _fire_puff := 0.0
var _fire_cry := 0.0
var _fire_label: Label3D
var _light_predicted_at := -10000
var _mv: Dictionary = {}
var _roll_t := 0.0
var _roll_cd := 0.0
var _roll_dir := Vector2.DOWN
var _dodge_toast := 0.0
var _bubble: Label3D
var _bubble_t := 0.0
## Online: the friend's network peer id playing this survivor (0 = the host's
## own player or a bot). See [RemoteController].
var peer_id := 0
## Kills this run by zombie type (records and codex for a friend's character).
var kill_types: Dictionary = {}
## Online: blueprints the friend's own character knows (crafting checks).
var blueprints: Array = []
## Character level shown in the team panel (0 = use the host's profile).
var level := 0
var _net_to := Vector3.ZERO
var _net_vel := Vector3.ZERO
var _net_ratio := 0.0
## The zombie holding this survivor (붙잡힘), or null. See [method Game.start_grab].
var grabbed_by: Zombie = null
## The hold's struggle bar and bites while [member grabbed_by] is set.
var grab: GrabHold = null
## Seconds before another zombie may grab this survivor again.
var grab_immune := 0.0
## Friend: the hold's struggle bar from the host (-1 = not held).
var net_grab := -1.0

# --- Co-op actions (see [CoopDirector]) ---
## The downed teammate on my back (업기), or null.
var carrying: Survivor = null
## The teammate carrying me while I am downed, or null.
var carried_by: Survivor = null
## Standing by a wall with hands cupped (받쳐 주기) for a teammate to climb.
var boosting := false
## Waiting to be boosted over the wall I am standing at (담 넘기).
var want_climb := false
## Climb over a wall in progress: seconds elapsed (< 0 = none), from, to.
var climb_t := -1.0
var _climb_from := Vector2.ZERO
var _climb_to := Vector2.ZERO
## My walkie-talkie (무전기).
var radio: Radio
## Female body and voice ([method set_gender]); looks only.
var female := false


## Configures the survivor. Call before adding to the tree.
func setup(p_game: Game, p_index: int, p_name: String, p_color: Color, p_is_bot: bool) -> void:
	game = p_game
	index = p_index
	display_name = p_name
	vest_color = p_color
	is_bot = p_is_bot
	stats = SurvivorStats.from_balance(game.balance)
	var gear := game.balance.dict("weapons").duplicate()
	gear.merge(game.balance.dict("armor"))
	gear.erase("_note")
	loadout = Loadout.new(gear)
	loadout.configure_grades(game.balance.dict("weapon_grades"))
	bag = Bag.from_balance(game.balance)
	profession = Profession.from_defs({}, "")
	_base_speed = game.balance.f("survivor.move_speed", 5.0)
	_speed = _base_speed
	_interact_range = game.balance.f("survivor.interact_range", 1.5)
	_mv = game.balance.dict("movement")
	_combat = game.balance.dict("combat")
	stamina = Stamina.from_defs(_mv)
	stealth = StealthMeter.from_defs(game.balance.dict("stealth"))
	radio = Radio.from_defs(game.balance.dict("radio"))
	collision_layer = World.LAYER_SURVIVOR
	collision_mask = World.LAYER_WALL | World.LAYER_GATE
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
	stats.died.connect(func(t: bool) -> void: died.emit(self, t))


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


## Hair (style, colour) by seat, so four survivors of one gender still differ.
const HAIR_MALE := [["short", Color("1e1a17")], ["short", Color("2a221c")], ["short", Color("3a2a20")], ["short", Color("141210")]]
const HAIR_FEMALE := [["ponytail", Color("1e1a17")], ["long", Color("2a221c")], ["ponytail", Color("3a2a20")], ["long", Color("141210")]]


## Gives this survivor [param g] ([constant CharacterProfile.MALE] or
## [constant CharacterProfile.FEMALE]): rebuilds the body (narrower
## shoulders, long hair or a bun) and switches the voice. Looks only.
func set_gender(g: String) -> void:
	var f := CharacterProfile.clean_gender(g) == CharacterProfile.FEMALE
	if f == female:
		return
	female = f
	if _body == null:
		return
	var old := _body
	var pose := old.transform
	old.spine.remove_child(_light)
	remove_child(old)
	old.queue_free()
	_armor_meshes.clear()
	_build_body()
	_body.transform = pose
	_body.spine.add_child(_light)
	# Held weapons, armour and job gear go back on the new body.
	_shown_melee = "?"
	_shown_gun = "?"
	_shown_body = ""
	if profession and profession.id != "":
		_dress(profession.id)


## [param sound] in this survivor's voice: "hurt" and "down" have a higher
## female take ("hurt_f", "down_f").
func voice(sound: String) -> String:
	return sound + "_f" if female and sound in ["hurt", "down"] else sound


func _build_body() -> void:
	var body := Humanoid.new()
	var hairs: Array = HAIR_FEMALE if female else HAIR_MALE
	var hair: Array = hairs[index % hairs.size()]
	body.build(game.world, {"skin": Color("e0b896") if index != 3 else Color("d4a882"), "shirt": Color("5a6270"),
		"pants": Color("30343c"), "shoes": Color("26221e"), "hair": hair[1], "hair_style": hair[0], "female": female})
	add_child(body)
	_rig = body
	_body = body
	# Team-coloured vest and a backpack: the colour is how you tell survivors apart.
	var w := 0.9 if female else 1.0
	body.box(body.spine, Vector3(0.47 * w, 0.34, 0.27), Vector3(0, 0.33, 0), vest_color)
	body.box(body.spine, Vector3(0.12, 0.08, 0.02), Vector3(-0.12 * w, 0.42, 0.14), vest_color.lightened(0.35))
	body.box(body.spine, Vector3(0.34 * w, 0.4, 0.16), Vector3(0, 0.32, -0.2), Color("4a3f30"))
	body.box(body.spine, Vector3(0.3 * w, 0.12, 0.05), Vector3(0, 0.22, -0.29), Color("3c3326"))
	_melee_mesh = body.box(body.hand_r, Vector3(0.07, 0.82, 0.07), Vector3(0, -0.36, 0), Color("c9a26b"), 0.6)
	_gun_mesh = body.box(body.hand_r, Vector3(0.07, 0.3, 0.1), Vector3(0, -0.1, 0.03), Color("1e1e1e"), 0.4)
	body.bake([_melee_mesh, _gun_mesh])
	_arm_r = body.arm_r
	_arm_l = body.arm_l
	_leg_r = body.leg_r
	_leg_l = body.leg_l


func _build_model() -> void:
	_build_body()
	# Flashlight: a SpotLight3D shines along its local -Z; the rig faces +Z.
	_light = SpotLight3D.new()
	_light.position = Vector3(0.15, 0.4, 0.2)
	_light.rotation.y = PI
	_light.rotation.x = deg_to_rad(-9.0)
	var torch: Dictionary = game.balance.dict("lighting.flashlight")
	_light_energy = float(torch.get("energy", _light_energy))
	_glow_energy = float(torch.get("glow_energy", _glow_energy))
	_light.spot_range = float(torch.get("range", 26.0))
	_light.spot_angle = float(torch.get("angle", 32.0))
	_light.spot_angle_attenuation = 0.6
	_light.spot_attenuation = 0.45
	_light.light_color = Color("fff0c0")
	_light.light_energy = 0.0
	_light.light_volumetric_fog_energy = 0.8
	_light.shadow_enabled = true
	_body.spine.add_child(_light)
	_glow = OmniLight3D.new()
	_glow.position = Vector3(0, 2.4, 0)
	_glow.omni_range = float(torch.get("glow_range", 5.0))
	_glow.light_color = _light.light_color
	_glow.light_energy = 0.0
	_glow.light_volumetric_fog_energy = 0.0
	add_child(_glow)
	_beam = _make_beam()
	_light.add_child(_beam)
	_name_label = _make_label(display_name + (" [BOT]" if is_bot else ""), vest_color.lightened(0.45), 2.2)
	_bubble = _make_label("", Color.WHITE, 3.6)
	_bubble.font_size = 46
	_bubble.outline_size = 14
	_bubble.outline_modulate = Color(0.05, 0.06, 0.1, 0.95)
	_bubble.visible = false
	_down_label = _make_label("쓰러짐!", Color("ff6b6b"), 1.2)
	_down_label.visible = false
	_sick_label = _make_label("감염", Color("a8e040"), 2.5)
	_sick_label.font_size = 32
	_sick_label.visible = false
	_tired_label = _make_label(str(game.balance.dict("movement").get("tired_label", "기력 부족")), Color("ffb070"), 2.8)
	_tired_label.font_size = 26
	_tired_label.outline_size = 6
	_tired_label.visible = false
	_fire_label = _make_label(game.relabel("불붙었다! {k:roll} 키로 굴러서 꺼라"), Color("ffa040"), 3.1)
	_fire_label.font_size = 22
	_fire_label.outline_size = 6
	_fire_label.visible = false
	_sick_mat = StandardMaterial3D.new()
	_sick_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sick_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sick_mat.albedo_color = Color(0.5, 0.75, 0.1, 0.0)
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
	set_profession_data(id, game.balance.dict("professions." + id))


## Whether this survivor's flashlight casts shadows (graphics setting).
func set_flashlight_shadow(on: bool) -> void:
	if _light:
		_light.shadow_enabled = on


## Gives this survivor job [param id] with [param data] (the job's numbers
## with a raised character's perks applied, see [CharacterProfile]).
## Level gains raise max HP ("bonus_max_hp") and stamina ("bonus_stamina").
func set_profession_data(id: String, data: Dictionary) -> void:
	profession = Profession.from_defs({id: data}, id)
	_speed = _base_speed * profession.mul("move_speed")
	bag.capacity = game.balance.f("bag.capacity", 20.0) * profession.mul("bag_capacity")
	stats.max_hp = game.balance.f("survivor.max_hp", 100.0) + profession.bonus("bonus_max_hp")
	stats.hp = stats.max_hp
	stamina = Stamina.from_defs(_mv, profession.bonus("bonus_stamina"), profession.mul("stamina_regen"),
		profession.mul("roll_cost"))
	_dress(id)
	refresh_label()


## Updates the name tag over the head (name, job, [BOT]) after the name,
## job or who controls this survivor changed.
func refresh_label() -> void:
	if _name_label and profession:
		_name_label.text = "%s · %s%s" % [display_name, profession.display_name(), " [BOT]" if is_bot else ""]


## Profession gear so each job reads at a glance: nurse cap and mask, courier
## helmet and delivery box, carpenter hard hat and tool belt, reservist cap.
func _dress(id: String) -> void:
	var b := _body
	b.clear_accessories()
	match id:
		"nurse":
			b.accessory(b.head, Vector3(0.24, 0.08, 0.2), Vector3(0, 0.31, 0.01), Color("f4f4f0"))
			b.accessory(b.head, Vector3(0.07, 0.025, 0.01), Vector3(0, 0.31, 0.112), Color("d83030"))
			b.accessory(b.head, Vector3(0.025, 0.07, 0.01), Vector3(0, 0.31, 0.112), Color("d83030"))
			b.accessory(b.head, Vector3(0.22, 0.09, 0.03), Vector3(0, 0.07, 0.15), Color("bfe0f0"))
			b.accessory(b.spine, Vector3(0.1, 0.1, 0.02), Vector3(0.13, 0.42, 0.145), Color("f4f4f0"))
		"courier":
			b.dome(0.18, Vector3(0, 0.2, 0), Color("e0661e"))
			b.accessory(b.head, Vector3(0.24, 0.05, 0.02), Vector3(0, 0.17, 0.16), Color("202428"))
			b.accessory(b.spine, Vector3(0.46, 0.46, 0.36), Vector3(0, 0.38, -0.36), Color("d8382c"))
			b.accessory(b.spine, Vector3(0.36, 0.1, 0.02), Vector3(0, 0.44, -0.545), Color("f4f4f0"))
		"carpenter":
			b.dome(0.18, Vector3(0, 0.21, 0), Color("f2c230"))
			b.accessory(b.head, Vector3(0.38, 0.025, 0.38), Vector3(0, 0.21, 0.02), Color("f2c230"))
			b.accessory(b.hips, Vector3(0.42, 0.08, 0.28), Vector3(0, 0.02, 0), Color("7a5530"))
			b.accessory(b.hips, Vector3(0.05, 0.22, 0.05), Vector3(0.2, -0.08, 0.08), Color("8a8f98"), 0.3)
		"reservist":
			b.accessory(b.head, Vector3(0.31, 0.1, 0.31), Vector3(0, 0.3, 0), Color("4f5a3a"))
			b.accessory(b.head, Vector3(0.28, 0.025, 0.12), Vector3(0, 0.26, 0.19), Color("3f4a2e"))
			b.accessory(b.spine, Vector3(0.49, 0.12, 0.29), Vector3(0, 0.2, 0), Color("4f5a3a"))
			b.accessory(b.arm_l, Vector3(0.14, 0.08, 0.14), Vector3(0, -0.08, 0), Color("4f5a3a"))


## Plane position (x, z).
func plane_pos() -> Vector2:
	return World.to2(global_position)


## Which way the body faces (rig yaw, radians).
func rig_yaw() -> float:
	return _rig.rotation.y if _rig else 0.0


## Starts a climb over a wall from where I stand to [param to] (see [CoopDirector]).
func begin_climb(to: Vector2) -> void:
	_clear_interact()
	_climb_from = plane_pos()
	_climb_to = to
	climb_t = 0.0
	want_climb = false
	collision_mask = 0


## Moves the climb on by [param k] (0..1). Returns true when it ends.
func move_climb(k: float) -> bool:
	var p := _climb_from.lerp(_climb_to, clampf(k, 0.0, 1.0))
	global_position = World.to3(p)
	if k >= 1.0:
		climb_t = -1.0
		collision_mask = World.LAYER_WALL | World.LAYER_GATE
		return true
	return false


## Friend: sets the climb ends seen from the host.
func net_climb(from: Vector2, to: Vector2, t: float) -> void:
	_climb_from = from
	_climb_to = to
	climb_t = t


## Name and kind of what holding interact would act on now ("" if nothing).
func interact_label() -> String:
	var t := _find_interact_target()
	match t.get("kind", ""):
		"revive": return "E 길게: %s 살리기 · %s 업기" % [(t["node"] as Survivor).display_name, game.key_label("coop")]
		"shutter":
			var gt := t["node"] as ShutterGate
			if gt.is_inside(plane_pos()):
				return "E 길게: 셔터 걸쇠 풀기 (안에서는 혼자, 조용히)"
			return "E 길게: 셔터 같이 들기 (%d/%d명, 시끄럽다)" % [gt.holders(), gt.need]
		"rescue": return "E 길게: 생존자 구하기"
		"repair":
			var b := t["node"] as Barricade
			if not b.state.can_repair():
				return "E 길게: %s 보강 — 목수만 (판자 %d개)" % [b.label, game.supplies.have(self, "planks")]
			return "E 길게: %s 판자 막기 (판자 %d개)" % [b.label, game.supplies.have(self, "planks")]
		"treat":
			var o := t["node"] as Survivor
			if game.supplies.have(self, "med") <= 0:
				return "E 길게: %s 응급처치 — 간호사만 (약 없이 HP +%d)" % [o.display_name, int(profession.bonus("first_aid_heal"))]
			return "E 길게: %s 치료하기 (약 %d개)" % [o.display_name, game.supplies.have(self, "med")]
		"search":
			var spot := t["node"] as LootSpot
			if spot is BodyLoot:
				if (spot as BodyLoot).pile or spot.label == "떨어진 짐":
					return "E 길게: 떨어진 짐 줍기"
				return "E 길게: %s 몸 뒤지기" % spot.label
			if spot is SupplyCrate:
				return "E 길게: %s 열기" % spot.label
			return "E 길게: %s 뒤지기 (남은 %d번)" % [spot.label, spot.searches_left]
		"craft":
			var why := game.craft_blocker(self, craft_choice)
			var rname := game.recipes.display_name(craft_choice)
			if why != "":
				return "작업대: %s — %s · %s 다른 것" % [rname, why, game.key_label("craft_next")]
			return "E 길게: %s 만들기 · %s 다른 것" % [rname, game.key_label("craft_next")]
	return ""


## 0..1 progress of the current hold-interact.
func interact_ratio() -> float:
	if game.net_puppet:
		return _net_ratio
	match _interact_kind:
		"revive": return (_interact_target as Survivor).stats.revive_progress / stats.revive_seconds
		"shutter": return (_interact_target as ShutterGate).progress
		"rescue": return (_interact_target as Stranded).progress / (_interact_target as Stranded).hold_seconds
		"repair": return _interact_progress / _repair_seconds()
		"search": return _interact_progress / _search_seconds(_interact_target as LootSpot)
		"treat": return _interact_progress / _treat_seconds()
		"craft": return _interact_progress / _craft_seconds()
	return 0.0


func _search_seconds(spot: LootSpot) -> float:
	if spot is BodyLoot:
		return profession.task_seconds(game.balance.f("zombie_loot.search_seconds", 1.1), "search_speed")
	if spot is SupplyCrate:
		return game.balance.f("supply_drop.search_seconds", 2.5)
	return profession.task_seconds(game.balance.f("survivor.search_seconds", 1.6), "search_speed")


func _treat_seconds() -> float:
	return game.balance.f("calls.treat_seconds", 1.4)


## True while holding interact over something to search (a spot or a body).
func is_searching() -> bool:
	return _interact_kind == "search"


func _repair_seconds() -> float:
	return profession.task_seconds(game.balance.f("survivor.repair_seconds", 1.2), "repair_speed")


func _craft_seconds() -> float:
	var base := float(game.recipes.get_recipe(craft_choice).get("seconds", 2.5))
	return profession.task_seconds(base, "craft_speed")


## Night lighting: the flashlight shines while [param on], at [param level]
## (0 … 1) of its full brightness.
func set_flashlight(on: bool, level: float = 1.0) -> void:
	_light.light_energy = _light_energy * level if on else 0.0
	_glow.light_energy = _glow_energy * level if on else 0.0
	_beam.visible = on


static var _beam_mat: ShaderMaterial

## Flashlight haze: brightest down the middle of the cone and fading to
## nothing at its sides, so the beam reads as light in the air instead of a
## see-through plastic cone with hard edges. Clear at the lamp (no glare blob
## on the holder) and fading out far.
const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.93, 0.75);
uniform float strength = 0.085;
void fragment() {
	float v = UV.y;
	float along = smoothstep(0.0, 0.3, v) * (1.0 - smoothstep(0.3, 1.0, v));
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float side = facing * facing * facing;
	ALBEDO = tint;
	ALPHA = along * side * strength;
}
"""


func _make_beam() -> MeshInstance3D:
	var length := 6.5
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = tan(deg_to_rad(22.0)) * length
	cm.height = length
	cm.radial_segments = 16
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	if _beam_mat == null:
		var sh := Shader.new()
		sh.code = BEAM_SHADER
		_beam_mat = ShaderMaterial.new()
		_beam_mat.shader = sh
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = _beam_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The cylinder stands along +Y with its narrow top up; lay it along the
	# light's -Z with the narrow end at the lamp.
	mi.rotation.x = PI * 0.5
	mi.position = Vector3(0, 0, -length * 0.5)
	mi.visible = false
	return mi


func _physics_process(delta: float) -> void:
	if game == null or game.ended:
		return
	if game.net_puppet:
		_net_tick(delta)
		return
	stats.tick(delta, game.coop.bleed_mul(self))
	_cooldown = maxf(_cooldown - delta, 0.0)
	_tick_swing(delta)
	_recoil = maxf(_recoil - delta, 0.0)
	_fire_flash = maxf(_fire_flash - delta, 0.0)
	_patch_cd = maxf(_patch_cd - delta, 0.0)
	first_aid_left = maxf(first_aid_left - delta, 0.0)
	if on_fire > 0.0:
		_tick_on_fire(delta)
	_roll_cd = maxf(_roll_cd - delta, 0.0)
	_dodge_toast = maxf(_dodge_toast - delta, 0.0)
	grab_immune = maxf(grab_immune - delta, 0.0)
	if _bubble_t > 0.0:
		_bubble_t -= delta
		_bubble.visible = _bubble_t > 0.0
		_bubble.modulate.a = clampf(_bubble_t / 0.4, 0.0, 1.0)
	stamina.tick(delta)
	sprinting = false
	walking = false
	motion = "still"
	if stats.is_downed:
		_roll_t = 0.0
		_atk_windup = 0.0
		_swing_t = -1.0
		want_roll = false
		velocity = Vector3.ZERO
		_clear_interact()
		game.coop.drop_coop_state(self)
		if stats.is_dead:
			self_revive_in = 0.0
		if self_revive_in > 0.0:
			self_revive_in -= delta
			if self_revive_in <= 0.0:
				self_revive_in = 0.0
				stats.add_revive(stats.revive_seconds)
				game.fx.heal_glow(global_position)
				game.sfx.play("revive", global_position, 0.0)
				game.toast("%s: 아드레날린 주사로 스스로 일어났다!" % display_name)
		_animate()
		return
	if controller:
		controller.call("update", self, delta)
	if grabbed_by and _tick_grabbed(delta):
		_animate()
		return
	if game.coop.step(self, delta):
		_animate()
		return
	if _roll_t > 0.0:
		_roll_t = maxf(_roll_t - delta, 0.0)
		want_roll = false
		var rs := float(_mv.get("roll_distance", 3.6)) / maxf(float(_mv.get("roll_seconds", 0.4)), 0.05)
		velocity = Vector3(_roll_dir.x, 0.0, _roll_dir.y) * rs
		motion = "sprint"
		game.tick_stealth(self, delta)
		move_and_slide()
		global_position.y = 0.0
		_animate()
		return
	if want_roll:
		want_roll = false
		if _roll_cd <= 0.0 and stamina.roll():
			_clear_interact()
			_atk_windup = 0.0
			_swing_t = -1.0
			_roll_dir = move_dir.normalized() if move_dir.length() > 0.1 else aim_dir.normalized()
			_roll_t = float(_mv.get("roll_seconds", 0.42))
			_roll_cd = _roll_t + float(_mv.get("roll_cooldown", 0.25))
			game.sfx.play("swing", global_position, -8.0 if is_bot else -3.0, 0.2)
			game.guide_did(self, "roll")
			_animate()
			return
		elif not is_bot and stamina.winded:
			game.personal(self, "toast", ["숨이 차서 구를 수 없다!"])
	var interacting := want_interact and _handle_interact(delta)
	if not want_interact:
		_clear_interact()
	var mv := Vector2.ZERO if interacting else move_dir.limit_length(1.0) * _speed * stats.speed_multiplier()
	if carrying:
		mv *= game.coop.carry_mul()
	if want_sprint and not interacting and move_dir.length() > 0.1 and stamina.sprint(delta):
		sprinting = true
		mv *= float(_mv.get("sprint_mul", 1.5))
	elif want_walk and not interacting and move_dir.length() > 0.1:
		walking = true
		mv *= game.balance.f("stealth.walk_mul", 0.45)
	if _swing_t >= 0.0 and _swing_tl and _swing_tl.part(_swing_t) == 1 and not interacting:
		# Stepping into the blow.
		mv += aim_dir.normalized() * float(_combat.get("step_speed", 1.8)) * (0.5 if _swing_tired else 1.0)
	velocity = Vector3(mv.x, 0.0, mv.y)
	move_and_slide()
	global_position.y = 0.0
	if carrying:
		game.coop.hold_on_back(self)
	if interacting:
		motion = "walk"
	elif get_real_velocity().length() > 0.3:
		motion = "sprint" if sprinting else ("walk" if walking else "move")
	game.tick_stealth(self, delta)
	var stride_before := int(_walk / PI)
	_walk += get_real_velocity().length() * delta * 2.2
	if int(_walk / PI) != stride_before:
		game.sfx.play("step", global_position, (-22.0 if is_bot else -13.0) + (5.0 if sprinting else 0.0) - (8.0 if walking else 0.0), 0.15)
		if sprinting and int(_walk / PI) % 2 == 0:
			# Running feet are heard by wandering zombies close by.
			game.make_noise(plane_pos(), float(_mv.get("sprint_noise_radius", 5.0)), 0.0, self)
	if _atk_windup > 0.0:
		_atk_windup -= delta
		if _atk_windup <= 0.0:
			_atk_windup = 0.0
			_strike()
	if want_attack and _cooldown <= 0.0 and not interacting and not sprinting:
		_attack()
	_animate()


## True while a zombie holds this survivor (here or, online, on the host).
func is_grabbed() -> bool:
	return grabbed_by != null if not game.net_puppet else net_grab >= 0.0


## Held by a zombie: no moving, swinging or rolling. Space (the roll key)
## struggles; bots struggle by themselves. Returns false when the hold is
## already gone.
func _tick_grabbed(delta: float) -> bool:
	if not is_instance_valid(grabbed_by) or grabbed_by.grabbing != self or grab == null:
		grabbed_by = null
		grab = null
		return false
	velocity = Vector3.ZERO
	_clear_interact()
	_atk_windup = 0.0
	_swing_t = -1.0
	_roll_t = 0.0
	motion = "still"
	if want_roll:
		want_roll = false
		game.sfx.play("struggle", global_position, -6.0 if is_bot else 0.0, 0.2)
		if grab.struggle():
			game.end_grab(self, "struggle")
			return true
	var r := grab.tick(delta, is_bot)
	if r["bite"]:
		game.on_grab_bite(self, grabbed_by)
	if r["free"] and grabbed_by:
		game.end_grab(self, "struggle")
	return true


func _tick_swing(delta: float) -> void:
	if _swing_t >= 0.0:
		_swing_t += delta
		if _swing_tl == null or _swing_t >= _swing_tl.length():
			_swing_t = -1.0


## Poses the body for this frame, then eases it in from the last pose. A
## swing is left crisp (its timeline is the hit's timing).
func _animate() -> void:
	_animate_pose()
	var dt := get_physics_process_delta_time()
	var crisp := _swing_t >= 0.0 or _roll_t > 0.0
	_body.settle(dt, 0.0 if crisp else game.balance.f("look.pose_blend_rate", 18.0))


func _animate_pose() -> void:
	if loadout.melee != _shown_melee:
		_shown_melee = loadout.melee
		_melee_mesh.mesh = WeaponModels.mesh(loadout.melee)
		_melee_mesh.material_override = game.world.actor_vc_mat(0.6)
		_melee_mesh.position = Vector3.ZERO
	if loadout.gun != _shown_gun:
		_shown_gun = loadout.gun
		_gun_mesh.mesh = WeaponModels.mesh(loadout.gun)
		_gun_mesh.material_override = game.world.actor_vc_mat(0.45)
		_gun_mesh.position = Vector3.ZERO
	if loadout.body != _shown_body:
		_shown_body = loadout.body
		_wear_armor(loadout.body)
	_sick_label.visible = stats.infected and not stats.is_downed
	var low := self == game.player and not stats.is_downed and weapon == "melee" \
		and (stamina.winded or stamina.value < weapon_stat("stamina", "melee", float(_mv.get("melee_stamina_cost", 8.0))))
	_tick_fire_look(get_physics_process_delta_time())
	_tired_label.visible = low and on_fire <= 0.0
	if low:
		_tired_label.modulate.a = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.008)
		_tired_label.position.y = 2.8 if not _sick_label.visible else 3.1
	_gas_flash = maxf(_gas_flash - get_physics_process_delta_time(), 0.0)
	var aflame := on_fire > 0.0 and not stats.is_downed
	var sick := stats.infected or _gas_flash > 0.0 or aflame
	if aflame:
		# Glowing orange while the clothes burn.
		_sick_mat.albedo_color = Color(1.0, 0.42, 0.08, 0.3 + 0.15 * sin(Time.get_ticks_msec() * 0.03))
	elif sick:
		_sick_mat.albedo_color = Color(0.5, 0.75, 0.1, _sick_mat.albedo_color.a)
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
		_sick_mat.albedo_color.a = (0.12 + 0.18 * pulse) if stats.infected else 0.25
	if sick != _sick_on or _body.meshes.size() != _sick_parts:
		_sick_on = sick
		_sick_parts = _body.meshes.size()
		for m in _body.meshes:
			m.material_overlay = _sick_mat if sick else null
	_down_label.visible = stats.is_downed and not stats.turned and carried_by == null
	_name_label.visible = not stats.is_downed
	var dt := get_physics_process_delta_time()
	_anim_t += dt
	_flinch = maxf(_flinch - dt * 4.0, 0.0)
	_rig.visible = not stats.turned
	_ring.visible = not stats.is_dead
	if stats.is_dead:
		_down_label.text = "%s · 사망" % display_name
		_down_label.modulate = Color(0.75, 0.75, 0.75)
	elif stats.is_downed:
		var left := int(ceil(stats.bleed_left))
		_down_label.text = ("쓰러짐! %s 살리기 · %s 업기" % [game.key_label("interact"), game.key_label("coop")]) + ("  %d초" % left if stats.bleed_seconds > 0.0 else "")
		_down_label.modulate = Color(1, 1, 1) if stats.bleed_ratio() > 0.35 else Color(1, 0.6 + 0.4 * sin(_anim_t * 12.0), 0.6)
	if carried_by and is_instance_valid(carried_by):
		# Over the carrier's shoulders (소방관 업기), lying across them.
		var yaw := carried_by.rig_yaw() + PI / 2
		_rig.rotation = Vector3(-PI / 2, yaw, 0)
		var along := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI / 2) * Vector3.UP
		_rig.position = Vector3(0, 1.35, 0) - along * 0.85
		_body.pose_walk(0.0, 0.0, _anim_t)
		_body.arm_l.rotation = Vector3(-0.2 + sin(_anim_t * 6.0) * 0.1, 0, -0.3)
		_body.arm_r.rotation = Vector3(-0.2 - sin(_anim_t * 6.0) * 0.1, 0, 0.3)
		_down_anim = 1.0
		return
	if climb_t >= 0.0:
		# Up and over: a hop with the legs tucked.
		var k := game.coop.climb_progress(self)
		_rig.rotation = Vector3(0.0, atan2(_climb_to.x - _climb_from.x, _climb_to.y - _climb_from.y), 0)
		_rig.position = Vector3(0, 1.5 * sin(k * PI), 0)
		_body.pose_walk(0.0, 0.0, _anim_t)
		_body.arm_l.rotation = Vector3(-2.6 + k * 1.6, 0, -0.2)
		_body.arm_r.rotation = Vector3(-2.6 + k * 1.6, 0, 0.2)
		_body.leg_l.rotation.x = -1.2 * sin(k * PI)
		_body.leg_r.rotation.x = -0.9 * sin(k * PI)
		_body.shin_l.rotation.x = 1.6 * sin(k * PI)
		_body.shin_r.rotation.x = 1.3 * sin(k * PI)
		return
	if stats.is_downed:
		# Collapse onto the back over 0.45 s instead of snapping flat.
		_down_anim = minf(_down_anim + dt / 0.45, 1.0)
		var fall := ease(_down_anim, 2.2)
		_rig.rotation = Vector3(-PI / 2 * fall, _rig.rotation.y, 0)
		_rig.position = Vector3(0, 0.2 * fall, 0)
		_body.pose_walk(0.0, 0.0, _anim_t)
		_body.arm_l.rotation = Vector3(-0.4, 0, -0.6)
		_body.arm_r.rotation = Vector3(-2.6, 0, 0.3)
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		_ring.scale = Vector3(1.4 + pulse * 0.2, 0.1, 1.4 + pulse * 0.2)
		_ring_mat.albedo_color = Color(1, 0.3, 0.3).lerp(Color("7cf07c"), stats.revive_progress / stats.revive_seconds)
		return
	_down_anim = 0.0
	_ring.scale = Vector3(1, 0.1, 1)
	_ring_mat.albedo_color = Color(vest_color.lightened(0.3), 0.9 if not is_bot else 0.45)
	if _roll_t > 0.0:
		# Forward roll along the dodge direction, tucked, turning round the
		# body's middle instead of the feet.
		var k := 1.0 - _roll_t / maxf(float(_mv.get("roll_seconds", 0.42)), 0.05)
		var b := Basis(Vector3.UP, atan2(_roll_dir.x, _roll_dir.y)) * Basis(Vector3.RIGHT, TAU * ease(k, 0.8))
		var c := Vector3(0, 0.5, 0)
		_rig.transform = Transform3D(b, c - b * c + Vector3(0, -0.25 * sin(k * PI), 0))
		_body.pose_walk(0.0, 0.0, _anim_t)
		_body.spine.rotation.x = 0.9
		_body.head.rotation.x = 0.5
		_body.leg_l.rotation.x = -1.5
		_body.leg_r.rotation.x = -1.3
		_body.shin_l.rotation.x = 1.9
		_body.shin_r.rotation.x = 1.7
		_body.arm_l.rotation = Vector3(-1.2, 0, -0.2)
		_body.arm_r.rotation = Vector3(-1.2, 0, 0.2)
		_melee_mesh.visible = weapon == "melee"
		_gun_mesh.visible = weapon == "gun"
		return
	_rig.position = Vector3.ZERO
	# Face the aim direction: plane (x, z) → yaw, with the rig's front on +Z.
	var yaw := atan2(aim_dir.x, aim_dir.y)
	_rig.rotation = Vector3(0, lerp_angle(_rig.rotation.y, yaw, clampf(dt * 18.0, 0.0, 1.0)), 0)
	var v := _net_vel if game.net_puppet else get_real_velocity()
	var want := clampf(Vector2(v.x, v.z).length() / maxf(_speed, 0.1), 0.0, 1.0)
	_move_amount = lerpf(_move_amount, want, clampf(dt * 10.0, 0.0, 1.0))
	# Walking direction in the body's own frame (x right, y forward), so the
	# hips turn toward where the legs go while the chest stays on the aim.
	var lv := Basis(Vector3.UP, -_rig.rotation.y) * Vector3(v.x, 0.0, v.z)
	var local := Vector2(lv.x, lv.z) / maxf(_speed, 0.1)
	_run_blend = lerpf(_run_blend, 1.0 if sprinting else 0.0, clampf(dt * 8.0, 0.0, 1.0))
	_body.pose_move(_walk, _move_amount, _anim_t, local, _run_blend)
	if _swing_tired or stamina.winded:
		# Out of breath: shoulders drop, head hangs a little.
		_body.spine.rotation.x += 0.1
		_body.head.rotation.x += 0.12 + sin(_anim_t * 7.0) * 0.03
	_melee_mesh.visible = weapon == "melee"
	_gun_mesh.visible = weapon == "gun"
	if _interact_kind != "":
		# Working with both hands (searching, hammering, crafting, reviving).
		var hammer := sin(_anim_t * 14.0)
		_body.spine.rotation.x = 0.35
		_body.arm_r.rotation = Vector3(-1.2 + hammer * 0.45, 0, 0.1)
		_body.arm_l.rotation = Vector3(-1.0, 0, -0.1)
		_body.fore_r.rotation.x = -0.6
		_body.fore_l.rotation.x = -0.5
	elif weapon == "gun":
		# Two-handed aim along the arm, with recoil kicking the arms up.
		var kick := _recoil * 4.0
		_body.arm_r.rotation = Vector3(-PI / 2 + kick, -0.15, 0)
		_body.arm_l.rotation = Vector3(-PI / 2 + kick * 0.8, 0.42, 0)
		_body.fore_r.rotation.x = 0.0
		_body.fore_l.rotation.x = -0.3
		_body.spine.rotation.x = -kick * 0.15
	elif _swing_t >= 0.0 and _swing_tl:
		_pose_swing()
	else:
		_pose_ready()
	if carrying:
		# Both hands up holding the teammate on my shoulders, bent under the weight.
		_body.spine.rotation.x += 0.25
		_body.arm_l.rotation = Vector3(-2.5, 0.3, -0.2)
		_body.arm_r.rotation = Vector3(-2.5, -0.3, 0.2)
		_body.fore_l.rotation.x = -1.1
		_body.fore_r.rotation.x = -1.1
		_melee_mesh.visible = false
		_gun_mesh.visible = false
	elif boosting:
		# Crouched by the wall, hands cupped low for a foot.
		_body.hips.position.y -= 0.32
		_body.spine.rotation.x = 0.55
		_body.leg_l.rotation.x = -1.0
		_body.leg_r.rotation.x = -1.0
		_body.shin_l.rotation.x = 1.6
		_body.shin_r.rotation.x = 1.6
		_body.arm_l.rotation = Vector3(-1.0, 0.5, 0)
		_body.arm_r.rotation = Vector3(-1.0, -0.5, 0)
		_melee_mesh.visible = false
		_gun_mesh.visible = false
	if is_grabbed():
		# Held: leaning back away from it, twisting, arms shoving at it.
		var jerk := sin(_anim_t * 31.0)
		_body.spine.rotation.x -= 0.35
		_body.spine.rotation.y += jerk * 0.25
		_body.head.rotation.x -= 0.25
		_body.arm_l.rotation = Vector3(-1.25 + jerk * 0.3, 0.3, -0.1)
		_body.arm_r.rotation = Vector3(-1.25 - jerk * 0.3, -0.3, 0.1)
		_rig.rotation.z = jerk * 0.08
	if _flinch > 0.0:
		# Knocked by a hit: the body bends away from where it came from, the
		# head snaps, arms jolt up.
		var f := ease(_flinch, 0.6)
		var away := Vector2(0, -1)
		if _hurt_dir != Vector2.ZERO:
			var lh := Basis(Vector3.UP, -_rig.rotation.y) * Vector3(_hurt_dir.x, 0.0, _hurt_dir.y)
			away = Vector2(lh.x, lh.z).normalized()
		_body.spine.rotation.x += 0.5 * f * away.y
		_body.spine.rotation.z -= 0.4 * f * away.x
		_body.head.rotation.x += 0.45 * f * away.y
		_body.arm_l.rotation.x -= 0.6 * f
		_body.arm_r.rotation.x -= 0.3 * f
		_body.hips.position.y -= 0.06 * f
		_rig.position += Vector3(_hurt_dir.x, 0.0, _hurt_dir.y) * 0.12 * f


## How the melee weapon is carried between swings, by weapon style, so
## each one shows its shape: heavy axes and sledges rest on the shoulder,
## the spear is held up and forward, the chainsaw at the hip pointing out,
## bats and pipes low in front.
func _pose_ready() -> void:
	var b := _body
	match str(game.balance.dict("weapons." + loadout.melee).get("swing", "sweep")):
		"overhead", "heavy_sweep":
			b.arm_r.rotation = Vector3(-0.55, 0.0, 0.25)
			b.fore_r.rotation.x = -2.3
			b.hand_r.rotation = Vector3(0.0, 0.0, 0.0)
		"thrust":
			b.arm_r.rotation = Vector3(-0.45, 0.0, 0.12)
			b.fore_r.rotation.x = -1.25
		"saw":
			b.arm_r.rotation = Vector3(-0.4, 0.0, 0.1)
			b.fore_r.rotation.x = -1.2
			b.arm_l.rotation = Vector3(-0.7, 0.5, 0.0)
			b.fore_l.rotation.x = -1.0
		_:
			b.arm_r.rotation.x = minf(b.arm_r.rotation.x, -0.35)
			b.fore_r.rotation.x = -0.75


## Poses the body along the current melee swing (see [SwingTimeline]): the
## weapon drawn back, the blow with the hips and chest turning into it and
## the front knee bending, then the follow-through and back to ready.
func _pose_swing() -> void:
	var b := _body
	var a := _swing_tl.curve(_swing_t)
	var d := _swing_tl.drive(_swing_t)
	var sag := 0.75 if _swing_tired else 1.0
	var side := _swing_side
	var fwd := Vector3(aim_dir.x, 0.0, aim_dir.y).normalized()
	match _swing_style:
		"thrust":
			# Spear: pull back to the hip with both hands, then drive it out.
			var ext := clampf((a + 1.0) * 0.5, 0.0, 1.1)
			b.arm_r.rotation = Vector3(lerpf(-0.45, -PI / 2 - 0.05, ext), 0.0, 0.15)
			b.fore_r.rotation.x = lerpf(-1.7, 0.0, ext)
			b.arm_l.rotation = Vector3(lerpf(-0.9, -1.5, ext), 0.55, 0.0)
			b.fore_l.rotation.x = lerpf(-1.3, -0.35, ext)
			b.spine.rotation.y = lerpf(0.5, -0.3, ext) * sag
			b.spine.rotation.x += 0.3 * d
			b.head.rotation.y = -b.spine.rotation.y * 0.7
			_rig.position += fwd * 0.22 * d
		"overhead":
			# Axe: raised high behind the head, the back arching, then a chop
			# that bends the whole body down into it.
			var k := clampf((a + 1.0) * 0.5, 0.0, 1.1)
			b.arm_r.rotation = Vector3(lerpf(-3.0, -0.65, k), -0.2, 0.1)
			b.arm_l.rotation = Vector3(lerpf(-2.9, -0.75, k), 0.35, -0.1)
			b.fore_r.rotation.x = lerpf(-1.0, -0.1, k)
			b.fore_l.rotation.x = lerpf(-1.0, -0.3, k)
			b.spine.rotation.x = lerpf(-0.35, 0.6, k) * sag
			b.head.rotation.x = lerpf(0.25, -0.35, k)
			b.hips.position.y -= 0.1 * d
			_rig.position += fwd * 0.12 * d
		"saw":
			# Chainsaw: held out in front with both hands, shaking.
			var j := sin(_anim_t * 70.0) * 0.06
			b.arm_r.rotation = Vector3(-1.25 + j, -0.1, 0.0)
			b.arm_l.rotation = Vector3(-1.2 - j, 0.45, 0.0)
			b.fore_r.rotation.x = -0.35
			b.fore_l.rotation.x = -0.55
			b.spine.rotation.x += 0.2 + j
		_:
			# Bat, pipe, sledge: a diagonal sweep, alternating forehand and
			# backhand; heavy ones are two-handed and turn the whole body.
			var big := 1.3 if _swing_style == "heavy_sweep" else 1.0
			var aa := a * sag
			# Three key poses, blended along the arc: drawn back over the
			# shoulder (elbow bent, weapon behind the head), the blow (arm
			# out in front), and wrapped round the other side.
			var back := Vector4(-2.1, 0.55, -1.7, 0.8)
			var hit := Vector4(-1.45, 0.0, -0.15, 0.0)
			var wrap := Vector4(-1.1, -0.95, -0.45, -0.75)
			var p := hit.lerp(back, -aa) if aa < 0.0 else hit.lerp(wrap, minf(aa, 1.0)) + (wrap - hit) * maxf(aa - 1.0, 0.0)
			b.arm_r.rotation = Vector3(p.x, p.y * side, 0.0)
			b.fore_r.rotation.x = p.z
			b.spine.rotation.y = p.w * side * big
			b.hips.rotation.y = 0.4 * p.w * side * big
			b.head.rotation.y = -0.7 * p.w * side * big
			if _swing_style == "heavy_sweep":
				# Two hands on the handle.
				b.arm_l.rotation = Vector3(p.x + 0.15, p.y * side + 0.55, 0.0)
				b.fore_l.rotation.x = p.z - 0.25
			else:
				# Free hand tucked in front of the chest for balance.
				b.arm_l.rotation = Vector3(-0.8 - 0.3 * d, 0.35, -0.15)
				b.fore_l.rotation.x = -1.3
			b.spine.rotation.x += 0.22 * d * big
			b.hips.position.y -= 0.07 * d * big
			_rig.position += fwd * 0.12 * d
	# Front foot plants, back foot pushes, on every style but the chainsaw.
	if _swing_style != "saw":
		b.leg_l.rotation.x -= 0.5 * d
		b.shin_l.rotation.x += 0.45 * d
		b.leg_r.rotation.x += 0.35 * d
		b.shin_r.rotation.x += 0.2 * d
	if _swing_tired:
		b.spine.rotation.x += 0.12


## Plays the hit reaction. [param from] is the plane direction the blow
## travelled (the body bends along it).
func flinch(from: Vector2 = Vector2.ZERO) -> void:
	_flinch = 1.0
	_hurt_dir = from.normalized() if from != Vector2.ZERO else Vector2.ZERO


func _find_interact_target() -> Dictionary:
	var me := plane_pos()
	var r2 := _interact_range * _interact_range
	for s in game.survivors:
		if s != self and s.stats.is_downed and not s.stats.is_dead and s.carried_by == null \
				and me.distance_squared_to(s.plane_pos()) <= r2 * 1.3:
			return {"kind": "revive", "node": s}
	for s in game.survivors:
		if s != self and can_treat(s) and me.distance_squared_to(s.plane_pos()) <= r2 * 1.3:
			return {"kind": "treat", "node": s}
	var st := game.stranded
	if st and is_instance_valid(st) and st.waiting() and me.distance_to(st.plane_pos()) <= _interact_range + 0.4:
		return {"kind": "rescue", "node": st}
	# Boarding and searching can both be in reach inside a building: the
	# closer one wins.
	var repair: Barricade = null
	if game.supplies.have(self, "planks") > 0:
		var extra := RoleDuty.extra_planks(profession)
		for b in game.world.all_barricades():
			if b.state.can_repair(extra) and b.rect.grow(_interact_range).has_point(me):
				repair = b
				break
	for gt in game.coop.gates:
		if gt.locked and me.distance_squared_to(gt.plane_pos()) <= r2 * 1.4:
			return {"kind": "shutter", "node": gt}
	var search: LootSpot = null
	for spot in game.all_loot_spots():
		if spot.has_loot() and me.distance_squared_to(spot.plane_pos()) <= r2:
			search = spot
			break
	if repair and search:
		if me.distance_to(search.plane_pos()) < me.distance_to(repair.center()):
			return {"kind": "search", "node": search}
		return {"kind": "repair", "node": repair}
	if repair:
		return {"kind": "repair", "node": repair}
	if search:
		return {"kind": "search", "node": search}
	if craft_choice != "" and game.supplies.near_bench(self, _interact_range + 0.4) != null:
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
				game.voice.on_revived(self, other)
				game.sfx.play("revive", other.global_position)
				game.toast("%s → %s 부활!" % [display_name, other.display_name])
				_clear_interact()
		"shutter":
			var gt := _interact_target as ShutterGate
			gt.hold(self)
			if fmod(_interact_progress, 0.6) + delta >= 0.6:
				game.sfx.play("hammer", global_position, -12.0 if is_bot else -6.0, 0.4)
			_interact_progress += delta
		"rescue":
			if (_interact_target as Stranded).hold(delta):
				stats.rescues += 1
				game.on_rescued(self)
				_clear_interact()
		"repair":
			if fmod(_interact_progress, 0.4) + delta >= 0.4:
				game.sfx.play("hammer", global_position, -8.0 if is_bot else -2.0, 0.2)
			_interact_progress += delta
			if _interact_progress >= _repair_seconds():
				_interact_progress = 0.0
				var b := _interact_target as Barricade
				var extra := RoleDuty.extra_planks(profession)
				if b.state.can_repair(extra) and game.supplies.use(self, "planks"):
					var was_full := not b.state.can_repair()
					b.state.add_plank(profession.mul("plank_strength"), extra)
					if extra > 0:
						stats.role_done += 1
					if was_full and not is_bot:
						game.personal(self, "dmg", [World.to3(b.center(), 2.3), 0.0, true, "목수 보강!"])
					game.sfx.play("hammer", World.to3(b.center(), 1.0), 2.0, 0.1)
					game.fx.splinters(World.to3(b.center(), 0.8), 5)
					if not is_bot:
						game.personal(self, "dmg", [World.to3(b.center(), 1.8), 0.0, false,
							"%s 판자 %d/%d" % [b.label, b.state.planks(), b.state.max_planks]])
					game.on_barricade_changed()
					game.guide_did(self, "repair")
		"search":
			if fmod(_interact_progress, 0.5) + delta >= 0.5:
				game.sfx.play("search", global_position, -6.0 if not is_bot else -14.0, 0.2)
			_interact_progress += delta
			var spot := _interact_target as LootSpot
			if _interact_progress >= _search_seconds(spot):
				_interact_progress = 0.0
				game.on_searched(self, spot)
		"treat":
			_interact_progress += delta
			if _interact_progress >= _treat_seconds():
				_interact_progress = 0.0
				treat(_interact_target as Survivor)
				_clear_interact()
		"craft":
			var why := game.craft_blocker(self, craft_choice)
			if why != "":
				_interact_progress = 0.0
				var now := Time.get_ticks_msec() / 1000.0
				if not is_bot and now - _blocked_at > 1.5:
					_blocked_at = now
					game.sfx.play("empty", global_position, -2.0)
					game.personal(self, "dmg", [global_position + Vector3(0, 2.3, 0), 0.0, false, why])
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
	elif _interact_kind == "rescue" and is_instance_valid(_interact_target):
		(_interact_target as Stranded).reset()
	_interact_target = null
	_interact_kind = ""
	_interact_progress = 0.0


## Eats one food (storage first inside a building, else the bag). Returns true if eaten.
func eat() -> bool:
	if stats.is_downed or stats.hunger >= stats.max_hunger - 5.0:
		return false
	if game.supplies.use(self, "food"):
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
		var needs := o.stats.hp < o.stats.max_hp - 5.0 or (o.stats.infected and cures_with_med())
		if o != self and not o.stats.is_downed and needs and o.plane_pos().distance_to(plane_pos()) <= r:
			out.append(o)
	return out


## True when this survivor's ordinary med also cures infection (간호사).
func cures_with_med() -> bool:
	return profession.bonus("med_cures_infection") > 0.0


## True when I can treat teammate [param o] now: they called me (치료해줘)
## and I have a med, or I am a 간호사 and they are hurt (a med, or my
## 응급처치 is ready). See [RoleDuty].
func can_treat(o: Survivor) -> bool:
	if o == self or o.stats.is_downed or o.stats.is_dead:
		return false
	var meds := game.supplies.have(self, "med")
	if game.wants_heal(o) and meds > 0:
		return true
	if not RoleDuty.treats_anyone(profession):
		return false
	if not RoleDuty.needs_care(o.stats.hp, o.stats.max_hp, o.stats.infected, cures_with_med(), profession.mul("treat_below")):
		return false
	return meds > 0 or (RoleDuty.first_aid_amount(profession, first_aid_left) > 0.0 and o.stats.hp < o.stats.max_hp - 5.0)


## Uses one med (see [method Supplies.use]). A nurse's med heals more, also heals
## teammates nearby, and cures infection in everyone it reaches.
## Returns true if used.
func use_med() -> bool:
	if stats.is_downed:
		return false
	var others := aura_targets()
	var self_cure := stats.infected and cures_with_med()
	if stats.hp >= stats.max_hp - 5.0 and others.is_empty() and not self_cure:
		return false
	if game.supplies.use(self, "med"):
		var amount := game.balance.f("survivor.med_heal", 50.0) * profession.mul("med_heal")
		stats.heal(amount)
		var cured: Array[String] = []
		if cures_with_med() and stats.cure():
			cured.append(display_name)
		for o in others:
			stats.role_done += 1
			o.stats.heal(amount * profession.bonus("heal_aura_ratio"))
			if cures_with_med() and o.stats.cure():
				cured.append(o.display_name)
			game.fx.heal_glow(o.global_position)
		game.fx.heal_glow(global_position)
		if not cured.is_empty():
			game.toast("%s(간호사)가 감염 치료: %s" % [display_name, ", ".join(cured)])
		elif not others.is_empty():
			game.toast("%s(간호사)가 %d명을 함께 치료했다" % [display_name, others.size()])
		return true
	return false


## Treats teammate [param o] with one med of mine (치료해줘): heals
## them like a med of mine would (a nurse's also cures infection).
## Returns true if a med was used.
func treat(o: Survivor) -> bool:
	if stats.is_downed or o == null or o.stats.is_downed:
		return false
	var needs := RoleDuty.needs_care(o.stats.hp, o.stats.max_hp, o.stats.infected, cures_with_med())
	if not needs:
		return false
	if not game.supplies.use(self, "med"):
		# 간호사 응급처치: no med, a smaller heal on a cooldown.
		var aid := RoleDuty.first_aid_amount(profession, first_aid_left) if RoleDuty.treats_anyone(profession) else 0.0
		if aid <= 0.0 or o.stats.hp >= o.stats.max_hp - 5.0:
			return false
		first_aid_left = profession.bonus("first_aid_cooldown")
		o.stats.heal(aid)
		stats.role_done += 1
		game.fx.heal_glow(o.global_position)
		game.sfx.play("revive", o.global_position, -8.0)
		game.toast("%s(간호사) → %s 응급처치 +%d" % [display_name, o.display_name, int(aid)])
		o.say("고마워!", Color("ffc0e6"), 1.8)
		return true
	o.stats.heal(game.balance.f("survivor.med_heal", 50.0) * profession.mul("med_heal"))
	if RoleDuty.treats_anyone(profession):
		stats.role_done += 1
	if cures_with_med() and o.stats.cure():
		game.toast("%s(간호사)가 %s의 감염을 치료했다" % [display_name, o.display_name])
	game.fx.heal_glow(o.global_position)
	game.sfx.play("revive", o.global_position, -6.0)
	game.on_treated(self, o)
	return true


## Takes one antidote (해독제) (see [method Supplies.use]) if infected. Returns true if used.
func use_antidote() -> bool:
	if stats.is_downed or not stats.infected:
		return false
	if game.supplies.use(self, "antidote"):
		stats.cure()
		game.fx.heal_glow(global_position)
		game.sfx.play("revive", global_position, -4.0)
		game.toast("%s: 해독제를 먹었다. 감염이 나았다" % display_name)
		return true
	return false


## A zombie's claw for [param amount] from plane direction [param dir]:
## body armour cuts the damage and the infection chance.
func take_zombie_hit(amount: float, dir: Vector2, by: String = "normal") -> void:
	if is_dodging():
		if not is_bot and _dodge_toast <= 0.0:
			_dodge_toast = 1.0
			game.personal(self, "dmg", [global_position + Vector3(0, 2.0, 0), 0.0, false, "회피!"])
		return
	var dmg := amount * loadout.stat("body", "damage_taken", 1.0)
	_hurt_by(by)
	var infected := stats.zombie_hit(dmg, game.rng.randf(), loadout.stat("body", "infect_mul", 1.0))
	game.on_survivor_hit(self, dir)
	if infected:
		game.on_infected(self)


## Remembers what hurt this survivor last (for [DeathReport]).
func _hurt_by(by: String) -> void:
	last_hurt_by = by
	last_hurt_at = Time.get_ticks_msec() / 1000.0


## What took this survivor down: the last thing that hurt it, or the slow
## killers (infection, hunger) when nothing hit it in the last moment.
func down_cause() -> String:
	var recent := Time.get_ticks_msec() / 1000.0 - last_hurt_at < 0.6
	if not recent or last_hurt_by == "":
		if stats.infected:
			return "infection"
		if stats.hunger <= 0.0:
			return "hunger"
	return last_hurt_by if last_hurt_by != "" else "normal"


## Shows a speech bubble over the head for [param seconds] ("위험!", "도와줘!").
func say(text: String, col: Color = Color.WHITE, seconds: float = 2.6) -> void:
	if _bubble == null:
		return
	if game.sync and game.net and game.net.is_host():
		game.sync.on_say(self, text, col, seconds)
	_bubble.text = "“%s”" % text
	_bubble.modulate = col
	_bubble.visible = true
	_bubble_t = seconds


## True when zombies at night know where this survivor is: spotted (내 소음
## full) or holed up in a building, which the night horde always finds.
func exposed() -> bool:
	return stealth.spotted or game.world.shelter_at(plane_pos()) != null


## True in the untouchable part of a dodge roll.
func is_dodging() -> bool:
	return _roll_t > 0.0 and _roll_t > float(_mv.get("roll_seconds", 0.42)) - float(_mv.get("roll_invuln_seconds", 0.3))


## True while rolling (moving fast, not attacking).
func is_rolling() -> bool:
	return _roll_t > 0.0


## Every screen: flames off a burning survivor, a scream now and then, and
## (for the one burning) how to put it out.
func _tick_fire_look(delta: float) -> void:
	var burning := on_fire > 0.0 and not stats.is_downed
	_fire_label.visible = burning and self == game.player
	if not burning:
		return
	_fire_label.modulate.a = 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.012)
	_fire_puff -= delta
	if _fire_puff <= 0.0:
		_fire_puff = 0.04
		var off := Vector3(randf_range(-0.22, 0.22), randf_range(0.4, 1.5), randf_range(-0.22, 0.22))
		game.fx.flame_local(global_position + off, Vector3(0, 1.3, 0) - velocity * 0.4, 1.25)
	_fire_cry -= delta
	if _fire_cry <= 0.0:
		_fire_cry = randf_range(0.8, 1.2)
		game.sfx.play_local(voice("hurt"), global_position, 2.0 if self == game.player else -2.0, 0.25)
		game.sfx.play_local("fire", global_position, -10.0)


## Fire (our own 화염병) for [param amount] (this frame's share).
func take_fire(amount: float) -> void:
	_hurt_by("fire")
	stats.take_damage(amount * loadout.stat("body", "damage_taken", 1.0))
	_fire_flash = 0.3
	_gas_flash = 0.2
	if not stats.is_downed and _roll_t <= 0.0:
		if on_fire <= 0.0:
			_fire_cry = 0.0
		on_fire = maxf(on_fire, game.balance.f("fire.survivor_burn_seconds", 2.5) * game.fire_mul())
	if not is_bot and _fire_flash > 0.0:
		game.on_burned(self)


## Host: one tick of burning on the body. Rolling puts it out.
func _tick_on_fire(delta: float) -> void:
	if stats.is_downed or _roll_t > 0.0:
		if _roll_t > 0.0:
			game.fx.flame(global_position + Vector3(0, 0.3, 0), Vector3(0, 0.6, 0))
		on_fire = 0.0
		return
	on_fire = maxf(on_fire - delta, 0.0)
	_hurt_by("fire")
	stats.take_damage(game.balance.f("fire.survivor_burn_dps", 4.0) * delta * loadout.stat("body", "damage_taken", 1.0))


## Stinker gas for [param amount] (this frame's share). A 소방복 ignores it.
func take_gas(amount: float) -> void:
	if loadout.stat("body", "gas_immune", 0.0) > 0.0:
		return
	_hurt_by("gas")
	stats.take_damage(amount)
	_gas_flash = 0.2
	game.on_gassed(self)


## Shows body armour on the model: a dark plate vest, or a tan turnout coat
## with reflective stripes.
func _wear_armor(id: String) -> void:
	for m in _armor_meshes:
		_body.meshes.erase(m)
		m.queue_free()
	_armor_meshes.clear()
	if id == "":
		return
	var col := Color(str(game.balance.dict("armor." + id).get("color", "2c3540")))
	_armor_meshes.append(_body.box(_body.spine, Vector3(0.5, 0.4, 0.3), Vector3(0, 0.32, 0), col))
	if id == "vest":
		_armor_meshes.append(_body.box(_body.spine, Vector3(0.3, 0.14, 0.02), Vector3(0, 0.4, 0.16), Color("d8d8d0")))
	elif id == "padded":
		# Magazines taped round the chest and forearms with grey duct tape.
		for y in [0.18, 0.34, 0.5]:
			_armor_meshes.append(_body.box(_body.spine, Vector3(0.53, 0.05, 0.33), Vector3(0, y, 0), Color("b0b4b8")))
		_armor_meshes.append(_body.box(_body.spine, Vector3(0.2, 0.26, 0.02), Vector3(0.08, 0.32, 0.16), Color("d8c070")))
		_armor_meshes.append(_body.box(_body.fore_l, Vector3(0.14, 0.24, 0.14), Vector3(0, -0.12, 0), col))
		_armor_meshes.append(_body.box(_body.fore_r, Vector3(0.14, 0.24, 0.14), Vector3(0, -0.12, 0), col))
	else:
		for y in [0.2, 0.42]:
			_armor_meshes.append(_body.box(_body.spine, Vector3(0.52, 0.05, 0.32), Vector3(0, y, 0), Color("e8e8a0")))
		_armor_meshes.append(_body.box(_body.arm_l, Vector3(0.15, 0.3, 0.15), Vector3(0, -0.15, 0), col))
		_armor_meshes.append(_body.box(_body.arm_r, Vector3(0.15, 0.3, 0.15), Vector3(0, -0.15, 0), col))


## Switches the active slot ("melee" or "gun").
func set_weapon(slot: String) -> void:
	weapon = slot


## Stat [param key] of the weapon in [param slot] (active slot when empty).
func weapon_stat(key: String, slot: String = "", fallback: float = 0.0) -> float:
	return loadout.stat(slot if slot != "" else weapon, key, fallback)


func _damage_mul() -> float:
	if not is_bot:
		return 1.0
	return game.balance.f("bots.damage_multiplier", 1.0) * (game.bot_skill.damage if game.bot_skill else 1.0)


## True when the weapon in [param slot] can be used at full strength: it needs
## no ammo, or this survivor can reach (or this survivor has credit for) its ammo.
func has_ammo(slot: String) -> bool:
	var item := loadout.ammo_of(slot)
	return item == "" or game.supplies.have(self, item) > 0 or float(_ammo_credit.get(item, 0.0)) > 0.0


## Uses one shot of the weapon in [param slot]'s ammo. Weapons with
## "uses_per_ammo" take one item per that many uses. Returns false when empty.
func _use_ammo(slot: String) -> bool:
	var item := loadout.ammo_of(slot)
	if item == "":
		return true
	var per := maxi(int(loadout.stat(slot, "uses_per_ammo", 1.0)), 1)
	var credit := float(_ammo_credit.get(item, 0.0))
	if credit <= 0.0:
		if not game.supplies.use(self, item):
			return false
		credit += 1.0
	_ammo_credit[item] = credit - 1.0 / per
	return true


func _attack() -> void:
	if weapon == "gun":
		_shoot()
		return
	var heavy := weapon_stat("damage", "melee", 30.0) >= float(_combat.get("heavy_damage", 70.0))
	var cost := weapon_stat("stamina", "melee", float(_mv.get("melee_stamina_cost", 8.0)))
	_swing_tired = not stamina.attack(cost)
	_swing_style = str(game.balance.dict("weapons." + loadout.in_slot("melee")).get("swing", "sweep"))
	if _swing_style in ["sweep", "heavy_sweep"]:
		_swing_side = -_swing_side
	else:
		_swing_side = 1.0
	_swing_tl = SwingTimeline.make(_combat.get("swing", {}), weapon_stat("windup", "melee", 0.0), heavy, _swing_tired)
	_cooldown = weapon_stat("cooldown", "melee", 0.4) * (stamina.tired_cooldown_mul if _swing_tired else 1.0)
	_swing_count += 1
	if _swing_style == "saw":
		_swing_tl.windup = 0.0
		_swing_t = 0.05
		_strike()
	else:
		_cooldown = maxf(_cooldown, _swing_tl.windup + _swing_tl.strike)
		_swing_t = 0.0
		_atk_windup = maxf(_swing_tl.windup, 0.001)


## Melee: the blow lands (end of the wind-up). Hits every zombie in the
## weapon's arc in front of where the survivor aims now.
func _strike() -> void:
	var dmg := weapon_stat("damage", "melee", 30.0) * _damage_mul()
	if _swing_tired:
		dmg *= stamina.tired_damage_mul
	var dir := aim_dir.normalized()
	var me := plane_pos()
	var wid := loadout.in_slot("melee")
	if not _use_ammo("melee"):
		dmg *= weapon_stat("out_of_ammo_damage", "melee", 1.0)
		if not is_bot and _cooldown > 0.0 and game.rng.randf() < 0.05:
			game.personal(self, "toast", ["기름이 없어 %s 시동이 꺼졌다" % loadout.display_name("melee")])
	game.add_stealth(self, game.balance.f("stealth.attack_fill", 0.12))
	var heavy := weapon_stat("damage", "melee", 30.0) >= float(_combat.get("heavy_damage", 70.0))
	var reach := weapon_stat("range", "melee", 1.6)
	var arc := deg_to_rad(weapon_stat("arc_degrees", "melee", 100.0))
	if wid == "chainsaw":
		game.sfx.play("chainsaw", global_position, -6.0 if is_bot else -1.0, 0.1)
	else:
		game.sfx.play("whoosh_heavy" if heavy else "whoosh", global_position, -5.0 if is_bot else -1.0, 0.12)
		game.fx.slash(World.to3(me, 1.05), World.to3(dir), reach, arc, _swing_side, _swing_style, _swing_tired)
	var force := clampf(dmg / float(_combat.get("force_per_damage", 40.0)),
		float(_combat.get("force_min", 0.6)), float(_combat.get("force_max", 2.6)))
	var hits := 0
	var kills := 0
	for z: Zombie in game.zombies.duplicate():
		var to := z.plane_pos() - me
		if to.length() <= reach + z.radius and absf(dir.angle_to(to)) <= arc * 0.5:
			hits += 1
			if _hit_zombie(z, dmg, dir if wid == "chainsaw" else to.normalized().lerp(dir, 0.5).normalized(), force):
				kills += 1
	if hits > 0 and wid != "chainsaw":
		var key := "kill" if kills > 0 else ("heavy" if heavy else "normal")
		var stop := float((_combat.get("hitstop", {}) as Dictionary).get(key, 0.05))
		if heavy and kills > 0:
			stop += 0.02
		game.personal(self, "hitstop", [stop])
		game.personal(self, "punch", [float((_combat.get("punch", {}) as Dictionary).get(key, 0.03))])
		game.personal(self, "shake", [0.3 if heavy else (0.2 if kills > 0 else 0.14)])
		game.personal(self, "kick", [-dir, 0.12 if heavy else 0.07])
	var noise := weapon_stat("noise", "melee", 0.0)
	var broke := loadout.use("melee")
	if broke != "":
		game.on_weapon_broke(self, "melee", broke)
	if noise > 0.0:
		game.make_noise(me, weapon_stat("noise_radius", "melee", 0.0), noise, self)


func _shoot() -> void:
	_cooldown = weapon_stat("cooldown", "", 0.4) * profession.mul("gun_cooldown")
	var dmg := weapon_stat("damage", "", 30.0) * _damage_mul() * profession.mul("gun_damage")
	if not stamina.attack(weapon_stat("stamina", "", float(_mv.get("gun_stamina_cost", 0.0)))):
		dmg *= stamina.tired_damage_mul
	var dir := aim_dir.normalized()
	var me := plane_pos()
	var wid := loadout.in_slot("gun")
	if is_bot and weapon_stat("cone_degrees", "", 0.0) > 0.0 \
			and _teammate_in_flames(me, dir, deg_to_rad(weapon_stat("cone_degrees", "", 0.0))):
		# A bot holds fire while a teammate stands in the flames' way.
		_cooldown = 0.2
		return
	if not _use_ammo("gun"):
		weapon = "melee"
		game.sfx.play("empty", global_position)
		game.personal(self, "toast", ["%s이(가) 없다! 근접 무기로 바꿈" % Game.ITEM_NAMES.get(loadout.ammo_of("gun"), "탄약")])
		return
	var cone := weapon_stat("cone_degrees", "", 0.0)
	if cone > 0.0:
		_spray_fire(me, dir, dmg, deg_to_rad(cone))
	else:
		var loud := wid == "shotgun" or wid == "pipe_gun"
		var snd := "crossbow" if wid == "crossbow" else ("shotgun" if loud else "gun")
		game.sfx.play(snd, global_position, -3.0 if is_bot else 0.0, 0.08)
		if wid != "crossbow":
			game.fx.muzzle(World.to3(me + dir * 0.7, 1.1), World.to3(dir))
		_recoil = 0.2 if loud else 0.12
		game.personal(self, "shake", [0.32 if loud else (0.08 if wid == "smg" else 0.18)])
		game.personal(self, "kick", [dir, 0.3 if loud else 0.16])
		game.personal(self, "punch", [float((_combat.get("punch", {}) as Dictionary).get("gun", 0.015)) * (2.0 if loud else 1.0)])
		var pellets := maxi(int(weapon_stat("pellets", "", 1)), 1)
		var spread := deg_to_rad(weapon_stat("spread_degrees", "", 0.0))
		var force := clampf(dmg * pellets / float(_combat.get("force_per_damage", 40.0)),
			float(_combat.get("force_min", 0.6)), float(_combat.get("force_max", 2.6)))
		for k in pellets:
			var off := lerpf(-spread * 0.5, spread * 0.5, (k + 0.5) / pellets) if pellets > 1 else 0.0
			if pellets == 1 and spread > 0.0:
				off = game.rng.randf_range(-spread * 0.5, spread * 0.5)
			_fire_ray(me, dir.rotated(off), dmg, force)
	var broke := loadout.use("gun")
	if broke != "":
		game.on_weapon_broke(self, "gun", broke)
	game.make_noise(me, weapon_stat("noise_radius", "", 0.0), weapon_stat("noise", "", 0.0), self)


## The 화염방사기's reach today (rain shortens it, see [method Game.fire_mul]).
func _flame_reach() -> float:
	return weapon_stat("range", "", 5.0) * lerpf(1.0, game.fire_mul(), 0.5)


## True when another standing survivor is inside the flames' cone.
func _teammate_in_flames(me: Vector2, dir: Vector2, cone: float) -> bool:
	var reach := _flame_reach()
	for s in game.survivors:
		if s == self or s.stats.is_downed:
			continue
		var to := s.plane_pos() - me
		if to.length() <= reach + RADIUS and absf(dir.angle_to(to)) <= cone * 0.5 + 0.1:
			return true
	return false


## 화염방사기: burns every zombie in a cone of [param cone] radians, and any
## teammate in it too (weaker, "fire.friendly_mul"), and leaves fire on the
## ground where the jet ends.
func _spray_fire(me: Vector2, dir: Vector2, dmg: float, cone: float) -> void:
	var reach := _flame_reach()
	var wm := game.fire_mul()
	game.fx.flame_jet(World.to3(me + dir * 0.7, 1.1), World.to3(dir), reach)
	game.sfx.play("flame", global_position, -6.0 if is_bot else -2.0, 0.1)
	_recoil = 0.05
	var ignite := weapon_stat("ignite_seconds", "", 0.0) * wm
	for z: Zombie in game.zombies.duplicate():
		var to := z.plane_pos() - me
		if to.length() <= reach + z.radius and absf(dir.angle_to(to)) <= cone * 0.5:
			var killed := z.burn(dmg, ignite, self)
			game.personal(self, "hit", [killed])
			if killed:
				_on_hit(true)
	var ff := game.balance.f("fire.friendly_mul", 0.25)
	for s in game.survivors:
		if s == self or s.stats.is_downed:
			continue
		var to2 := s.plane_pos() - me
		if to2.length() <= reach + RADIUS and absf(dir.angle_to(to2)) <= cone * 0.5:
			s.take_fire(dmg * ff)
	if _patch_cd <= 0.0:
		_patch_cd = game.balance.f("fire.ground_every", 0.3)
		var at := me + dir * reach * game.rng.randf_range(0.65, 0.95)
		game.add_fire_patch(at, game.balance.f("fire.ground_radius", 0.9),
			game.balance.f("fire.ground_seconds", 2.5) * wm, self)


func _fire_ray(me: Vector2, dir: Vector2, dmg: float, force: float = 1.0) -> void:
	var end := me + dir * weapon_stat("range", "", 15.0)
	var q := PhysicsRayQueryParameters3D.create(World.to3(me, 1.1), World.to3(end, 1.1), World.LAYER_WALL)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		end = World.to2(hit["position"])
	# Zombies along the line, nearest first; "pierce" says how many one shot hits.
	var hits: Array = []
	for z in game.zombies:
		var closest := Geometry2D.get_closest_point_to_segment(z.plane_pos(), me, end)
		if closest.distance_to(z.plane_pos()) <= z.radius + 0.1:
			hits.append([me.distance_to(closest), z])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var pierce := maxi(int(weapon_stat("pierce", "", 1)), 1)
	for k in mini(pierce, hits.size()):
		end = me + dir * float(hits[k][0])
		_hit_zombie(hits[k][1], dmg, dir, force)
	game.fx.tracer(World.to3(me + dir * 0.7, 1.1), World.to3(end, 1.1))


## Hits zombie [param z] pushed along [param dir] with [param force] (1 =
## an ordinary blow). Returns true when it died.
func _hit_zombie(z: Zombie, dmg: float, dir: Vector2, force: float = 1.0) -> bool:
	var top := z.global_position + Vector3(0, 2.0 * (2.0 if z.type == "boss" else 1.0), 0)
	var killed := z.take_hit(dmg, dir, self, force)
	game.personal(self, "dmg", [top, dmg * z.last_hit_mul, killed or z.last_hit_mul > 1.0, ""])
	game.personal(self, "hit", [killed])
	_on_hit(killed)
	return killed


func _on_hit(killed: bool) -> void:
	if killed:
		stats.kills += 1
		if weapon == "gun" and profession.id == "reservist":
			stats.role_done += 1
		game.on_kill(self)


# --- Online (see NetSync) ----------------------------------------------------

const NET_KINDS := ["", "revive", "rescue", "repair", "search", "craft", "treat", "shutter"]
## Numbers in [method net_state].
const NET_STRIDE := 27
## Swing styles by number in [method net_state].
const NET_SWINGS := ["sweep", "heavy_sweep", "thrust", "overhead", "saw"]


## Host: fast-changing state for a snapshot (position, aim, health, moves),
## all numbers so the snapshot packs into a float array.
func net_state() -> Array:
	var flags := (1 if stats.is_downed else 0) | (2 if stats.infected else 0) | (4 if sprinting else 0) \
		| (8 if walking else 0) | (16 if stamina.winded else 0) | (32 if stealth.spotted else 0) | (64 if flashlight_on else 0) \
		| (128 if grabbed_by else 0) | (256 if on_fire > 0.0 else 0)
	return [snappedf(global_position.x, 0.01), snappedf(global_position.z, 0.01), snappedf(aim_dir.x, 0.01),
		snappedf(aim_dir.y, 0.01), 1 if weapon == "gun" else 0, flags, snappedf(stats.hp, 0.1), snappedf(stats.hunger, 0.1),
		snappedf(stats.revive_progress, 0.01), snappedf(stamina.value, 0.1), snappedf(stealth.level, 0.01),
		snappedf(_roll_t, 0.01), snappedf(_roll_dir.x, 0.01), snappedf(_roll_dir.y, 0.01), _swing_count % 1000,
		snappedf(_recoil, 0.01), NET_KINDS.find(_interact_kind), snappedf(interact_ratio(), 0.01), snappedf(self_revive_in, 0.1),
		maxi(NET_SWINGS.find(_swing_style), 0) | (8 if _swing_tired else 0) | (16 if _swing_side < 0.0 else 0),
		snappedf(grab.progress, 0.01) if grabbed_by and grab else -1.0,
		carrying.index + 1 if carrying else 0, net_coop_flags(), snappedf(stats.bleed_left, 0.1),
		snappedf(radio.battery, 0.1), snappedf(stats.infected_time, 0.1), snappedf(climb_t, 0.01)]


## Co-op flags for [method net_state]: 1 dead, 2 turned, 4 boosting,
## 8 waiting to climb, 16 climbing.
func net_coop_flags() -> int:
	return (1 if stats.is_dead else 0) | (2 if stats.turned else 0) | (4 if boosting else 0) \
		| (8 if want_climb else 0) | (16 if climb_t >= 0.0 else 0)


## Host: slow-changing state (gear, records) sent a few times a second.
func net_slow() -> Array:
	return [loadout.melee, loadout.gun, loadout.body, loadout.grades.duplicate(), loadout.wear.duplicate(),
		stats.max_hp, stats.kills, stats.revives_given, stats.rescues, stats.items_crafted, stats.items_found, craft_choice,
		bag.contents(), bag.capacity, stats.items_given, stats.role_done, snappedf(first_aid_left, 0.1)]


## Friend: takes [method net_state]. My own survivor keeps its predicted
## position and aim (see [method _net_tick]).
func net_apply(d: Array) -> void:
	var mine := self == game.player
	_net_to = Vector3(float(d[0]), 0.0, float(d[1]))
	if not mine:
		aim_dir = Vector2(float(d[2]), float(d[3]))
		weapon = "gun" if int(d[4]) == 1 else "melee"
		var rt := float(d[11])
		if rt > _roll_t + 0.05:
			_roll_dir = Vector2(float(d[12]), float(d[13]))
		_roll_t = rt
		if _net_to.distance_to(global_position) > 4.0:
			global_position = _net_to
	var flags := int(d[5])
	stats.is_downed = flags & 1 != 0
	stats.infected = flags & 2 != 0
	sprinting = flags & 4 != 0
	walking = flags & 8 != 0
	stamina.winded = flags & 16 != 0
	stealth.spotted = flags & 32 != 0
	on_fire = 1.0 if flags & 256 != 0 else 0.0
	if not mine or Time.get_ticks_msec() - _light_predicted_at > 600:
		flashlight_on = flags & 64 != 0
	var hp := float(d[6])
	if hp < stats.hp - 0.5 and not stats.is_downed:
		flinch()
	stats.hp = hp
	stats.hunger = float(d[7])
	stats.revive_progress = float(d[8])
	stamina.value = float(d[9])
	stealth.level = float(d[10])
	var count := int(d[14])
	if count != _swing_count % 1000:
		# A new swing on the host: play it here from the start.
		_swing_count = count
		var code := int(d[19])
		_swing_style = NET_SWINGS[clampi(code & 7, 0, NET_SWINGS.size() - 1)]
		_swing_tired = code & 8 != 0
		_swing_side = -1.0 if code & 16 != 0 else 1.0
		var heavy := loadout.stat("melee", "damage", 30.0) >= float(_combat.get("heavy_damage", 70.0))
		_swing_tl = SwingTimeline.make(_combat.get("swing", {}), loadout.stat("melee", "windup", 0.0), heavy, _swing_tired)
		_swing_t = 0.0
	var rc := float(d[15])
	if rc > _recoil + 0.03:
		_recoil = rc
		_fire_flash = 0.05
	_interact_kind = NET_KINDS[clampi(int(d[16]), 0, NET_KINDS.size() - 1)]
	_net_ratio = float(d[17])
	self_revive_in = float(d[18])
	net_grab = float(d[20]) if d.size() > 20 and int(d[5]) & 128 != 0 else -1.0
	if d.size() >= NET_STRIDE:
		var ci := int(d[21]) - 1
		var now: Survivor = game.survivors[ci] if ci >= 0 and ci < game.survivors.size() else null
		if now != carrying:
			if carrying and carrying.carried_by == self:
				carrying.carried_by = null
			carrying = now
			if carrying:
				carrying.carried_by = self
		var cf := int(d[22])
		stats.is_dead = cf & 1 != 0
		stats.turned = cf & 2 != 0
		boosting = cf & 4 != 0
		want_climb = cf & 8 != 0
		stats.bleed_left = float(d[23])
		radio.battery = float(d[24])
		stats.infected_time = float(d[25])
		var ct := float(d[26])
		if cf & 16 != 0:
			if climb_t < 0.0:
				net_climb(plane_pos(), plane_pos() + aim_dir, ct)
			climb_t = ct
		else:
			climb_t = -1.0


## Friend: takes [method net_slow].
func net_apply_slow(d: Array) -> void:
	loadout.melee = str(d[0])
	loadout.gun = str(d[1])
	loadout.body = str(d[2])
	loadout.grades = d[3]
	loadout.wear = d[4]
	stats.max_hp = float(d[5])
	stats.kills = int(d[6])
	stats.revives_given = int(d[7])
	stats.rescues = int(d[8])
	stats.items_crafted = int(d[9])
	stats.items_found = int(d[10])
	if self != game.player:
		craft_choice = str(d[11])
	if d.size() > 14:
		var have: Dictionary = d[12]
		for item in bag.counts:
			bag.counts[item] = int(have.get(item, 0))
		bag.capacity = float(d[13])
		stats.items_given = int(d[14])
	if d.size() > 16:
		stats.role_done = int(d[15])
		first_aid_left = float(d[16])


## Friend: shows a one-off action at once, before the host confirms it
## (rolling, switching weapon, choosing a recipe).
func net_predict(action: String, args: Array) -> void:
	match action:
		"roll":
			if _roll_cd <= 0.0 and not stats.is_downed and net_grab < 0.0 and stamina.roll():
				_roll_dir = move_dir.normalized() if move_dir.length() > 0.1 else aim_dir.normalized()
				_roll_t = float(_mv.get("roll_seconds", 0.42))
				_roll_cd = _roll_t + float(_mv.get("roll_cooldown", 0.25))
		"weapon":
			set_weapon(str(args[0]))
		"craft":
			craft_choice = str(args[0])
		"flashlight":
			flashlight_on = not flashlight_on
			_light_predicted_at = Time.get_ticks_msec()


## Friend: the frame for a survivor in the host's world. My own survivor
## reads the keyboard, sends it to the host and moves at once (prediction),
## easing toward where the host says it is; the others glide to the host's
## positions.
func _net_tick(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_tick_swing(delta)
	_recoil = maxf(_recoil - delta, 0.0)
	_fire_flash = maxf(_fire_flash - delta, 0.0)
	_roll_cd = maxf(_roll_cd - delta, 0.0)
	if _bubble_t > 0.0:
		_bubble_t -= delta
		_bubble.visible = _bubble_t > 0.0
		_bubble.modulate.a = clampf(_bubble_t / 0.4, 0.0, 1.0)
	var before := global_position
	if self == game.player and controller:
		controller.call("update", self, delta)
		game.net_send_input(self)
		var mv := Vector2.ZERO
		if _roll_t > 0.0:
			_roll_t = maxf(_roll_t - delta, 0.0)
			mv = _roll_dir * float(_mv.get("roll_distance", 3.6)) / maxf(float(_mv.get("roll_seconds", 0.4)), 0.05)
		elif not stats.is_downed and net_grab < 0.0 and not (want_interact and _interact_kind != "") \
				and not boosting and climb_t < 0.0:
			mv = move_dir.limit_length(1.0) * _speed * stats.speed_multiplier()
			if carrying:
				mv *= game.coop.carry_mul()
			elif want_sprint and move_dir.length() > 0.1 and stamina.value > 1.0 and not stamina.winded:
				mv *= float(_mv.get("sprint_mul", 1.5))
			elif want_walk and move_dir.length() > 0.1:
				mv *= game.balance.f("stealth.walk_mul", 0.45)
		velocity = Vector3(mv.x, 0.0, mv.y)
		move_and_slide()
		global_position.y = 0.0
		# Ease toward the host: firmly when standing still, gently on the move.
		var err := _net_to - global_position
		err.y = 0.0
		if err.length() > 2.5:
			global_position = _net_to
		else:
			var k := 6.0 if (mv.length() < 0.1 and _roll_t <= 0.0) else 0.6
			global_position += err * clampf(delta * k, 0.0, 1.0)
	else:
		if _roll_t > 0.0:
			_roll_t = maxf(_roll_t - delta, 0.0)
		global_position = global_position.lerp(_net_to, clampf(delta * 12.0, 0.0, 1.0))
	_net_vel = (global_position - before) / maxf(delta, 0.001)
	_walk += Vector2(_net_vel.x, _net_vel.z).length() * delta * 2.2
	_animate()
