class_name RealWater
extends Node3D
## REAL SCRAMBLE's pond: real water (you see through it, it bends what's
## under it, it reflects the sky and the trees, the wind and your hands make
## ripples), as deep as it looks, with fish that swim about and flee from you.
## At Christmas there's ice round the edge.

static var AT := Vector3(-14.6, 0.0, 0.4)
static var WATER_Y := -0.10
## its bed: a ball rolled along x (Pool.PLACES says what the numbers are;
## tools/real/make_map.py has the same): the old map's pond is a shallow one in
## this look, the new map's is the pool you swim in everywhere (build 93)
const OLD_BOWL := [-14.6, 0.4, 0.6, 4.0, 3.15]
static var BOWL_L := 0.6
static var BOWL_R := 4.0
static var BOWL_H := 3.15
## how far the water goes from the line the ball's rolled along
static var RIM := 2.33
const FISH := 11
const RINGS := 8

const WATER := """
shader_type spatial;
//MAPPED
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, shadows_disabled, depth_draw_always;
#ifdef MAPPED
// (build 94, the new map: see Pool) how deep, how far along the stream and
// across it, how far from the shore; where that picture is; how fast it runs
uniform sampler2D map : filter_linear, repeat_disable;
uniform vec4 map_at = vec4(0.0, 0.0, 1.0, 1.0);
uniform float speed = 1.7;
#endif
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 rings[8];
uniform vec3 daylight = vec3(1.0);
uniform vec3 at = vec3(0.0);
uniform float ice = 0.0;
// (half the straight part, the rim's roundness; how murky it is)
uniform vec2 size = vec2(0.6, 2.33);
uniform float murkier = 1.0;
uniform vec3 murk_col = vec3(0.016, 0.034, 0.018);
//LIB
//WIND
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
vec3 behind(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).x, 1.0);
	return v.xyz / v.w;
}
void fragment() {
	float g = gust_at(wp);
	vec2 d = wind_dir().xz;
	float t = real_wind.w;
	// how near the shore (1 at the water's edge)
	float e = length(vec2(max(abs(wp.x - at.x) - size.x, 0.0), wp.z - at.z)) / size.y;
	float fz = ice * smoothstep(0.56, 0.66, e + (n3(vec3(wp.xz * 0.23, 0.2)) - 0.5) * 0.9 + (n3(vec3(wp.xz * 1.1, 0.7)) - 0.5) * 0.22);
	// little waves, more of them in a gust
	vec2 sl = n3g(vec3(wp.xz * 0.42 - d * t * 0.075, t * 0.035)).xy * (0.035 + 0.13 * g);
	sl += n3g(vec3(wp.xz * 1.7 - d * t * 0.33, t * 0.09 + 0.3)).xy * (0.012 + 0.13 * g);
	float foam = 0.0;
#ifdef MAPPED
	vec4 m = texture(map, (wp.xz - map_at.xy) / map_at.zw);
	e = 1.0 - clamp(m.a, 0.0, 2.33) / 2.33;
	fz = ice * smoothstep(0.56, 0.66, e + (n3(vec3(wp.xz * 0.23, 0.2)) - 0.5) * 0.9 + (n3(vec3(wp.xz * 1.1, 0.7)) - 0.5) * 0.22);
	// the stream: everything on it moves along with it, white where it's
	// shallow and where it rubs along the stones
	float run = smoothstep(0.0, 1.6, m.g) * (1.0 - smoothstep(1.0, 1.9, abs(m.b)));
	if (run > 0.01) {
		vec2 p = vec2(m.b, m.g - t * speed);
		vec3 q1 = vec3(p * vec2(0.62, 0.24), t * 0.035);
		vec3 q2 = vec3(p * vec2(1.7, 0.66), t * 0.06 + 0.3);
		vec3 q3 = vec3(p * vec2(4.3, 1.9), t * 0.09 + 0.7);
		sl = mix(sl, n3g(q1).xy * 0.16 + n3g(q2).xy * 0.17 + n3g(q3).xy * 0.09, run);
		float streak = n3(q1) * 0.45 + n3(q2) * 0.35 + n3(q3) * 0.20;
		foam = run * smoothstep(0.62, 0.90, streak + (1.0 - smoothstep(0.0, 0.35, m.a)) * 0.08 + (1.0 - smoothstep(0.05, 0.50, m.r)) * 0.15) * 0.92;
	}
#endif
	// rings from hands, fish and falling things
	for (int i = 0; i < 8; i++) {
		if (rings[i].w > 0.0) {
			vec2 r = wp.xz - rings[i].xy;
			float ds = length(r);
			float x = ds - rings[i].z * 0.62;
			float w = exp(-x * x * 26.0) * exp(-rings[i].z * 1.15) * rings[i].w * smoothstep(0.0, 0.08, ds);
			sl += r / max(ds, 0.01) * cos(x * 42.0) * w * 0.55;
		}
	}
	sl *= 1.0 - fz;
	vec3 n = normalize(vec3(-sl.x, 1.0, -sl.y));
	bool under = !FRONT_FACING;
	vec3 vn = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 flat_n = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float dist = length(VERTEX);
	vec2 off = (vn - flat_n).xy * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * 0.30 / max(dist, 0.6);
	vec2 uv = clamp(SCREEN_UV + off, vec2(0.002), vec2(0.998));
	vec3 b = behind(uv, INV_PROJECTION_MATRIX);
	if (b.z > VERTEX.z - 0.01) {
		// (that's something in front of the water, not under it)
		uv = SCREEN_UV;
		b = behind(uv, INV_PROJECTION_MATRIX);
	}
	float path = max(length(b) - dist, 0.0);
	vec3 seen = texture(screen_tex, uv).rgb;
	float nv = clamp(dot(vn, VIEW), 0.0, 1.0);
	float fr = 0.02 + 0.98 * pow(1.0 - nv, 5.0);
	vec3 murk = murk_col * daylight;
	if (under) {
		// from below: the world above through a round window, dark round it
		float up = clamp(dot(-vn, VIEW), 0.0, 1.0);
		float win = smoothstep(0.62, 0.72, up);
		ALBEDO = vec3(0.0);
		EMISSION = mix(murk * 1.6, seen * vec3(0.75, 0.92, 0.80), win);
		ROUGHNESS = 0.05;
		SPECULAR = 0.2;
		NORMAL = -vn;
		ALPHA = 1.0;
	} else {
		vec3 thru = exp(-path * vec3(1.15, 0.52, 0.72) * murkier);
		vec3 c = seen * thru + murk * (1.0 - thru);
		float edge = smoothstep(0.0, 0.035, path);
		// ice: clear in places, white and cracked in others, snow blown over it
		float f1 = n3(vec3(wp.xz * 0.9, 0.4));
		float f2 = n3(vec3(wp.xz * 4.0, 0.1));
		float cr = abs(n3(vec3(wp.xz * 0.33, 0.55)) - n3(vec3(wp.xz * 0.35 + 0.4, 0.15)));
		float crack = smoothstep(0.012, 0.0, cr);
		float white = clamp(smoothstep(0.42, 0.66, f1 + (f2 - 0.5) * 0.35) + crack + smoothstep(0.82, 1.0, e) * 0.8, 0.0, 1.0);
		vec3 ic = mix(vec3(0.34, 0.47, 0.52), vec3(0.82, 0.88, 0.93), white);
		float ik = fz * mix(0.55, 0.96, white);
		ALBEDO = ic * ik;
		EMISSION = c * (1.0 - fr) * (1.0 - ik);
		ROUGHNESS = mix(0.018, mix(0.12, 0.6, white), fz);
		SPECULAR = mix(0.354, 0.42, fz);
		NORMAL = normalize(mix(vn, normalize(flat_n + (VIEW_MATRIX * vec4(n3g(vec3(wp.xz * 1.6, 0.3)) * 0.10, 0.0)).xyz), fz));
		AO = 1.0;
		ALPHA = max(edge, fz);
		ALBEDO = mix(ALBEDO, vec3(0.80, 0.86, 0.88), foam);
		EMISSION *= 1.0 - foam;
		ROUGHNESS = mix(ROUGHNESS, 0.55, foam);
		ALPHA = max(ALPHA, foam);
	}
}
"""

