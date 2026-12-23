class_name Mining
extends Node3D
## A small pickaxe lies on the Meadow. Hold grip near it to pick it up (let go
## to drop it). Climb under the island and swing it at the rock underneath:
## every hit clinks and chips a bigger hole, and red light leaks out. After 5
## hits the hole is big enough to crawl into a red glowing room, where a black
## fuzz bounces around without a sound... get too close and the game freezes
## and closes itself.

## (build 89: on the new map it's somewhere else)
static var PICK_SPOT := Vector3(0.8, 0.035, 15.4)
const HITS_TO_OPEN := 5
const HOLE_R := [0.15, 0.3, 0.45, 0.6, 0.75]
const ISLAND_ROCK := 1          # the Meadow's rocky underside (collider index)
const TUBE_R := 0.85
const TUBE_IN := 3.0            # how far in the room starts, at least
const ROOM_HALF := Vector3(2.2, 1.5, 2.2)
const CRASH_DIST := 1.0
const CELL := 2.0
const RING := 36

## The island's own look, plus the hole you're digging and its red glow.
const HOLE_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec4 hole = vec4(0.0, 0.0, 0.0, -1.0);
uniform float glow = 0.0;
uniform float snow = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
// Christmas: grass and leaves turn white, and snow sits on whatever faces up
vec3 snowy(vec3 c, vec3 wn, vec3 wp) {
	bool green = c.g > c.r * 1.08 && c.g > c.b * 1.08;
	float n = fract(sin(dot(floor(wp * 4.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float up = smoothstep(0.5, 0.75, wn.y + (n - 0.5) * 0.2);
	vec3 flake = vec3(0.9, 0.94, 1.0) * (0.93 + 0.07 * n);
	return mix(c, flake, green ? 1.0 : up);
}
void fragment() {
	float d = distance(wpos, hole.xyz);
	if (d < hole.w) { discard; }
	ALBEDO = snow > 0.5 ? snowy(COLOR.rgb, normalize(wnorm), wpos) : COLOR.rgb;
	ROUGHNESS = 1.0;
	float g = clamp(1.0 - (d - hole.w) / 1.3, 0.0, 1.0);
	EMISSION = vec3(1.0, 0.1, 0.05) * g * g * glow;
}
"""

## The tunnel and the room: glowing red, brightest at the ceiling.
const ROOM_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform mat4 room_inv = mat4(1.0);
uniform vec3 room_half = vec3(2.2, 1.5, 2.2);
uniform vec4 door = vec4(0.0, 0.0, 0.0, -1.0);
uniform vec4 mouth = vec4(0.0, 0.0, 0.0, 1.0);
uniform float is_tube = 0.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 l = (room_inv * vec4(wpos, 1.0)).xyz;
	float n = fract(sin(dot(floor(wpos * 2.3), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float pulse = 0.85 + 0.15 * sin(TIME * 1.4);
	vec3 c;
	if (is_tube > 0.5) {
		if (all(lessThan(abs(l), room_half - 0.01))) { discard; }
		float k = clamp(distance(wpos, mouth.xyz) / mouth.w, 0.0, 1.0);
		c = mix(vec3(0.2, 0.03, 0.03), vec3(0.62, 0.06, 0.05), k) * (0.8 + 0.4 * n);
	} else {
		if (distance(wpos, door.xyz) < door.w) { discard; }
		vec3 q = abs(l) / room_half;
		float hi = max(q.x, max(q.y, q.z));
		float lo = min(q.x, min(q.y, q.z));
		float edge = smoothstep(0.72, 1.0, q.x + q.y + q.z - hi - lo);
		float top = clamp(l.y / room_half.y * 0.5 + 0.5, 0.0, 1.0);
		c = mix(vec3(0.3, 0.02, 0.03), vec3(0.95, 0.12, 0.08), top) * (0.85 + 0.3 * n);
		c *= 1.0 - 0.55 * edge;
	}
	ALBEDO = c * pulse;
}
"""

var player: VRPlayer
var phys: Phys
var sfx: Sfx
var fx: FX
var level: Level
var pick: Node3D
var held := -1
var pick_vel := Vector3.ZERO
var resting := true
var tips_prev := [Vector3.ZERO, Vector3.ZERO]
var cool := 0.0
var hits := 0
var spot := Vector3.ZERO
var spot_n := Vector3.ZERO
var opened := false
var crashed := false
## what "crashing" does (the self-test swaps it out)
var crash_fn: Callable
## (V2.4) hands already holding one of the SHROOM MINE's pickaxes
var busy_hands := [false, false]
## for the self-test: grip values per hand instead of the controllers
var fake := {}
## online (set by NetGame): tell the room you grabbed, dropped or swung the
## pickaxe: net_hook.call("grab", side) / ("drop", transform, velocity) /
## ("rest", transform) / ("hit", point, normal)
var net_hook: Callable
## online: someone else holds the pickaxe (their fuzz, and which hand)
var other_holder: Node3D = null
var other_side := 1
## you dropped it, so you tell everyone where it ends up
var dropped_by_me := false

# the rock's look (its triangles, bucketed into a grid) so hits land on what you see
var rock_tris := PackedVector3Array()
var rock_grid := {}
var rock_task := -1
var rock_ready := false
var cast_n := Vector3.UP
var index_ms := 0.0

var solid_mi: MeshInstance3D
var plain_mat: Material
var hole_mat: ShaderMaterial
var room_mat: ShaderMaterial
var tube_mat: ShaderMaterial
var cave: Node3D
var room_c := Vector3.ZERO
var room_basis := Basis.IDENTITY
var door_pos := Vector3.ZERO
var door_local := Vector3.ZERO
var fuzz: MeshInstance3D
var fuzz_from := Vector3.ZERO
var fuzz_to := Vector3.ZERO
var fuzz_t := 0.0
var fuzz_lift := 0.36


func setup(p_player: VRPlayer, p_phys: Phys, p_sfx: Sfx, p_fx: FX, p_level: Level) -> void:
	player = p_player
	phys = p_phys
	sfx = p_sfx
	fx = p_fx
	level = p_level
	crash_fn = _crash
	sfx.streams["clink"] = _make_clink()
	solid_mi = level.get_node("world_solid")
	plain_mat = solid_mi.material_override
	hole_mat = ShaderMaterial.new()
	var hs := Shader.new()
	hs.code = HOLE_SHADER
	hole_mat.shader = hs
	hole_mat.set_shader_parameter("snow", 1.0 if level.xmas else 0.0)
	var rs := Shader.new()
	rs.code = ROOM_SHADER
	room_mat = ShaderMaterial.new()
	room_mat.shader = rs
	tube_mat = ShaderMaterial.new()
	tube_mat.shader = rs
	tube_mat.set_shader_parameter("is_tube", 1.0)
	pick = _build_pick()
	add_child(pick)
	if level.map == "new":
		PICK_SPOT = level.place("pick").origin
	_lay_down(PICK_SPOT, 0.3)
	# index the rock's triangles in the background (it's a big mesh)
	var o := ISLAND_ROCK * 13
	var c0 := Vector3(phys.cx[ISLAND_ROCK], phys.cy[ISLAND_ROCK], phys.cz[ISLAND_ROCK])
	var rad := Vector3(phys.cp[o], phys.cp[o + 1], phys.cp[o + 2])
	if OS.has_feature("web"):
		# no background threads on the web: index it now
		_index_rock(level.solid_verts, c0, rad)
		rock_ready = true
	else:
		rock_task = WorkerThreadPool.add_task(_index_rock.bind(level.solid_verts, c0, rad))


## (build 89) The new map: the pickaxe lies in front of the mushroom house. (The
## rock to dig in is the main island's, the same one with the same triangles.)
func map_changed() -> void:
	plain_mat = level.world_mat
	PICK_SPOT = level.place("pick").origin
	_lay_down(PICK_SPOT, 0.3)


func _build_pick() -> Node3D:
	var root := Node3D.new()
	var wood := Level.lambert(Color("#8a5a32"))
	var steel := Level.lambert(Color("#9aa3b5"))
	steel.emission_enabled = true
	steel.emission = Color("#2a2f3a")
	var handle := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.017
	cm.bottom_radius = 0.02
	cm.height = 0.46
	cm.radial_segments = 8
	handle.mesh = cm
	handle.material_override = wood
	# the handle runs along -Z (out of the fist), the head sits at its far end
	handle.rotation.x = PI / 2.0
	handle.position.z = -0.18
	root.add_child(handle)
	for s in [-1.0, 1.0]:
		var blade := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.05, 0.17, 0.04)
		blade.mesh = pm
		blade.material_override = steel
		blade.position = Vector3(0, s * 0.085, -0.4)
		blade.rotation.z = 0.0 if s > 0.0 else PI
		root.add_child(blade)
	# tiny specks hidden inside the handle so the hole and room shaders get
	# compiled the first time the pickaxe is seen, not on the first hit
	for m in [hole_mat, room_mat]:
		var speck := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.004, 0.004)
		speck.mesh = qm
		speck.material_override = m
		speck.position = Vector3(0, 0, -0.2)
		root.add_child(speck)
	return root


func _lay_down(at: Vector3, yaw: float) -> void:
	# lying flat: handle along the ground, the two points sideways
	pick.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI / 2.0), at)


