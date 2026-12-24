class_name Pool
extends RefCounted
## (build 93) The water you can swim in, on a Quest too: the pool under the new
## map's waterfall, and (till it's gone) the old map's pond. The hole is a real
## one: a ball rolled along x, taken out of what's solid (Phys: the bowl) and
## cut out of the ground you see (tools/map2/dig.mjs). In here: where the water
## is, how it holds you up, what pulling at it with your hands does, its bed,
## its top (from above and from below), what it's like with your eyes under it,
## and the splashes. (REAL SCRAMBLE has its own look for it: RealWater.)
## (build 94) The new map's stream too: a trench from the pool to the island's
## edge (level2.json: places.stream, data/map2/stream.bin), and its current
## carries you along it. At its end it gets shallow and you stop: it doesn't
## throw you off the island.

## [middle x, middle z, half the way the ball's rolled, how big the ball is,
## how high its middle is over the ground] (the same numbers: dig_old_pond.mjs
## and layout.mjs)
const PLACES := {
	"old": [-14.6, 0.4, 0.65, 2.152, 0.1],
	"new": [-10.9, -8.3, 0.9, 3.2, 0.35],
}
## the water's top, over the ground
const TOP := 0.05
## corners round the hole (dig.mjs: EDGE)
const EDGE := 56

const G := 9.8
## so much of you hangs in the water under your eyes, and how far in you are
## when you just float (your eyes are 15 cm over it then)
const BODY := 0.55
const FLOATS := 0.72
## under water you go up again by yourself, slowly (a bit more just under the top)
const UNDER_UP := 1.16
const DIVE_UP := 1.045
const RISE := 0.3
const DRAG := 0.95
const DRAG2 := 0.5
## what a hand's pull does
const PULL := 0.95
const HANDS_SLOW := 0.25
const RINGS := 8
## the current's got a hold of you (on top of the water's drag)
const STREAM_DRAG := 1.1
## water this deep (or less) doesn't hold you up, this deep it does
const SHALLOW := 0.12
const DEEP := 0.45
const STREAM_FILE := "res://data/map2/stream.bin"
const MAP_FILE := "res://data/map2/water_map.res"

static var on := false
static var mid := Vector2.ZERO
static var roll := 0.0
static var ball := 1.0
static var lift := 0.0
static var top := TOP
## how far the water goes from the line the ball's middle is rolled along
static var rim := 0.0
## the stream: spots along its middle (every half a meter), how wide it is (from
## its middle), how fast it runs, and its trench (see Phys: canal)
static var stream := false
static var line := PackedVector2Array()
static var half := 0.0
static var speed := 0.0
static var trench := PackedVector3Array()
static var trench_at: Array = []
static var pic_at := Vector4.ZERO


