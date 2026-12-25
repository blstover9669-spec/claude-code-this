class_name NewWardrobe
extends RefCounted
## (build 98) What the wardrobe looks like on the new map: a round dressing
## room inside a mushroom. A mirror with bulbs all round it, a table with
## whatever you're picking on it, a closet, drawers, a door, the mushroom's
## gills for a ceiling. (What it does is Wardrobe's, like before.)
## The room is built from the floor up; your eyes are EYES above it.

const EYES := 1.0
const R := 2.5
const TOP := 2.30
const GLASS := Vector2(1.24, 1.60)
const MIRROR_AT := Vector3(0, -0.12, -2.08)
const PANEL_AT := Vector3(0, -0.38, -0.5)
const SIGN_AT := Vector3(0, 1.0, -2.02)
## the hats on their stands are this much smaller than on you
const HAT_K := 0.112
const CREAM := Color("#fbe7c4")
const PAPER := Color("#fff1d0")
const BOARD := Color("#6e4327")

## Everything's lit by the room's own lamps, worked out per corner (there's no
## sun in here): each one's place from the floor's middle, and how far it
## shines; then its color. A color's alpha: how much light gets there.
const SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform vec3 tint : source_color = vec3(1.0);
uniform float pressed = 0.0;
varying vec3 lit;
const vec4 LAMP[7] = { vec4(0.0, 1.70, 0.55, 1.25), vec4(0.0, 1.35, -1.75, 1.25), vec4(-1.35, 1.72, -0.35, 1.0), vec4(1.35, 1.72, -0.35, 1.0),
	vec4(0.0, 1.72, 1.35, 1.0), vec4(-1.32, 1.1, -1.42, 0.45), vec4(1.62, 1.1, -1.20, 0.42) };
const vec3 SHINE[7] = { vec3(0.95, 0.86, 0.78), vec3(1.00, 0.87, 0.68), vec3(0.95, 0.76, 0.54), vec3(0.95, 0.76, 0.54),
	vec3(0.95, 0.76, 0.54), vec3(0.55, 0.42, 0.34), vec3(0.18, 0.62, 0.46) };
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - vec3(0.0, 299.0, 0.0);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 l = mix(vec3(0.20, 0.13, 0.13), vec3(0.30, 0.25, 0.27), n.y * 0.5 + 0.5);
	for (int i = 0; i < 7; i++) {
		vec3 d = LAMP[i].xyz - p;
		float r = length(d);
		float k = max(dot(n, d) / max(r, 0.01) * 0.72 + 0.28, 0.0);
		l += SHINE[i] * k / (1.0 + r * r / (LAMP[i].w * LAMP[i].w));
	}
	lit = l * COLOR.a;
}
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(1.75)) * tint * lit * (1.0 + pressed * 0.8) + tint * pressed * 0.12;
}
"""
## things that shine: their own color
const GLOW := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
void fragment() { ALBEDO = pow(COLOR.rgb, vec3(2.2)) * 1.25; }
"""
## the light round each of the mirror's bulbs
const HALO := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, blend_add, depth_draw_never;
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float k = max(1.0 - r, 0.0);
	ALBEDO = COLOR.rgb;
	ALPHA = k * k * 0.60;
}
"""
## a real look outside: the sky in the direction you look through the glass
const WINDOW := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform float night = 0.0;
varying vec3 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 d = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 day = mix(vec3(0.98, 0.72, 0.62), vec3(0.22, 0.45, 0.88), smoothstep(-0.12, 0.42, d.y));
	vec3 dark = mix(vec3(0.10, 0.09, 0.26), vec3(0.015, 0.02, 0.09), smoothstep(-0.12, 0.5, d.y));
	vec2 q = vec2(atan(d.x, -d.z) * 5.0 + TIME * 0.02, d.y * 11.0);
	float c = smoothstep(0.52, 0.72, noise(q) * 0.65 + noise(q * 2.3) * 0.35);
	vec2 s = vec2(atan(d.x, -d.z), d.y) * 42.0;
	float star = step(0.93, h(floor(s))) * smoothstep(0.22, 0.05, length(fract(s) - 0.5));
	ALBEDO = mix(mix(day, vec3(1.0, 0.95, 0.93), c * 0.85), dark + vec3(star) * (1.0 - c) + vec3(0.05, 0.05, 0.10) * c, night);
}
"""


static func mat(color := Color.WHITE) -> ShaderMaterial:
	return GiftLooks.smat(SHADER, {"tint": color})


# ================================================================== shapes

## A place in the round: th 0 is in front of you, more is to the right.
static func _p(th: float, r: float, y: float) -> Vector3:
	return Vector3(sin(th) * r, y, -cos(th) * r)


## Something standing by the wall, looking at you: x to its right, z to you.
static func _by(deg: float, r: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(deg)), _p(deg_to_rad(deg), r, 0.0))


static func _a(c: Color, k: float) -> Color:
	return Color(c.r, c.g, c.b, k)


## Smooth, from its points: f(i, j) gives [where, which way it faces, color].
static func grid(st: SurfaceTool, f: Callable, nu: int, nv: int) -> void:
	var rows := []
	for i in range(nu + 1):
		var row := []
		for j in range(nv + 1):
			row.append(f.call(i, j))
		rows.append(row)
	for i in range(nu):
		for j in range(nv):
			for t in [[rows[i][j], rows[i + 1][j], rows[i + 1][j + 1]], [rows[i][j], rows[i + 1][j + 1], rows[i][j + 1]]]:
				var n := ((t[2][0] as Vector3) - (t[0][0] as Vector3)).cross((t[1][0] as Vector3) - (t[0][0] as Vector3))
				if n.length_squared() < 1e-14:
					continue
				for k in ([0, 1, 2] if n.dot(t[0][1]) > 0.0 else [0, 2, 1]):
					st.set_color(t[k][2])
					st.set_uv(Vector2.ZERO)
					st.set_normal(t[k][1])
					st.add_vertex(t[k][0])