## The two pick points in world space (either end of the head can strike).
func _tips() -> Array:
	var t := pick.global_transform
	return [t * Vector3(0, 0.17, -0.4), t * Vector3(0, -0.17, -0.4)]


func _grip(side: int) -> float:
	var k := "%d:grip" % side
	if fake.has(k):
		return fake[k]
	var c: XRController3D = player.hands[side].controller
	return c.get_float(&"grip") if c != null else 0.0


func update(dt: float, _now: float) -> void:
	if crashed:
		return
	if not rock_ready and rock_task >= 0 and WorkerThreadPool.is_task_completed(rock_task):
		_finish_index()
	cool -= dt
	if other_holder != null:
		# someone else in the room holds it: it's in their fuzz's hand
		if is_instance_valid(other_holder) and other_holder.visible:
			var hn: Node3D = other_holder.hands[other_side]
			pick.global_transform = hn.global_transform.orthonormalized()
		if cave != null:
			_fuzz(dt)
		return
	# pick it up / drop it
	if held < 0:
		for side in range(2):
			var h = player.hands[side]
			if not busy_hands[side] and _grip(side) > 0.6 and h.pos.distance_to(pick.global_transform * Vector3(0, 0, -0.15)) < 0.22:
				held = side
				resting = false
				dropped_by_me = false
				player.haptic(h, 0.4, 0.04)
				sfx.click(h.pos)
				pick.global_transform = Transform3D(h.world_basis.orthonormalized(), h.pos)
				tips_prev = _tips()
				if net_hook.is_valid():
					net_hook.call("grab", side)
				break
	elif _grip(held) < 0.4:
		pick_vel = player.hands[held].vel
		held = -1
		dropped_by_me = true
		if net_hook.is_valid():
			net_hook.call("drop", pick.global_transform, pick_vel)
	if held >= 0:
		var h = player.hands[held]
		pick.global_transform = Transform3D(h.world_basis.orthonormalized(), h.pos)
		var tips := _tips()
		for k in range(2):
			if _swing(tips_prev[k], tips[k], dt):
				break
		tips_prev = tips
	elif not resting:
		_fall(dt)
	if cave != null:
		_fuzz(dt)


