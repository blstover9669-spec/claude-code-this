class_name GiftLooks
extends RefCounted
## (build 84) What the Christmas presents in the vents look like, and FIN's
## GIFT BOX: a hat that goes round his whole head, with holes for his eyes.
## Its secret: smack the bow and the lid pops open, and a gaming controller
## springs up with its lights blinking. All built here in code, in the fuzz's
## body space like the other hats: a ball 0.35 m round facing +Z.

const GIFT_BOX := "gift_box"
## where to smack it (the bow), how big that spot is, how long its secret lasts
const HIT_AT := Vector3(0, 0.55, 0)
const HIT_R := 0.20
const LASTS := 4.2
const PARTY := [Color("#ff4d4d"), Color("#ffd43b"), Color("#51cf66"), Color("#4dabf7"), Color("#f783ac"), Color("#ffffff"), Color("#9775fa")]
## the GIFT BOX: half as wide as this, from here to here (body space), and
## where its eye holes are
const BOX_W := 0.405
const BOX_LO := -0.035
const BOX_HI := 0.41
const EYE_X := 0.122
const EYE_Y := 0.08
const EYE_R := Vector2(0.098, 0.112)

## little lamps: each one's number is in UV.x; party: they run round in a chase
const LAMPS := """
shader_type spatial;
render_mode unshaded;
uniform float party = 0.0;
varying float lit;
void vertex() {
	float calm = 0.60 + 0.40 * sin(TIME * 2.4 + UV.x * 3.14159);
	float chase = pow(0.5 + 0.5 * sin(TIME * 7.5 - UV.x * 1.2566), 2.0);
	lit = mix(calm, 0.25 + 1.1 * chase, party);
	VERTEX.y += party * 0.010 * sin(TIME * 7.5 - UV.x * 1.2566);
}
void fragment() {
	ALBEDO = COLOR.rgb * lit + vec3(0.25) * smoothstep(0.75, 1.1, lit);
}
"""
## wrapping paper: dots, stripes or little trees, and a ribbon both ways round
const PAPER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec3 paper : source_color = vec3(0.2, 0.5, 0.9);
uniform vec3 mark : source_color = vec3(1.0);
uniform vec3 ribbon : source_color = vec3(0.9, 0.2, 0.2);
uniform float scale = 11.0;
uniform float rib = 0.045;
uniform int style = 0;
varying vec3 p;
varying vec3 n;
void vertex() { p = VERTEX; n = NORMAL; }
void fragment() {
	vec3 a = abs(n);
	vec2 uv = a.y > 0.6 ? p.xz : (a.x > a.z ? p.zy : p.xy);
	float r = a.y > 0.6 ? min(abs(p.x), abs(p.z)) : abs(uv.x);
	vec2 g = uv * scale;
	float row = floor(g.y);
	vec2 c = vec2(fract(g.x + 0.5 * mod(row, 2.0)) - 0.5, fract(g.y) - 0.5);
	float d = 1.0 - smoothstep(0.17, 0.22, length(c));
	if (style == 1) {
		d = smoothstep(0.44, 0.52, abs(fract((uv.x + uv.y) * scale * 0.55) - 0.5) * 2.0);
	} else if (style == 2) {
		// a little tree: two triangles and a trunk
		float w = max(0.26 - fract((c.y + 0.34) * 2.4) * 0.24, 0.0);
		d = step(abs(c.x), w) * step(abs(c.y + 0.0), 0.33);
		d = max(d, step(abs(c.x), 0.05) * step(-0.44, c.y) * step(c.y, -0.30));
	} else if (style == 3) {
		// a shark's fin
		vec2 q = c + vec2(0.05, 0.2);
		d = step(0.0, q.y) * step(q.y, 0.40) * step(q.x, 0.24 - q.y * 0.15) * step(-0.22 + q.y * q.y * 2.0, q.x);
	}
	vec3 col = mix(paper, mark, d);
	col = mix(col, ribbon, 1.0 - smoothstep(rib - 0.004, rib, r));
	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = 1.0;
}
"""
## paper bits: thrown up, tumbling, falling (each one's own numbers in its
## custom data and color)
const CONFETTI := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float t = 0.0;
uniform float up = 3.2;
uniform float wide = 1.7;
void vertex() {
	vec4 d = INSTANCE_CUSTOM;
	float a = d.x * 6.2832;
	vec3 v = vec3(cos(a) * d.y * wide, up * (0.55 + 0.6 * d.z), sin(a) * d.y * wide);
	float k = (1.0 - exp(-2.6 * t)) / 2.6;
	vec3 at = v * k + vec3(sin(t * 5.0 + d.w * 40.0) * 0.05, -0.62 * t * t, cos(t * 4.0 + d.w * 30.0) * 0.05);
	float s = t * (6.0 + 9.0 * d.w) + d.w * 20.0;
	mat3 ry = mat3(vec3(cos(s), 0.0, -sin(s)), vec3(0.0, 1.0, 0.0), vec3(sin(s), 0.0, cos(s)));
	mat3 rx = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(s * 0.7), sin(s * 0.7)), vec3(0.0, -sin(s * 0.7), cos(s * 0.7)));
	VERTEX = ry * rx * VERTEX * (1.0 - smoothstep(1.7, 2.3, t)) + at;
}
void fragment() { ALBEDO = COLOR.rgb; }
"""

