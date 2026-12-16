class_name BodyLoot
extends LootSpot
## A dead zombie's belongings (좀비 소지품), searched once by holding
## interact over the body. Its contents were rolled when it died
## ([ZombieLoot]); it rots away after a while. Marked by a small pale ring
## and a glint, so bodies worth a look stand out from the ones that are not.

## Unique id per run (online mirrors match on it).
var body_id := 0
## The rolled items (go to the team stash) and gear ("" for none).
var contents: Array[String] = []
var gear := ""
## Seconds left before the body is gone.
var life := 70.0
## True for a pile of dropped things (떨어진 짐), not a zombie.
var pile := false
var _glint: MeshInstance3D


## Fills the body: [param p_loot] is [method ZombieLoot.roll]'s result.
func setup_body(p_id: int, p_label: String, p_loot: Dictionary, p_life: float) -> void:
	setup(p_label, "body", LootTable.new({}, RandomNumberGenerator.new()), 1, 0)
	body_id = p_id
	contents.assign(p_loot.get("items", []))
	gear = str(p_loot.get("gear", ""))
	life = p_life


func _ready() -> void:
	super._ready()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.scale = Vector3(0.8, 0.2, 0.8)
	_glint = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 6
	sm.rings = 3
	_glint.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("fff4c0")
	_glint.material_override = m
	_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glint.position.y = 0.55
	add_child(_glint)
	_refresh()


## The body's belongings (once). Returns them; empty when already taken.
func search() -> Array[String]:
	if not has_loot():
		return []
	searches_left = 0
	_refresh()
	var out: Array[String] = contents.duplicate()
	return out


## True once it was searched or has rotted away.
func gone() -> bool:
	return not has_loot() or life <= 0.0


func _refresh() -> void:
	if _mat:
		_mat.albedo_color = Color("ffe28a") if has_loot() else Color(0.4, 0.4, 0.4, 0.0)
	if _ring:
		_ring.visible = has_loot()
	if _glint:
		_glint.visible = has_loot()


func _process(delta: float) -> void:
	life -= delta
	if _ring and has_loot():
		var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005 + body_id)
		_ring.scale = Vector3(0.78 + 0.1 * k, 0.2, 0.78 + 0.1 * k)
		_glint.position.y = 0.5 + 0.12 * k
		# Fading out over its last seconds.
		_mat.albedo_color.a = clampf(life / 8.0, 0.25, 1.0)