## Dropped: fall and settle on whatever is below (back to its spot if lost).
func _fall(dt: float) -> void:
	pick_vel.y -= 9.8 * dt
	var p := pick.global_position + pick_vel * dt
	var lst := phys.gather(p.x, p.y, p.z, 0.6)
	if phys.resolve_sphere(lst, p, 0.05, pick_vel, true):
		p = phys.rs_pos
		pick_vel = phys.rs_vel * 0.5
		if phys.rs_ground and pick_vel.length() < 0.4:
			resting = true
			_lay_down(p - phys.rs_n * 0.02, randf() * TAU)
			_rested()
			return
	if p.y < -30.0:
		resting = true
		_lay_down(PICK_SPOT, 0.3)
		_rested()
		return
	pick.global_position = p


## It settled: if you dropped it, everyone gets where exactly (their falls
## can end up a little different).
func _rested() -> void:
	if dropped_by_me and net_hook.is_valid():
		net_hook.call("rest", pick.global_transform)
	dropped_by_me = false


# ------------------------------------------------------------------ online
## Someone else picked it up (the host said so).
func net_grabbed(holder: Node3D, side: int) -> void:
	other_holder = holder
	other_side = side
	resting = false
	held = -1
	dropped_by_me = false


## Someone else let go of it: it falls the same way here.
func net_dropped(xf: Transform3D, v: Vector3) -> void:
	other_holder = null
	pick.global_transform = xf
	pick_vel = v
	resting = false
	dropped_by_me = false


