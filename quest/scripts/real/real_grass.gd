class_name RealGrass
extends Node3D
## REAL SCRAMBLE's grass: real blades (not a picture), a dozen in every tuft,
## over a hundred thousand tufts, plus long grass, clover, ferns, dandelions,
## pink flowers and fallen leaves (where: tools/real/make_grass.py). They
## bend with the wind, and out of the way of your hands and body. Far away
## only some are drawn, wider, so it still looks full.

const CHUNK := 4.0
## (build 89) the new map has its own (set before build())
var file := "grass.bin"
const KINDS := ["grass", "p1", "p2", "p3", "p4", "p5", "p6"]
## how far each kind is drawn
const FAR := [46.0, 40.0, 16.0, 45.0, 22.0, 22.0, 12.0]

const BLADES := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx, world_vertex_coords;
instance uniform float vis = 1.0;
instance uniform float wide = 1.0;
global uniform vec4 real_push0;
global uniform vec4 real_push1;
global uniform vec4 real_push2;
global uniform vec4 real_push3;
//LIB
//WIND
varying vec3 vn;
varying vec4 look;	// height up the blade, hue, how much sky, dry
varying vec3 wp;
varying float frost;
uniform float open_sky = 0.0;
vec3 pushed(vec4 c, vec3 root, float h) {
	vec3 d = root - c.xyz;
	d.y += h * 0.4;
	float k = clamp(1.0 - length(d) / max(c.w, 0.01), 0.0, 1.0);
	return vec3(normalize(d.xz + vec2(1e-4)), 1.0) * k * (2.0 - k);
}
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float t = UV.y;
	vec3 p = VERTEX;
	float keep = 1.0 - smoothstep(vis - 0.14, vis, INSTANCE_CUSTOM.x * 0.98);
	float v = max(INSTANCE_CUSTOM.z, open_sky);
	float s = snow_on(vec3(0.0, 1.0, 0.0), root, v);
	frost = max(s, real_snow * 0.45);
	keep *= mix(1.0, 0.50, s);
	// (a blade's own foot, so each one bends on its own)
	vec3 foot = root + mat3(MODEL_MATRIX) * CUSTOM0.xyz;
	vec3 rel = (p - foot) * keep;
	rel += TANGENT * UV.x * (wide - 1.0) * CUSTOM0.w * keep;
	float h = max(length(rel), 0.0001);
	// the wind: leans over with each gust, and trembles
	float g = gust_at(foot);
	vec3 d = wind_dir();
	float tm = real_wind.w;
	float ph = UV2.y * 6.28 + dot(foot.xz, vec2(3.1, 2.3));
	vec3 bend = d * g * (0.50 + 0.22 * sin(tm * 3.1 + ph)) + vec3(d.z, 0.0, -d.x) * sin(tm * 4.3 + ph * 1.7) * 0.13 * g;
	bend += vec3(sin(tm * 11.0 + ph * 5.0), 0.0, cos(tm * 9.3 + ph * 3.0)) * 0.035 * g * g;
	// hands and bodies push it over
	vec3 q = pushed(real_push0, foot, h) + pushed(real_push1, foot, h) + pushed(real_push2, foot, h) + pushed(real_push3, foot, h);
	bend += vec3(q.x, 0.0, q.y) * 1.7;
	float l = length(bend);
	bend *= min(1.0, 1.6 / max(l, 0.001));
	float a = clamp(l, 0.0, 1.6) * t;
	vec3 off = bend / max(l, 0.001) * step(0.0005, l);
	rel = rel * cos(a * 0.85) + off * h * sin(a * 0.85);
	rel.y = max(rel.y, 0.004 * t);
	VERTEX = foot + rel;
	wp = VERTEX;
	vn = normalize(NORMAL + off * a * 0.5);
	look = vec4(t, INSTANCE_CUSTOM.y * 0.7 + UV2.x * 0.3, v, step(0.93, UV2.x));
}
void fragment() {
	float t = look.x;
	float big = n3(vec3(wp.x, 3.0, wp.z) * 0.031);
	vec3 tint = mix(vec3(0.62, 0.80, 0.50), vec3(1.05, 1.02, 0.78), smoothstep(0.3, 0.7, big));
	vec3 c = mix(vec3(0.055, 0.085, 0.020), vec3(0.155, 0.215, 0.050), smoothstep(0.05, 0.95, t));
	c *= mix(vec3(0.80, 0.90, 0.80), vec3(1.28, 1.10, 0.86), look.y) * tint * 1.15;
	c = mix(c, vec3(0.34, 0.275, 0.135), look.w * 0.85);
	c = mix(c, vec3(0.30, 0.25, 0.11), smoothstep(0.86, 1.0, t) * 0.45);
	// a line down the middle of every blade
	c *= 1.0 + 0.22 * smoothstep(0.35, 0.0, abs(UV.x));
	float f = frost * smoothstep(0.25, 1.0, t);
	c = mix(c, vec3(0.80, 0.85, 0.92), f * 0.75);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n = normalize(vn);
	n = dot(n, vw) < 0.0 ? -n : n;
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), 0.55));
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.52, 0.42, t);
	SPECULAR = 0.30;
	BACKLIGHT = c * vec3(1.15, 1.25, 0.45) * t * (1.0 - f * 0.5);
	float v = look.z * mix(0.28, 1.0, smoothstep(0.0, 0.75, t));
	AO = v;
	AO_LIGHT_AFFECT = 0.55;
	EMISSION = bounced(c, vec3(0.0, 1.0, 0.0), look.z) * 0.8;
}
"""

var blade_mat: ShaderMaterial
var plant_mat: ShaderMaterial
var litter_mat: ShaderMaterial
var tuft_hi: ArrayMesh
var tuft_lo: ArrayMesh
## every patch: {"node", "kind", "n", "at" (its middle)}
var chunks: Array = []
var count := {}
## 1 is all of it; the automatic quality turns it down on slower computers
var amount := 1.0
var next_look := 0.0
var _data: Array = []
var _meshes := {}


## Reads where it all grows (in the background) and plants it.
func build(plant_meshes: Dictionary, snowy: bool) -> void:
	_meshes = plant_meshes
	tuft_hi = _tuft(12, 3, 0.0040, 71)
	tuft_lo = _tuft(6, 2, 0.0075, 72)
	blade_mat = RealLib.mat(BLADES)
	var inst := RealLib.LEAF.replace("varying float gu;", "varying float gu;\nvarying float iv;\nvarying float ih;\nuniform float dry = 0.0;\ninstance uniform float vis = 1.0;") \
		.replace("	vec3 p = VERTEX;\n	sn = NORMAL;", "	iv = INSTANCE_CUSTOM.z;\n	ih = INSTANCE_CUSTOM.y;\n	float keep = 1.0 - smoothstep(vis - 0.14, vis, INSTANCE_CUSTOM.x * 0.98);\n	vec3 p = mix(MODEL_MATRIX[3].xyz, VERTEX, keep);\n	sn = NORMAL;") \
		.replace("	float hue = COLOR.g;", "	float hue = fract(COLOR.g + ih);\n	c = mix(c, mix(vec3(0.30, 0.17, 0.05), vec3(0.42, 0.34, 0.09), ih) * (0.5 + 2.2 * lum(c)), dry);") \
		.replace("COLOR.r", "(COLOR.r * iv)")
	plant_mat = RealLib.mat(inst, {"leaf": "plants"}, {"snow_k": 0.55})
	litter_mat = RealLib.mat(inst, {"leaf": "plants"}, {"snow_k": 1.0, "dry": 1.0})
	var task := WorkerThreadPool.add_task(_read)
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var t0 := Time.get_ticks_msec()
	for d in _data:
		var kind: int = d["kind"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = tuft_lo if kind == 0 else _meshes[KINDS[kind]]
		mm.instance_count = d["n"]
		mm.buffer = d["buf"]
		mm.custom_aabb = d["box"]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = d["at"]
		mi.material_override = blade_mat if kind == 0 else (litter_mat if kind == 6 else plant_mat)
		# (only the bigger plants throw shadows: the grass is shaded by hand)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if kind in [1, 3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		chunks.append({"node": mi, "kind": kind, "n": d["n"], "at": (d["at"] as Vector3) + Vector3(CHUNK * 0.5, 0, CHUNK * 0.5), "hi": false, "shown": -1})
		count[KINDS[kind]] = int(count.get(KINDS[kind], 0)) + int(d["n"])
		if Time.get_ticks_msec() - t0 > 12:
			await get_tree().process_frame
			t0 = Time.get_ticks_msec()
	_data = []


## (in the background) grass.bin into what the graphics card wants.
func _read() -> void:
	var b := FileAccess.get_file_as_bytes(RealLib.DIR + file)
	var n := b.decode_u32(4)
	var o := 8
	for c in range(n):
		var kind := b.decode_u32(o)
		var at := Vector3(b.decode_float(o + 4), b.decode_float(o + 8), b.decode_float(o + 12))
		var cnt := b.decode_u32(o + 16)
		o += 20
		var buf := PackedFloat32Array()
		buf.resize(cnt * 16)
		var top := 0.0
		for i in range(cnt):
			var x := b.decode_u16(o) / 65535.0 * CHUNK
			var z := b.decode_u16(o + 2) / 65535.0 * CHUNK
			var y := b.decode_s16(o + 4) / 1000.0
			var a := b[o + 6] / 256.0 * TAU
			var s := b[o + 7] / 128.0
			var ca := cos(a) * s
			var sa := sin(a) * s
			var lx := b.decode_s8(o + 10) / 127.0
			var lz := b.decode_s8(o + 11) / 127.0
			var k := i * 16
			# (turned and sized, its up leaning a little)
			buf[k] = ca
			buf[k + 1] = lx * s
			buf[k + 2] = sa
			buf[k + 3] = x
			buf[k + 5] = s
			buf[k + 7] = y
			buf[k + 8] = -sa
			buf[k + 9] = lz * s
			buf[k + 10] = ca
			buf[k + 11] = z
			buf[k + 12] = float(i) / cnt
			buf[k + 13] = b[o + 8] / 255.0
			buf[k + 14] = b[o + 9] / 255.0
			top = maxf(top, y)
			o += 12
		_data.append({"kind": kind, "at": at, "n": cnt, "buf": buf, "box": AABB(Vector3(-0.5, -0.2, -0.5), Vector3(CHUNK + 1.0, top + 1.3, CHUNK + 1.0))})


## One tuft: thin, curved, pointed blades round a middle. (UV: across the
## blade -1 to 1, and 0 at its foot to 1 at its tip; CUSTOM0: where its foot
## is, and half how wide it is there.)
static func _tuft(blades: int, rows: int, half: float, seed_n: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var tt := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cu := PackedFloat32Array()
	var idx := PackedInt32Array()
	for k in range(blades):
		var a := k * 2.39996 + rng.randf_range(-0.4, 0.4)
		var r := 0.105 * sqrt((k + 0.5) / blades)
		var foot := Vector3(cos(a) * r, 0.0, sin(a) * r)
		var out := Vector3(cos(a + rng.randf_range(-1.1, 1.1)), 0, sin(a + rng.randf_range(-1.1, 1.1))).normalized()
		var side := Vector3(-out.z, 0, out.x)
		var h := rng.randf_range(0.075, 0.150)
		var lean := rng.randf_range(0.15, 0.75)
		var r1 := rng.randf()
		var r2 := rng.randf()
		var b0 := v.size()
		for j in range(rows + 1):
			var t := float(j) / rows
			var c := foot + Vector3.UP * h * (t - 0.22 * lean * t * t) + out * h * lean * t * t * 0.85 - Vector3.UP * (0.012 if j == 0 else 0.0)
			var slope := (Vector3.UP * (1.0 - 0.44 * lean * t) + out * lean * t * 1.7).normalized()
			var n := side.cross(slope).normalized()
			var w := half * (1.0 - pow(t, 1.8)) * (0.9 + 0.35 * sin(t * PI))
			var ends := [-1.0, 1.0] if j < rows else [0.0]
			for s in ends:
				v.append(c + side * s * w)
				nn.append((n + side * s * 0.55).normalized())
				tt.append_array([side.x, side.y, side.z, 1.0])
				uv.append(Vector2(s, t))
				uv2.append(Vector2(r1, r2))
				cu.append_array([foot.x, foot.y, foot.z, w])
		for j in range(rows):
			var q := b0 + j * 2
			if j < rows - 1:
				idx.append_array([q, q + 2, q + 1, q + 1, q + 2, q + 3])
			else:
				idx.append_array([q, q + 2, q + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TANGENT] = tt
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = cu
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


## A few times a second: how much of each patch to draw, from how far it is.
func look(cam: Vector3, now: float, force := false) -> void:
	if now < next_look and not force:
		return
	next_look = now + 0.12
	for c in chunks:
		var node: MultiMeshInstance3D = c["node"]
		var kind: int = c["kind"]
		var d := cam.distance_to(c["at"])
		var far: float = FAR[kind] * lerpf(0.6, 1.0, amount)
		if d > far:
			node.visible = false
			c["shown"] = -1
			continue
		var share := 1.0
		var hi := false
		if kind == 0:
			# thick close by, thinner and wider with distance
			hi = d < 8.5 * amount
			if d > 4.0:
				share = lerpf(1.0, 0.42, smoothstep(4.0, 13.0, d))
				share = lerpf(share, 0.15, smoothstep(13.0, 30.0, d))
			share *= lerpf(0.55, 1.0, amount)
		share *= 1.0 - smoothstep(far * 0.80, far, d)
		var n := int(ceilf(c["n"] * minf(share * 1.02 + 0.02, 1.0)))
		if n == c["shown"] and hi == c["hi"]:
			continue
		c["shown"] = n
		node.visible = n > 0
		var mm := node.multimesh
		mm.visible_instance_count = n
		if kind == 0:
			if hi != c["hi"]:
				c["hi"] = hi
				mm.mesh = tuft_hi if hi else tuft_lo
			node.set_instance_shader_parameter("wide", clampf(1.0 / sqrt(maxf(share, 0.02)), 1.0, 3.2))
		node.set_instance_shader_parameter("vis", 2.0 if share >= 0.999 else share)
