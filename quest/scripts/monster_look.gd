class_name MonsterLook
extends RefCounted
## HORROR's monster (V2.5.1), built here in code (low-poly, like the fuzz):
## a tall, hunched, eyeless creature, light light white green:
##   body   lumpy pale skin, taller than a fuzz and leaning forward, darker
##          underneath and in its creases
##   fur    ragged spikes of fur all over its back, head and shoulders, and a
##          row of bony spines down its back
##   face   no eyes (it's blind): two sealed-over dents where they'd be, and a
##          huge dark mouth full of sharp teeth that breathes open and shut
##          (and opens wide when its player talks)
##   claws  long bony fingers with dark points instead of paws
## It goes onto any fuzz (a shrmonk, another player, your mirror self): the
## fuzz's own body becomes the monster's body, its eyes, mouth and hat hide,
## and its paws turn into claws. Its skin glows a little in the dark.

const SKIN := Color("#cdf3d3")
const SHADE := Color("#6f927a")
const BONE := Color("#eef0dd")
const TIP := Color("#3a453c")
const MAW := Color("#1c0508")
const GUM := Color("#5e1520")
## the mouth's middle (body space: +Z is the front, +Y up)
const MOUTH := Vector3(0.0, -0.1, 0.325)
## the skin's faint glow (the dark mouth doesn't glow)
const SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform float glow = 0.2;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	EMISSION = COLOR.rgb * vec3(0.8, 1.0, 0.86) * glow;
}
"""

static var _meshes := {}
static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = SHADER
		_mat.shader = sh
	return _mat


static func meshes() -> Dictionary:
	if _meshes.is_empty():
		_meshes = {"body": _body(), "fur": _fur(), "maw": _maw(), "jaw": _jaw(),
			"claws_nz": _claws(-1.0), "claws_pz": _claws(1.0)}
	return _meshes


# ================================================================== put on

## Put the monster on a fuzz, or take it off again.
##   body       the fuzz's body (it becomes the monster's)
##   hide       its eyes, mouth, hat... (hidden while it's the monster)
##   hands      its hands: claws go on them (their paws hide), or, with
##              swap_hands, the hand itself turns into claws (a shrmonk's)
##   fwd        which way its hands point: -1 (players' -Z) or 1 (shrmonks' +Z)
##   layers     render layers for the monster's parts (your own mirror self:
##              only mirrors see it)
static func apply(body: MeshInstance3D, hide: Array, hands: Array, swap_hands: bool, fwd: float, on: bool, layers := 1) -> void:
	if body == null or on == body.has_meta("monster"):
		return
	var m := meshes()
	if on:
		var keep := {"mesh": body.mesh, "mat": body.material_override, "hidden": [], "claws": [], "hand_meshes": []}
		body.mesh = m["body"]
		body.material_override = material()
		for part in ["fur", "maw", "jaw"]:
			var mi := _mi(m[part], layers)
			mi.name = "Monster_" + part
			body.add_child(mi)
		for n in hide:
			if n != null and is_instance_valid(n) and (n as Node3D).visible:
				(n as Node3D).visible = false
				keep["hidden"].append(n)
		var claw: Mesh = m["claws_pz" if fwd > 0.0 else "claws_nz"]
		for h in hands:
			if h == null or not is_instance_valid(h):
				continue
			if swap_hands and h is MeshInstance3D:
				keep["hand_meshes"].append([h, (h as MeshInstance3D).mesh, (h as MeshInstance3D).material_override])
				(h as MeshInstance3D).mesh = claw
				(h as MeshInstance3D).material_override = material()
			else:
				var lay := 1
				for c in (h as Node).get_children():
					if c is VisualInstance3D and (c as Node3D).visible:
						lay = (c as VisualInstance3D).layers
						(c as Node3D).visible = false
						keep["hidden"].append(c)
				var cl := _mi(claw, lay)
				cl.name = "Monster_claws"
				(h as Node).add_child(cl)
				keep["claws"].append(cl)
		body.set_meta("monster", keep)
		animate(body, 0.0, 0.0)
	else:
		var keep: Dictionary = body.get_meta("monster")
		body.mesh = keep["mesh"]
		body.material_override = keep["mat"]
		for part in ["fur", "maw", "jaw"]:
			var n := body.get_node_or_null("Monster_" + part)
			if n:
				body.remove_child(n)
				n.queue_free()
		for n in keep["hidden"]:
			if is_instance_valid(n):
				(n as Node3D).visible = true
		for c in keep["claws"]:
			if is_instance_valid(c):
				(c as Node).get_parent().remove_child(c)
				(c as Node).queue_free()
		for e in keep["hand_meshes"]:
			if is_instance_valid(e[0]):
				(e[0] as MeshInstance3D).mesh = e[1]
				(e[0] as MeshInstance3D).material_override = e[2]
		body.remove_meta("monster")


static func is_on(body: Node) -> bool:
	return body != null and body.has_meta("monster")


## Its mouth breathes open and shut (twitching now and then), wider while its
## player talks (talk 0..1).
static func animate(body: MeshInstance3D, t: float, talk: float) -> void:
	var jaw := body.get_node_or_null("Monster_jaw") as Node3D
	var maw := body.get_node_or_null("Monster_maw") as Node3D
	if jaw == null or maw == null:
		return
	var breath := 0.35 + 0.3 * sin(t * 2.2) + 0.12 * sin(t * 7.3) * maxf(0.0, sin(t * 0.9))
	var open := clampf(maxf(breath, talk), 0.0, 1.0)
	jaw.position = Vector3(0.0, -open * 0.045, open * 0.008)
	maw.scale = Vector3(1.0, 0.85 + open * 0.45, 1.0)
	maw.position = MOUTH * (1.0 - maw.scale.y) * Vector3(0, 1, 0) + Vector3(0, -open * 0.012, 0)


static func _mi(mesh: Mesh, layers: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material()
	mi.layers = layers
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ================================================================== meshes

## Where the skin is in a direction from the middle (the same for the body,
## the fur and the spines, so they sit on it).
static func _surface(dir: Vector3) -> Vector3:
	var n := FuzzModel._noise(dir * 3.1 + Vector3(1.3, 0.4, 2.2)) * 0.65 + FuzzModel._noise(dir * 8.0) * 0.35
	# taller than a fuzz, a little narrower side to side and front to back
	var p := Vector3(dir.x * 0.38, dir.y * 0.47 + 0.08, dir.z * 0.36)
	# hunched: its top leans forward
	var up := clampf((p.y + 0.05) / 0.5, 0.0, 1.0)
	p.z += 0.17 * up * up
	# lumpy
	p += dir * (n - 0.45) * 0.075
	# the mouth: a hollow in the front of its face
	p.z -= _mouth_k(dir) * 0.07
	return p


static func _mouth_k(dir: Vector3) -> float:
	return FuzzModel._smooth(0.5, 0.82, dir.z) * FuzzModel._smooth(-0.6, -0.3, dir.y) * FuzzModel._smooth(0.15, -0.08, dir.y) \
		* FuzzModel._smooth(0.62, 0.4, absf(dir.x))


static func _body() -> ArrayMesh:
	var ico := FuzzModel._icosphere(3)
	var verts: Array = ico[0]
	var faces: Array = ico[1]
	var pos := []
	var col := []
	for d in verts:
		var dir: Vector3 = d
		pos.append(_surface(dir))
		var n := FuzzModel._noise(dir * 5.0 + Vector3(4.0, 1.0, 2.0))
		# darker underneath, in the dips and down in the mouth
		var c := SKIN.lerp(SHADE, FuzzModel._smooth(0.1, -0.9, dir.y) * 0.65 + (0.5 - n) * 0.5)
		c = c.lerp(GUM * 0.6, _mouth_k(dir) * 0.85)
		# the sealed-over dents where its eyes would be
		for sx in [-1.0, 1.0]:
			var e := Vector3(0.36 * sx, 0.26, 0.9).normalized()
			c = c.lerp(SHADE * 0.55, FuzzModel._smooth(0.975, 0.995, dir.dot(e)) * 0.85)
		col.append(c)
	var nrm := []
	nrm.resize(pos.size())
	for i in range(pos.size()):
		nrm[i] = Vector3.ZERO
	for f in faces:
		var a: Vector3 = pos[f[0]]
		var b: Vector3 = pos[f[1]]
		var c: Vector3 = pos[f[2]]
		var fn := (b - a).cross(c - a)
		if fn.dot(a + b + c) < 0.0:
			fn = -fn
		for k in range(3):
			nrm[f[k]] += fn
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		FuzzModel._tri(st, [pos[f[0]], pos[f[1]], pos[f[2]]], [nrm[f[0]].normalized(), nrm[f[1]].normalized(), nrm[f[2]].normalized()],
			[col[f[0]], col[f[1]], col[f[2]]], Vector3(0, 0.07, 0))
	return st.commit()


## A spike from base point a pointing along d (this long, this thick at the
## base): sides only (its base is in the skin). Colors base to tip.
static func _spike(st: SurfaceTool, a: Vector3, d: Vector3, length: float, r: float, sides: int, c0: Color, c1: Color) -> void:
	var ax := d.normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := ax.cross(u)
	var tip := a + ax * length
	for i in range(sides):
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := a + (u * cos(a0) + w * sin(a0)) * r
		var p1 := a + (u * cos(a1) + w * sin(a1)) * r
		var n := (u * cos((a0 + a1) * 0.5) + w * sin((a0 + a1) * 0.5) + ax * (r / length)).normalized()
		FuzzModel._tri(st, [p0, p1, tip], [n, n, n], [c0, c0, c1], a, n)


static func _fur() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6661
	# ragged fur: over its back, head and shoulders (not its face)
	var placed := 0
	var tries := 0
	while placed < 90 and tries < 2000:
		tries += 1
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		if dir.length() < 0.2 or dir.length() > 1.0:
			continue
		dir = dir.normalized()
		if dir.z > 0.45 or dir.y < -0.45:
			continue
		var a := _surface(dir) - dir * 0.01
		# (matted: they lie back and down)
		var d := (dir + Vector3(rng.randf_range(-0.25, 0.25), -0.3, -0.45)).normalized()
		var length := rng.randf_range(0.07, 0.15) * (1.0 + maxf(0.0, dir.y) * 0.4)
		_spike(st, a, d, length, rng.randf_range(0.018, 0.03), 3, SKIN * 0.92, SHADE * 0.9)
		placed += 1
	# bony spines down its back, biggest at the top
	for i in range(7):
		var ang := 0.25 + i * 0.27
		var dir := Vector3(0.0, cos(ang), -sin(ang)).normalized()
		var a := _surface(dir) - dir * 0.015
		var d := (dir + Vector3(0, 0.35, -0.25)).normalized()
		_spike(st, a, d, lerpf(0.2, 0.08, i / 6.0), lerpf(0.04, 0.022, i / 6.0), 5, BONE, TIP)
	return st.commit()


## Where its eyes would be (it has none): the middle of each empty socket.
static func socket(sx: float) -> Vector3:
	return _surface(Vector3(0.36 * sx, 0.26, 0.9).normalized())


## The dark mouth and its top row of teeth, and its two empty eye sockets.
static func _maw() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		var at := socket(sx)
		FuzzModel._ellipsoid(st, at + Vector3(0, 0, -0.012), Vector3(0.062, 0.036, 0.024), 12, 6, Color("#0b140e"))
		FuzzModel._ellipsoid(st, at + Vector3(0, 0, -0.004), Vector3(0.03, 0.016, 0.02), 8, 4, Color("#030604"))
	FuzzModel._ellipsoid(st, MOUTH, Vector3(0.2, 0.1, 0.06), 16, 8, MAW)
	FuzzModel._ellipsoid(st, MOUTH + Vector3(0, -0.01, -0.015), Vector3(0.16, 0.07, 0.05), 12, 6, GUM)
	for i in range(11):
		var x := lerpf(-0.165, 0.165, i / 10.0)
		var k := sqrt(maxf(0.0, 1.0 - pow(x / 0.2, 2.0)))
		var a := MOUTH + Vector3(x, 0.085 * k, 0.045 * k + 0.012)
		# (the fangs, either side, are longest)
		var fang := absf(absf(x) - 0.1) < 0.02
		_spike(st, a, Vector3(0, -1, -0.15), 0.07 if fang else rng_len(i), 0.016 if fang else 0.012, 4, BONE, BONE * 0.86)
	return st.commit()


static func rng_len(i: int) -> float:
	return 0.042 + 0.012 * float((i * 7) % 3)


## The bottom row of teeth (they drop when it opens up).
static func _jaw() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(10):
		var x := lerpf(-0.15, 0.15, i / 9.0)
		var k := sqrt(maxf(0.0, 1.0 - pow(x / 0.2, 2.0)))
		var a := MOUTH + Vector3(x, -0.08 * k, 0.04 * k + 0.012)
		_spike(st, a, Vector3(0, 1, -0.1), 0.04 + 0.01 * float((i * 5) % 3), 0.012, 4, BONE * 0.95, BONE)
	return st.commit()


## A bony hand: a knobbly palm and four long claws (and a short thumb claw),
## pointing along fwd Z.
static func _claws(fwd: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	FuzzModel._ellipsoid(st, Vector3(0, 0, 0.0), Vector3(0.05, 0.034, 0.055), 10, 6, SKIN * 0.95)
	for i in range(4):
		var x := -0.036 + i * 0.024
		var base := Vector3(x, -0.004, 0.04 * fwd)
		var mid := base + Vector3(x * 0.4, -0.02, 0.085 * fwd)
		_capsule_seg(st, base, mid, 0.011, SKIN * 0.9)
		_spike(st, mid, Vector3(x * 0.3, -0.75, 0.62 * fwd), 0.085, 0.011, 4, BONE, TIP)
	var tb := Vector3(-0.05 if fwd < 0.0 else 0.05, -0.01, 0.01 * fwd)
	_spike(st, tb, Vector3(-0.6 if fwd < 0.0 else 0.6, -0.5, 0.5 * fwd), 0.07, 0.011, 4, BONE, TIP)
	return st.commit()


static func _capsule_seg(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := ax.cross(u)
	var sides := 5
	for i in range(sides):
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var o0 := u * cos(a0) + w * sin(a0)
		var o1 := u * cos(a1) + w * sin(a1)
		var mid := (a + b) * 0.5
		FuzzModel._tri(st, [a + o0 * r, a + o1 * r, b + o1 * r], [o0, o1, o1], [col, col, col], mid)
		FuzzModel._tri(st, [a + o0 * r, b + o1 * r, b + o0 * r], [o0, o1, o0], [col, col, col], mid)