static func _put(st: SurfaceTool, tr: Transform3D, prim: PrimitiveMesh, c: Vector3, color: Color, b := Basis.IDENTITY) -> void:
	GiftLooks.add(st, prim, tr * Transform3D(b, c), color)


static func _plate(st: SurfaceTool, tr: Transform3D, w: float, h: float, d: float, c: Vector3, r: float, color: Color, b := Basis.IDENTITY) -> void:
	NewBoards.plate(st, w, h, d, tr * c, r, color, tr.basis * b)


## A round hat box with its lid and a ribbon; how high it is comes back.
static func _hat_box(st: SurfaceTool, tr: Transform3D, c: Vector3, r: float, h: float, color: Color, ribbon: Color) -> float:
	_put(st, tr, GiftLooks.can(r, h, 20), c + Vector3(0, h * 0.5, 0), color)
	_put(st, tr, GiftLooks.can(r * 1.06, h * 0.26, 20), c + Vector3(0, h, 0), color.lightened(0.18))
	_put(st, tr, GiftLooks.box(Vector3(r * 0.26, h * 1.0, r * 2.03)), c + Vector3(0, h * 0.5, 0), ribbon)
	_put(st, tr, GiftLooks.box(Vector3(r * 0.26, h * 0.27, r * 2.14)), c + Vector3(0, h + 0.002, 0), ribbon)
	for s in [-1.0, 1.0]:
		_put(st, tr, GiftLooks.ball(1.0, 9), c + Vector3(s * r * 0.24, h * 1.13 + r * 0.10, 0), ribbon.lightened(0.1),
			Basis(Vector3.BACK, s * 0.5) * Basis.from_scale(Vector3(r * 0.27, r * 0.13, r * 0.15)))
	return h * 1.13


## A spotted cap (a roof, a lamp): as wide, high and deep as size.
static func _cap(st: SurfaceTool, tr: Transform3D, c: Vector3, size: Vector3, color: Color, spots := 9) -> void:
	_put(st, tr, NewBoards.dome(1.0, 1.0, 24), c, color, Basis.from_scale(size))
	_put(st, tr, GiftLooks.can(0.985, 0.10, 24), c - Vector3(0, 0.035 * size.y, 0), _a(Color("#f0cfae"), 0.8), Basis.from_scale(size))
	for i in range(spots):
		var a := i * 2.4 + 0.5
		var k := 0.20 + 0.66 * float(i) / maxf(1.0, spots - 1.0)
		var n := Vector3(cos(a) * k, sqrt(1.0 - k * k), sin(a) * k)
		var out := Vector3(n.x / size.x, n.y / size.y, n.z / size.z).normalized()
		var s := (0.19 if i % 2 == 0 else 0.13) * minf(size.x, size.z * 1.4)
		_put(st, tr, GiftLooks.ball(1.0, 8), c + n * size, NewBoards.SPOT, Basis(Quaternion(Vector3.UP, out)) * Basis.from_scale(Vector3(s, s * 0.16, s)))


# ==================================================================== room

## It's made once (tools/map2/pack_wardrobe.gd) and kept in a file, so a Quest
## only has to load it. (No file: it's made right here.)
const FILE := "res://data/map2/wardrobe.res"