## Where it came to rest (as the one who dropped it saw it).
func net_rest(xf: Transform3D) -> void:
	other_holder = null
	held = -1
	resting = true
	pick.global_transform = xf


## Someone else's blow (no buzz in your hands for theirs).
func net_hit(p: Vector3, n: Vector3) -> void:
	hit(p, n, true)


## Everything about the pickaxe and the hole, for someone joining the room.
func net_state() -> Dictionary:
	var t := pick.global_transform
	return {"t": _xf_arr(t), "rest": resting, "spot": _v_arr(spot), "n": _v_arr(spot_n), "hits": hits}


func net_apply(s: Dictionary) -> void:
	var hits_there := int(s.get("hits", 0))
	if hits_there > 0:
		var p := _arr_v(s.get("spot", []))
		var n := _arr_v(s.get("n", []))
		_clear_hole()
		hits = 0
		for i in range(hits_there):
			hit(p, n, true)
	if bool(s.get("rest", true)):
		net_rest(_arr_xf(s.get("t", [])))


static func _v_arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


static func _arr_v(a) -> Vector3:
	if typeof(a) != TYPE_ARRAY or a.size() < 3:
		return Vector3.ZERO
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


static func _xf_arr(t: Transform3D) -> Array:
	var q := t.basis.orthonormalized().get_rotation_quaternion()
	return [snappedf(t.origin.x, 0.001), snappedf(t.origin.y, 0.001), snappedf(t.origin.z, 0.001),
		snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001)]


static func _arr_xf(a) -> Transform3D:
	if typeof(a) != TYPE_ARRAY or a.size() < 7:
		return Transform3D(Basis.IDENTITY, PICK_SPOT)
	var q := Quaternion(float(a[3]), float(a[4]), float(a[5]), float(a[6]))
	q = q.normalized() if q.length_squared() > 1e-6 else Quaternion.IDENTITY
	return Transform3D(Basis(q), Vector3(float(a[0]), float(a[1]), float(a[2])))


## A pick point moving fast into the island's rocky underside is a hit.
func _swing(prev: Vector3, tip: Vector3, dt: float) -> bool:
	if cool > 0.0 or opened:
		return false
	var seg := tip - prev
	var length := seg.length()
	if length < 1e-4 or length / maxf(dt, 1e-4) < 1.8:
		return false
	# the rock's look sits within ~0.6 m of its collider: only look closer then
	if phys.sdf_one(ISLAND_ROCK, tip.x, tip.y, tip.z) > 1.0:
		return false
	if not rock_ready:
		_finish_index()
	var dir := seg / length
	var t := _cast(prev, dir, length + 0.02)
	if t < 0.0:
		return false
	var n := phys.normal_at(ISLAND_ROCK, tip.x, tip.y, tip.z)
	if dir.dot(cast_n if cast_n.dot(n) > 0.0 else -cast_n) > 0.0:
		return false # coming out of the rock, not going in
	hit(prev + dir * t, n)
	return true


