class_name LootSpot
extends Node3D
## A building entrance survivors can search (hold E) a limited number of times.
## Shown as a glowing ring on the ground; dims when empty.

var label := ""
var kind := ""
var searches_left := 0
var max_searches := 0
var rolls_per_search := 2
var table: LootTable
## Survivor (bot) that has claimed this spot, so bots spread out.
var claimed_by: Node = null
var _ring: MeshInstance3D
var _mat: StandardMaterial3D


## Configures the spot with its loot [param p_table].
func setup(p_label: String, p_kind: String, p_table: LootTable, p_searches: int, p_rolls: int) -> void:
	label = p_label
	kind = p_kind
	table = p_table
	searches_left = p_searches
	max_searches = p_searches
	rolls_per_search = p_rolls


func _ready() -> void:
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.45
	tm.outer_radius = 0.58
	tm.rings = 24
	_ring.mesh = tm
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.material_override = _mat
	_ring.position.y = 0.06
	_ring.scale = Vector3(1, 0.2, 1)
	add_child(_ring)
	_refresh()


## Plane position (x, z).
func plane_pos() -> Vector2:
	return World.to2(global_position)


## True while searches remain.
func has_loot() -> bool:
	return searches_left > 0


## Performs one search. Returns the found item names (empty when exhausted).
func search() -> Array[String]:
	if not has_loot():
		return []
	searches_left -= 1
	_refresh()
	return table.roll_many(rolls_per_search)


## New morning: scavengers' leftovers turn up again, up to the original count.
func restock(amount: int) -> void:
	searches_left = mini(searches_left + amount, max_searches)
	_refresh()


func _refresh() -> void:
	if _mat:
		_mat.albedo_color = Color("f2d14b") if has_loot() else Color(0.4, 0.4, 0.4, 0.6)


func _process(_delta: float) -> void:
	if _ring and has_loot():
		var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
		_ring.scale = Vector3(1.0 + 0.12 * k, 0.2, 1.0 + 0.12 * k)
