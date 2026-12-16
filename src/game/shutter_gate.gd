class_name ShutterGate
extends Node3D
## A rolled-down steel shutter (셔터) over one doorway of a locked building
## (잠긴 건물). It blocks survivors and zombies alike (layer
## [constant World.LAYER_GATE]), so a locked building's untouched supplies
## can only be reached two ways, both needing the team:
## - 밖에서 둘이 들기: [member need] people hold E on it from outside at
##   once ([CoopRules.shutter_rate]). Loud: it draws zombies.
## - 담 넘어 들어가 걸쇠 풀기: someone boosted over the wall
##   ([CoopDirector]) holds E on it from inside alone for
##   "unlatch_seconds" to open it quietly.
## At night zombies piled against it tear it open ([member hp]).
## Numbers: the "coop" block.

signal opened(by: Survivor, from_inside: bool)

## True while down (blocking).
var locked := true
## 0..1 how far it is up.
var progress := 0.0
## People needed at once from outside.
var need := 2
## The doorway it covers and its building.
var barricade: Barricade
var shelter: Shelter
## Strength against zombies clawing at it.
var hp := 400.0
var _defs: Dictionary = {}
## Survivor → physics frame it last held the gate.
var _holders: Dictionary = {}
var _ticked := -1
var _body: StaticBody3D
var _shape: CollisionShape3D
var _door: MeshInstance3D
var _tag: Label3D
## Friend: holders count from the host (-1 = count locally).
var net_holders := -1


## Puts the gate over [param b] of building [param sh].
func setup(b: Barricade, sh: Shelter, defs: Dictionary) -> void:
	barricade = b
	shelter = sh
	_defs = defs
	need = int(defs.get("shutter_need", 2))
	hp = float(defs.get("gate_hp", 400.0))


func _ready() -> void:
	var r := barricade.rect
	_body = StaticBody3D.new()
	_body.collision_layer = World.LAYER_GATE
	_body.collision_mask = 0
	_shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(maxf(r.size.x, 0.3), 2.2, maxf(r.size.y, 0.3))
	_shape.shape = bs
	_shape.position = World.to3(r.get_center(), 1.1)
	_body.add_child(_shape)
	add_child(_body)
	# The shutter: grey steel slats over the doorway, yellow-black band at the foot.
	var horizontal := absf(barricade.normal.y) > 0.5
	var width := (r.size.x if horizontal else r.size.y) + 0.2
	_door = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width if horizontal else 0.1, 1.5, 0.1 if horizontal else width)
	_door.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("9aa4ad")
	m.metallic = 0.6
	m.roughness = 0.45
	_door.material_override = m
	_door.position = World.to3(r.get_center(), 0.75)
	add_child(_door)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("5a6066")
	for k in 6:
		var slat := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(width + 0.02 if horizontal else 0.12, 0.04, 0.12 if horizontal else width + 0.02)
		slat.mesh = sb
		slat.material_override = sm
		slat.position = Vector3(0, -0.62 + k * 0.25, 0)
		_door.add_child(slat)
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(width + 0.04 if horizontal else 0.13, 0.12, 0.13 if horizontal else width + 0.04)
	band.mesh = bb
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color("f2c230")
	band.material_override = hm
	band.position = Vector3(0, -0.7, 0)
	_door.add_child(band)
	_tag = Label3D.new()
	_tag.text = "잠김\n둘이 들기 · 담 넘어 걸쇠"
	_tag.font_size = 40
	_tag.pixel_size = 0.01
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.modulate = Color("ffd54a")
	_tag.outline_size = 8
	_tag.position = World.to3(r.get_center() + barricade.normal * 0.5, 0.9)
	add_child(_tag)
	_apply()


## Uses [param f] for the tag over the gate (Korean glyphs).
func set_font(f: Font) -> void:
	if _tag and f:
		_tag.font = f


## Plane position of the doorway.
func plane_pos() -> Vector2:
	return barricade.center()


## True if plane point [param p] is on the building's inside of the gate.
func is_inside(p: Vector2) -> bool:
	return (p - barricade.center()).dot(barricade.normal) < 0.0


## Called each frame by a survivor holding E on the gate.
func hold(s: Node3D) -> void:
	_holders[s] = Engine.get_physics_frames()
	_advance()


## People holding it from outside right now.
func holders() -> int:
	if net_holders >= 0:
		return net_holders
	return _count(false)


func _count(inside: bool) -> int:
	var now := Engine.get_physics_frames()
	var n := 0
	for s in _holders:
		if is_instance_valid(s) and now - int(_holders[s]) <= 1 and is_inside(World.to2((s as Node3D).global_position)) == inside:
			n += 1
	return n


## True while someone outside is lifting it but it needs more hands.
func waiting_for_help() -> bool:
	return locked and holders() > 0 and holders() < need


func _advance() -> void:
	var frame := Engine.get_physics_frames()
	if _ticked == frame or not locked:
		return
	_ticked = frame
	var dt := get_physics_process_delta_time()
	var inside := _count(true) > 0
	var rate := CoopRules.shutter_rate(_defs, _count(false))
	if inside:
		rate = maxf(rate, 1.0 / maxf(float(_defs.get("unlatch_seconds", 2.0)), 0.1))
	progress = minf(progress + rate * dt, 1.0)
	if progress >= 1.0:
		var by: Survivor = null
		for s in _holders:
			if is_instance_valid(s):
				by = s as Survivor
		open(by, inside)


## Zombies clawing at it: [param amount] damage. Returns true if it gave way.
func damage(amount: float) -> bool:
	if not locked:
		return false
	hp -= amount
	if hp <= 0.0:
		open(null, false)
		return true
	return false


## Opens it for good (lifted, unlatched or torn open).
func open(by: Survivor, from_inside: bool) -> void:
	if not locked:
		return
	locked = false
	progress = 1.0
	_apply()
	opened.emit(by, from_inside)


func _apply() -> void:
	if _shape:
		_shape.set_deferred("disabled", not locked)
	if _tag:
		_tag.visible = locked


func _process(delta: float) -> void:
	if _door == null:
		return
	var up := 2.2 if not locked else progress * 1.1
	var shake := 0.03 * sin(Time.get_ticks_msec() * 0.06) if waiting_for_help() else 0.0
	_door.position.y = lerpf(_door.position.y, 0.75 + up, clampf(delta * 6.0, 0.0, 1.0)) + shake
	_door.visible = _door.position.y < 2.9


## Friend: mirrors the host's gate.
func net_set(p_locked: bool, p_progress: float, p_holders: int) -> void:
	progress = p_progress
	net_holders = p_holders
	if p_locked != locked:
		locked = p_locked
		_apply()
