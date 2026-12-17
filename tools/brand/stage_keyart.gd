extends SceneTree
## Key-art staging: loads the game, arranges a moment, frames a custom camera
## and saves a PNG. Settings come from a JSON file in env STAGE.

var cfg: Dictionary
var game: Node
var frame := 0
var cam: Camera3D
var staged := false
var pins := {}


func _initialize() -> void:
	cfg = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("STAGE")))
	change_scene_to_file("res://src/main.tscn")


func _v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


func _process(_dt: float) -> bool:
	frame += 1
	if game == null:
		game = current_scene
		return false
	var anchor: Vector2 = game.world.safehouse_rect.get_center()
	if cfg.has("anchor"):
		anchor = _v2(cfg["anchor"])
	if frame == 3 and cfg.get("info", false):
		print("safehouse ", game.world.safehouse_rect)
		print("lights ", game.world.streetlights)
		for b in game.world.all_barricades():
			print("door ", b.outer_point(), " n ", b.normal)
		for n in root.find_children("*", "VisualInstance3D", true, false):
			var bx: AABB = (n as VisualInstance3D).global_transform * (n as VisualInstance3D).get_aabb()
			var c := bx.get_center()
			if c.x > 32 and c.x < 43 and c.z > 37 and c.z < 43:
				print("near ", n.get_path(), " ", n.get_class(), " ", bx)
		for sh in game.world.shelters:
			print("shelter ", sh.name, " ", sh.center())
	if frame == int(cfg.get("stage_at", 20)) and not staged:
		staged = true
		Engine.time_scale = float(cfg.get("settle_scale", 1.0))
		for z in game.zombies.duplicate():
			z.queue_free()
		game.zombies.clear()
		var people: Array = cfg.get("survivors", [])
		for k in game.survivors.size():
			var s = game.survivors[k]
			if k >= people.size():
				s.visible = false
				s.process_mode = Node.PROCESS_MODE_DISABLED
				continue
			var p: Dictionary = people[k]
			s.controller = null
			s._ring.layers = 1 << 19
			s.global_position = World.to3(anchor + _v2(p["at"]))
			s.aim_dir = _v2(p["aim"]).normalized()
			pins[s] = [s.global_position, s.aim_dir]
			if p.has("weapon"):
				s.set_weapon(str(p["weapon"]))
			if p.has("flash"):
				s.set_flashlight(bool(p["flash"]))
		for zd in cfg.get("zombies", []):
			var z = game._spawn_zombie(str(zd.get("type", "normal")), anchor + _v2(zd["at"]), false)
			z.process_mode = Node.PROCESS_MODE_DISABLED if zd.get("frozen", true) else Node.PROCESS_MODE_INHERIT
			z.aggressive = bool(zd.get("chase", true))
			z.rotation.y = atan2(-float(zd["face"][0]), -float(zd["face"][1])) if zd.has("face") else 0.0
		for l in cfg.get("lights", []):
			var o := OmniLight3D.new()
			o.light_color = Color(str(l.get("color", "ffd9a0")))
			o.light_energy = float(l.get("energy", 1.0))
			o.omni_range = float(l.get("range", 6.0))
			o.position = World.to3(anchor + _v2(l["at"]), float(l.get("h", 2.0)))
			root.add_child(o)
		cam = Camera3D.new()
		cam.fov = float(cfg.get("fov", 38))
		cam.far = 300.0
		root.add_child(cam)
		var tgt: Vector3 = World.to3(anchor + _v2(cfg["look_at"]), float(cfg.get("look_h", 1.0)))
		var off: Array = cfg["cam"]
		cam.global_position = World.to3(anchor + Vector2(off[0], off[2]), float(off[1]))
		cam.look_at(tgt, Vector3.UP)
		cam.make_current()
		cam.cull_mask = cam.cull_mask & ~(1 << 19)
		game._hud.visible = false
		for r in cfg.get("hide_rects", []):
			_hide_rect(Rect2(anchor + Vector2(r[0], r[1]), Vector2(r[2], r[3])))
		if cfg.get("clear_view", true):
			_clear_view(cam.global_position, tgt)
		_hide_labels(root)
	if staged and frame == int(cfg.get("freeze_at", 50)):
		Engine.time_scale = float(cfg.get("time_scale", 0.02))
	if staged:
		for s in pins:
			s.global_position = pins[s][0]
			s.aim_dir = pins[s][1]
			s.velocity = Vector3.ZERO
	if staged and cam:
		cam.make_current()
		if frame % 5 == 0:
			_hide_labels(root)
	if frame == int(cfg.get("shoot_at", 60)):
		for s in game.survivors:
			print("surv ", s.display_name, " ", s.global_position, " vis ", s.visible, " down ", s.stats.is_downed)
		var img := root.get_texture().get_image()
		img.save_png(str(cfg.get("out", "/tmp/brand/shot.png")))
		print("saved ", cfg.get("out"))
		return true
	return false


func _hide_labels(n: Node) -> void:
	if n is Label3D:
		(n as Label3D).layers = 1 << 19
	for c in n.get_children():
		_hide_labels(c)


## Hides scenery (trees, lamps, cars) standing between the camera and the
## subject.
func _clear_view(from: Vector3, to: Vector3) -> void:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for n in root.find_children("*", "VisualInstance3D", true, false):
		var vi := n as VisualInstance3D
		if _is_actor(vi):
			continue
		var box := vi.get_aabb()
		box = vi.global_transform * box
		if box.size.x > 7.0 or box.size.z > 7.0 or box.end.y < 0.6:
			continue
		var c := Vector2(box.get_center().x, box.get_center().z)
		var p := Geometry2D.get_closest_point_to_segment(c, a, b)
		var t := a.distance_to(p) / maxf(a.distance_to(b), 0.01)
		var ray_h := lerpf(from.y, to.y, t)
		if c.distance_to(p) < 1.4 + maxf(box.size.x, box.size.z) * 0.5 and box.end.y > ray_h - 0.5 and t > 0.05 and t < 0.92:
			vi.layers = 1 << 19


func _hide_rect(r: Rect2) -> void:
	for n in root.find_children("*", "Node3D", true, false):
		if _is_actor(n):
			continue
		var p: Vector3 = (n as Node3D).global_position
		if n is VisualInstance3D:
			var bx: AABB = (n as VisualInstance3D).global_transform * (n as VisualInstance3D).get_aabb()
			if bx.size.length() > 0.01:
				p = bx.get_center()
			if bx.size.x > 20.0 or bx.size.z > 20.0 or bx.end.y < 0.35:
				continue
		if r.has_point(Vector2(p.x, p.z)):
			if n is VisualInstance3D:
				(n as VisualInstance3D).layers = 1 << 19
			elif n is Light3D:
				(n as Light3D).light_energy = 0.0
				(n as Light3D).visible = false


func _is_actor(n: Node) -> bool:
	var p := n
	while p:
		if p is Survivor or p is Zombie:
			return true
		p = p.get_parent()
	return false
