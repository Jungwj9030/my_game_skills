class_name Humanoid
extends Node3D
## Low-poly jointed person shared by survivors and zombies: hips, spine,
## neck/head, shoulders and elbows, hips and knees, so walking bends knees and
## swings arms instead of sliding boxes.
##
## Faces +Z. Limbs hang along local -Y from their pivot; a negative X rotation
## swings a limb forward. Owners drive the pose every frame with
## [method pose_walk] and then override joints for attacks.
## [br]Build options ([method build]): skin, shirt, pants, shoes, hair (Color),
## hair_style (short/long/bald/bun/ponytail), frame (normal/thin/big), zombie (bool),
## female (bool: narrower shoulders and chest, slightly smaller).

var hips: Node3D
var spine: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var fore_l: Node3D
var fore_r: Node3D
## Attach point for held items, at the right palm (points along the forearm).
var hand_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var shin_l: Node3D
var shin_r: Node3D
## Every mesh of the body (for hit-flash overlays).
var meshes: Array[MeshInstance3D] = []
## Forward lean of the spine at rest (zombies hunch).
var hunch := 0.0

## Shared glowing-eye material of every zombie; [method set_eye_glow] turns
## it up at night so eyes show in the dark before the bodies do.
static var eye_glow: StandardMaterial3D

var _world: World
var _hip_y := 0.95
var _accessories: Array[Node] = []


## Builds the body. [param o] is the option dictionary described above.
func build(world: World, o: Dictionary) -> void:
	_world = world
	var skin: Color = o.get("skin", Color("e0b896"))
	var shirt: Color = o.get("shirt", Color("888888"))
	var pants: Color = o.get("pants", Color("30343c"))
	var shoes: Color = o.get("shoes", Color("1e1e20"))
	var frame: String = o.get("frame", "normal")
	var zombie: bool = o.get("zombie", false)
	var wide := 1.0 if frame == "normal" else (0.82 if frame == "thin" else 1.4)
	var female: bool = o.get("female", false)
	var chest := 0.86 if female else 1.0
	if female:
		scale = Vector3.ONE * 0.95
	hips = _pivot(self, Vector3(0, _hip_y, 0))
	box(hips, Vector3(0.34 * wide, 0.18, 0.22 * minf(wide, 1.2)), Vector3(0, 0.0, 0), pants)
	# Legs: thigh → knee → shin → shoe.
	for side in [-1, 1]:
		var leg := _pivot(hips, Vector3(0.1 * side * wide, -0.04, 0))
		cyl(leg, 0.085 * wide, 0.07 * wide, 0.45, Vector3(0, -0.225, 0), pants)
		var shin := _pivot(leg, Vector3(0, -0.45, 0))
		cyl(shin, 0.068 * wide, 0.055 * wide, 0.43, Vector3(0, -0.215, 0), pants)
		var shoe_col := skin.darkened(0.2) if zombie and side == 1 and o.get("barefoot", false) else shoes
		box(shin, Vector3(0.12, 0.08, 0.24), Vector3(0, -0.44, 0.04), shoe_col)
		if side == -1:
			leg_l = leg
			shin_l = shin
		else:
			leg_r = leg
			shin_r = shin
	# Spine: belly, chest, shoulders.
	spine = _pivot(hips, Vector3(0, 0.08, 0))
	box(spine, Vector3(0.36 * wide, 0.24, 0.22 * wide), Vector3(0, 0.12, 0.0 if frame != "big" else 0.04), shirt)
	box(spine, Vector3(0.44 * wide * chest, 0.3, 0.25 * minf(wide, 1.2)), Vector3(0, 0.37, 0), shirt)
	box(spine, Vector3(0.5 * wide * chest, 0.08, 0.24 * minf(wide, 1.2)), Vector3(0, 0.5, 0), shirt.darkened(0.08))
	cyl(spine, 0.055, 0.06, 0.1, Vector3(0, 0.58, 0), skin)
	# Head.
	head = _pivot(spine, Vector3(0, 0.62, 0))
	var hm := SphereMesh.new()
	hm.radius = 0.15
	hm.height = 0.3
	hm.radial_segments = 8
	hm.rings = 5
	var hmi := _mesh(head, hm, Vector3(0, 0.13, 0.01), skin)
	hmi.scale = Vector3(0.95, 1.08, 1.0)
	var eye_col := Color("f0e85a") if zombie else Color("201a18")
	for ex in [-0.055, 0.055]:
		var eye := box(head, Vector3(0.05, 0.04, 0.02), Vector3(ex, 0.15, 0.145), eye_col)
		if zombie:
			eye.material_override = _eye_glow()
	box(head, Vector3(0.04, 0.05, 0.04), Vector3(0, 0.1, 0.155), skin.darkened(0.08))
	if zombie:
		box(head, Vector3(0.1, 0.03, 0.02), Vector3(0, 0.04, 0.145), Color("2a0a0a"))
	_hair(o.get("hair", Color("2a221c")), str(o.get("hair_style", "short")))
	# Arms: upper → elbow → forearm → hand.
	for side in [-1, 1]:
		var arm := _pivot(spine, Vector3(0.27 * side * wide * chest, 0.48, 0))
		cyl(arm, 0.065 * minf(wide, 1.25), 0.055 * minf(wide, 1.25), 0.3, Vector3(0, -0.15, 0), shirt if not o.get("bare_arms", false) else skin)
		var fore := _pivot(arm, Vector3(0, -0.3, 0))
		cyl(fore, 0.055 * minf(wide, 1.25), 0.045 * minf(wide, 1.25), 0.26, Vector3(0, -0.13, 0), skin)
		box(fore, Vector3(0.08, 0.1, 0.07), Vector3(0, -0.31, 0), skin)
		if side == -1:
			arm_l = arm
			fore_l = fore
		else:
			arm_r = arm
			fore_r = fore
	hand_r = _pivot(fore_r, Vector3(0, -0.32, 0.02))


