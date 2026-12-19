extends GdUnitTestSuite
## Tests for MapShuffle: the same seed gives the same map, different seeds
## give different maps, buildings trade places but keep their slots' walls,
## mirroring is its own inverse, and the stash and richness marks land.

const DEFS := {"swap_shelters": true, "swap_slack": 2.5, "mirror_chance": 0.5,
	"richness": {"-1": 1, "0": 2, "1": 1}}


func _map() -> Dictionary:
	return World.load_map()


func _rng(sd: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = sd
	return r


func test_same_seed_same_map() -> void:
	var a := MapShuffle.apply(_map(), DEFS, _rng(42))
	var b := MapShuffle.apply(_map(), DEFS, _rng(42))
	assert_str(JSON.stringify(a)).is_equal(JSON.stringify(b))


func test_seeds_give_different_layouts() -> void:
	var seen := {}
	for sd in 30:
		var m := MapShuffle.apply(_map(), DEFS, _rng(sd))
		var names: Array = []
		for d in m["shelters"]:
			names.append("%s@%s" % [d["name"], d["rect"]])
		seen[str(names)] = true
	assert_int(seen.size()).is_greater(6)


func test_source_map_is_not_changed() -> void:
	var src := _map()
	var before := JSON.stringify(src)
	MapShuffle.apply(src, DEFS, _rng(3))
	assert_str(JSON.stringify(src)).is_equal(before)


func test_swapped_buildings_keep_slot_walls_and_bring_identity() -> void:
	var src := _map()
	var m := src.duplicate(true)
	var order := MapShuffle.swap_shelters(m, _rng(9), 100.0)
	for slot in order.size():
		var was: Dictionary = src["shelters"][slot]
		var who: Dictionary = src["shelters"][order[slot]]
		var now: Dictionary = m["shelters"][slot]
		assert_str(str(now["rect"])).is_equal(str(was["rect"]))
		assert_int(now["openings"].size()).is_equal(was["openings"].size())
		assert_str(now["name"]).is_equal(who["name"])
		assert_str(now["kind"]).is_equal(who["kind"])
		var r: Array = now["rect"]
		for sp in now["spots"]:
			assert_bool(sp["pos"][0] >= 1.0 and sp["pos"][0] <= r[2] - 1.0).is_true()
			assert_bool(sp["pos"][1] >= 1.0 and sp["pos"][1] <= r[3] - 1.0).is_true()
		# Doorway labels name the building that moved in.
		for o in now["openings"]:
			if o["id"] != "door":
				assert_str(o["label"]).starts_with(MapShuffle.short_name(who))


func test_slack_keeps_big_buildings_out_of_small_slots() -> void:
	var m := _map()
	var order := MapShuffle.swap_shelters(m, _rng(5), 0.0)
	for slot in order.size():
		var a: Array = _map()["shelters"][slot]["rect"]
		var b: Array = _map()["shelters"][order[slot]]["rect"]
		assert_bool(a[2] >= b[2] and a[3] >= b[3]).is_true()


func test_mirror_twice_is_identity() -> void:
	for axis in ["x", "z"]:
		var m := _map()
		var before := JSON.stringify(m)
		MapShuffle.mirror(m, axis)
		assert_str(JSON.stringify(m)).is_not_equal(before)
		MapShuffle.mirror(m, axis)
		m["shelters"].map(func(d: Dictionary) -> Dictionary:
			d.erase("flip_" + axis)
			return d)
		assert_str(JSON.stringify(m)).is_equal(before)


func test_mirror_x_flips_sides_and_words() -> void:
	var m := _map()
	MapShuffle.mirror(m, "x")
	var sh: Dictionary = m["safehouse"]
	var west: Dictionary = sh["openings"].filter(func(o: Dictionary) -> bool: return o["id"] == "west")[0]
	assert_str(west["side"]).is_equal("east")
	assert_str(west["label"]).is_equal("동쪽 창")
	var r: Array = sh["rect"]
	assert_float(r[0] + r[2] * 0.5).is_equal_approx(37.5, 0.01)


func test_mirror_follows_allowed_axes() -> void:
	var m := _map()
	m["mirror"] = []
	for sd in 10:
		var out := MapShuffle.apply(m, DEFS, _rng(sd))
		assert_bool(out["layout"]["mirror_x"] or out["layout"]["mirror_z"]).is_false()


func test_richness_and_stash() -> void:
	var m := MapShuffle.apply(_map(), DEFS, _rng(1), {"stash": true, "loot_delta": -1})
	var stashes := 0
	for d in m["shelters"]:
		assert_bool(int(d["loot_bonus"]) in [-1, 0, 1]).is_true()
		if d.get("stash", false):
			stashes += 1
			assert_str(m["stash_name"]).is_equal(d["name"])
	assert_int(stashes).is_equal(1)
	assert_int(m["loot_delta"]).is_equal(-1)


func test_vehicle_loot_count_is_kept() -> void:
	var src := World.load_map("res://assets/data/map_busan.json")
	var count := func(m: Dictionary) -> int:
		var n := 0
		for b in m["buildings"]:
			if b.get("kind") == "container" and b.get("loot", true):
				n += 1
		return n
	var m := src.duplicate(true)
	MapShuffle.shuffle_vehicles(m, _rng(7))
	assert_int(count.call(m)).is_equal(count.call(src))