## The water's here now (none: the map has no pool). st: the map's stream, if it
## has one.
static func put(p: Array, water := TOP, st := {}) -> void:
	on = not p.is_empty()
	stream = on and not st.is_empty()
	if not on:
		return
	if stream:
		line = PackedVector2Array()
		var l: Array = st["line"]
		var last := int(st["last"])
		for i in range(0, last + 1, 2):
			line.append(Vector2(l[i][0], l[i][1]))
		if last % 2 == 1:
			line.append(Vector2(l[last][0], l[last][1]))
		half = st["half"]
		speed = st["speed"]
		trench_at = st["grid"]
		pic_at = Vector4(st["pic"][0], st["pic"][1], st["pic"][2], st["pic"][3])
		if trench.is_empty():
			var f := FileAccess.get_file_as_bytes(STREAM_FILE).to_float32_array()
			trench.resize(f.size() / 3)
			for i in range(trench.size()):
				trench[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	mid = Vector2(p[0], p[1])
	roll = p[2]
	ball = p[3]
	lift = p[4]
	top = water
	rim = sqrt(maxf(ball * ball - (lift - top) * (lift - top), 0.0))


## Takes the hole out of the main island (its top is the map's first solid
## piece, its underside the second), or fills it in again.
static func dig(phys: Phys) -> void:
	phys.bowl = PackedFloat64Array([mid.x - roll, mid.x + roll, lift, mid.y, ball])
	phys.bowl_i = 0 if on else -1
	phys.bowl_j = 1 if on else -1
	phys.canal_w = 0
	if stream:
		phys.canal = trench
		phys.canal_x = trench_at[0]
		phys.canal_z = trench_at[1]
		phys.canal_c = trench_at[2]
		phys.canal_x2 = phys.canal_x + (int(trench_at[3]) - 2) * phys.canal_c
		phys.canal_z2 = phys.canal_z + (int(trench_at[4]) - 2) * phys.canal_c
		phys.canal_w = int(trench_at[3])


## The stream's trench at a spot: how far it is from its middle line, and the
## round shape there (see Phys: canal). (Far away: nowhere near it.)
static func canal(x: float, z: float) -> Vector3:
	if not stream:
		return Vector3(1e6, 1.0, 0.0)
	var c: float = trench_at[2]
	var w := int(trench_at[3])
	var fx: float = (x - float(trench_at[0])) / c
	var fz: float = (z - float(trench_at[1])) / c
	if fx < 0.0 or fz < 0.0 or fx >= w - 2 or fz >= int(trench_at[4]) - 2:
		return Vector3(1e6, 1.0, 0.0)
	var i := int(fx)
	var k := int(fz)
	var o := k * w + i
	fx -= i
	return trench[o].lerp(trench[o + 1], fx).lerp(trench[o + w].lerp(trench[o + w + 1], fx), fz - k)


static func _off(x: float, z: float) -> float:
	var dx := maxf(absf(x - mid.x) - roll, 0.0)
	var dz := z - mid.y
	return sqrt(dx * dx + dz * dz)


## Is there water at this spot of the map (`by`: this much further out)?
static func over(x: float, z: float, by := 0.0) -> bool:
	return on and ((absf(x - mid.x) < roll + rim + by and _off(x, z) < rim + by) or (stream and canal(x, z).x < half + by))


## How high its bed is there (9: not in the hole).
static func bed(x: float, z: float) -> float:
	var q := _off(x, z)
	var y := lift - sqrt(ball * ball - q * q) if on and q < ball else 9.0
	if stream:
		var c := canal(x, z)
		if c.x < c.y:
			y = minf(y, c.z - sqrt(c.y * c.y - c.x * c.x))
	return y


## Is that point in the water?
static func has(p: Vector3) -> bool:
	if not on or p.y > top or p.y < lift - ball:
		return false
	var q := _off(p.x, p.z)
	if q * q + (p.y - lift) * (p.y - lift) < ball * ball:
		return true
	if not stream:
		return false
	var c := canal(p.x, p.z)
	return c.x * c.x + (p.y - c.z) * (p.y - c.z) < c.y * c.y


## How far you're in it, by where your eyes are: 0 (not at all) to 1 (under).
## (Where it's only a bit deep it doesn't hold you up.)
static func wet(eyes: Vector3) -> float:
	if not on or eyes.y >= top + BODY or eyes.y < lift - ball or not over(eyes.x, eyes.z):
		return 0.0
	return minf((top + BODY - eyes.y) / BODY, 1.0) * smoothstep(SHALLOW, DEEP, top - bed(eyes.x, eyes.z))


## How the water moves there: along the stream, faster in the middle of it, and
## a bit towards its middle; in the pool, only near where it runs out.
static func flow(p: Vector3) -> Vector3:
	if not stream:
		return Vector3.ZERO
	var q := Vector2(p.x, p.z)
	var far := canal(p.x, p.z).x
	if far > 1.6:
		return Vector3.ZERO
	var best := INF
	var at := Vector2.ZERO
	var dir := Vector2.ZERO
	var start := false
	for i in range(line.size() - 1):
		var a := line[i]
		var e := line[i + 1] - a
		var t := clampf((q - a).dot(e) / e.length_squared(), 0.0, 1.0)
		var d := q.distance_squared_to(a + e * t)
		if d < best:
			best = d
			at = a + e * t
			dir = e
			start = i == 0 and t == 0.0
	dir = dir.normalized()
	var d1 := sqrt(best)
	var k := 1.0 - smoothstep(half * 0.9, half * 1.6, d1)
	if start:
		# (it draws you in)
		k = 1.0 - smoothstep(0.1, 1.5, d1)
		dir = dir.lerp((at - q).normalized(), minf(d1, 1.0) * 0.8).normalized()
	var w := dir * speed * k * (1.0 - 0.4 * minf(d1 / half, 1.0) ** 2) + (at - q) * (0.0 if start else 0.8 * k)
	return Vector3(w.x, 0.0, w.y)


## What the water does to how you move: it holds you up and slows you down.
static func carry(vel: Vector3, eyes: Vector3, k: float, dt: float) -> Vector3:
	var deep := top - eyes.y
	var up := k / FLOATS if k < FLOATS else lerpf(1.0, UNDER_UP, (k - FLOATS) / (1.0 - FLOATS))
	vel.y += G * lerpf(up, DIVE_UP, smoothstep(0.0, 0.6, deep)) * dt
	# (it slows you down against how it moves itself: the stream takes you along)
	var run := flow(eyes)
	vel -= run
	vel *= exp(-(DRAG + DRAG2 * vel.length() + (STREAM_DRAG if run != Vector3.ZERO else 0.0)) * k * dt)
	vel += run
	# (at the top you don't go up and down like a cork)
	if vel.y > 0.0:
		vel.y *= exp(-2.6 * k * (1.0 - smoothstep(0.0, 0.4, deep)) * dt)
	return vel


## A hand pulls at the water (hv: how it moves, next to you): you go the other
## way. Bringing your arms forward again hardly holds you back.
static func pull(hv: Vector3, look: Vector3, dt: float) -> Vector3:
	var s := hv.length()
	if s < HANDS_SLOW:
		return Vector3.ZERO
	var c := -hv.dot(look) / s
	return hv * (-minf(s, 3.5) * PULL * (1.0 if c >= 0.0 else lerpf(1.0, 0.28, -c)) * dt)


# ==================================================================== the look

const WATER_SHADER := """
shader_type spatial;
//MAPPED
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// how light it is (1 day), Christmas (ice round the edge), the ERROR world
uniform float light = 1.0;
uniform float ice = 0.0;
uniform float dead = 0.0;
uniform vec3 low_sky = vec3(0.93, 0.80, 0.74);
#ifdef MAPPED
// (the new map) a little picture of the water: how deep, how far along the
// stream and across it, how far from the shore; where it is; how fast it runs
uniform sampler2D map : filter_linear, repeat_disable;
uniform vec4 map_at = vec4(0.0, 0.0, 1.0, 1.0);
uniform float speed = 1.7;
#else
// middle x and z, half the roll, the ball; how high its middle is
uniform vec4 hole = vec4(0.0, 0.0, 1.0, 3.0);
uniform float hole_y = 0.3;
#endif
// rings on it: x, z, how old, how strong (and if there are any)
uniform vec4 rings[8];
uniform int ringing = 0;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
// little waves: which way they lean, and where they glint
vec3 waves(vec2 p, float t) {
	vec2 a = p * 3.3 + vec2(t * 0.9, -t * 0.7);
	vec2 b = p * mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * 6.1 - vec2(t * 1.5, t * 1.1);
	vec2 a1 = a + vec2(sin(a.y) * 1.3, sin(a.x * 1.1) * 1.2);
	vec2 b1 = b + vec2(sin(b.y), sin(b.x));
	return vec3(vec2(cos(a1.x), cos(a1.y)) * 0.055 + vec2(cos(b1.x), cos(b1.y)) * 0.045, sin(a1.x) * 0.5 + sin(b1.x) * 0.3 + sin(b1.y) * 0.2);
}
void fragment() {
	float t = TIME * (1.0 - dead);
#ifdef MAPPED
	vec4 m = texture(map, (wp.xz - map_at.xy) / map_at.zw);
	float deep = max(m.r - 0.05, 0.0);
	float shore_d = m.a;
	// in the stream everything on it moves along with it
	float run = smoothstep(0.0, 1.6, m.g) * (1.0 - smoothstep(1.0, 1.9, abs(m.b)));
	float along = m.g - t * speed;
	vec3 w = vec3(0.0);
	if (run < 0.99) {
		w = waves(wp.xz, t);
	}
	float foam = 0.0;
	float film = 0.0;
	if (run > 0.01) {
		w = mix(w, waves(vec2(m.b * 1.35, along * 0.75), t * 0.3) * vec3(1.5, 1.5, 1.0), run);
		float f = sin(m.b * 7.5 + 1.8 * sin(along * 0.9 + m.b * 1.4)) * 0.55 + sin(along * 1.7 + 2.0 * sin(m.b * 3.1 + 1.0)) * 0.45;
		// (more of it where it's shallow: over the edge it's all white)
		film = run * (1.0 - smoothstep(0.02, 0.40, deep));
		foam = run * smoothstep(0.50, 0.95, f + 0.45 * film) * (1.0 - 0.35 * film);
	}
#else
	float q = length(vec2(max(abs(wp.x - hole.x) - hole.z, 0.0), wp.z - hole.y));
	float deep = max(wp.y - hole_y + sqrt(max(hole.w * hole.w - q * q, 0.0)), 0.0) * step(q, hole.w);
	float shore_d = hole.w - q + 0.12;
	vec3 w = waves(wp.xz, t);
	float foam = 0.0;
	float film = 0.0;
#endif
	vec2 s = w.xy;
	float glint = w.z;
	for (int i = 0; i < ringing; i++) {
		if (rings[i].w > 0.0) {
			vec2 r = wp.xz - rings[i].xy;
			float l = length(r);
			float x = l - rings[i].z * 1.1;
			float k = exp(-x * x * 30.0) * exp(-rings[i].z * 1.7) * rings[i].w;
			s += r / max(l, 0.02) * cos(x * 26.0) * k * 0.5;
			glint += k * 1.1 * cos(x * 26.0);
		}
	}
	vec3 n = normalize(vec3(-s.x, 1.0, -s.y));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	// (which side you're on: by where your eyes are, not by which way it's drawn)
	if (CAMERA_POSITION_WORLD.y > wp.y) {
		float f = 0.03 + 0.97 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);
		vec3 up = reflect(-v, n);
		vec3 sky = mix(low_sky, vec3(0.36, 0.60, 0.95), smoothstep(0.0, 0.65, up.y));
		vec3 c = mix(vec3(0.36, 0.86, 0.90), vec3(0.05, 0.44, 0.76), smoothstep(0.0, 1.9, deep));
		float shine = smoothstep(0.72, 0.98, glint);
		c = mix(c, sky, f * 0.85) + vec3(0.9, 0.97, 1.0) * shine * 0.38;
		float al = mix(mix(0.26, 0.46, smoothstep(0.05, 1.8, deep)), 0.93, f) + shine * 0.3;
		// (where it runs over the edge it looks like the fall behind it)
		c = mix(c, vec3(0.30, 0.68, 0.86), film * 0.8);
		al = mix(al, 0.84, film);
		c = mix(c, vec3(0.90, 0.98, 1.0), foam * 0.75);
		al = mix(al, 0.90, foam * 0.75);
		// a light line where it meets the stones
		float shore = 1.0 - smoothstep(0.10, 0.34 + 0.06 * sin(t * 1.3 + wp.x * 4.0 + wp.z * 3.0), shore_d);
		c = mix(c, vec3(0.80, 0.95, 0.97), shore * 0.45);
		al = max(al, shore * 0.42);
		// Christmas: ice round the edge, with cracks (you can go through it)
		if (ice > 0.0) {
			float e = 1.0 - smoothstep(0.15, 0.70 + 0.22 * sin(wp.x * 2.3) * sin(wp.z * 1.9 + 1.0), shore_d);
			float fz = ice * smoothstep(0.15, 0.5, e);
			float crack = smoothstep(0.93, 0.99, abs(sin(wp.x * 3.1 + sin(wp.z * 2.3) * 2.0)));
			c = mix(c, mix(vec3(0.74, 0.88, 0.97), vec3(1.0), crack), fz);
			al = max(al, fz * 0.86);
		}
		c *= mix(vec3(0.16, 0.22, 0.42), vec3(1.0), light);
		ALBEDO = mix(c, vec3(dot(c, vec3(0.12, 0.2, 0.06))), dead);
		ALPHA = clamp(al, 0.0, 1.0);
	} else {
		// from below: the light comes in through a round window over you, and
		// further off it's like a dark mirror
		float up = clamp(dot(-v, n), 0.0, 1.0);
		float win = smoothstep(0.50, 0.74, up + glint * 0.05);
		vec3 c = mix(vec3(0.06, 0.42, 0.62), vec3(0.66, 0.95, 1.0), win);
		c += vec3(0.55, 0.75, 0.8) * (smoothstep(0.55, 0.95, glint) + foam) * (0.25 + 0.5 * win);
		c *= mix(vec3(0.10, 0.15, 0.30), vec3(1.0), light);
		ALBEDO = mix(c, vec3(dot(c, vec3(0.12, 0.2, 0.06))), dead);
		ALPHA = mix(0.94, 0.60, win);
	}
}
"""

## The bed: what's deep down gets less light, and bluer; the sun makes a net of
## light on it; from over the water you see it through all of that.
const BED_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform float top = 0.05;
uniform float light = 1.0;
uniform float dead = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
%s
float net(vec2 p, float t) {
	vec2 q = p + vec2(sin(p.y * 1.7 + t), cos(p.x * 1.9 - t * 0.8)) * 0.35;
	float a = abs(sin(q.x * 3.1 + sin(q.y * 2.3 + t * 0.6)));
	float b = abs(sin(q.y * 2.9 + sin(q.x * 2.7 - t * 0.7)));
	return pow(1.0 - min(a, b), 5.0);
}
void fragment() {
	vec3 n = normalize(wnorm);
	float d = max(top - wpos.y, 0.0);
	vec3 c = detailed(COLOR.rgb, n, wpos, false);
	vec3 down = exp(-d * vec3(0.20, 0.055, 0.03));
	float sun = net(wpos.xz + wpos.y * 0.4, TIME * 1.1 * (1.0 - dead)) * clamp(0.35 + n.y, 0.0, 1.0) * smoothstep(0.02, 0.3, d) * exp(-d * 0.35);
	vec3 e = c * down * (vec3(0.30, 0.36, 0.40) + vec3(0.85, 1.0, 0.95) * sun * 1.5) * light * light;
	vec3 see = vec3(1.0);
	vec3 murk = vec3(0.0);
	float over = CAMERA_POSITION_WORLD.y - top;
	if (over > 0.0) {
		// (the light's way to you through the water: it bends at the top)
		vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
		float far = d / max(sqrt(1.0 - (1.0 - v.y * v.y) * 0.56), 0.3);
		see = exp(-far * vec3(0.46, 0.13, 0.08));
		murk = vec3(0.04, 0.42, 0.62) * (1.0 - see) * light;
	}
	c *= down * see;
	e = e * see + murk;
	float g = dot(c, vec3(0.3, 0.59, 0.11)) * 0.5;
	ALBEDO = mix(c, vec3(g), dead);
	EMISSION = mix(e, vec3(0.0), dead);
	ROUGHNESS = 1.0;
}
"""

## how it is under water: what you see further off turns into this blue
const UNDER := Color(0.10, 0.55, 0.76)
const UNDER_DEEP := Color(0.05, 0.36, 0.58)
const SEE_FROM := 0.6
const SEE_TO := 14.0

var level
## the water's look without a stream (false) and with one (true)
var shaders := {}
var picture: ImageTexture
var water: ShaderMaterial
var bed_mat: ShaderMaterial
var rings: Array = []
var ring_i := 0
var lively := false
## who was in the water a moment ago, and where
var were := {}
var splash_at := {}
## your eyes are under
var under := false
var fog_was: Array = []


func setup(p_level) -> void:
	level = p_level
	for i in range(RINGS):
		rings.append(Vector4.ZERO)
	water = ShaderMaterial.new()
	# (first of all the see-through things, so the waterfall's in front of it)
	water.render_priority = -1
	bed_mat = ShaderMaterial.new()
	var bs := Shader.new()
	bs.code = BED_SHADER % Level.DETAIL_FN
	bed_mat.shader = bs
	bed_mat.set_shader_parameter("detail", level.detail_tex)
	tell()


## The looks know where the water is.
func tell() -> void:
	if water == null or not on:
		return
	var sh: Shader = shaders.get(stream)
	if sh == null:
		sh = Shader.new()
		sh.code = WATER_SHADER.replace("//MAPPED", "#define MAPPED") if stream else WATER_SHADER
		shaders[stream] = sh
	if water.shader != sh:
		water.shader = sh
	if stream:
		if picture == null:
			picture = ImageTexture.create_from_image(load(MAP_FILE))
		water.set_shader_parameter("map", picture)
		water.set_shader_parameter("map_at", pic_at)
		water.set_shader_parameter("speed", speed)
	else:
		water.set_shader_parameter("hole", Vector4(mid.x, mid.y, roll, ball))
		water.set_shader_parameter("hole_y", lift)
	bed_mat.set_shader_parameter("top", top)


func set_dead(on_: bool) -> void:
	for m in [water, bed_mat]:
		if m:
			m.set_shader_parameter("dead", 1.0 if on_ else 0.0)


## (the old map's: the new one's comes ready-made, with the stream's)
## Its bed: earth at the edge, rock, and sand at the bottom. Rings of corners,
## fewer and fewer on the way down (so the pieces are all about as big); the
## first one is the hole's edge in the ground.
static func bed_mesh(p: Array) -> ArrayMesh:
	var m := Vector3(p[0], p[4], p[1])
	var half: float = p[2]
	var r: float = p[3]
	var a0 := acos(clampf(float(p[4]) / r, -1.0, 1.0))
	var noise := FastNoiseLite.new()
	noise.seed = 93
	noise.frequency = 0.55
	# a spot on the hole's side: how far round (0..1), how far down
	var spot := func(u: float, f: float) -> Vector3:
		var w := r * sin(f)
		var long := PI * w + 2.0 * half
		var at := fposmod(u, 1.0) * 2.0 * long
		var back := at >= long
		if back:
			at -= long
		# (half the round end on the right, along the front, the left one; and back)
		var x: float
		var z: float
		var turn := PI * w * 0.5
		if at < turn:
			x = half + w * cos(at / maxf(w, 1e-5))
			z = w * sin(at / maxf(w, 1e-5))
		elif at < turn + 2.0 * half:
			x = half - (at - turn)
			z = w
		else:
			var a := (at - turn - 2.0 * half) / maxf(w, 1e-5) + PI * 0.5
			x = -half + w * cos(a)
			z = w * sin(a)
		if back:
			x = -x
			z = -z
		var q := m + Vector3(x, -r * cos(f), z)
		var out := (q - Vector3(clampf(q.x, m.x - half, m.x + half), m.y, m.z)).normalized()
		# (hardly any lumps: your hands feel the ball)
		return q + out * noise.get_noise_3dv(q * 3.0) * 0.06
	var rings_ := []
	var first := PackedVector3Array()
	for i in range(EDGE):
		var a := (float(i) + 0.5) / EDGE * TAU
		first.append(m + Vector3(signf(cos(a)) * half + cos(a) * r * sin(a0), -m.y, sin(a) * r * sin(a0)))
	rings_.append(first)
	var rows := int(ceil(a0 * r / 0.42))
	for j in range(1, rows + 1):
		var f := a0 * (1.0 - float(j) / rows)
		var many := maxi(4, int(round((TAU * r * sin(f) + 4.0 * half) / 0.52)))
		var ring_ := PackedVector3Array()
		for i in range(many):
			ring_.append(spot.call((i + 0.5 * (j % 2)) / many, f))
		rings_.append(ring_)
	var pick := func(q: Vector3, n: Vector3) -> Color:
		var dirt := Color("#7a5234").srgb_to_linear()
		var rock := Color("#a59fc2").srgb_to_linear().lerp(Color("#6d6594").srgb_to_linear(), clampf(0.5 + noise.get_noise_3dv(q * 2.2) * 1.4, 0.0, 1.0))
		var sand := Color("#fbeed8").srgb_to_linear().lerp(Color("#dfc9a0").srgb_to_linear(), clampf(0.45 + noise.get_noise_3dv(q * 3.1 + Vector3(9, 0, 3)) * 1.2, 0.0, 1.0))
		var c := rock.lerp(Color("#6fae4a").srgb_to_linear(), 0.7 if noise.get_noise_3dv(q * 1.3 + Vector3(4, 7, 1)) > 0.24 and n.y > 0.2 else 0.0)
		# (how far down the ball's side)
		var low := (m.y - q.y) / r + noise.get_noise_3dv(q * 1.1 + Vector3(1, 5, 8)) * 0.12
		c = sand if low > 0.70 else c
		return dirt.lerp(c, smoothstep(-0.10, -0.34, q.y + noise.get_noise_3dv(q * 2.0) * 0.10))
	var v := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var put_ := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		var n := (c - a).cross(b - a)
		if n.length() < 1e-5:
			return
		n = n.normalized()
		var g := (a + b + c) / 3.0
		# (seen from inside the hole)
		if n.dot(Vector3(clampf(g.x, m.x - half, m.x + half), m.y, m.z) - g) < 0.0:
			n = -n
			var t := b
			b = c
			c = t
		var col: Color = pick.call(g, n)
		for q in [a, b, c]:
			v.append(q)
			ns.append(n)
			cs.append(col)
	for j in range(rows):
		var o: PackedVector3Array = rings_[j]
		var w: PackedVector3Array = rings_[j + 1]
		# round both at once: always the next corner that's nearer
		var at := func(q: Vector3) -> float:
			return fposmod(atan2(q.z - m.z, (q.x - m.x) * 0.72), TAU)
		var ow := PackedFloat32Array()
		var ww := PackedFloat32Array()
		for q in o:
			ow.append(at.call(q))
		for q in w:
			ww.append(at.call(q))
		var i0 := 0
		var k0 := 0
		for i in range(o.size()):
			if ow[i] < ow[i0]:
				i0 = i
		for k in range(w.size()):
			if ww[k] < ww[k0]:
				k0 = k
		var i := 0
		var k := 0
		while i < o.size() or k < w.size():
			var na := ow[(i0 + i + 1) % o.size()] + (TAU if i0 + i + 1 >= o.size() + i0 else 0.0)
			var nb := ww[(k0 + k + 1) % w.size()] + (TAU if k0 + k + 1 >= w.size() + k0 else 0.0)
			var a := o[(i0 + i) % o.size()]
			var b := w[(k0 + k) % w.size()]
			if k >= w.size() or (i < o.size() and na <= nb):
				put_.call(a, o[(i0 + i + 1) % o.size()], b)
				i += 1
			else:
				put_.call(a, w[(k0 + k + 1) % w.size()], b)
				k += 1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_COLOR] = cs
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


# =================================================================== every step

## A ring spreads on the water.
func ring(x: float, z: float, strong: float) -> void:
	rings[ring_i] = Vector4(x, z, 0.0, strong)
	ring_i = (ring_i + 1) % RINGS
	lively = true


func splash(p: Vector3, hard: float, sfx: Sfx, fx: FX) -> void:
	ring(p.x, p.z, clampf(0.25 + hard * 0.22, 0.3, 1.1))
	fx.burst(Vector3(p.x, top + 0.06, p.z), Color("#bfe6f5") * lerpf(0.35, 1.0, _light()), int(clampf(5.0 + hard * 5.0, 5.0, 26.0)), 1.2 + minf(hard, 5.0) * 0.55, 0.55)
	sfx.splash(p, hard)


## who: {someone or something: where it is, or [where, how big a splash it makes]}.
func step(dt: float, who: Dictionary, sfx: Sfx, fx: FX) -> void:
	if not on:
		return
	if lively:
		lively = false
		for i in range(RINGS):
			var q: Vector4 = rings[i]
			if q.w > 0.0:
				q.z += dt
				if q.z > 3.0:
					q.w = 0.0
				rings[i] = q
				lively = true
		water.set_shader_parameter("rings", rings)
		water.set_shader_parameter("ringing", RINGS if lively else 0)
	var l := _light()
	water.set_shader_parameter("light", l)
	bed_mat.set_shader_parameter("light", l)
	var gone := were.keys()
	for k in who:
		var big := 1.0
		var p: Vector3
		if who[k] is Array:
			p = who[k][0]
			big = who[k][1]
		else:
			p = who[k]
		if not over(p.x, p.z, 0.3) or p.y > top + 4.0:
			continue
		gone.erase(k)
		if were.has(k):
			var o: Vector3 = were[k]
			var s := (p - o).length() / maxf(dt, 0.001)
			splash_at[k] = float(splash_at.get(k, 0.0)) - dt
			# (someone put somewhere else didn't fall in)
			if s < 30.0:
				if (o.y > top) != (p.y > top) and s > 0.55 and splash_at[k] <= 0.0:
					splash(p, s * 0.42 * big, sfx, fx)
					splash_at[k] = 0.16
				elif absf(p.y - top) < 0.12 and s > 0.4 and splash_at[k] <= 0.0:
					ring(p.x, p.z, clampf(s * 0.16 * big, 0.10, 0.45))
					splash_at[k] = 0.14
		were[k] = p
	for k in gone:
		were.erase(k)
		splash_at.erase(k)


## How light it is out there (1: day).
func _light() -> float:
	return clampf((level.sun.light_energy + level.sky_fill.light_energy) / 1.6, 0.03, 1.0)


## With your eyes under it everything further off is blue. The fog belongs to
## others too (night, HORROR, the dreams...): it's only borrowed for the
## picture: lent at the end of every step, given back at the start of the next.
func lend(eyes: Vector3) -> void:
	under = has(eyes)
	if not under or not fog_was.is_empty():
		return
	var env: Environment = level.env
	fog_was = [env.fog_light_color, env.fog_depth_begin, env.fog_depth_end]
	var l := _light()
	env.fog_light_color = UNDER.lerp(UNDER_DEEP, clampf((top - eyes.y) / 3.0, 0.0, 1.0)) * lerpf(0.06, 1.0, l)
	env.fog_depth_begin = SEE_FROM
	env.fog_depth_end = SEE_TO


func give_back() -> void:
	if fog_was.is_empty():
		return
	var env: Environment = level.env
	env.fog_light_color = fog_was[0]
	env.fog_depth_begin = fog_was[1]
	env.fog_depth_end = fog_was[2]
	fog_was = []