static func build(root: Node3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = load(FILE) if ResourceLoader.exists(FILE) else make()
	mi.position.y = -EYES
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in range(3):
		mi.set_surface_override_material(i, [mat(), GiftLooks.smat(GLOW), GiftLooks.smat(HALO)][i])
	root.add_child(mi)


## The room: what the lamps shine on, what shines, and the light round the bulbs.
static func make() -> ArrayMesh:
	var st := GiftLooks._st()
	var gl := GiftLooks._st()
	var ha := GiftLooks._st()
	_shell(st, gl)
	_closet(st, _by(-54.0, 2.0))
	_drawers(st, gl, _by(50.0, 2.05))
	_behind(st, gl)
	_table(st, gl)
	_frame(st, gl, ha)
	var out := ArrayMesh.new()
	for q: SurfaceTool in [st, gl, ha]:
		q.index()
		q.commit(out)
	return out


static func _shell(st: SurfaceTool, gl: SurfaceTool) -> void:
	var rnd := NewLounge._rnd
	# the floor: boards, darker towards the wall
	var n := 23
	for i in range(n):
		var z0 := -R + 2.0 * R * i / n
		var z1 := -R + 2.0 * R * (i + 1) / n
		var half := sqrt(maxf(0.0, R * R - minf(z0 * z0, z1 * z1) if z0 * z1 > 0.0 else R * R)) + 0.02
		var cut := lerpf(-0.9, 0.9, rnd.call(i, 1.0))
		var f := func(k: int, j: int) -> Array:
			var x := lerpf(-half, half, k / 14.0)
			var z := z0 if j == 0 else (z1 if j == 1 else z1)
			var c := Color("#a4613a").lerp(Color("#7c4425"), rnd.call(i, 1.0 if x < cut else 2.0))
			return [Vector3(x, 0.0, z), Vector3.UP, _a(c, 1.0 - 0.5 * smoothstep(1.5, 2.5, Vector2(x, z).length()))]
		grid(st, f, 14, 1)
		GiftLooks.add(st, GiftLooks.box(Vector3(half * 2.0, 0.004, 0.010)), GiftLooks.at(Vector3(0, 0.0, z1)), Color("#34200f"))
	# the wall: boards below, the mushroom's own stem above
	var seg := 60
	for i in range(seg):
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var c := Color("#8a5230").lerp(Color("#6d3f24"), rnd.call(i, 4.0))
		var mid := -_p((a0 + a1) * 0.5, 1.0, 0.0)
		for q in [[0.0, 0.25, 0.55, 0.85], [0.25, 0.56, 0.85, 1.0]]:
			grid(st, func(k: int, j: int) -> Array: return [_p(a0 if k == 0 else a1, R - 0.03, q[j]), mid, _a(c, q[2 + j])], 1, 1)
		GiftLooks.add(st, GiftLooks.box(Vector3(0.008, 0.56, 0.02)), Transform3D(Basis(Vector3.UP, -a0), _p(a0, R - 0.032, 0.28)), Color("#3a2213"))
	var ring := func(r0: float, y0: float, y1: float, thick: float, c: Color) -> void:
		var prof := [[r0, y0], [r0 - thick, y0 + 0.008], [r0 - thick, y1 - 0.008], [r0, y1]]
		for k in range(3):
			grid(st, func(i: int, j: int) -> Array:
				var q: Array = prof[k + j]
				var out: Vector3 = [Vector3.DOWN, Vector3.ZERO, Vector3.UP][k]
				var th := TAU * i / 60.0
				return [_p(th, q[0], q[1]), (out if k != 1 else -_p(th, 1.0, 0.0)), c], 60, 1)
	ring.call(R, 0.55, 0.62, 0.07, Color("#a96a3c"))
	ring.call(R, 0.0, 0.07, 0.05, Color("#5c3820"))
	ring.call(R, TOP - 0.10, TOP, 0.09, Color("#8a5230"))
	var ys := [0.60, 0.72, 1.0, 1.35, 1.7, 2.0, TOP]
	grid(st, func(i: int, j: int) -> Array:
		var th := TAU * i / 120.0
		var fold := cos(th * 30.0)
		var y: float = ys[j]
		var c := CREAM.lerp(Color("#e3b98a"), 0.34 - 0.34 * fold)
		return [_p(th, R + 0.012 * fold, y), (-_p(th, 1.0, 0.0) + _p(th + PI * 0.5, 1.0, 0.0) * 0.30 * sin(th * 30.0)).normalized(), _a(c, [0.62, 0.9, 1.0, 1.0, 0.95, 0.82, 0.55][j])], 120, 6)
	# the ceiling: gills, from the wall up to the middle
	var gills := 54
	for i in range(gills):
		for s in [-1.0, 1.0]:
			grid(st, func(k: int, j: int) -> Array:
				var t := k / 5.0
				var r := lerpf(R + 0.01, 0.26, t)
				var th: float = TAU * (i + (0.5 * s if j == 1 else 0.0)) / gills
				var low := TOP - 0.02 + 0.40 * sin(t * PI * 0.5)
				var y := low + (0.16 * sqrt(sin(PI * clampf(t * 0.86 + 0.07, 0.0, 1.0))) if j == 1 else 0.0)
				var side := _p(th + PI * 0.5 * s, 1.0, 0.0)
				return [_p(th, r, y), (Vector3.DOWN * 0.55 + side * 0.8).normalized(), Color(1.0, 0.86, 0.68, 1.0) if j == 0 else Color(0.82, 0.50, 0.36, 0.42)], 5, 1)
	GiftLooks.add(st, GiftLooks.can(0.34, 0.10, 24, 0.40), GiftLooks.at(Vector3(0, TOP + 0.36, 0)), Color("#8a5230"))
	GiftLooks.add(st, GiftLooks.ball(0.12, 14), GiftLooks.at(Vector3(0, TOP + 0.31, 0)), Color("#a96a3c"))
	# little lights along the wall
	for i in range(12):
		NewBoards.bulbs_into(st, gl, _p(TAU * (i + 0.5) / 12.0, R - 0.12, TOP - 0.08), _p(TAU * (i + 1.5) / 12.0, R - 0.12, TOP - 0.08), 0.10, 3, 0.024)
	# lamps
	for q in [[-1.35, -0.35, NewBoards.VIOLET], [1.35, -0.35, NewBoards.VIOLET], [0.0, 1.35, NewBoards.RED]]:
		var at := Vector3(q[0], 1.86, q[1])
		GiftLooks.add(st, GiftLooks.can(0.009, 0.75, 6), GiftLooks.at(at + Vector3(0, 0.50, 0)), Color("#3a2213"))
		_cap(st, Transform3D.IDENTITY, at, Vector3(0.25, 0.17, 0.25), q[2], 7)
		GiftLooks.add(gl, GiftLooks.ball(0.10, 16), GiftLooks.at(at - Vector3(0, 0.05, 0)), Color("#ffe3a6"))
	# the rug, and the mushroom you sit on
	for q in [[1.22, NewBoards.RED.darkened(0.10)], [1.08, CREAM], [1.00, NewBoards.RED.darkened(0.10)], [0.66, Color("#2b5a92")], [0.54, CREAM]]:
		var y: float = 0.006 + 0.004 * (1.22 - float(q[0])) * 6.0
		grid(st, func(i: int, j: int) -> Array:
			return [Vector3(cos(TAU * i / 40.0), 0, sin(TAU * i / 40.0)) * float(q[0]) * j / 3.0 + Vector3(0, y, 0.05), Vector3.UP, _a(q[1], [0.55, 0.75, 0.95, 1.0][j])], 40, 3)
	NewBoards.shroom(st, 0.0, 0.16, 0.40, 0.36, NewBoards.RED, 0.12, 11)


## The closet: a wardrobe with a mushroom's cap for a roof, its doors open.
static func _closet(st: SurfaceTool, tr: Transform3D) -> void:
	var wood := Color("#a5673b")
	var dark := Color("#6e4327")
	_put(st, tr, GiftLooks.box(Vector3(1.0, 1.58, 0.03)), Vector3(0, 0.82, -0.22), _a(dark, 0.62))
	for s in [-1.0, 1.0]:
		_put(st, tr, GiftLooks.box(Vector3(0.06, 1.60, 0.46)), Vector3(s * 0.50, 0.82, 0), wood)
		_put(st, tr, GiftLooks.can(0.05, 0.08, 10, 0.065), Vector3(s * 0.42, 0.02, 0.14), dark)
	_put(st, tr, GiftLooks.box(Vector3(1.06, 0.08, 0.46)), Vector3(0, 0.08, 0), wood)
	_put(st, tr, GiftLooks.box(Vector3(0.96, 0.03, 0.40)), Vector3(0, 0.60, -0.01), wood)
	_put(st, tr, GiftLooks.box(Vector3(1.10, 0.07, 0.50)), Vector3(0, 1.63, 0), wood.lightened(0.05))
	_put(st, tr, GiftLooks.can(0.013, 0.96, 8), Vector3(0, 1.50, 0), Color("#d9b45a"), Basis(Vector3.BACK, PI * 0.5))
	# coats in every color a fuzz can be
	var cols := [Color("#4dabf7"), Color("#ffa94d"), Color("#69db7c"), Color("#f783ac"), Color("#b197fc"), Color("#ffd43b"), Color("#ff6b5e")]
	for i in range(cols.size()):
		var x := lerpf(-0.39, 0.39, i / 6.0)
		var h: float = [0.62, 0.70, 0.56, 0.72, 0.60, 0.68, 0.58][i]
		var turn := Basis(Vector3.UP, 0.42 * sin(i * 2.2))
		NewLounge.soft(st, tr * Vector3(x, 1.43 - h * 0.5, 0.02), Vector3(0.115, h, 0.32), cols[i], tr.basis * turn, 0.55)
		_put(st, tr, GiftLooks.can(0.007, 0.10, 5), Vector3(x, 1.47, 0.02), Color("#d9b45a"))
		_put(st, tr, GiftLooks.box(Vector3(0.120, 0.05, 0.325)), Vector3(x, 1.43 - h * 0.80, 0.02), (cols[i] as Color).lightened(0.45), turn)
	_hat_box(st, tr, Vector3(-0.25, 0.12, 0.02), 0.18, 0.28, Color("#7bdff2"), Color("#fff7ec"))
	_hat_box(st, tr, Vector3(0.22, 0.12, 0.0), 0.20, 0.32, Color("#f783ac"), Color("#ffd43b"))
	for s in [-1.0, 1.0]:
		var dt := tr * Transform3D(Basis(Vector3.UP, s * deg_to_rad(128.0)), Vector3(s * 0.53, 0.0, 0.24))
		_put(st, dt, GiftLooks.box(Vector3(0.52, 1.50, 0.035)), Vector3(-s * 0.26, 0.86, 0), wood)
		for q in [[1.24, 0.60], [0.48, 0.60]]:
			_plate(st, dt, 0.40, q[1], 0.055, Vector3(-s * 0.26, q[0], 0), 0.06, wood.lightened(0.14))
		_put(st, dt, GiftLooks.ball(0.026, 10), Vector3(-s * 0.47, 0.88, -s * 0.0 + 0.03), Color("#ffd43b"))
		_put(st, dt, GiftLooks.ball(0.026, 10), Vector3(-s * 0.47, 0.88, -0.03), Color("#ffd43b"))
	_cap(st, tr, Vector3(0, 1.67, 0), Vector3(0.74, 0.38, 0.40), NewBoards.RED, 11)


## Drawers with hat boxes and glowing mushrooms on them, under a window.
static func _drawers(st: SurfaceTool, gl: SurfaceTool, tr: Transform3D) -> void:
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	_put(st, tr, GiftLooks.box(Vector3(1.0, 0.70, 0.40)), Vector3(0, 0.43, 0), Color("#8a5230"))
	_plate(st, tr, 1.10, 0.50, 0.05, Vector3(0, 0.80, 0.01), 0.07, Color("#b9794a"), flat)
	for s in [-1.0, 1.0]:
		_put(st, tr, GiftLooks.can(0.045, 0.09, 10, 0.06), Vector3(s * 0.42, 0.04, 0.12), Color("#5c3820"))
		for k in range(3):
			var c := Vector3(s * 0.245, 0.19 + 0.225 * k, 0.205)
			_plate(st, tr, 0.45, 0.195, 0.03, c, 0.04, Color("#cf935e"))
			_put(st, tr, GiftLooks.ball(0.026, 10), c + Vector3(0, 0, 0.032), NewBoards.RED)
	var top := 0.825
	var h := _hat_box(st, tr, Vector3(-0.30, top, 0), 0.185, 0.22, Color("#b197fc"), Color("#fff7ec"))
	_hat_box(st, tr, Vector3(-0.29, top + h - 0.02, 0.01), 0.14, 0.16, Color("#ffd43b"), Color("#ff6b5e"))
	# thread
	for q in [[-0.02, 0.10, Color("#ff6b5e")], [0.07, 0.15, Color("#4dabf7")], [0.05, 0.03, Color("#69db7c")]]:
		var c := Vector3(q[0], top, q[1])
		_put(st, tr, GiftLooks.can(0.030, 0.06, 12), c + Vector3(0, 0.04, 0), q[2])
		for y in [0.006, 0.074]:
			_put(st, tr, GiftLooks.can(0.037, 0.012, 12), c + Vector3(0, y, 0), Color("#e9c58f"))
	NewLounge._pot(st, gl, tr * Vector3(0.32, top, 0.0))
	NewLounge._pot(st, gl, tr * Vector3(0.20, top, -0.08))
	# the window
	var at := Vector3(0, 1.56, -0.36)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.30
	tm.outer_radius = 0.38
	tm.rings = 28
	tm.ring_segments = 8
	_put(st, tr, tm, at, Color("#a5673b"), Basis(Vector3.RIGHT, PI * 0.5))
	_put(st, tr, GiftLooks.box(Vector3(0.62, 0.028, 0.03)), at, Color("#a5673b"))
	_put(st, tr, GiftLooks.box(Vector3(0.028, 0.62, 0.03)), at, Color("#a5673b"))


## The window's glass (its own look), and where it is.
static func window(night: float) -> MeshInstance3D:
	var d := GiftLooks.can(0.32, 0.01, 28)
	var mi := GiftLooks.node(d, GiftLooks.smat(WINDOW, {"night": night}))
	mi.transform = Transform3D(Basis.IDENTITY, Vector3(0, -EYES, 0)) * _by(50.0, 2.05) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.56, -0.37))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Behind you (the mirror shows it): the door, scarves, a shelf, mushrooms.