func _hair(col: Color, style: String) -> void:
	match style:
		"bald":
			return
		"long":
			box(head, Vector3(0.3, 0.1, 0.3), Vector3(0, 0.27, -0.01), col)
			box(head, Vector3(0.3, 0.34, 0.08), Vector3(0, 0.08, -0.14), col)
			box(head, Vector3(0.05, 0.22, 0.2), Vector3(-0.15, 0.12, -0.02), col)
			box(head, Vector3(0.05, 0.22, 0.2), Vector3(0.15, 0.12, -0.02), col)
		"ponytail":
			# Tied back: a tail hangs past the nape, readable from above and
			# under a cap or helmet.
			box(head, Vector3(0.3, 0.1, 0.3), Vector3(0, 0.27, -0.01), col)
			box(head, Vector3(0.3, 0.2, 0.08), Vector3(0, 0.16, -0.14), col)
			box(head, Vector3(0.05, 0.16, 0.16), Vector3(-0.15, 0.16, -0.03), col)
			box(head, Vector3(0.05, 0.16, 0.16), Vector3(0.15, 0.16, -0.03), col)
			box(head, Vector3(0.1, 0.1, 0.08), Vector3(0, 0.19, -0.2), col.lightened(0.05))
			box(head, Vector3(0.09, 0.3, 0.07), Vector3(0, 0.0, -0.22), col)
		"bun":
			box(head, Vector3(0.3, 0.1, 0.3), Vector3(0, 0.27, -0.01), col)
			box(head, Vector3(0.3, 0.16, 0.08), Vector3(0, 0.18, -0.14), col)
			box(head, Vector3(0.13, 0.13, 0.13), Vector3(0, 0.3, -0.15), col)
		_:
			box(head, Vector3(0.31, 0.09, 0.31), Vector3(0, 0.27, -0.01), col)
			box(head, Vector3(0.31, 0.14, 0.07), Vector3(0, 0.18, -0.14), col)


# --- Mesh helpers -----------------------------------------------------------

static func _eye_glow() -> StandardMaterial3D:
	if eye_glow == null:
		eye_glow = StandardMaterial3D.new()
		eye_glow.albedo_color = Color("f0e85a")
		eye_glow.emission_enabled = true
		eye_glow.emission = Color("ffe070")
		eye_glow.emission_energy_multiplier = 0.0
	return eye_glow


## 0 = plain yellow eyes (day) … 1 = bright glints that bloom (night).
static func set_eye_glow(amount: float) -> void:
	_eye_glow().emission_energy_multiplier = amount * 9.0


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _mesh(parent: Node3D, m: Mesh, pos: Vector3, col: Color, rough: float = 0.85) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _world.actor_mat(col, rough)
	mi.position = pos
	parent.add_child(mi)
	meshes.append(mi)
	return mi


