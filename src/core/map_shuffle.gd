class_name MapShuffle
extends RefCounted
## Makes every run's map a little different (매판 다른 맵), so a region can't
## be learned by heart: the enterable buildings trade places, the whole map
## may be mirrored, which cars and containers can be searched moves around,
## and each building rolls how much is left inside (some picked over, some
## untouched, one may be the 구호물자 stash of [RunTwist] "relief").
##
## Works on the parsed map dictionary before [World] builds it, and only
## through the RNG it is handed, so a friend given the same seed gets the
## same map. The region keeps its identity: same theme, safehouse and set
## pieces. Pure rules, unit-tested. Numbers come from "map_shuffle" in
## game_balance.json; a map lists the axes it may be mirrored on in "mirror".

const DIR_WORDS := {"north": "북쪽", "south": "남쪽", "west": "서쪽", "east": "동쪽"}
## Keys that travel with a building when buildings trade places.
const IDENTITY_KEYS := ["name", "kind", "color", "sign_color", "floor", "zombie_outfit"]
## Vehicle and stack kinds whose "loot" flags and colours get shuffled.
const VEHICLE_KINDS := ["car", "truck", "container", "train"]


## Returns a shuffled deep copy of [param map]. [param defs] is the
## "map_shuffle" block; [param twist] the [RunTwist] data ("stash",
## "loot_delta"). The result carries "layout" ({"mirror_x", "mirror_z",
## "order"}) and, with a stash, "stash_name".
static func apply(map: Dictionary, defs: Dictionary, rng: RandomNumberGenerator, twist: Dictionary = {}) -> Dictionary:
	var m: Dictionary = map.duplicate(true)
	if m.is_empty():
		return m
	var order: Array = range(m.get("shelters", []).size())
	if bool(defs.get("swap_shelters", true)):
		order = swap_shelters(m, rng, float(defs.get("swap_slack", 2.5)))
	shuffle_vehicles(m, rng)
	roll_richness(m, defs.get("richness", {}), rng)
	if bool(twist.get("stash", false)):
		mark_stash(m, rng)
	m["loot_delta"] = int(twist.get("loot_delta", 0))
	var allow: Array = m.get("mirror", [])
	var chance := float(defs.get("mirror_chance", 0.5))
	var mx := rng.randf() < chance and allow.has("x")
	var mz := rng.randf() < chance and allow.has("z")
	if mx:
		mirror(m, "x")
	if mz:
		mirror(m, "z")
	m["layout"] = {"mirror_x": mx, "mirror_z": mz, "order": order}
	return m


## Short name of a building for its doorway labels ("마트", "소방서"): the
## first word of a side opening's label, else of the door's, else the name.
static func short_name(d: Dictionary) -> String:
	var door := ""
	for o in d.get("openings", []):
		var words := str(o.get("label", "")).split(" ", false)
		if words.is_empty():
			continue
		if str(o.get("id", "")) != "door":
			return words[0]
		door = words[0]
	return door if door != "" else str(d.get("name", ""))


## Lets the enterable buildings trade places: each slot keeps its walls and
## doorways, the building moved in brings its name, look, loot kind, zombies
## and search spots (squeezed to fit a smaller slot). A building only moves
## into a slot at most [param slack] metres smaller on either side.
## Returns the order used (order[slot] = index of the building moved in).
static func swap_shelters(m: Dictionary, rng: RandomNumberGenerator, slack: float) -> Array:
	var list: Array = m.get("shelters", [])
	var n := list.size()
	var order: Array = range(n)
	if n < 2:
		return order
	var tries := 24
	var found := false
	for _t in tries:
		_shuffle(order, rng)
		found = true
		for slot in n:
			if not _fits(list[slot], list[order[slot]], slack):
				found = false
				break
		if found:
			break
	if not found:
		order = range(n)
	var ids: Array = []
	for d in list:
		ids.append(_identity(d))
	for slot in n:
		_move_in(list[slot], ids[order[slot]])
	return order