## One pickaxe blow at a point on the rock (n = the rock's outward normal).
## quiet: someone else's (or replayed) blow, not yours to tell the room about.
func hit(p: Vector3, n: Vector3, quiet := false) -> void:
	if not rock_ready:
		_finish_index()
	if not quiet and net_hook.is_valid():
		net_hook.call("hit", p, n)
	cool = 0.3
	if hits == 0 or p.distance_to(spot) > 1.2:
		# a fresh spot: start the hole here
		_clear_hole()
		spot = p
		spot_n = n
		hits = 0
		_build_cave()
	hits = mini(hits + 1, HITS_TO_OPEN)
	sfx.dig(p, 0.95, randf_range(0.92, 1.08))
	fx.dust(p, "stone", 1.0)
	fx.burst(p, Color("#ff3a2a"), 4 + hits * 2, 1.5, 0.5)
	if held >= 0:
		player.haptic(player.hands[held], 0.9, 0.06)
	# the hole grows with every hit, and red light leaks out around it
	hole_mat.set_shader_parameter("hole", Vector4(spot.x, spot.y, spot.z, HOLE_R[hits - 1]))
	hole_mat.set_shader_parameter("glow", 0.3 + 0.14 * hits)
	solid_mi.material_override = hole_mat
	cave.visible = true
	if hits >= HITS_TO_OPEN:
		_open()


func _clear_hole() -> void:
	hole_mat.set_shader_parameter("hole", Vector4(0, 0, 0, -1))
	solid_mi.material_override = plain_mat
	if cave != null:
		cave.queue_free()
		cave = null


## The tunnel and the red room behind the spot (seen through the hole).
func _build_cave() -> void:
	_place_room(spot, spot_n)
	cave = Node3D.new()
	add_child(cave)
	var inv := Transform3D(room_basis, room_c).affine_inverse()
	for m in [room_mat, tube_mat]:
		m.set_shader_parameter("room_inv", Projection(inv))
		m.set_shader_parameter("room_half", ROOM_HALF)
	room_mat.set_shader_parameter("door", Vector4(door_pos.x, door_pos.y, door_pos.z, TUBE_R))
	tube_mat.set_shader_parameter("mouth", Vector4(spot.x, spot.y, spot.z, maxf(spot.distance_to(door_pos), 0.1)))
	var tube := MeshInstance3D.new()
	tube.mesh = _tube_mesh(spot, spot_n, door_pos)
	tube.material_override = tube_mat
	cave.add_child(tube)
	var room := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = ROOM_HALF * 2.0
	room.mesh = bm
	room.material_override = room_mat
	room.global_transform = Transform3D(room_basis, room_c)
	cave.add_child(room)
	# the black fuzz: one flat colour, no shading, no eyes, no sound
	fuzz = MeshInstance3D.new()
	fuzz.mesh = level.meshes["bot_body"]
	fuzz.material_override = Level.unshaded(Color.BLACK)
	fuzz_lift = -fuzz.mesh.get_aabb().position.y
	cave.add_child(fuzz)
	fuzz_from = _fuzz_spot()
	fuzz_to = fuzz_from
	fuzz_t = 0.0
	fuzz.global_position = fuzz_from
	cave.visible = false


## Put the room a few metres in, wholly inside the island, with its doorway
## (in the floor, or in a wall when digging into a steep side) facing the hole.
func _place_room(p: Vector3, n: Vector3) -> void:
	var inward := -n
	var flat := Vector3(inward.x, 0.0, inward.z)
	if flat.length() < 0.15:
		flat = Vector3(phys.cx[ISLAND_ROCK] - p.x, 0.0, phys.cz[ISLAND_ROCK] - p.z)
		if flat.length() < 0.1:
			flat = Vector3.FORWARD
	flat = flat.normalized()
	room_basis = Basis(Vector3.UP, atan2(-flat.x, -flat.z))
	if inward.y > 0.6:
		door_local = Vector3(0, -ROOM_HALF.y, 1.1)
	else:
		door_local = Vector3(0, 0.1, ROOM_HALF.z)
	var best := INF
	for depth in [TUBE_IN, 3.8, 4.6, 5.6, 6.8, 8.0]:
		var e: Vector3 = p + inward * depth
		var c := e - room_basis * door_local
		var m := _room_clearance(c)
		if m < best:
			best = m
			room_c = c
			door_pos = e
		if m < -0.7:
			break