static var _shaders := {}


# ==================================================================== helpers

static func smat(code: String, params := {}) -> ShaderMaterial:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## A ready-made shape into a mesh, in a color (num: its lamp number).
static func add(st: SurfaceTool, prim: PrimitiveMesh, xf: Transform3D, color: Color, num := 0.0) -> void:
	var arr := prim.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	for i in idx:
		st.set_color(color)
		st.set_uv(Vector2(num, 0.0))
		st.set_normal((nb * n[i]).normalized())
		st.add_vertex(xf * v[i])


static func at(p: Vector3, b := Basis.IDENTITY) -> Transform3D:
	return Transform3D(b, p)


static func ball(r: float, segs := 10) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = maxi(3, segs / 2)
	return s


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func can(r: float, h: float, segs := 12, top := -1.0, rings := 1) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0.0 else top
	c.height = h
	c.radial_segments = segs
	c.rings = rings
	return c


static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, out := Vector3.ZERO) -> void:
	var n := (c - a).cross(b - a).normalized()
	if out != Vector3.ZERO and n.dot(out) < 0.0:
		n = -n
		var q := b
		b = c
		c = q
	for v in [a, b, c]:
		st.set_color(color)
		# (as add() does: in one mesh either every corner has it or none, or
		# it's an error for each corner)
		st.set_uv(Vector2.ZERO)
		st.set_normal(n)
		st.add_vertex(v)