static func _behind(st: SurfaceTool, gl: SurfaceTool) -> void:
	var tr := _by(180.0, 2.42)
	var arch := func(w: float, h: float) -> PackedVector2Array:
		var pts := PackedVector2Array([Vector2(-w * 0.5, 0.0), Vector2(w * 0.5, 0.0)])
		for i in range(17):
			pts.append(Vector2(cos(PI * i / 16.0) * w * 0.5, h - w * 0.5 + sin(PI * i / 16.0) * w * 0.5))
		return pts
	NewBoards.extrude(st, arch.call(1.16, 1.86), 0.12, tr * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), Color("#5c3820"))
	NewBoards.extrude(st, arch.call(0.96, 1.74), 0.06, tr * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.05)), Color("#b9794a"))
	for i in range(1, 5):
		_put(st, tr, GiftLooks.box(Vector3(0.012, 1.24, 0.01)), Vector3(-0.48 + 0.192 * i, 0.63, 0.082), Color("#6d3f24"))
	for y in [0.34, 1.06]:
		_plate(st, tr, 0.80, 0.075, 0.02, Vector3(-0.05, y, 0.09), 0.03, Color("#4a4658"))
	_put(st, tr, GiftLooks.ball(0.045, 12), Vector3(0.36, 0.72, 0.13), Color("#ffd43b"))
	_put(gl, tr, GiftLooks.can(0.13, 0.02, 20), Vector3(0, 1.38, 0.08), Color("#ffd98a"), Basis(Vector3.RIGHT, PI * 0.5))
	for b in [Basis.IDENTITY, Basis(Vector3.BACK, PI * 0.5)]:
		_put(st, tr, GiftLooks.box(Vector3(0.27, 0.02, 0.03)), Vector3(0, 1.38, 0.085), Color("#6d3f24"), b)
	# scarves on hooks
	tr = _by(-128.0, 2.44)
	_plate(st, tr, 1.05, 0.13, 0.05, Vector3(0, 1.52, 0), 0.05, Color("#a5673b"))
	for i in range(4):
		var c: Color = [Color("#ff6b5e"), Color("#ffd43b"), Color("#74c0fc"), Color("#8ce99a")][i]
		var x := -0.37 + 0.245 * i
		var h := 0.62 if i % 2 == 0 else 0.50
		_put(st, tr, GiftLooks.ball(0.032, 10), Vector3(x, 1.52, 0.07), Color("#ffe3a6"))
		NewLounge.soft(st, tr * Vector3(x, 1.50 - h * 0.5, 0.055), Vector3(0.15, h, 0.07), c, tr.basis, 0.5)
		for k in range(3):
			_put(st, tr, GiftLooks.box(Vector3(0.152, 0.03, 0.074)), Vector3(x, 1.50 - h * (0.62 + 0.11 * k), 0.055), c.lightened(0.5))
	# a shelf with more boxes
	tr = _by(128.0, 2.32)
	_plate(st, tr, 1.10, 0.28, 0.04, Vector3(0, 1.16, 0), 0.05, Color("#a5673b"), Basis(Vector3.RIGHT, -PI * 0.5))
	for s in [-1.0, 1.0]:
		_put(st, tr, GiftLooks.box(Vector3(0.04, 0.05, 0.26)), Vector3(s * 0.38, 1.06, -0.01), Color("#6d3f24"), Basis(Vector3.RIGHT, -0.6))
	_hat_box(st, tr, Vector3(-0.36, 1.18, 0), 0.13, 0.20, Color("#ff8787"), Color("#fff7ec"))
	_hat_box(st, tr, Vector3(-0.04, 1.18, 0), 0.15, 0.15, Color("#8ce99a"), Color("#ffd43b"))
	_hat_box(st, tr, Vector3(0.33, 1.18, 0), 0.12, 0.24, Color("#74c0fc"), Color("#ff8787"))
	# mushrooms along the wall
	for q in [[-92.0, 2.18, 0.86, 0.30, NewBoards.VIOLET], [-84.0, 2.02, 0.42, 0.17, Color("#ffb347")], [92.0, 2.18, 0.78, 0.29, NewBoards.RED], [83.0, 2.05, 0.38, 0.16, Color("#7bdff2")],
			[-155.0, 2.22, 0.40, 0.17, NewBoards.RED], [155.0, 2.22, 0.52, 0.20, NewBoards.VIOLET]]:
		var p := _p(deg_to_rad(q[0]), q[1], 0.0)
		NewBoards.shroom(st, p.x, p.z, q[2], q[3], q[4], float(q[3]) * 0.27, 7)
	for q in [[-101.0, 2.22, 0.17], [-79.0, 2.24, 0.12], [101.0, 2.24, 0.15], [77.0, 2.2, 0.11], [-148.0, 2.3, 0.13], [149.0, 2.3, 0.12], [-17.5, 2.3, 0.15], [18.5, 2.3, 0.12]]:
		var p := _p(deg_to_rad(q[0]), q[1], q[2])
		GiftLooks.add(st, GiftLooks.can(0.012, q[2], 6), GiftLooks.at(Vector3(p.x, p.y * 0.5, p.z)), NewBoards.STEM)
		GiftLooks.add(gl, NewBoards.dome(0.055, 0.06, 10), GiftLooks.at(p), Color("#7df9ff"))