static func _fits(slot: Dictionary, who: Dictionary, slack: float) -> bool:
	var a: Array = slot.get("rect", [0, 0, 1, 1])
	var b: Array = who.get("rect", [0, 0, 1, 1])
	return float(a[2]) >= float(b[2]) - slack and float(a[3]) >= float(b[3]) - slack


static func _identity(d: Dictionary) -> Dictionary:
	var out := {}
	for k in IDENTITY_KEYS:
		if d.has(k):
			out[k] = d[k]
	var r: Array = d.get("rect", [0, 0, 1, 1])
	out["design"] = d.get("design", [float(r[2]), float(r[3])])
	out["spots"] = (d.get("spots", []) as Array).duplicate(true)
	out["short"] = short_name(d)
	for o in d.get("openings", []):
		if str(o.get("id", "")) == "door":
			out["door_label"] = str(o.get("label", ""))
	return out


static func _move_in(slot: Dictionary, who: Dictionary) -> void:
	for k in IDENTITY_KEYS:
		slot.erase(k)
		if who.has(k):
			slot[k] = who[k]
	var r: Array = slot.get("rect", [0, 0, 1, 1])
	var w := float(r[2])
	var h := float(r[3])
	var design: Array = who["design"]
	slot["design"] = design
	# Shrink (never stretch) the spots the way the furniture is shrunk.
	var fx := minf(1.0, w / maxf(float(design[0]), 0.1))
	var fz := minf(1.0, h / maxf(float(design[1]), 0.1))
	var spots: Array = []
	for s in who["spots"]:
		var p: Array = s.get("pos", [1, 1])
		spots.append({"label": s.get("label", "?"), "pos": [
			clampf(float(p[0]) * fx, 1.0, w - 1.0), clampf(float(p[1]) * fz, 1.0, h - 1.0)]})
	slot["spots"] = spots
	var short := str(who["short"])
	for o in slot.get("openings", []):
		match str(o.get("id", "")):
			"door":
				o["label"] = str(who.get("door_label", "%s 문" % short))
			"back":
				o["label"] = "%s 뒷문" % short
			_:
				o["label"] = "%s %s 창" % [short, DIR_WORDS.get(str(o.get("side", "")), "")]


## Moves which cars, trucks, containers and train cars can be searched (and
## their paint) between vehicles of the same kind. Buses keep theirs.
static func shuffle_vehicles(m: Dictionary, rng: RandomNumberGenerator) -> void:
	var groups := {}
	for b in m.get("buildings", []):
		var kind := str(b.get("kind", ""))
		if kind in VEHICLE_KINDS and not bool(b.get("bus", false)):
			if not groups.has(kind):
				groups[kind] = []
			groups[kind].append(b)
	for kind in VEHICLE_KINDS:
		if not groups.has(kind):
			continue
		var list: Array = groups[kind]
		var loot: Array = []
		var paint: Array = []
		for b in list:
			loot.append(bool(b.get("loot", true)))
			paint.append([b.get("color"), b.get("colors"), b.get("text")])
		_shuffle(loot, rng)
		_shuffle(paint, rng)
		for i in list.size():
			var b: Dictionary = list[i]
			b["loot"] = loot[i]
			for k in 3:
				var key: String = ["color", "colors", "text"][k]
				if paint[i][k] == null:
					b.erase(key)
				else:
					b[key] = paint[i][k]


## Rolls how picked-over each enterable building is: "loot_bonus" = extra
## searches per spot, from the [param weights] ({"-1": w, "0": w, "1": w}).
static func roll_richness(m: Dictionary, weights: Dictionary, rng: RandomNumberGenerator) -> void:
	var keys: Array = []
	var total := 0.0
	for k in weights:
		if float(weights[k]) > 0.0:
			keys.append(k)
			total += float(weights[k])
	if keys.is_empty():
		return
	for d in m.get("shelters", []):
		var roll := rng.randf() * total
		var pick: Variant = keys[0]
		for k in keys:
			pick = k
			roll -= float(weights[k])
			if roll < 0.0:
				break
		d["loot_bonus"] = int(str(pick))


