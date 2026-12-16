class_name ShutterStore
extends LootSpot
## A storeroom behind a heavy rolling shutter (셔터 창고). Too heavy for one
## person: it only rises while [member need] survivors hold E on it at the
## same time ([CoopRules.shutter_rate]). Opening it rattles loudly (draws
## zombies), and the room behind is richer than an ordinary spot: more rolls
## per search and a good chance of a weapon. Numbers: "coop" block.

signal opened(by: Survivor)

## True until lifted.
var locked := true
## 0..1 how far the shutter is up.
var progress := 0.0
## People needed at once.
var need := 2
var _defs: Dictionary = {}
## Survivor → physics frame it last held the shutter.
var _holders: Dictionary = {}
var _door: MeshInstance3D
var _tag: Label3D
var _slats: Array[MeshInstance3D] = []
## Last physics frame the progress was advanced (once per frame).
var _ticked := -1
## Friend: holders count from the host (-1 = count locally).
var net_holders := -1


## Sets the shutter rules from a "coop" block.
func setup_shutter(defs: Dictionary) -> void:
	_defs = defs
	need = int(defs.get("shutter_need", 2))
	rolls_per_search = int(defs.get("shutter_rolls", 4))
	searches_left = int(defs.get("shutter_searches", 3))
	max_searches = searches_left


func _ready() -> void:
	super._ready()
	# The shutter: a slatted grey-steel panel standing over the spot.
	_door = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.6, 1.4, 0.12)
	_door.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("9aa4ad")
	m.metallic = 0.6
	m.roughness = 0.45
	_door.material_override = m
	_door.position = Vector3(0, 0.7, 0)
	add_child(_door)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("4d5257")
	sm.metallic = 0.5
	sm.roughness = 0.5
	for k in 6:
		var slat := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(1.62, 0.04, 0.14)
		slat.mesh = sb
		slat.material_override = sm
		slat.position = Vector3(0, -0.6 + k * 0.24, 0)
		_door.add_child(slat)
		_slats.append(slat)
	if not locked:
		_door.position.y = 2.1
	# Yellow-black hazard band along the bottom, and a tag that shows
	# through roofs: it needs two people.
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(1.64, 0.12, 0.15)
	band.mesh = bb
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color("f2c230")
	band.material_override = hm
	band.position = Vector3(0, -0.66, 0)
	_door.add_child(band)
	_tag = Label3D.new()
	_tag.text = "셔터 · 둘이 들기"
	_tag.font_size = 34
	_tag.pixel_size = 0.01
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.modulate = Color("8fb4ff")
	_tag.outline_size = 8
	_tag.position = Vector3(0, 2.0, 0)
	add_child(_tag)


## Uses [param f] for the tag over the shutter (Korean glyphs).
func set_font(f: Font) -> void:
	if _tag and f:
		_tag.font = f


## Bots and the search prompt see no loot until the shutter is up.
func has_loot() -> bool:
	return not locked and super.has_loot()


## Called each frame by a survivor holding E on the shutter.
func hold(s: Node) -> void:
	_holders[s] = Engine.get_physics_frames()
	_advance()


## People holding it right now.
func holders() -> int:
	if net_holders >= 0:
		return net_holders
	var now := Engine.get_physics_frames()
	var n := 0
	for s in _holders:
		if is_instance_valid(s) and now - int(_holders[s]) <= 1:
			n += 1
	return n


## True while someone is holding it but it still needs more hands.
func waiting_for_help() -> bool:
	return locked and holders() > 0


func _advance() -> void:
	var frame := Engine.get_physics_frames()
	if _ticked == frame or not locked:
		return
	_ticked = frame
	var dt := get_physics_process_delta_time()
	progress = minf(progress + CoopRules.shutter_rate(_defs, holders()) * dt, 1.0)
	if progress >= 1.0:
		locked = false
		_refresh()
		var by: Node = null
		for s in _holders:
			by = s
		opened.emit(by as Survivor)


func _process(delta: float) -> void:
	super._process(delta)
	if _door == null:
		return
	var up := 2.1 if not locked else progress * 1.0
	# A held shutter that will not budge shudders.
	var shake := 0.03 * sin(Time.get_ticks_msec() * 0.06) if locked and holders() > 0 and holders() < need else 0.0
	_door.position.y = lerpf(_door.position.y, 0.7 + up, clampf(delta * 6.0, 0.0, 1.0)) + shake
	_door.visible = _door.position.y < 2.7
	if _tag:
		_tag.visible = locked


func _refresh() -> void:
	super._refresh()
	if _mat and locked:
		_mat.albedo_color = Color("8fb4ff")


## Friend: mirrors the host's shutter.
func net_set(p_locked: bool, p_progress: float, p_holders: int) -> void:
	var was := locked
	locked = p_locked
	progress = p_progress
	net_holders = p_holders
	if was != locked:
		_refresh()