## The table in front of you, with drawers on both sides.
static func _table(st: SurfaceTool, gl: SurfaceTool) -> void:
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	NewBoards.plate(st, 1.44, 0.62, 0.05, Vector3(0, 0.395, -0.70), 0.18, Color("#b9794a"), flat)
	NewBoards.plate(st, 1.36, 0.54, 0.03, Vector3(0, 0.36, -0.70), 0.15, Color("#8a5230"), flat)
	for s in [-1.0, 1.0]:
		GiftLooks.add(st, GiftLooks.box(Vector3(0.36, 0.34, 0.42)), GiftLooks.at(Vector3(s * 0.46, 0.18, -0.70)), Color("#8a5230"))
		for z in [-1.0, 1.0]:
			for y in [0.105, 0.265]:
				NewBoards.plate(st, 0.31, 0.135, 0.02, Vector3(s * 0.46, y, -0.70 + z * 0.213), 0.03, Color("#cf935e"))
				GiftLooks.add(st, GiftLooks.ball(0.02, 9), GiftLooks.at(Vector3(s * 0.46, y, -0.70 + z * 0.232)), NewBoards.RED)
	NewLounge._pot(st, gl, Vector3(0.60, 0.42, -0.84))
	# brushes in a jar
	GiftLooks.add(st, GiftLooks.can(0.045, 0.11, 14, 0.052), GiftLooks.at(Vector3(-0.60, 0.475, -0.84)), Color("#74c0fc"))
	for i in range(4):
		var b := Basis.from_euler(Vector3(0.18 * cos(i * 1.7), 0, 0.2 * sin(i * 1.7)))
		var c := Vector3(-0.60, 0.50, -0.84)
		GiftLooks.add(st, GiftLooks.can(0.006, 0.17, 6), Transform3D(b, c + b.y * 0.06), Color("#e9c58f"))
		GiftLooks.add(st, GiftLooks.ball(1.0, 8), Transform3D(b * Basis.from_scale(Vector3(0.013, 0.026, 0.013)), c + b.y * 0.16), [Color("#ff6b5e"), Color("#ffd43b"), Color("#b197fc"), Color("#69db7c")][i])


