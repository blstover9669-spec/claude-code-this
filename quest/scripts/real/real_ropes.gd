class_name RealRopes
extends Node3D
## REAL SCRAMBLE's rope physics, for the island's swinging ropes. Each one is
## a chain of 32 little pieces with weight: it hangs, swings and whips like a
## rope, won't fold sharper than a rope can, stretches a little (you bounce
## when you catch it or drop onto it), the wind pushes it, your hands, head
## and body push it aside, and it lies over whatever it touches. It's drawn
## as three strands twisted together, tied round its branch, a knot and a
## frayed end at the bottom.
## Where they hang and how long they are stays the same, so it's the same
## ropes for everyone in a room.

const N := 32
const STEPS := 5
const R := 0.030
## how much longer a rope gets with somebody hanging on it (0.022: 2.2%)
const STRETCH := 0.022
## it can't fold tighter than this (1: straight)
const BEND := 0.90

const SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, world_vertex_coords;
uniform vec3 pts[33];
uniform float len = 5.0;
uniform float snow_k = 1.0;
//LIB
//SNOW
varying vec3 wp;
varying vec3 wn;
varying vec2 q;
varying float strand;
vec3 at(float t) {
	// a smooth line through the points
	float f = clamp(t, 0.0, 1.0) * 32.0;
	int i = clamp(int(f), 0, 31);
	float u = f - float(i);
	vec3 a = pts[max(i - 1, 0)];
	vec3 b = pts[i];
	vec3 c = pts[i + 1];
	vec3 d = pts[min(i + 2, 32)];
	return 0.5 * (2.0 * b + (c - a) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u * u + (3.0 * b - a - 3.0 * c + d) * u * u * u);
}
void vertex() {
	float t = UV.y;
	float an = UV.x * 6.2831853;
	vec3 c = at(t);
	vec3 up = normalize(at(t - 0.004) - at(t + 0.004) + vec3(0.0, 1e-5, 0.0));
	vec3 ref = abs(up.x) < 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
	vec3 s = normalize(cross(up, ref));
	vec3 o = cross(s, up);
	// three strands wound round each other
	float tw = t * len * 21.0;
	float ph = an * 1.5 + tw * 1.5;
	float lobe = abs(cos(ph));
	strand = lobe;
	float r = %s * (0.70 + 0.34 * lobe);
	// it's thinner where it's worn, and swells into the knot
	r *= 1.0 + 0.05 * sin(t * len * 3.1);
	vec3 out_ = s * cos(an) + o * sin(an);
	float dl = -sin(ph) * sign(cos(ph)) * 0.34 * 1.5;
	vec3 side = s * -sin(an) + o * cos(an);
	vec3 n = normalize(out_ - side * dl * 0.75 - up * dl * 0.45);
	VERTEX = c + out_ * r;
	NORMAL = n;
	wp = VERTEX;
	wn = n;
	q = vec2(ph, t * len);
}
void fragment() {
	float near = clamp(1.8 - length(VERTEX) * 0.45, 0.0, 1.0);
	float f1 = n3(vec3(q.x * 0.9, q.y * 1.1 + q.x * 0.22, 0.3));
	float f2 = n3(vec3(q.x * 4.0, q.y * 3.0 + q.x * 0.9, 0.7));
	vec3 c = mix(vec3(0.40, 0.29, 0.155), vec3(0.60, 0.48, 0.30), f1);
	c *= 0.42 + 0.62 * strand;
	c *= mix(1.0, 0.68 + 0.66 * f2, near);
	// darker where hands hold it
	c = mix(c, c * vec3(0.62, 0.56, 0.50), smoothstep(0.45, 0.7, n3(vec3(q.y * 0.30, 0.5, 0.1))) * 0.7);
	vec3 n = normalize(normalize(wn) + n3g(vec3(q.x * 3.0, q.y * 2.0 + q.x * 0.7, 0.2)) * 0.30 * near);
	float r = 0.93;
	float s = snow_on(normalize(wn), wp, 0.8) * snow_k * 0.6;
	snowed(c, n, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.18;
	AO = mix(0.35, 1.0, strand);
	AO_LIGHT_AFFECT = 0.45;
	EMISSION = bounced(c, n, 0.55);
}
"""

var ropes: Ropes
var phys: Phys
var wind: RealWind
var on := true
var pts: Array = []
var old: Array = []
var mats: Array = []
var nodes: Array = []
var ends: Array = []
var count := 0
var cam := Vector3.ZERO
## how hard each one's pulled right now (1: just its own weight), and how
## fast that changes (for the creaking)
var pull := PackedFloat32Array()
var turn := 0


func build(p_ropes: Ropes, p_wind: RealWind, knot_mat: Material) -> void:
	ropes = p_ropes
	phys = ropes.phys
	wind = p_wind
	count = Ropes.ROPES.size()
	pull.resize(count)
	var tube := _tube(150, 18)
	for r in range(count):
		var a := ropes._anchor(r)
		var l := ropes._len(r)
		var p := PackedVector3Array()
		for i in range(N + 1):
			p.append(a + Vector3.DOWN * l * i / N)
		pts.append(p)
		old.append(p.duplicate())
		var m := RealLib.mat(SHADER.replace("%s", str(R)))
		m.set_shader_parameter("len", l)
		mats.append(m)
		var mi := MeshInstance3D.new()
		mi.name = "Rope%d" % r
		mi.mesh = tube
		mi.material_override = m
		mi.custom_aabb = AABB(a - Vector3(l, l, l) * 1.1, Vector3(l, l, l) * 2.2)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		nodes.append(mi)
		# tied round its branch, and the knot with its frayed end
		var wrap := MeshInstance3D.new()
		wrap.mesh = _wrap_mesh(0.30 if r < 4 else 0.10)
		wrap.material_override = knot_mat
		add_child(wrap)
		wrap.global_position = a
		var k := MeshInstance3D.new()
		k.mesh = _knot_mesh()
		k.material_override = knot_mat
		add_child(k)
		ends.append([wrap, k])
	ropes.real = self
	set_on(true)


func set_on(v: bool) -> void:
	on = v
	for r in range(count):
		# (the normal ones start from where these are)
		ropes.old[r] = (ropes.pts[r] as PackedVector3Array).duplicate()
		for n in ropes.segs[r]:
			(n as Node3D).visible = not v


## A straight tube the shader bends along the rope (UV: round it, down it).
static func _tube(rows: int, sides: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in range(rows + 1):
		for s in range(sides + 1):
			v.append(Vector3(s, j, 0))
			uv.append(Vector2(float(s) / sides, float(j) / rows))
	var w := sides + 1
	for j in range(rows):
		for s in range(sides):
			var a := j * w + s
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## A curved round piece of rope through points (for knots), into st.
static func _coil(st: SurfaceTool, p: PackedVector3Array, rad: float, sides := 8) -> void:
	var rings := []
	var side := Vector3.ZERO
	for i in range(p.size()):
		var d := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		if i == 0:
			side = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		else:
			side = (side - d * side.dot(d)).normalized()
		var o := d.cross(side)
		var ring := []
		for s in range(sides + 1):
			var a := TAU * s / sides
			var n := side * cos(a) + o * sin(a)
			ring.append([p[i] + n * rad, n, Vector2(float(s) / sides, i * 0.12), Plane(d, 1.0)])
		rings.append(ring)
	for i in range(rings.size() - 1):
		for s in range(sides):
			for q in [rings[i][s], rings[i + 1][s], rings[i][s + 1], rings[i][s + 1], rings[i + 1][s], rings[i + 1][s + 1]]:
				st.set_normal(q[1])
				st.set_uv(q[2])
				st.set_tangent(q[3])
				st.set_color(Color(0.8, 0, 0, 0))
				st.add_vertex(q[0])


## The rope tied round a branch: a few turns and a hitch.
static func _wrap_mesh(br: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := PackedVector3Array()
	for i in range(56):
		var a := TAU * 3.5 * i / 55.0 - PI * 0.5
		p.append(Vector3(cos(a) * (br + 0.03), br + sin(a) * (br + 0.03), (i / 55.0 - 0.5) * 0.16))
	_coil(st, p, 0.028)
	var k := PackedVector3Array()
	for i in range(26):
		var a := TAU * 1.4 * i / 25.0
		k.append(Vector3(cos(a) * 0.045, -0.035 - i * 0.0022, sin(a) * 0.045))
	_coil(st, k, 0.026)
	return st.commit()


## The knot at the bottom, and the strands coming undone under it.
static func _knot_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for turn_ in range(3):
		var p := PackedVector3Array()
		var b := Basis(Vector3(1, 0.4 * turn_, 0.7 - turn_ * 0.6).normalized(), turn_ * 1.15 + 0.35)
		for i in range(20):
			var a := TAU * i / 18.0
			p.append(b * Vector3(cos(a) * 0.048, 0.014 * sin(a * 2.0), sin(a) * 0.048))
		_coil(st, p, 0.027)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in range(26):
		var a := rng.randf() * TAU
		var o := Vector3(cos(a), 0, sin(a))
		var p := PackedVector3Array()
		var l := rng.randf_range(0.09, 0.17)
		var sp := rng.randf_range(0.15, 0.55)
		for j in range(5):
			var t := j / 4.0
			p.append(o * (0.012 + sp * l * t * t) + Vector3.DOWN * (0.045 + l * t) + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.006 * t)
		_coil(st, p, 0.0042, 4)
	return st.commit()


## You're on a rope: it gives a little, and pulls back (called by Ropes in
## place of a rope that can't stretch).
func hang(dt: float, a: Vector3) -> void:
	var d := ropes.swing_p - a
	var l := d.length()
	var s := ropes.swing_s
	if l <= s or l < 1e-4:
		return
	var dn := d / l
	var over := l - s
	# so stiff that your weight stretches it by STRETCH
	var k := 9.8 / (s * STRETCH)
	var c := 2.0 * sqrt(k) * 0.24
	var out := ropes.swing_v.dot(dn)
	ropes.swing_v -= dn * (k * over + c * out) * dt
	# and never more than three times that
	var most := s * STRETCH * 3.0
	if over > most:
		ropes.swing_p = a + dn * (s + most)
		out = ropes.swing_v.dot(dn)
		if out > 0.0:
			ropes.swing_v -= dn * out


## One frame of every rope near you (the ones far off just hang).
func simulate(dt: float, push_body: bool) -> void:
	var pl := ropes.player
	dt = minf(dt, 1.0 / 30.0)
	turn += 1
	for r in range(count):
		var p: PackedVector3Array = pts[r]
		var o: PackedVector3Array = old[r]
		var a := ropes._anchor(r)
		var full := ropes._len(r)
		var mine: bool = ropes.swing_rope == r
		# held somewhere: you, and anyone else in the room
		var pins := {}
		var load := 0.0
		if mine:
			pins[clampi(roundi(ropes.swing_s / full * N), 1, N)] = ropes.swing_p + ropes.catch_off
			load = 1.0
		for side in range(2):
			if ropes.held[side] == r and not (mine and side == ropes.swing_hand):
				var hi := clampi(roundi(ropes.held_s[side] / full * N), 1, N)
				if not pins.has(hi):
					pins[hi] = pl.hands[side].pos
		for h in ropes.others + ropes.hooks:
			if int(h[0]) == r:
				var hi := clampi(roundi(float(h[1]) / full * N), 1, N)
				if not pins.has(hi):
					pins[hi] = h[2]
					load = 1.0
		var d2 := cam.distance_squared_to(a + Vector3.DOWN * full * 0.5)
		if pins.is_empty() and d2 > 26.0 * 26.0 and turn % 3 != r % 3:
			continue
		var steps := STEPS if d2 < 18.0 * 18.0 or not pins.is_empty() else 2
		var h := dt / steps
		if pins.is_empty() and d2 > 26.0 * 26.0:
			h *= 3.0
		var seg := full / N * (1.0 + STRETCH * 0.5 * load)
		var w := wind.dir() * wind.gust(a) * 4.2
		var sway := Vector3(-w.z, 0, w.x) * 0.22 * sin(wind.clock * 2.7 + r * 1.9)
		w += sway
		var keep := 1.0 - 0.55 * h
		var g := Vector3(0, -9.8, 0) * h * h
		# (what the air does to a rope this thick)
		var air := 0.24 * h
		var hands := [pl.hands[0].pos, pl.hands[1].pos] if push_body else []
		for _s in range(steps):
			for i in range(1, N + 1):
				var cur := p[i]
				var v := (cur - o[i]) * keep
				v += (w * h - v) * air * (0.5 + 0.5 * i / N)
				o[i] = cur
				p[i] = cur + v + g
			p[0] = a
			for hi in pins:
				p[hi] = pins[hi]
			# every piece keeps its length (from the top down, then back up)
			for i in range(N):
				var d := p[i + 1] - p[i]
				var l := d.length()
				if l < 1e-6:
					continue
				var fix := d * ((l - seg) / l)
				if i == 0 or pins.has(i):
					if not pins.has(i + 1):
						p[i + 1] -= fix
				elif pins.has(i + 1):
					p[i] += fix
				else:
					p[i] += fix * 0.5
					p[i + 1] -= fix * 0.5
			for i in range(N - 1, -1, -1):
				var d := p[i + 1] - p[i]
				var l := d.length()
				if l < 1e-6:
					continue
				var fix := d * ((l - seg) / l)
				if i == 0 or pins.has(i):
					if not pins.has(i + 1):
						p[i + 1] -= fix
				elif pins.has(i + 1):
					p[i] += fix
				else:
					p[i] += fix * 0.5
					p[i + 1] -= fix * 0.5
			# and it can't fold sharply
			var least := seg * 2.0 * BEND
			for i in range(1, N):
				var d := p[i + 1] - p[i - 1]
				var l := d.length()
				if l < least and l > 1e-6:
					var fix := d * ((least - l) / l) * 0.22
					if not pins.has(i + 1):
						p[i + 1] += fix
					if i > 1 and not pins.has(i - 1):
						p[i - 1] -= fix
			for hi in pins:
				p[hi] = pins[hi]
			p[0] = a
		# out of the way of heads, bodies and open hands
		if push_body:
			for i in range(1, N + 1):
				if not pins.has(i):
					p[i] = Ropes._push_out(p[i], pl.head, Ropes.HEAD_PUSH)
					p[i] = Ropes._push_out(p[i], pl.body_pos, Ropes.BODY_PUSH)
			for side in range(2):
				if ropes.held[side] < 0:
					for i in range(1, N + 1):
						p[i] = Ropes._push_out(p[i], hands[side], 0.075)
		for k in range(0, ropes.other_bodies.size() - 1, 2):
			for i in range(1, N + 1):
				if not pins.has(i):
					p[i] = Ropes._push_out(p[i], ropes.other_bodies[k], Ropes.HEAD_PUSH)
					p[i] = Ropes._push_out(p[i], ropes.other_bodies[k + 1], Ropes.BODY_PUSH)
		# it lies on rocks, trunks and the ground (a few points a frame)
		if d2 < 20.0 * 20.0:
			var c := a + Vector3.DOWN * full * 0.5
			var near := phys.gather(c.x, c.y, c.z, full * 0.75 + 1.2)
			for j in range(6):
				var i := N - (turn * 6 + j) % (N - 3)
				if pins.has(i):
					continue
				var q := p[i]
				var dist := phys.sdf(q.x, q.y, q.z, near)
				if dist < R and phys.hit_col >= 0:
					var n := phys.normal_at(phys.hit_col, q.x, q.y, q.z)
					p[i] = q + n * (R - dist)
					# (rubbing on it slows it down)
					o[i] = o[i].lerp(p[i], 0.5)
		pts[r] = p
		old[r] = o
		# what the rest of the game knows of it: its 11 points
		var few: PackedVector3Array = ropes.pts[r]
		for i in range(Ropes.SEGS + 1):
			few[i] = p[i * N / Ropes.SEGS]
		ropes.pts[r] = few
		pull[r] = 1.0 + (ropes.swing_v.length_squared() / maxf(ropes.swing_s, 0.5) / 9.8 + 1.0) * 6.0 if mine else 1.0
		draw(r)


func draw(r: int) -> void:
	var p: PackedVector3Array = pts[r]
	(mats[r] as ShaderMaterial).set_shader_parameter("pts", p)
	var dn := (p[N] - p[N - 1]).normalized()
	if dn.length_squared() < 0.5:
		dn = Vector3.DOWN
	(ends[r][1] as Node3D).global_transform = Transform3D(Basis(Quaternion(Vector3.DOWN, dn)), p[N] + dn * 0.03)