const FISH_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform sampler2D fish_a : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D fish_n : filter_linear_mipmap_anisotropic;
uniform vec3 daylight = vec3(1.0);
uniform float water_y = -0.10;
//LIB
varying vec4 me;	// its tail beat, how it's bending, which fish, how fast
varying vec3 op;
varying float deep;
void vertex() {
	me = INSTANCE_CUSTOM;
	op = VERTEX;
	// the body waves, the tail most; it curves into a turn
	float z = VERTEX.z + 0.5;
	float a = mix(0.012, 0.085, z * z) * (0.55 + me.w);
	float w = sin(me.x - z * 5.2) * a + me.y * (z - 0.35) * (z - 0.35) * 0.55;
	float dw = cos(me.x - z * 5.2) * -5.2 * a + me.y * (z - 0.35) * 1.1;
	VERTEX.x += w;
	float an = atan(dw);
	mat2 r = mat2(vec2(cos(an), -sin(an)), vec2(sin(an), cos(an)));
	NORMAL.xz = r * NORMAL.xz;
	TANGENT.xz = r * TANGENT.xz;
	// the side fins row
	float fin = smoothstep(0.075, 0.12, abs(op.x)) * smoothstep(0.1, -0.1, op.y);
	VERTEX.y += sin(me.x * 0.6 + sign(op.x)) * 0.03 * fin;
	deep = max(water_y - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y, 0.0);
}
void fragment() {
	vec3 c = texture(fish_a, UV).rgb;
	vec3 n = texture(fish_n, UV).rgb;
	float id = me.z;
	float g = lum(c);
	// some are koi: white with orange and black
	float koi = step(0.55, id);
	vec3 q = op * vec3(1.2, 1.2, 1.9) + id * 37.0;
	float p1 = smoothstep(0.50, 0.56, n3(q * 0.62));
	float p2 = smoothstep(0.62, 0.66, n3(q * 0.81 + 0.4));
	vec3 k = mix(vec3(0.84, 0.80, 0.74), vec3(0.86, 0.23, 0.035), max(p1, step(0.86, id)));
	k = mix(k, vec3(0.035, 0.035, 0.04), p2 * step(id, 0.80));
	c = mix(c * vec3(1.15, 1.05, 0.80), k * (0.45 + 2.3 * g), koi);
	// the light that gets down there
	c *= exp(-deep * vec3(0.95, 0.42, 0.55));
	ALBEDO = c;
	NORMAL_MAP = vec3(n.xy, 1.0);
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = clamp(n.b * 0.55, 0.12, 0.6);
	SPECULAR = 0.6;
	METALLIC = 0.18 * (1.0 - koi);
	BACKLIGHT = c * 0.15;
}
"""

var mat: ShaderMaterial
var fish_mat: ShaderMaterial
var probe: ReflectionProbe
var fish: Array = []
var fish_mm: MultiMesh
var snowy := false
var rng := RandomNumberGenerator.new()
## ripple rings: Vector4(x, z, how old, how strong)
var rings := PackedVector4Array()
## where hands and bodies were, to see them go in and out of the water
var was := {}
var drops: Array = []
var next_drop := 0
var next_rise := 4.0
var probe_t := 0.0
## RealWorld sets it: a splash or a plop was made (where, how hard)
var on_splash: Callable
var drop_fx: CPUParticles3D
var murky := false
var clear_fog := []
var level
var clear_water := false


## (before build) Which map's it is.
static func at_map(map: String) -> void:
	var p: Array = OLD_BOWL if map == "old" else Pool.PLACES[map]
	AT = Vector3(p[0], 0.0, p[1])
	BOWL_L = p[2]
	BOWL_R = p[3]
	BOWL_H = p[4]
	WATER_Y = -0.10 if map == "old" else Pool.TOP
	RIM = sqrt(BOWL_R * BOWL_R - (BOWL_H - WATER_Y) * (BOWL_H - WATER_Y))


func build(fish_mesh: Mesh, p_level, snow: bool) -> void:
	snowy = snow
	level = p_level
	clear_water = level.map != "old"
	rng.seed = 77
	rings.resize(RINGS)
	mat = RealLib.mat(WATER.replace("//MAPPED", "#define MAPPED") if clear_water else WATER, {}, {"at": AT, "ice": 1.0 if snow else 0.0, "size": Vector2(BOWL_L, RIM), "murkier": 0.30 if clear_water else 1.0,
		"murk_col": Vector3(0.012, 0.046, 0.054) if clear_water else Vector3(0.016, 0.034, 0.018)})
	mat.render_priority = -1
	if clear_water:
		mat.set_shader_parameter("map", ImageTexture.create_from_image(load(Pool.MAP_FILE)))
		mat.set_shader_parameter("map_at", Pool.pic_at)
		mat.set_shader_parameter("speed", Pool.speed)
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	# (the new map's: the pool and the stream in one piece, like the normal one)
	mi.mesh = _surface() if not clear_water else level.meshes["world_water"]
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1 | (1 << 11)
	add_child(mi)
	# what it reflects: the pond's surroundings, taken now and then
	probe = ReflectionProbe.new()
	probe.position = Vector3(AT.x, 1.3, AT.z)
	probe.size = Vector3(26, 9, 26)
	probe.box_projection = true
	probe.max_distance = 70.0
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	if "reflection_mask" in probe:
		probe.set("reflection_mask", 1 << 11)
	probe.cull_mask = Mirror.ALL_LAYERS & ~(1 << 11)
	add_child(probe)
	_make_fish(fish_mesh)
	for i in range(4):
		drops.append(_droplets())


## Its hollow and its water (off: the normal look's, see Pool). You float and
## swim in it the same way.
func set_deep(on: bool) -> void:
	if on:
		Pool.put([AT.x, AT.z, BOWL_L, BOWL_R, BOWL_H], WATER_Y, level.data["places"]["stream"] if clear_water else {})
		Pool.dig(level.phys)
	else:
		level.set_pool(true)


## The height of its bed (above 0: outside it).
static func bed(x: float, z: float) -> float:
	var q := Vector2(maxf(absf(x - AT.x) - BOWL_L, 0.0), z - AT.z).length()
	return BOWL_H - sqrt(BOWL_R * BOWL_R - q * q) if q < BOWL_R else 9.0


static func in_pond(p: Vector3) -> bool:
	return Pool.has(p)


## Your eyes are under (or out again): green and murky, you can't see far.
func murk(env: Environment, under: bool, light: Vector3) -> void:
	if under == murky and not under:
		return
	if under and not murky:
		clear_fog = [env.fog_density, env.fog_aerial_perspective, env.fog_sky_affect, env.fog_sun_scatter, env.fog_light_color, env.fog_light_energy]
		env.fog_density = 0.95 if not clear_water else 0.20
		env.fog_aerial_perspective = 0.0
		env.fog_sky_affect = 1.0
		env.fog_sun_scatter = 0.0
	murky = under
	if under:
		env.fog_light_color = Color(0.24, 0.42, 0.44) if snowy else (Color(0.13, 0.46, 0.52) if clear_water else Color(0.36, 0.52, 0.27))
		env.fog_light_energy = (0.20 if not clear_water else 0.34) * maxf(light.x * 0.3 + light.y * 0.6 + light.z * 0.1, 0.004)
	else:
		env.fog_density = clear_fog[0]
		env.fog_aerial_perspective = clear_fog[1]
		env.fog_sky_affect = clear_fog[2]
		env.fog_sun_scatter = clear_fog[3]
		env.fog_light_color = clear_fog[4]
		env.fog_light_energy = clear_fog[5]


func _surface() -> ArrayMesh:
	var wl := RIM
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var seg := 64
	var rows := 10
	v.append(Vector3(AT.x, WATER_Y, AT.z))
	n.append(Vector3.UP)
	for r in range(1, rows + 1):
		var k := float(r) / rows * 1.10
		for s in range(seg):
			var a := TAU * s / seg
			var sx := signf(cos(a)) * BOWL_L * minf(1.0, absf(cos(a)) * 1.6)
			v.append(Vector3(AT.x + (sx + cos(a) * wl) * k, WATER_Y, AT.z + sin(a) * wl * k))
			n.append(Vector3.UP)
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
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _make_fish(mesh: Mesh) -> void:
	fish_mat = RealLib.mat(FISH_SHADER, {"fish": "fish"}, {"water_y": WATER_Y})
	fish_mm = MultiMesh.new()
	fish_mm.transform_format = MultiMesh.TRANSFORM_3D
	fish_mm.use_custom_data = true
	fish_mm.mesh = mesh
	fish_mm.instance_count = FISH
	fish_mm.custom_aabb = AABB(AT + Vector3(-5, -3.5, -5), Vector3(10, 5, 10))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Fish"
	mi.multimesh = fish_mm
	mi.material_override = fish_mat
	add_child(mi)
	for i in range(FISH):
		var a := rng.randf() * TAU
		var p := AT + Vector3(cos(a) * 1.3, 0, sin(a) * 1.0)
		p.y = lerpf(bed(p.x, p.z) + 0.16, WATER_Y - 0.13, rng.randf())
		fish.append({"p": p, "yaw": rng.randf() * TAU, "v": 0.12, "go": p, "think": 0.0, "beat": rng.randf() * 6.0, "bend": 0.0,
			"len": rng.randf_range(0.20, 0.42), "id": (i + 0.5) / FISH, "scared": 0.0, "pitch": 0.0, "rise": 0.0})


## A ring spreads out from here.
func ring(x: float, z: float, k: float) -> void:
	var worst := 0
	for i in range(RINGS):
		if rings[i].w <= 0.0:
			worst = i
			break
		if rings[i].z > rings[worst].z:
			worst = i
	rings[worst] = Vector4(x, z, 0.0, k)


func _droplets() -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.emitting = false
	c.one_shot = true
	c.explosiveness = 0.92
	c.amount = 26
	c.lifetime = 0.7
	c.direction = Vector3.UP
	c.spread = 38.0
	c.gravity = Vector3(0, -9.8, 0)
	c.initial_velocity_min = 0.8
	c.initial_velocity_max = 2.6
	c.scale_amount_min = 0.4
	c.scale_amount_max = 1.0
	var sm := SphereMesh.new()
	sm.radius = 0.011
	sm.height = 0.026
	sm.radial_segments = 6
	sm.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.85, 0.9, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.03
	m.metallic_specular = 0.6
	sm.material = m
	c.mesh = sm
	add_child(c)
	return c


## Something hit the water: a ring, drops, and its sound.
func splash(p: Vector3, hard: float) -> void:
	ring(p.x, p.z, clampf(hard * 0.55, 0.15, 1.4))
	if hard > 0.5:
		var c: CPUParticles3D = drops[next_drop]
		next_drop = (next_drop + 1) % drops.size()
		c.global_position = Vector3(p.x, WATER_Y + 0.01, p.z)
		c.initial_velocity_max = clampf(hard * 1.25, 1.0, 4.5)
		c.initial_velocity_min = c.initial_velocity_max * 0.3
		c.amount = int(clampf(hard * 14.0, 8.0, 42.0))
		c.restart()
	for f in fish:
		if (f["p"] as Vector3).distance_to(p) < 1.6:
			f["scared"] = 1.4
			_flee(f, p)
	if on_splash.is_valid():
		on_splash.call(p, hard)


## A drop falls off a wet hand.
func drip(p: Vector3) -> void:
	if drop_fx == null:
		drop_fx = _droplets()
		drop_fx.amount = 2
		drop_fx.explosiveness = 0.6
		drop_fx.initial_velocity_min = 0.0
		drop_fx.initial_velocity_max = 0.15
		drop_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		drop_fx.emission_sphere_radius = 0.05
	drop_fx.global_position = p - Vector3(0, 0.06, 0)
	drop_fx.restart()


func _flee(f: Dictionary, from: Vector3) -> void:
	var a: Vector3 = f["p"] - from
	a.y = 0.0
	a = a.normalized() if a.length() > 0.01 else Vector3.RIGHT
	a = a.rotated(Vector3.UP, rng.randf_range(-0.7, 0.7))
	f["go"] = _inside((f["p"] as Vector3) + a * 1.5)
	f["think"] = rng.randf_range(0.6, 1.2)


## How far from the middle they go, along and across it.
static func _room() -> Vector2:
	return Vector2((BOWL_L + RIM) * 0.80, RIM * 0.77)


## The nearest spot a fish can be: off the bed, under the surface.
func _inside(p: Vector3) -> Vector3:
	var q := Vector2(p.x - AT.x, p.z - AT.z)
	var lim := 1.0
	var far := _room()
	q = Vector2(q.x / far.x, q.y / far.y)
	if q.length() > lim:
		q = q.normalized() * lim
	var x := AT.x + q.x * far.x
	var z := AT.z + q.y * far.y
	var lo := bed(x, z) + 0.12
	return Vector3(x, clampf(p.y, lo, maxf(lo, WATER_Y - 0.10)), z)


## `movers`: {who: where} for hands and bodies near it.
func update(dt: float, light: Vector3, movers: Dictionary, cam: Vector3) -> void:
	var near := cam.distance_to(AT) < 40.0
	mat.set_shader_parameter("daylight", light)
	fish_mat.set_shader_parameter("daylight", light)
	for i in range(RINGS):
		if rings[i].w > 0.0:
			rings[i].z += dt
			if rings[i].z > 4.0:
				rings[i].w = 0.0
	# in and out of the water
	for k in movers:
		var p: Vector3 = movers[k]
		if was.has(k):
			var o: Vector3 = was[k]
			var sp := (p - o).length() / maxf(dt, 0.001)
			if (bed(p.x, p.z) < WATER_Y or Pool.over(p.x, p.z)) and sp < 40.0:
				if (o.y - WATER_Y) * (p.y - WATER_Y) < 0.0 and sp > 0.35:
					splash(p, sp * 0.5)
				elif absf(p.y - WATER_Y) < 0.09 and sp > 0.25 and rng.randf() < dt * 7.0:
					ring(p.x, p.z, clampf(sp * 0.22, 0.08, 0.5))
			if p.y < 0.35 and sp > 0.8:
				for f in fish:
					if (f["p"] as Vector3).distance_to(p) < 0.85 and f["scared"] < 0.6:
						f["scared"] = 1.2
						_flee(f, p)
		was[k] = p
	mat.set_shader_parameter("rings", rings)
	if near:
		_swim(dt)
	# (the sun's moved on: look around the pond again)
	probe_t += dt
	if probe_t > 25.0 and near:
		probe_t = 0.0
		probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
		get_tree().create_timer(0.12).timeout.connect(func() -> void: probe.update_mode = ReflectionProbe.UPDATE_ONCE)


func _swim(dt: float) -> void:
	# now and then one comes up for a fly
	next_rise -= dt
	if next_rise < 0.0:
		next_rise = rng.randf_range(7.0, 18.0)
		var f: Dictionary = fish[rng.randi() % FISH]
		f["rise"] = 1.0
		var g := _inside(AT + Vector3(rng.randf_range(-1.6, 1.6), 0, rng.randf_range(-1.1, 1.1)))
		g.y = WATER_Y - 0.035
		f["go"] = g
		f["think"] = 6.0
	var slow := 0.55 if snowy else 1.0
	for i in range(FISH):
		var f: Dictionary = fish[i]
		var p: Vector3 = f["p"]
		f["think"] -= dt
		f["scared"] = maxf(f["scared"] - dt, 0.0)
		var go: Vector3 = f["go"]
		if f["think"] <= 0.0 or (p.distance_to(go) < 0.18 and f["rise"] <= 0.0):
			var far := _room()
			go = _inside(AT + Vector3(rng.randf_range(-far.x, far.x), rng.randf_range(BOWL_H - BOWL_R, -0.12), rng.randf_range(-far.y, far.y)))
			f["go"] = go
			f["rise"] = 0.0
			f["think"] = rng.randf_range(3.0, 8.0)
		if f["rise"] > 0.0 and p.distance_to(go) < 0.14:
			f["rise"] = 0.0
			f["think"] = 0.0
			ring(p.x, p.z, 0.35)
			if on_splash.is_valid():
				on_splash.call(p, 0.25)
		# turn towards it (and away from each other), the nose to -Z
		var to := go - p
		for o in fish:
			if o != f:
				var a: Vector3 = p - (o["p"] as Vector3)
				var l := a.length()
				if l < 0.32 and l > 0.001:
					to += a / l * (0.32 - l) * 2.4
		var want := atan2(-to.x, -to.z)
		var turn := wrapf(want - float(f["yaw"]), -PI, PI)
		var scared: float = f["scared"]
		var rate := (4.2 if scared > 0.0 else 1.25) * slow
		var step := clampf(turn, -rate * dt, rate * dt)
		f["yaw"] = wrapf(float(f["yaw"]) + step, -PI, PI)
		f["bend"] = lerpf(f["bend"], clampf(turn, -1.0, 1.0) * (1.3 if scared > 0.0 else 0.8), minf(1.0, dt * 4.0))
		var sp := (1.25 if scared > 0.0 else lerpf(0.10, 0.24, f["id"])) * slow
		if absf(turn) > 1.2 and scared <= 0.0:
			sp *= 0.45
		f["v"] = lerpf(f["v"], sp, minf(1.0, dt * (6.0 if scared > 0.0 else 1.2)))
		var v: float = f["v"]
		var fwd := Vector3(-sin(f["yaw"]), 0, -cos(f["yaw"]))
		var dy := clampf(go.y - p.y, -0.35 * v - 0.02, 0.35 * v + 0.02)
		p += (fwd * v + Vector3(0, dy, 0)) * dt
		var inside := _inside(p) if f["rise"] <= 0.0 else p
		p = p.lerp(inside, minf(1.0, dt * 5.0))
		f["p"] = p
		f["pitch"] = lerpf(f["pitch"], clampf(dy / maxf(v, 0.08), -0.5, 0.5), minf(1.0, dt * 3.0))
		f["beat"] = fposmod(float(f["beat"]) + dt * (3.2 + v * 17.0) * slow, TAU * 50.0)
		var b := Basis.from_euler(Vector3(f["pitch"], f["yaw"], 0.0)).scaled(Vector3.ONE * float(f["len"]))
		fish_mm.set_instance_transform(i, Transform3D(b, p))
		fish_mm.set_instance_custom_data(i, Color(f["beat"], f["bend"], f["id"], clampf(v * 1.3, 0.0, 1.0)))