## Round the mirror: wood in the shape of the arch, with bulbs on it, and the
## sign over it.
static func _frame(st: SurfaceTool, gl: SurfaceTool, ha: SurfaceTool) -> void:
	var half := GLASS * 0.5
	var at := MIRROR_AT + Vector3(0, EYES, 0)
	var arch := minf(half.x, half.y * 0.6)
	# the middle of the wood all the way round: [where, which way is out]
	var way := []
	for i in range(9):
		way.append([Vector2(half.x, lerpf(-half.y, half.y - arch, i / 9.0)), Vector2.RIGHT])
	for i in range(25):
		var a := PI * i / 24.0
		way.append([Vector2(cos(a) * half.x, half.y - arch + sin(a) * arch), Vector2(cos(a) * arch, sin(a) * half.x).normalized()])
	for i in range(1, 10):
		way.append([Vector2(-half.x, lerpf(half.y - arch, -half.y, i / 9.0)), Vector2.LEFT])
	var prof := [[-0.02, 0.0], [-0.02, 0.035], [0.01, 0.055], [0.11, 0.055], [0.14, 0.03], [0.14, -0.06]]
	for k in range(prof.size() - 1):
		var d := Vector2(float(prof[k + 1][0]) - float(prof[k][0]), float(prof[k + 1][1]) - float(prof[k][1])).normalized()
		grid(st, func(i: int, j: int) -> Array:
			var w: Array = way[i]
			var o: Vector2 = w[1]
			var q: Vector2 = (w[0] as Vector2) + o * float(prof[k + j][0])
			return [at + Vector3(q.x, q.y, prof[k + j][1]), Vector3(-o.x * d.y, -o.y * d.y, d.x), Color("#c07f4d") if k == 2 else Color("#a5673b")], way.size() - 1, 1)
	NewBoards.plate(st, GLASS.x + 0.36, 0.14, 0.12, at + Vector3(0, -half.y - 0.01, -0.01), 0.04, Color("#8a5230"))
	var along := 0.0
	var next := 0.06
	for i in range(way.size() - 1):
		var a: Vector2 = (way[i][0] as Vector2) + (way[i][1] as Vector2) * 0.06
		var b: Vector2 = (way[i + 1][0] as Vector2) + (way[i + 1][1] as Vector2) * 0.06
		var len := a.distance_to(b)
		while next <= along + len:
			var q := a.lerp(b, (next - along) / len)
			var p := at + Vector3(q.x, q.y, 0.085)
			GiftLooks.add(st, GiftLooks.can(0.028, 0.02, 7), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), p - Vector3(0, 0, 0.025)), Color("#d9b45a"))
			GiftLooks.add(gl, GiftLooks.ball(0.034, 9), GiftLooks.at(p), Color("#fff0c4"))
			for t in [[-1, -1], [1, 1], [1, -1], [-1, -1], [-1, 1], [1, 1]]:
				ha.set_color(Color(1.0, 0.72, 0.36))
				ha.set_uv(Vector2(t[0] * 0.5 + 0.5, t[1] * 0.5 + 0.5))
				ha.set_normal(Vector3.BACK)
				ha.add_vertex(p + Vector3(float(t[0]) * 0.15, float(t[1]) * 0.15, 0.02))
			next += 0.178
		along += len
	# the sign
	var s := SIGN_AT + Vector3(0, EYES, -0.05)
	NewBoards.plate(st, 1.74, 0.37, 0.05, s, 0.13, Color("#5c3820"))
	NewBoards.plate(st, 1.64, 0.28, 0.05, s + Vector3(0, 0, 0.012), 0.10, Color("#7a4a2b"))
	for sd in [-1.0, 1.0]:
		_cap(st, Transform3D.IDENTITY, s + Vector3(sd * 0.83, 0.10, 0.02), Vector3(0.12, 0.10, 0.09), NewBoards.RED if sd < 0.0 else NewBoards.VIOLET, 5)