## Adds a box of [param sz] at [param pos] under [param parent].
func box(parent: Node3D, sz: Vector3, pos: Vector3, col: Color, rough: float = 0.85) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = sz
	return _mesh(parent, bm, pos, col, rough)


## Adds a 6-sided tapered cylinder (low-poly limb) under [param parent].
func cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, pos: Vector3, col: Color) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = 6
	cm.rings = 1
	return _mesh(parent, cm, pos, col)


## Adds a half-dome (helmet, hard hat) of radius [param r] on the head.
func dome(r: float, pos: Vector3, col: Color) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r
	sm.is_hemisphere = true
	sm.radial_segments = 8
	sm.rings = 3
	var mi := _mesh(head, sm, pos, col, 0.5)
	_accessories.append(mi)
	return mi


## Adds an accessory box (removed again by [method clear_accessories]).
func accessory(parent: Node3D, sz: Vector3, pos: Vector3, col: Color, rough: float = 0.8) -> MeshInstance3D:
	var mi := box(parent, sz, pos, col, rough)
	_accessories.append(mi)
	return mi


## Removes every accessory added so far.
func clear_accessories() -> void:
	for n in _accessories:
		meshes.erase(n)
		n.queue_free()
	_accessories.clear()


## Merges the body's plain coloured parts into one mesh per joint, with the
## colours kept as vertex colours: a zombie goes from ~50 draw calls (times
## the shadow passes) to about a dozen. Glowing, transparent and accessory
## parts stay separate. Call once the body is fully dressed; after it,
## [member meshes] lists the merged meshes (hit flash still works).
## Accessories, and parts in [param keep] (held weapons that change), are
## not merged.
func bake(keep: Array = []) -> void:
	var groups := {}
	var order: Array = []
	var kept: Array[MeshInstance3D] = []
	for mi in meshes:
		var m := mi.material_override as StandardMaterial3D
		if m == null or m.emission_enabled or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
				or not mi.visible or _accessories.has(mi) or keep.has(mi) or mi.get_child_count() > 0:
			kept.append(mi)
			continue
		var key := [mi.get_parent(), m.roughness]
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		(groups[key] as Array).append(mi)
	meshes.clear()
	meshes.append_array(kept)
	for key in order:
		var list: Array = groups[key]
		var parent: Node3D = key[0]
		var merged := MeshInstance3D.new()
		merged.mesh = _merge_coloured(list)
		merged.material_override = _world.actor_vc_mat(float(key[1]))
		parent.add_child(merged)
		meshes.append(merged)
		for mi: MeshInstance3D in list:
			mi.free()


