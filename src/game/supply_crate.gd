class_name SupplyCrate
extends LootSpot
## Air-dropped supply crate (재난문자 event). Searched once (hold E) for fixed
## contents from "supply_drop" in game_balance.json, marked by red flare smoke
## and a light so it can be seen from across the block.

var contents: Array[String] = []
var bonus_weapon := ""
## True for the helicopter crate: its weapon is always given.
var always_weapon := false
var _light: OmniLight3D


## Fills the crate from the "supply_drop" block [param data].
func setup_crate(data: Dictionary) -> void:
	setup(str(data.get("label", "보급 상자")), "supply", LootTable.new({}, RandomNumberGenerator.new()), 1, 0)
	contents.clear()
	var c: Dictionary = data.get("contents", {})
	for item in c:
		for k in int(c[item]):
			contents.append(item)
	bonus_weapon = str(data.get("weapon", ""))


func _ready() -> void:
	super._ready()
	var crate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.1, 0.8, 0.8)
	crate.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("4d5a32")
	crate.material_override = m
	crate.position.y = 0.4
	add_child(crate)
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(1.12, 0.12, 0.82)
	band.mesh = bb
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color("d0d0c0")
	band.material_override = bmat
	band.position.y = 0.4
	add_child(band)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.25, 0.2)
	_light.omni_range = 7.0
	_light.light_energy = 2.5
	_light.position = Vector3(0.7, 0.6, 0.0)
	add_child(_light)
	var smoke := CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	sm.radial_segments = 6
	sm.rings = 3
	smoke.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.9, 0.35, 0.3, 0.3)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke.material_override = smat
	smoke.amount = 40
	smoke.lifetime = 3.0
	smoke.direction = Vector3(0.3, 1, 0)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 1.2
	smoke.initial_velocity_max = 2.0
	smoke.gravity = Vector3(0.4, 0.2, 0)
	smoke.scale_amount_min = 0.6
	smoke.scale_amount_max = 1.6
	smoke.position = Vector3(0.7, 0.3, 0)
	add_child(smoke)


## Opens the crate once: returns its contents.
func search() -> Array[String]:
	if not has_loot():
		return []
	searches_left = 0
	_refresh()
	if _light:
		_light.light_energy = 0.4
	return contents.duplicate()