# ============================================================ on the table

## A button: round corners, a light top and darker sides (white: its material
## colors it).
static var _keys := {}


static func key_mesh(w: float, h: float, d: float) -> ArrayMesh:
	var size := Vector3(w, h, d)
	if not _keys.has(size):
		_keys[size] = _key_mesh(w, h, d)
	return _keys[size]


static func _key_mesh(w: float, h: float, d: float) -> ArrayMesh:
	var st := GiftLooks._st()
	var r := minf(w, h) * 0.24
	NewBoards.plate(st, w, h, d * 0.9, Vector3(0, 0, -d * 0.05), r, Color(0.80, 0.80, 0.80))
	NewBoards.plate(st, w - 0.010, h - 0.010, d * 0.5, Vector3(0, 0, d * 0.25), maxf(r - 0.005, 0.002), Color.WHITE)
	return st.commit()


## What the buttons of a view are on, standing on the table.
static func board(root: Node3D, w: float, h: float, y := 0.0, x := 0.0) -> void:
	var st := GiftLooks._st()
	NewBoards.plate(st, w, h, 0.03, Vector3(x, y, -0.022), 0.05, Color("#a5673b"))
	NewBoards.plate(st, w - 0.03, h - 0.03, 0.01, Vector3(x, y, -0.006), 0.038, BOARD)
	_feet(st, x, w * 0.36, y - h * 0.5)
	NewBoards._put(root, st, mat())


## Two feet, from a board's lower edge straight down to the table.
static func _feet(st: SurfaceTool, x: float, wide: float, low: float) -> void:
	var up := Basis(Vector3.RIGHT, 0.55)
	# (the table's top, from the board's edge)
	var h := PANEL_AT.y + low * cos(0.55) + 0.58
	for s in [-1.0, 1.0]:
		if h > 0.005:
			GiftLooks.add(st, GiftLooks.box(Vector3(0.07, h, 0.05)), Transform3D(up, Vector3(x + s * wide, low + 0.012, -0.030) - up.y * h * 0.5), Color("#a5673b"))


static func show_only_you(n: Node) -> void:
	# (these aren't in the mirror: they'd stand in front of you in it)
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = Mirror.EYES_ONLY
	for c in n.get_children():
		show_only_you(c)


