class_name RealClouds
extends Node3D
## REAL SCRAMBLE's clouds: puffs of real mist (worked out in 3D and lit from
## six sides by tools/real/make_clouds.py, mixed here by where the sun is).
## The ones you can stand on, the ones that float about, big heaps of them far
## away, and a whole sea of clouds far below the islands.

## the floating ones [x, y, z, size] (where the normal map has them)
const DECOR := [
	[102.62, 16.7, 44.67, 5.99], [-62.88, -16.25, -18.04, 10.29], [-3.31, 27.63, 79.49, 10.55], [4.37, 19.51, -134.48, 9.28],
	[-87.54, 27.46, 84.27, 9.41], [38.52, -23.62, -34.85, 10.15], [-134.38, 24.96, -67.2, 5.83], [-44.02, -3.43, -95.18, 5.64],
	[-69.33, 22.45, -57.3, 7.96], [-51.71, -7.01, -23.63, 4.17], [62.3, 23.84, 35.67, 6.75], [38.82, 1.59, -47.52, 6.47],
	[-67.16, -16.59, -9.27, 4.78], [15.79, -5.02, 114.51, 5.29], [-52.07, -20.61, 79.19, 8.78], [-43.97, 24.46, 49.67, 9.21],
	[-24.24, 7.89, 91.6, 5.94], [49.04, -1.49, 64.29, 7.98], [-67.65, -4.56, 116.11, 4.4], [-142.22, -2.66, -6.88, 7.18],
	[-127.47, -13.87, -37.49, 6.08], [29.95, -18.27, 70.08, 7.7], [98.56, -5.0, 16.82, 4.92], [47.92, 21.6, -62.27, 9.7]]
const SEA_Y := -38.0

const PUFF := """
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D clouds_a : filter_linear_mipmap, repeat_disable;
uniform sampler2D clouds_n : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 eye = vec3(0.0);
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_col = vec3(1.0);
uniform vec3 amb_up = vec3(0.4);
uniform vec3 amb_down = vec3(0.3);
uniform vec3 haze = vec3(0.6);
uniform float haze_k = 0.0016;
varying vec3 vx;
varying vec3 vy;
varying vec3 vz;
varying float fl;
varying float far;
varying float thick;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	fl = INSTANCE_CUSTOM.x > 0.5 ? 1.0 : -1.0;
	// turned to face you (the same for both eyes)
	vec3 d = eye - c;
	d.y *= 0.72;
	vz = normalize(d);
	vx = normalize(cross(vec3(0.0, 1.0, 0.0), vz));
	vy = cross(vz, vx);
	vec3 w = c + (vx * VERTEX.x * fl + vy * VERTEX.y) * s;
	far = length(w - eye);
	thick = INSTANCE_CUSTOM.z * smoothstep(0.35, 1.0 + s * 0.35, far);
	UV = (UV + vec2(mod(INSTANCE_CUSTOM.y, 2.0), floor(INSTANCE_CUSTOM.y * 0.5))) * 0.5;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
}
void fragment() {
	vec4 a = texture(clouds_a, UV);
	vec3 b = texture(clouds_n, UV).rgb;
	float al = a.a * thick;
	if (al < 0.004) discard;
	vec3 l = vec3(dot(to_sun, vx) * fl, dot(to_sun, vy), dot(to_sun, vz));
	vec3 k = l * l;
	float lit = (l.x > 0.0 ? a.r : b.r) * k.x + (l.y > 0.0 ? a.g : b.g) * k.y + (l.z > 0.0 ? b.b : a.b) * k.z;
	// looking towards the sun: the thin edges light up
	lit *= 1.0 + 0.9 * pow(max(-l.z, 0.0), 3.0);
	vec3 c = sun_col * lit * 0.62 + amb_up * (0.25 + 0.60 * a.g) + amb_down * b.g * 0.55;
	// soft where it meets something
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).x, 1.0);
	float gap = VERTEX.z - v.z / v.w;
	al *= clamp(gap * 1.6 + 0.15, 0.0, 1.0);
	c = mix(haze, c, exp(-far * haze_k));
	ALBEDO = c * al;
	ALPHA = al;
}
"""