## How far inside the island the room's outline is (most negative is best).
func _room_clearance(c: Vector3) -> float:
	var worst := -INF
	var h := ROOM_HALF + Vector3(0.3, 0.3, 0.3)
	for ix in [-1.0, 0.0, 1.0]:
		for iy in [-1.0, 0.0, 1.0]:
			for iz in [-1.0, 0.0, 1.0]:
				if ix == 0.0 and iy == 0.0 and iz == 0.0:
					continue
				var w := c + room_basis * Vector3(h.x * ix, h.y * iy, h.z * iz)
				var lst := phys.gather(w.x, w.y, w.z, 0.1)
				worst = maxf(worst, phys.sdf(w.x, w.y, w.z, lst))
	return worst


## The tunnel: its mouth hugs the rock's bumpy surface all the way round the
## hole, so nothing of it pokes out, then it runs straight to the doorway.
func _tube_mesh(p: Vector3, n: Vector3, e: Vector3) -> ArrayMesh:
	var ax := (e - p).normalized()
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := n.cross(u)
	var u2 := (u - ax * u.dot(ax)).normalized()
	var w2 := (w - ax * w.dot(ax) - u2 * w.dot(u2)).normalized()
	var start := PackedVector3Array()
	var finish := PackedVector3Array()
	for k in range(RING):
		var a := TAU * k / RING
		var lat := p + (u * cos(a) + w * sin(a)) * TUBE_R
		var t := _cast(lat + n, -n, 2.0)
		var s := lat + n * (1.0 - t) if t >= 0.0 else lat
		start.append(s - n * 0.02)
		finish.append(e + (u2 * cos(a) + w2 * sin(a)) * TUBE_R + ax * 0.6)
	var segs := 6
	var verts := PackedVector3Array()
	for j in range(segs):
		var f0 := float(j) / segs
		var f1 := float(j + 1) / segs
		for k in range(RING):
			var k2 := (k + 1) % RING
			var a0 := start[k].lerp(finish[k], f0)
			var b0 := start[k2].lerp(finish[k2], f0)
			var a1 := start[k].lerp(finish[k], f1)
			var b1 := start[k2].lerp(finish[k2], f1)
			for v in [a0, a1, b1, a0, b1, b0]:
				verts.append(v)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


## Five hits: the rock is really open now, so you can climb in.
func _open() -> void:
	opened = true
	var ax := (door_pos - spot).normalized()
	phys.carve(spot - ax * 0.8, door_pos + ax * 0.3, TUBE_R)
	var bi := phys.add_box(room_c, ROOM_HALF, room_basis, "stone", 0.05)
	phys.cneg[bi] = 1
	sfx.boing(spot, 0.3)


func _fuzz_spot() -> Vector3:
	var floor_y := room_c.y - ROOM_HALF.y + fuzz_lift
	var pick_l := Vector3.ZERO
	for _i in range(12):
		pick_l = Vector3(randf_range(-1.6, 1.6), 0.0, randf_range(-1.6, 1.6))
		if Vector2(pick_l.x - door_local.x, pick_l.z - door_local.z).length() > 1.8:
			break
	var w := room_c + room_basis * pick_l
	return Vector3(w.x, floor_y, w.z)


## It bounces about the room in silence; get too close and the game "crashes".
func _fuzz(dt: float) -> void:
	fuzz_t += dt
	if fuzz_t > 0.9:
		fuzz_t = 0.0
		fuzz_from = fuzz_to
		fuzz_to = _fuzz_spot()
	var k := fuzz_t / 0.9
	var p := fuzz_from.lerp(fuzz_to, k)
	p.y += sin(k * PI) * 1.0
	var go := fuzz_to - fuzz_from
	var yaw := atan2(go.x, go.z) if go.length() > 0.05 else fuzz.rotation.y
	var sq := 1.0 - 0.25 * (1.0 - absf(sin(k * PI)))
	fuzz.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1.0 / sqrt(sq), sq, 1.0 / sqrt(sq))), p)
	if opened and player.head.distance_to(p) < CRASH_DIST:
		crashed = true
		crash_fn.call()