## The little picture on each of the menu's buttons.
static func icon(id: String) -> MeshInstance3D:
	var st := GiftLooks._st()
	var tr := Transform3D.IDENTITY
	match id:
		"NAME":
			# a name tag on a string
			_plate(st, tr, 0.080, 0.046, 0.010, Vector3(0, -0.006, 0), 0.010, PAPER)
			for y in [0.002, -0.013]:
				_put(st, tr, GiftLooks.box(Vector3(0.052, 0.005, 0.004)), Vector3(0, y, 0.006), Color("#4a3b6b"))
			for s in [-1.0, 1.0]:
				_put(st, tr, GiftLooks.can(0.002, 0.036, 5), Vector3(s * 0.013, 0.029, 0), Color("#ff6b5e"), Basis(Vector3.BACK, s * 0.75))
		"COLOR":
			# paint, and a brush
			for q in [[-0.024, -0.010, 0.020, Color("#4dabf7")], [0.004, -0.018, 0.015, Color("#ffd43b")], [-0.008, 0.012, 0.015, Color("#69db7c")]]:
				_put(st, tr, GiftLooks.ball(1.0, 10), Vector3(q[0], q[1], 0), q[3], Basis.from_scale(Vector3(q[2], q[2], 0.009)))
			var b := Basis(Vector3.BACK, -0.7)
			_put(st, tr, GiftLooks.can(0.005, 0.055, 7), Vector3(0.034, 0.014, 0.008), Color("#e9c58f"), b)
			_put(st, tr, GiftLooks.ball(1.0, 8), Vector3(0.010, -0.014, 0.008), Color("#ff5d8f"), b * Basis.from_scale(Vector3(0.009, 0.016, 0.009)))
		"COSMETICS":
			_cap(st, Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, -0.018, 0)), Vector3.ZERO, Vector3(0.042, 0.042, 0.034), NewBoards.RED, 7)
		"EXIT":
			# a door with an arrow
			_plate(st, tr, 0.044, 0.064, 0.008, Vector3(-0.012, 0, 0), 0.012, Color("#7a4a2b"))
			_put(st, tr, GiftLooks.ball(0.004, 7), Vector3(0.002, -0.003, 0.006), Color("#ffd43b"))
			_put(st, tr, GiftLooks.box(Vector3(0.026, 0.009, 0.006)), Vector3(0.024, 0, 0.007), PAPER)
			NewBoards.extrude(st, PackedVector2Array([Vector2(0.034, -0.014), Vector2(0.052, 0.0), Vector2(0.034, 0.014)]), 0.006, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.007)), PAPER)
	return GiftLooks.node(st.commit(), mat())


## A blob of paint (white: its material colors it).
static func blob(r: float, num: int) -> ArrayMesh:
	var st := GiftLooks._st()
	var edge := func(a: float) -> float: return r * (1.0 + 0.10 * sin(a * 3.0 + num) + 0.06 * sin(a * 5.0 + num * 2.0))
	grid(st, func(i: int, j: int) -> Array:
		var a := TAU * i / 28.0
		var t := j / 6.0
		var q := sin(t * PI * 0.5) * float(edge.call(a))
		return [Vector3(cos(a) * q, sin(a) * q, cos(t * PI * 0.5) * r * 0.55), Vector3(cos(a) * sin(t * 1.5), sin(a) * sin(t * 1.5), cos(t * 1.5) + 0.12).normalized(), Color.WHITE.darkened(0.18 * t)], 28, 6)
	return st.commit()


## The painter's board those are on.
static func palette(root: Node3D) -> void:
	var st := GiftLooks._st()
	var pts := PackedVector2Array()
	for i in range(48):
		var a := TAU * i / 48.0
		var dent := 1.0 - 0.20 * exp(-pow((a - 4.95) / 0.30, 2.0))
		pts.append(Vector2(cos(a) * 0.345, 0.022 + sin(a) * 0.165) * Vector2(1, 1) * dent * (1.0 + 0.03 * sin(a * 2.0 + 0.6)))
	NewBoards.extrude(st, pts, 0.022, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.011)), Color("#e0a86c"))
	_feet(st, 0.0, 0.17, -0.125)
	# (the hole for your thumb)
	GiftLooks.add(st, GiftLooks.can(1.0, 0.002, 20), Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(0.026, 1, 0.017)), Vector3(0.285, 0.02, 0.0012)), Color("#3a2213"))
	NewBoards._put(root, st, mat())


## What a hat is on: a round foot, a post and a ball the size of your head
## (all from the ball's middle).
static var _stand: ArrayMesh = null


static func stand() -> MeshInstance3D:
	if _stand != null:
		return GiftLooks.node(_stand, mat())
	var st := GiftLooks._st()
	var r := 0.365 * HAT_K
	GiftLooks.add(st, GiftLooks.can(0.034, 0.010, 18, 0.030), GiftLooks.at(Vector3(0, -r - 0.030, 0)), Color("#8a5230"))
	GiftLooks.add(st, GiftLooks.can(0.009, 0.036, 8), GiftLooks.at(Vector3(0, -r - 0.014, 0)), Color("#c98a55"))
	GiftLooks.add(st, GiftLooks.ball(r, 18), GiftLooks.at(Vector3.ZERO), Color("#f3cf9a"))
	_stand = st.commit()
	return GiftLooks.node(_stand, mat())


## One of the shelves the hats are on (y: how high on the board).
static func shelf(root: Node3D, y: float) -> void:
	var st := GiftLooks._st()
	NewBoards.plate(st, 0.94, 0.084, 0.016, Vector3(0, y, 0.026), 0.02, Color("#c98a55"), Basis(Vector3.RIGHT, 0.55 - PI * 0.5))
	NewBoards._put(root, st, mat())


## The rules' scroll.
static func scroll(root: Node3D, c: Vector3, w: float, h: float) -> void:
	var st := GiftLooks._st()
	NewBoards.plate(st, w, h, 0.008, c, 0.01, PAPER)
	for s in [-1.0, 1.0]:
		var p := c + Vector3(0, s * h * 0.5, 0.0)
		GiftLooks.add(st, GiftLooks.can(0.022, w + 0.03, 14), Transform3D(Basis(Vector3.BACK, PI * 0.5), p), Color("#e8c891"))
		for e in [-1.0, 1.0]:
			GiftLooks.add(st, GiftLooks.ball(0.03, 12), GiftLooks.at(p + Vector3(e * (w * 0.5 + 0.03), 0, 0)), NewBoards.RED)
	NewBoards._put(root, st, mat())