## Marks one enterable building as the stash (구호물자 창고) and records its
## name in "stash_name".
static func mark_stash(m: Dictionary, rng: RandomNumberGenerator) -> void:
	var list: Array = m.get("shelters", [])
	if list.is_empty():
		return
	var d: Dictionary = list[rng.randi_range(0, list.size() - 1)]
	d["stash"] = true
	m["stash_name"] = str(d.get("name", ""))


## Mirrors the whole map across its middle on [param axis] ("x": east ↔
## west, "z": north ↔ south): every rect, point, side, doorway offset, road
## and direction word. Buildings record it in "flip_x" / "flip_z" so their
## furniture follows.
static func mirror(m: Dictionary, axis: String) -> void:
	var s: Array = m.get("size", [75, 50])
	var ax := 0 if axis == "x" else 1
	var span := float(s[ax])
	var sides := ["east", "west"] if axis == "x" else ["south", "north"]
	var words := [DIR_WORDS[sides[0]], DIR_WORDS[sides[1]]]
	var sh: Dictionary = m.get("safehouse", {})
	if not sh.is_empty():
		_flip_rect(sh, ax, span)
		var wb: Array = sh.get("workbench", [])
		if wb.size() == 2:
			wb[ax] = span - float(wb[ax])
		_flip_openings(sh, sides, words)
	for d in m.get("shelters", []):
		_flip_rect(d, ax, span)
		_flip_openings(d, sides, words)
		var r: Array = d["rect"]
		var extent := float(r[2 + ax])
		for sp in d.get("spots", []):
			var p: Array = sp["pos"]
			p[ax] = extent - float(p[ax])
		var key := "flip_" + axis
		d[key] = not bool(d.get(key, false))
	for b in m.get("buildings", []):
		_flip_rect(b, ax, span)
		for k in ["loot_side", "facing"]:
			if b.has(k):
				b[k] = _flip_side(str(b[k]), sides)
	for b in m.get("blocks", []):
		_flip_rect(b, ax, span)
	for d in m.get("decor", []):
		if d.has("rect"):
			_flip_rect(d, ax, span)
			var r: Array = d["rect"]
			var horizontal := float(r[2]) >= float(r[3])
			# Lane offsets run across the road: flip them when the road is cut that way.
			if horizontal == (axis == "z"):
				var across := float(r[3]) if horizontal else float(r[2])
				for k in ["lanes", "edges"]:
					if d.has(k):
						var out: Array = []
						for off in d[k]:
							out.append(across - float(off))
						d[k] = out
		if d.has("pos"):
			var p: Array = d["pos"]
			p[ax] = span - float(p[ax])
	for p in m.get("streetlights", []):
		p[ax] = span - float(p[ax])
	for p in m.get("props", []):
		var q: Array = p.get("pos", [])
		if q.size() == 2:
			q[ax] = span - float(q[ax])
		if p.has("facing"):
			p["facing"] = _flip_side(str(p["facing"]), sides)
	var roads: Dictionary = m.get("roads", {})
	var key2 := "vertical_x" if axis == "x" else "horizontal_z"
	if roads.has(key2):
		var out2: Array = []
		for v in roads[key2]:
			out2.append(span - float(v))
		roads[key2] = out2


static func _flip_rect(d: Dictionary, ax: int, span: float) -> void:
	if not d.has("rect"):
		return
	var r: Array = d["rect"]
	r[ax] = span - float(r[ax]) - float(r[2 + ax])


static func _flip_side(side: String, sides: Array) -> String:
	if side == sides[0]:
		return sides[1]
	if side == sides[1]:
		return sides[0]
	return side


static func _flip_openings(d: Dictionary, sides: Array, words: Array) -> void:
	for o in d.get("openings", []):
		var side := str(o.get("side", "south"))
		if side in sides:
			o["side"] = _flip_side(side, sides)
		else:
			# A doorway along the other walls slides to the mirrored spot.
			o["offset"] = 1.0 - float(o.get("offset", 0.5))
		var label := str(o.get("label", ""))
		label = label.replace(words[0], "\u0001").replace(words[1], words[0]).replace("\u0001", words[1])
		o["label"] = label


## Fisher-Yates shuffle of [param a] in place with [param rng].
static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t