## Freeze everything for a moment, then close the game.
func _crash() -> void:
	AudioServer.set_bus_mute(0, true)
	get_tree().paused = true
	get_tree().create_timer(1.0, true).timeout.connect(func() -> void: get_tree().quit())


# --------------------------------------------------------------- rock lookups
## (worker thread) Keep the rock underside's triangles and bucket them.
func _index_rock(v: PackedVector3Array, c0: Vector3, rad: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	var tris := PackedVector3Array()
	var grid := {}
	var i := 0
	while i + 2 < v.size():
		var a := v[i]
		var b := v[i + 1]
		var c := v[i + 2]
		i += 3
		var m := (a + b + c) / 3.0
		if m.y > c0.y + 0.3:
			continue
		var q := (m - c0) / rad
		var qq := q.length_squared()
		if qq < 0.8 or qq > 1.25:
			continue
		var ti := tris.size() / 3
		tris.append(a)
		tris.append(b)
		tris.append(c)
		var lo := Vector3(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)), minf(a.z, minf(b.z, c.z))) - Vector3.ONE
		var hi := Vector3(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)), maxf(a.z, maxf(b.z, c.z))) + Vector3.ONE
		for gx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
			for gy in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
				for gz in range(floori(lo.z / CELL), floori(hi.z / CELL) + 1):
					var key := Vector3i(gx, gy, gz)
					if grid.has(key):
						grid[key].append(ti)
					else:
						grid[key] = [ti]
	rock_tris = tris
	rock_grid = grid
	index_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _finish_index() -> void:
	if rock_ready or rock_task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(rock_task)
	rock_ready = true


## Nearest hit of a ray (o + d*t, t in [0, max_t]) on the rock's look, or -1.
## cast_n gets the face's normal.
func _cast(o: Vector3, d: Vector3, max_t: float) -> float:
	var best := -1.0
	var seen := {}
	var steps := int(ceil(max_t))
	for s in range(steps + 1):
		var pt := o + d * minf(float(s), max_t)
		var key := Vector3i(floori(pt.x / CELL), floori(pt.y / CELL), floori(pt.z / CELL))
		if not rock_grid.has(key):
			continue
		for ti in rock_grid[key]:
			if seen.has(ti):
				continue
			seen[ti] = true
			var a := rock_tris[ti * 3]
			var e1 := rock_tris[ti * 3 + 1] - a
			var e2 := rock_tris[ti * 3 + 2] - a
			var pv := d.cross(e2)
			var det := e1.dot(pv)
			if absf(det) < 1e-9:
				continue
			var inv := 1.0 / det
			var sv := o - a
			var bu := sv.dot(pv) * inv
			if bu < 0.0 or bu > 1.0:
				continue
			var qv := sv.cross(e1)
			var bv := d.dot(qv) * inv
			if bv < 0.0 or bu + bv > 1.0:
				continue
			var t := e2.dot(qv) * inv
			if t >= 0.0 and t <= max_t and (best < 0.0 or t < best):
				best = t
				cast_n = e1.cross(e2).normalized()
	return best


## A metal-on-rock clink, made from a few ringing tones and a scrape of noise.
func _make_clink() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.32)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in range(n):
		var t := float(i) / rate
		var ring := (sin(TAU * 1250.0 * t) + 0.7 * sin(TAU * 2830.0 * t) + 0.5 * sin(TAU * 4170.0 * t)) * exp(-t * 18.0)
		var chip := rng.randf_range(-1.0, 1.0) * exp(-t * 60.0)
		data.encode_s16(i * 2, int(clampf((ring * 0.45 + chip * 0.6), -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w