const SEA := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform sampler2D noise2 : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_col = vec3(1.0);
uniform vec3 amb_up = vec3(0.4);
uniform vec3 haze = vec3(0.6);
uniform vec2 drift = vec2(0.0);
varying vec3 wp;
float billow(vec2 p, float lod) {
	p = p + drift * 60.0;
	float a = textureLod(noise2, p * 0.00115, lod).r;
	float b = textureLod(noise2, p * 0.0041 + 0.3, lod).b;
	float c = textureLod(noise2, p * 0.0128 + 0.7, lod).b;
	return a * 1.10 + b * 0.36 + c * 0.13;
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = length(wp.xz);
	wp.y += (billow(wp.xz, 0.0) - 0.80) * mix(17.0, 30.0, smoothstep(80.0, 420.0, far));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}
void fragment() {
	vec3 vw = wp - CAMERA_POSITION_WORLD;
	float far = length(vw);
	float lod = clamp(log2(far * 0.010), 0.0, 4.0);
	float e = 1.6 + far * 0.012;
	float h = billow(wp.xz, lod);
	float hx = billow(wp.xz + vec2(e, 0.0), lod);
	float hz = billow(wp.xz + vec2(0.0, e), lod);
	float fine = texture(noise2, (wp.xz + drift * 60.0) * 0.047).b;
	vec3 n = normalize(vec3(-(hx - h) * 19.0 / e, 1.0, -(hz - h) * 19.0 / e));
	// in the shade of the bigger billows towards the sun
	vec2 s = normalize(to_sun.xz + vec2(1e-4));
	float up = max(to_sun.y, 0.05);
	float sh = 0.0;
	for (int i = 1; i <= 3; i++) {
		float st = float(i) * 7.0;
		sh = max(sh, billow(wp.xz + s * st, lod + 1.0) * 19.0 - h * 19.0 - st * up / max(length(to_sun.xz), 0.05) * 0.8);
	}
	float lit = clamp((dot(n, to_sun) + 0.45) / 1.45, 0.0, 1.0) * exp(-max(sh, 0.0) * 0.16);
	float cs = max(dot(normalize(vw), to_sun), 0.0);
	float deep = smoothstep(0.62, 1.02, h);
	vec3 c = sun_col * lit * (0.40 + 0.24 * deep + 0.08 * fine) * (1.0 + 0.6 * pow(cs, 6.0) * deep) + amb_up * (0.42 + 0.55 * deep);
	c = mix(haze, c, exp(-far * 0.0022));
	ALBEDO = c;
}
"""

var puff_mat: ShaderMaterial
var sea_mat: ShaderMaterial
var heaps: Array = []
var eye_was := Vector3(0, -9999, 0)
var next_sort := 0
var hard_heaps: Array = []


func build(level: Level) -> void:
	puff_mat = RealLib.mat(PUFF, {"clouds": "clouds"})
	puff_mat.render_priority = 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	# the ones you can stand on: as wide and as high as their collisions
	for c in level.data["colliders"]:
		if str(c["m"]) != "cloud":
			continue
		var at := Vector3(c["c"][0], c["c"][1], c["c"][2])
		var r := Vector3(c["p"][0], c["p"][1], c["p"][2])
		var puffs := []
		var n := 9 + int(r.x / r.y * 5.0)
		for i in range(n):
			var a := i * 2.39996 + rng.randf_range(-0.3, 0.3)
			var k := sqrt((i + 0.4) / n)
			var s := lerpf(1.02, 0.66, k) * r.y * rng.randf_range(0.95, 1.15)
			var top := r.y * sqrt(maxf(1.0 - k * k * 0.80, 0.0))
			puffs.append([Vector3(cos(a) * k * r.x * 0.80, top - s * 0.86 - 0.03, sin(a) * k * r.z * 0.80), s * 1.52, 1.0])
		var h := _heap(at, puffs, rng)
		if str(c.get("tag", "")) == "hardcloud":
			hard_heaps.append(h)
	# the ones that only float about
	for d in DECOR:
		var s0: float = d[3]
		var puffs := []
		for i in range(11):
			var a := rng.randf() * TAU
			var k := sqrt(rng.randf()) * 1.25
			puffs.append([Vector3(cos(a) * k * s0, rng.randf_range(-0.18, 0.34) * s0 * (1.3 - k * 0.7), sin(a) * k * s0), s0 * rng.randf_range(0.75, 1.25) * (1.25 - k * 0.35), 0.92])
		_heap(Vector3(d[0], d[1], d[2]), puffs, rng)
	# heaps like mountains, far off
	for i in range(13):
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / 13.0
		var dist := rng.randf_range(330.0, 470.0)
		var big := rng.randf_range(26.0, 46.0)
		var puffs := []
		for j in range(15):
			var up := rng.randf()
			var w := lerpf(1.9, 0.55, up)
			puffs.append([Vector3(rng.randf_range(-w, w), up * 1.55, rng.randf_range(-0.6, 0.6)) * big, big * rng.randf_range(0.9, 1.35) * lerpf(1.1, 0.75, up), 0.95])
		_heap(Vector3(cos(a) * dist, -34.0 + rng.randf_range(-6.0, 6.0), sin(a) * dist), puffs, rng)
	# the sea of clouds
	var sea := MeshInstance3D.new()
	sea.name = "CloudSea"
	sea.mesh = _disc(12.0, 1100.0, 74, 120)
	sea.position.y = SEA_Y
	sea_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SEA
	sea_mat.shader = sh
	sea_mat.set_shader_parameter("noise2", RealLib.tex("noise2"))
	sea.material_override = sea_mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.extra_cull_margin = 200.0
	add_child(sea)


## One cloud: its puffs [where, how big, how thick], drawn far to near.
func _heap(at: Vector3, puffs: Array, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	mm.mesh = q
	mm.instance_count = puffs.size()
	var wide := 0.0
	var list := []
	for p in puffs:
		wide = maxf(wide, (p[0] as Vector3).length() + p[1] * 1.45)
		list.append({"p": p[0], "s": p[1], "c": Color(rng.randf(), float(rng.randi() % 4), p[2], 0.0)})
	mm.custom_aabb = AABB(Vector3.ONE * -wide, Vector3.ONE * wide * 2.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = at
	mi.material_override = puff_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	heaps.append({"node": mi, "list": list, "at": at, "wide": wide})
	_sort(heaps[-1], Vector3(0, 2, 17))
	return mi


func _sort(h: Dictionary, eye: Vector3) -> void:
	var o: Vector3 = eye - (h["at"] as Vector3)
	var l: Array = h["list"]
	for p in l:
		p["d"] = (p["p"] as Vector3).distance_squared_to(o)
	l.sort_custom(func(a, b): return a["d"] > b["d"])
	var mm: MultiMesh = (h["node"] as MultiMeshInstance3D).multimesh
	for i in range(l.size()):
		var p: Dictionary = l[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(p["s"])), p["p"]))
		mm.set_instance_custom_data(i, p["c"])


func update(eye: Vector3, sky: RealSky, hard: bool) -> void:
	puff_mat.set_shader_parameter("eye", eye)
	var d := sky.daylight()
	var by_moon := sky.night > 0.5
	var to := sky.moon_dir if by_moon else sky.sun_dir
	var c := sky.sun_col
	var k := RealSky.K / PI
	var sc := Vector3(c.r, c.g, c.b) * k * smoothstep(-2.0, 1.5, sky.sun_el)
	if by_moon:
		sc = Vector3(0.055, 0.070, 0.105) * sky.moon_k
	var a := smoothstep(-9.0, 25.0, sky.sun_el)
	var up := Vector3(0.20, 0.28, 0.42) * a + Vector3(0.0075, 0.011, 0.022) * sky.night
	for m in [puff_mat, sea_mat]:
		m.set_shader_parameter("to_sun", to)
		m.set_shader_parameter("sun_col", sc)
		m.set_shader_parameter("amb_up", up)
		m.set_shader_parameter("haze", sky.haze_col())
	puff_mat.set_shader_parameter("amb_down", d * 0.30)
	sea_mat.set_shader_parameter("drift", sky.drift)
	for h in hard_heaps:
		h.visible = hard
	# a few of them put back in order each frame (far to near), as you move
	for i in range(4):
		next_sort = (next_sort + 1) % heaps.size()
		_sort(heaps[next_sort], eye)


## A wide round sheet: close together in the middle, wider apart far out.
static func _disc(first: float, last: float, rows: int, seg: int) -> ArrayMesh:
	var v := PackedVector3Array([Vector3.ZERO])
	var idx := PackedInt32Array()
	for r in range(rows):
		var rad := first * pow(last / first, float(r) / (rows - 1))
		for s in range(seg):
			var a := TAU * (s + 0.5 * (r % 2)) / seg
			v.append(Vector3(cos(a) * rad, 0, sin(a) * rad))
	for s in range(seg):
		idx.append_array([0, 1 + s, 1 + (s + 1) % seg])
	for r in range(rows - 1):
		for s in range(seg):
			var a := 1 + r * seg + s
			var b := 1 + r * seg + (s + 1) % seg
			idx.append_array([a, a + seg, b, b, a + seg, b + seg])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