static func node(mesh: Mesh, mat: Material, p := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = p
	return mi


## A bow: two loops, a knot and two tails (w: from side to side).
static func bow(st: SurfaceTool, p: Vector3, w: float, color: Color) -> void:
	var dark := color.darkened(0.18)
	for sg in [-1.0, 1.0]:
		# (a wide band bent round: every loop as deep as the ribbon)
		var n := 14
		var hw := w * 0.105
		for k in range(n):
			var pts := []
			for q in [k, k + 1]:
				var a: float = TAU * float(q) / n
				var r := Vector2(0.26 * w, 0.155 * w)
				var c := Vector2(r.x * (1.0 - cos(a)), r.y * sin(a) * (0.55 + 0.45 * (1.0 - cos(a)) * 0.5))
				c = c.rotated(0.42)
				pts.append(Vector3(sg * c.x, c.y + w * 0.02, 0))
			var o: Vector3 = (pts[0] + pts[1]) * 0.5 - Vector3(sg * 0.24 * w, w * 0.12, 0)
			var shade := color.lerp(dark, 0.55 * absf(sin(TAU * (k + 0.5) / n)))
			for f in [[1.0, shade], [-1.0, color.darkened(0.42)]]:
				var a0: Vector3 = p + pts[0] + Vector3(0, 0, hw)
				var a1: Vector3 = p + pts[1] + Vector3(0, 0, hw)
				var b0: Vector3 = p + pts[0] - Vector3(0, 0, hw)
				var b1: Vector3 = p + pts[1] - Vector3(0, 0, hw)
				tri(st, a0, a1, b1, f[1], o * float(f[0]))
				tri(st, a0, b1, b0, f[1], o * float(f[0]))
		# the tails, down over the side
		add(st, box(Vector3(w * 0.13, 0.012, w * 0.42)), Transform3D(Basis(Vector3.UP, sg * 0.55) * Basis(Vector3.RIGHT, 0.10), p + Vector3(sg * w * 0.14, 0.012, w * 0.20)), dark)
	add(st, ball(w * 0.115, 10), Transform3D(Basis.from_scale(Vector3(1.0, 0.85, 1.0)), p + Vector3(0, w * 0.07, 0)), dark)


# ==================================================================== the hat

## The GIFT BOX, ready to go under a fuzz's body.
static func hat(layers := 1) -> Hat:
	var h := Hat.new()
	h.name = "GiftBox"
	h.build()
	_layers(h, layers)
	return h


static func _layers(n: Node, layers: int) -> void:
	for c in n.get_children():
		if c is VisualInstance3D:
			(c as VisualInstance3D).layers = layers
		_layers(c, layers)


## Paper bits, once (confetti_step moves them; gone after 2.3 s).
static func confetti(colors: Array, n := 70, size := 0.024) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(size, size * 1.5)
	mm.mesh = q
	mm.instance_count = n
	mm.custom_aabb = AABB(Vector3(-3, -4, -3), Vector3(6, 8, 6))
	for i in range(n):
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_color(i, colors[i % colors.size()])
		mm.set_instance_custom_data(i, Color(randf(), sqrt(randf()), randf(), randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = smat(CONFETTI)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The GIFT BOX: how it moves, and its secret.
class Hat extends Node3D:
	## seconds into its secret (-1: nothing going on)
	var t := -1.0
	var smacks := 0
	var parts := {}

	func _put(key: String, n: Node3D) -> Node3D:
		parts[key] = n
		add_child(n)
		return n

	func build() -> void:
		var paper := Color("#1c7ed6")
		var ribbon := Color("#e8343f")
		var mat := GiftLooks.smat(PAPER, {"paper": paper, "mark": Color("#d0ebff"), "ribbon": ribbon, "style": 3, "scale": 8.5, "rib": 0.040})
		var st := GiftLooks._st()
		var w := BOX_W
		var c := Color.WHITE
		var inner := Color(0.18, 0.18, 0.22)
		# back and sides, inside and out
		for s in [[Vector3(-w, 0, -w), Vector3(w, 0, -w), Vector3.FORWARD], [Vector3(-w, 0, -w), Vector3(-w, 0, w), Vector3.LEFT], [Vector3(w, 0, -w), Vector3(w, 0, w), Vector3.RIGHT]]:
			for side in [[0.0, 1.0, c], [0.018, -1.0, inner]]:
				var off: Vector3 = -(s[2] as Vector3) * float(side[0])
				var a: Vector3 = s[0] + off + Vector3(0, BOX_LO, 0)
				var b: Vector3 = s[1] + off + Vector3(0, BOX_LO, 0)
				var up := Vector3(0, BOX_HI - BOX_LO, 0)
				GiftLooks.tri(st, a, b, b + up, side[2], (s[2] as Vector3) * float(side[1]))
				GiftLooks.tri(st, a, b + up, a + up, side[2], (s[2] as Vector3) * float(side[1]))
		# the front, with two round holes for the eyes
		for sg in [-1.0, 1.0]:
			var x0 := minf(0.0, sg * w)
			var x1 := maxf(0.0, sg * w)
			var m := Vector2(sg * EYE_X, EYE_Y)
			var angs := []
			for k in range(28):
				angs.append(TAU * k / 28.0)
			for corner in [Vector2(x0, BOX_LO), Vector2(x1, BOX_LO), Vector2(x0, BOX_HI), Vector2(x1, BOX_HI)]:
				angs.append(fposmod((corner - m).angle(), TAU))
			angs.sort()
			var rim := func(a: float) -> Vector2:
				var d := Vector2(cos(a), sin(a))
				var k := 1e9
				if absf(d.x) > 1e-6:
					k = minf(k, ((x1 if d.x > 0.0 else x0) - m.x) / d.x)
				if absf(d.y) > 1e-6:
					k = minf(k, ((BOX_HI if d.y > 0.0 else BOX_LO) - m.y) / d.y)
				return m + d * k
			var hole := func(a: float) -> Vector2:
				var d := Vector2(cos(a), sin(a))
				return m + d / sqrt(d.x * d.x / (EYE_R.x * EYE_R.x) + d.y * d.y / (EYE_R.y * EYE_R.y))
			for k in range(angs.size()):
				var a0: float = angs[k]
				var a1: float = angs[(k + 1) % angs.size()]
				if absf(a1 - a0) < 1e-5:
					continue
				var h0: Vector2 = hole.call(a0)
				var h1: Vector2 = hole.call(a1)
				var r0: Vector2 = rim.call(a0)
				var r1: Vector2 = rim.call(a1)
				for side in [[w, 1.0, c], [w - 0.018, -1.0, inner]]:
					var z: float = side[0]
					var out := Vector3(0, 0, side[1])
					GiftLooks.tri(st, Vector3(h0.x, h0.y, z), Vector3(r0.x, r0.y, z), Vector3(r1.x, r1.y, z), side[2], out)
					GiftLooks.tri(st, Vector3(h0.x, h0.y, z), Vector3(r1.x, r1.y, z), Vector3(h1.x, h1.y, z), side[2], out)
				# the cardboard's edge in the hole
				var inw := Vector3(m.x - (h0.x + h1.x) * 0.5, m.y - (h0.y + h1.y) * 0.5, 0)
				var e := Color(0.62, 0.55, 0.45)
				GiftLooks.tri(st, Vector3(h0.x, h0.y, w), Vector3(h1.x, h1.y, w), Vector3(h1.x, h1.y, w - 0.018), e, inw)
				GiftLooks.tri(st, Vector3(h0.x, h0.y, w), Vector3(h1.x, h1.y, w - 0.018), Vector3(h0.x, h0.y, w - 0.018), e, inw)
		_put("box", GiftLooks.node(st.commit(), mat))
		# the lid, on a hinge at the back
		var hinge := Node3D.new()
		hinge.position = Vector3(0, BOX_HI - 0.02, -w - 0.015)
		_put("hinge", hinge)
		var lid := GiftLooks.node(GiftLooks.box(Vector3(w * 2.0 + 0.045, 0.075, w * 2.0 + 0.045)), GiftLooks.smat(PAPER, {"paper": Color("#1971c2"), "mark": Color("#d0ebff"), "ribbon": ribbon, "style": 3, "scale": 8.5, "rib": 0.040}), Vector3(0, 0.0375, w + 0.015))
		hinge.add_child(lid)
		var bs := GiftLooks._st()
		GiftLooks.bow(bs, Vector3.ZERO, 0.66, ribbon)
		var bw := GiftLooks.node(bs.commit(), Level.lambert(Color.WHITE, true), Vector3(0, 0.080, w + 0.015))
		hinge.add_child(bw)
		parts["bow"] = bw
		# what's inside: a gaming controller on a spring
		var jack := Node3D.new()
		jack.position = Vector3(0, BOX_HI, 0)
		jack.visible = false
		_put("jack", jack)
		var pad := GiftLooks.gamepad(0.30)
		jack.add_child(pad)
		parts["pad"] = pad
		var spring := GiftLooks._st()
		for k in range(40):
			var a := k * 0.63
			var b := (k + 1) * 0.63
			var pa := Vector3(cos(a) * 0.045, k / 40.0, sin(a) * 0.045)
			var pb := Vector3(cos(b) * 0.045, (k + 1) / 40.0, sin(b) * 0.045)
			var d := pb - pa
			GiftLooks.add(spring, GiftLooks.can(0.006, d.length() * 1.1, 5), Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (pa + pb) * 0.5), Color("#ced4da"))
		var sp := GiftLooks.node(spring.commit(), Level.lambert(Color.WHITE, true))
		jack.add_child(sp)
		parts["spring"] = sp

	# =============================================================== moving

	## Smacked! True if its secret starts (not while it's still going).
	func smack(sfx: Sfx) -> bool:
		if t >= 0.0:
			return false
		t = 0.0
		smacks += 1
		var p := global_transform * HIT_AT
		sfx.boing(p, 1.0)
		sfx._play3d("gift_open", p, 0.7)
		return true

	## The lid flies open, the controller springs up with its lights blinking,
	## bounces about, drops back, and the lid shuts.
	func step(dt: float, now: float) -> void:
		if t >= 0.0:
			t += dt
			if t >= LASTS:
				t = -1.0
		var hinge := parts["hinge"] as Node3D
		var jack := parts["jack"] as Node3D
		var pad := parts["pad"] as Node3D
		var spring := parts["spring"] as Node3D
		if t < 0.0:
			hinge.rotation.x = 0.0
			jack.visible = false
			return
		var open := minf(1.0, t / 0.16)
		var shut := clampf((t - 3.35) / 0.28, 0.0, 1.0)
		var wob := exp(-t * 3.2) * sin(t * 17.0) * 0.16
		hinge.rotation.x = -(2.0 * (1.0 - pow(1.0 - open, 2.0)) + wob) * (1.0 - shut * shut) - (exp(-(t - 3.63) * 11.0) * absf(sin((t - 3.63) * 20.0)) * 0.10 if t > 3.63 else 0.0)
		jack.visible = t > 0.05 and t < 3.55
		var y := 0.0
		if t < 2.9:
			y = 0.40 * (1.0 - exp(-t * 9.0) * cos(t * 13.0))
		else:
			y = 0.40 * (1.0 - smoothstep(2.9, 3.4, t)) - 0.12 * smoothstep(2.9, 3.4, t)
		pad.position = Vector3(sin(t * 5.2) * 0.035 * exp(-t * 0.5), y, 0)
		pad.rotation = Vector3(-0.22 + sin(t * 6.1) * 0.10, sin(t * 2.6) * 0.45, sin(t * 7.3) * 0.12)
		spring.position = Vector3(0, -0.30, 0)
		spring.scale = Vector3(1, maxf(0.02, y + 0.27), 1)


# ==================================================================== gamepad

## A gaming controller (nobody's in particular): two handles, two sticks, a
## plus pad and four colored buttons that blink. w: from side to side.
static func gamepad(w: float) -> Node3D:
	var root := Node3D.new()
	var s := w / 0.30
	var st := _st()
	var shell := Color("#343a40")
	var dark := Color("#15171b")
	var x := func(p: Vector3, b := Basis.IDENTITY) -> Transform3D: return Transform3D(b.scaled(Vector3.ONE * s) if b != Basis.IDENTITY else Basis.from_scale(Vector3.ONE * s), p * s)
	add(st, ball(0.058, 14), x.call(Vector3(0, 0.0, 0), Basis.from_scale(Vector3(1.55, 0.85, 0.52))), shell)
	for sg in [-1.0, 1.0]:
		add(st, ball(0.064, 14), x.call(Vector3(0.088 * sg, 0.004, 0), Basis.from_scale(Vector3(0.95, 0.95, 0.55))), shell)
		add(st, ball(0.045, 12), x.call(Vector3(0.115 * sg, -0.062, 0.0), Basis(Vector3.BACK, sg * 0.42) * Basis.from_scale(Vector3(0.80, 1.55, 0.72))), shell)
		add(st, box(Vector3(0.060, 0.018, 0.030)), x.call(Vector3(0.085 * sg, 0.062, -0.006)), dark)
		add(st, can(0.021, 0.018, 14), x.call(Vector3(0.042 * sg, -0.022, 0.034), Basis(Vector3.RIGHT, PI * 0.5)), dark)
		add(st, ball(0.018, 10), x.call(Vector3(0.042 * sg, -0.022, 0.046), Basis.from_scale(Vector3(1, 1, 0.45))), Color("#495057"))
	for b in [Vector3(0.036, 0.012, 0.012), Vector3(0.012, 0.036, 0.012)]:
		add(st, box(b), x.call(Vector3(-0.090, 0.014, 0.037)), dark)
	root.add_child(node(st.commit(), Level.lambert(Color.WHITE, true)))
	var lamps := _st()
	var i := 0
	for q in [[Vector3(0.090, 0.032, 0.038), Color("#ffd43b")], [Vector3(0.108, 0.014, 0.037), Color("#ff4d4d")], [Vector3(0.090, -0.004, 0.038), Color("#51cf66")], [Vector3(0.072, 0.014, 0.038), Color("#4dabf7")]]:
		add(lamps, ball(0.010, 10), x.call(q[0], Basis.from_scale(Vector3(1, 1, 0.6))), q[1], float(i))
		i += 1
	# a strip of lights along the middle
	for k in range(5):
		add(lamps, ball(0.006, 8), x.call(Vector3(-0.024 + k * 0.012, 0.026, 0.030)), PARTY[k], float(i))
		i += 1
	root.add_child(node(lamps.commit(), smat(LAMPS, {"party": 1.0})))
	return root


# =================================================================== presents

## A wrapped present standing on the floor (size: wide, high, deep): "box" and
## "lid" (with its bow), and what's needed to shake and open it.
static func present(size: Vector3, paper: Color, ribbon: Color, style: int) -> Node3D:
	var root := Node3D.new()
	var mark := paper.lightened(0.55) if paper.get_luminance() < 0.72 else paper.darkened(0.25)
	var b := node(box(size), smat(PAPER, {"paper": paper, "mark": mark, "ribbon": ribbon, "style": style, "scale": 13.0, "rib": size.x * 0.085}), Vector3(0, size.y * 0.5, 0))
	b.name = "box"
	root.add_child(b)
	# (open, you look into it)
	var ins := node(box(Vector3(size.x - 0.03, 0.004, size.z - 0.03)), Level.unshaded(Color("#120c18")), Vector3(0, size.y + 0.001, 0))
	ins.name = "inside"
	ins.visible = false
	root.add_child(ins)
	var lid := Node3D.new()
	lid.name = "lid"
	lid.position = Vector3(0, size.y - 0.02, 0)
	root.add_child(lid)
	var lh := 0.06
	lid.add_child(node(box(Vector3(size.x + 0.03, lh, size.z + 0.03)), smat(PAPER, {"paper": paper.darkened(0.10), "mark": mark, "ribbon": ribbon, "style": style, "scale": 13.0, "rib": size.x * 0.085}), Vector3(0, lh * 0.5, 0)))
	var st := _st()
	bow(st, Vector3(0, lh + 0.004, 0), size.x * 0.85, ribbon)
	lid.add_child(node(st.commit(), Level.lambert(Color.WHITE, true)))
	return root