## One mesh from [param parts] (siblings), each part's material colour
## written into its vertices.
static func _merge_coloured(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for mi: MeshInstance3D in parts:
		var col := (mi.material_override as StandardMaterial3D).albedo_color
		var xf := mi.transform
		var nb := xf.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var base := verts.size()
			for k in v.size():
				verts.append(xf * v[k])
				norms.append((nb * n[k]).normalized() if k < n.size() else Vector3.UP)
				cols.append(col)
			var ix: Variant = a[Mesh.ARRAY_INDEX]
			if ix is PackedInt32Array and not (ix as PackedInt32Array).is_empty():
				for i in ix:
					idx.append(base + i)
			else:
				for k in v.size():
					idx.append(base + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# --- Posing -----------------------------------------------------------------

var _settled: Array[Quaternion] = []


## Eases every joint from where it was last frame toward the pose just set,
## so switching from one pose to another (start searching, stop running,
## a zombie spotting you, a hit landing) blends over a few frames instead
## of snapping. Call after posing, once per frame. [param rate] is how fast
## (per second) the pose catches up; 0 snaps (and remembers the pose).
## Cyclic motion (walking) is barely changed: it is already smooth.
func settle(dt: float, rate: float) -> void:
	var joints: Array[Node3D] = [hips, spine, head, arm_l, arm_r, fore_l, fore_r, leg_l, leg_r, shin_l, shin_r]
	var snap := rate <= 0.0 or dt <= 0.0 or _settled.size() != joints.size()
	var w := 1.0 - exp(-rate * dt)
	if _settled.size() != joints.size():
		_settled.resize(joints.size())
	for i in joints.size():
		var j := joints[i]
		var target := j.quaternion
		if snap:
			_settled[i] = target
			continue
		var q := _settled[i].slerp(target, w)
		j.quaternion = q
		_settled[i] = q

## Sets a walk-cycle pose. [param phase] advances with distance walked;
## [param amount] 0..1 blends from standing (with breathing) to a full stride.
## [param t] is a running time for idle motion.
func pose_walk(phase: float, amount: float, t: float) -> void:
	var s := sin(phase)
	var c := cos(phase)
	leg_l.rotation = Vector3(-s * 0.6 * amount, 0, 0)
	leg_r.rotation = Vector3(s * 0.6 * amount, 0, 0)
	shin_l.rotation = Vector3((0.1 + maxf(c, 0.0) * 0.9) * amount, 0, 0)
	shin_r.rotation = Vector3((0.1 + maxf(-c, 0.0) * 0.9) * amount, 0, 0)
	hips.position = Vector3(0.0, _hip_y - 0.03 * amount + absf(s) * 0.05 * amount, 0.0)
	hips.rotation = Vector3.ZERO
	var breathe := sin(t * 2.2) * 0.02 * (1.0 - amount)
	spine.rotation = Vector3(hunch + 0.08 * amount + breathe, s * 0.12 * amount, 0)
	head.rotation = Vector3(-hunch * 0.6, -s * 0.08 * amount, 0)
	arm_l.rotation = Vector3(s * 0.55 * amount, 0, -0.08)
	arm_r.rotation = Vector3(-s * 0.55 * amount, 0, 0.08)
	fore_l.rotation = Vector3(-0.25 - maxf(s, 0.0) * 0.4 * amount, 0, 0)
	fore_r.rotation = Vector3(-0.25 - maxf(-s, 0.0) * 0.4 * amount, 0, 0)


## Survivor locomotion on top of [method pose_walk]: the hips turn toward
## where the legs are going while the chest stays on the aim, the body leans
## into the movement and sideways into a strafe, the weight shifts from foot
## to foot, running pumps the arms with bent elbows, and standing still the
## body sways and glances around.
## [param local] is the movement in the body's own frame (x right, y
## forward), as a fraction of full speed; [param run] 0..1 blends in running.
## Example: `body.pose_move(walk_phase, 0.8, t, Vector2(0.6, 0.6), 0.0)`
## walks diagonally forward-right.
func pose_move(phase: float, amount: float, t: float, local: Vector2, run: float) -> void:
	var dir := local.normalized() if local.length() > 0.05 else Vector2(0, 1)
	var back := dir.y < -0.35
	# Walking backwards plays the stride in reverse instead of moonwalking.
	pose_walk(-phase if back else phase, amount * (1.0 + 0.25 * run), t)
	var s := sin(phase)
	var turn := 0.0
	if amount > 0.05:
		var a := atan2(-dir.x, -dir.y) if back else atan2(dir.x, dir.y)
		turn = clampf(a, -1.1, 1.1) * 0.7 * amount
	hips.rotation.y = turn
	hips.rotation.z = s * 0.06 * amount
	hips.position.x = s * 0.03 * amount
	spine.rotation.y -= turn
	spine.rotation.x += (0.07 * dir.y * amount) + 0.3 * run
	spine.rotation.z = -dir.x * 0.12 * amount - s * 0.04 * amount
	head.rotation.x -= 0.2 * run
	if run > 0.01:
		# Sprint: elbows bent, arms pumping hard.
		arm_l.rotation.x = lerpf(arm_l.rotation.x, s * 1.0 * amount - 0.2, run)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, -s * 1.0 * amount - 0.2, run)
		fore_l.rotation.x = lerpf(fore_l.rotation.x, -1.4, run)
		fore_r.rotation.x = lerpf(fore_r.rotation.x, -1.4, run)
	var idle := 1.0 - clampf(amount * 2.0, 0.0, 1.0)
	if idle > 0.0:
		# Standing: weight sways between the feet, eyes wander.
		hips.rotation.z += sin(t * 0.9) * 0.03 * idle
		spine.rotation.z += -sin(t * 0.9) * 0.025 * idle
		head.rotation.y += sin(t * 0.37) * 0.25 * idle
		leg_l.rotation.z = -0.04 * idle
		leg_r.rotation.z = 0.04 * idle
		shin_l.rotation.x += maxf(sin(t * 0.9), 0.0) * 0.12 * idle
		shin_r.rotation.x += maxf(-sin(t * 0.9), 0.0) * 0.12 * idle
