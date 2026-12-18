class_name Shelter
extends RefCounted
## A building survivors can walk into and hold for the night: the safehouse
## (행복상가) or an enterable building (마트, 병원, 경찰서, 소방서).
##
## Four walls with openings ([Barricade]s) that only zombies are blocked by,
## and, for enterable buildings, searchable spots inside whose loot matches
## the building ([member kind] picks the loot table and gear pool).
## Geometry is on the ground plane (x, z). Built by [World] from the
## "safehouse" and "shelters" entries of map_block.json.

var name := ""
## Loot and look kind ("safehouse", "mart", "hospital", "police", "fire").
var kind := ""
var rect := Rect2()
var wall := 0.5
## Wall height (m): the roof ([InteriorCover]) sits on top.
var height := 1.3
var barricades: Array[Barricade] = []
var loot_spots: Array[LootSpot] = []
## Outfit theme for the zombies that lurk inside (see [Zombie]).
var zombie_outfit := ""
var is_safehouse := false
## True for this run's 구호물자 stash ([RunTwist] "relief"): more to find,
## more zombies inside.
var stash := false
## Plane spot of this building's storage box (보관함) and workbench (작업대);
## Vector2.INF when it has none. Placed by [World] in a quiet corner.
var box_pos := Vector2.INF
var bench_pos := Vector2.INF


## True when plane point [param p] is inside the walls.
func has_point(p: Vector2) -> bool:
	return rect.grow(-wall * 0.5).has_point(p)


## True when [param b] is one of this shelter's openings.
func owns(b: Barricade) -> bool:
	return b != null and barricades.has(b)


## Opening closest to plane point [param p].
func nearest_barricade(p: Vector2) -> Barricade:
	var best: Barricade = null
	var best_d := INF
	for b in barricades:
		var d := p.distance_squared_to(b.center())
		if d < best_d:
			best_d = d
			best = b
	return best


## Opening with the lowest barricade HP (the one to board next).
func weakest_barricade() -> Barricade:
	var worst: Barricade = null
	for b in barricades:
		if worst == null or b.state.hp < worst.state.hp:
			worst = b
	return worst


## Plane centre of the floor.
func center() -> Vector2:
	return rect.get_center()
