class_name LootSpot
extends Node2D
## A building entrance survivors can search (hold E) a limited number of times.

var label := ""
var searches_left := 0
var max_searches := 0
var rolls_per_search := 2
var table: LootTable
## Survivor (bot) that has claimed this spot, so bots spread out.
var claimed_by: Node = null


## Configures the spot with its loot [param p_table].
func setup(p_label: String, p_table: LootTable, p_searches: int, p_rolls: int) -> void:
	label = p_label
	table = p_table
	searches_left = p_searches
	max_searches = p_searches
	rolls_per_search = p_rolls


## True while searches remain.
func has_loot() -> bool:
	return searches_left > 0


## Performs one search. Returns the found item names (empty when exhausted).
func search() -> Array[String]:
	if not has_loot():
		return []
	searches_left -= 1
	queue_redraw()
	return table.roll_many(rolls_per_search)


## New morning: scavengers' leftovers turn up again, up to the original count.
func restock(amount: int) -> void:
	searches_left = mini(searches_left + amount, max_searches)
	queue_redraw()


func _draw() -> void:
	var c := Color("f2d14b") if has_loot() else Color(0.6, 0.6, 0.6, 0.5)
	draw_arc(Vector2.ZERO, 14, 0, TAU, 24, c, 3.0)
	for k in searches_left:
		draw_circle(Vector2(-8 + k * 8, 22), 3, c)
