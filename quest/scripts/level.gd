class_name Level
extends Node3D
## Loads the exported level (geometry, colliders, nav graph) and builds the
## sky, lights, fog, cloud sea and lava.

const SKY_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 top_col : source_color = vec3(0.31, 0.525, 0.91);
uniform vec3 horizon_col : source_color = vec3(1.0, 0.784, 0.635);
uniform vec3 bottom_col : source_color = vec3(0.851, 0.608, 0.776);
uniform vec3 sun_col : source_color = vec3(1.0, 0.941, 0.784);
uniform vec3 sun_dir = vec3(-0.62, 0.42, 0.66);
uniform float night = 0.0;
// V2.0: soft high clouds drifting across (from the world's detail picture)
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float clouds = 1.0;
varying vec3 dir;
void vertex() { dir = VERTEX; }
void fragment() {
	vec3 d = normalize(dir);
	float h = d.y;
	vec3 c = h > 0.0 ? mix(horizon_col, top_col, pow(min(h * 1.4, 1.0), 0.55)) : mix(horizon_col, bottom_col, pow(min(-h * 2.0, 1.0), 0.6));
	float s = max(dot(d, normalize(sun_dir)), 0.0);
	if (h > 0.02 && clouds > 0.0) {
		vec2 cuv = d.xz / (h + 0.2) * 0.16 + vec2(TIME * 0.004, TIME * 0.0016);
		float cl = texture(detail, cuv).r * 0.72 + texture(detail, cuv * 2.6).g * 0.28;
		float a = smoothstep(0.5, 0.76, cl) * smoothstep(0.02, 0.3, h) * (1.0 - night) * 0.6 * clouds;
		vec3 lit = mix(vec3(1.0, 0.97, 0.96), sun_col, 0.25) + sun_col * pow(s, 8.0) * 0.35;
		c = mix(c, lit, a);
	}
	c += sun_col * (pow(s, 900.0) * 4.0 + pow(s, 24.0) * 0.5 + pow(s, 4.0) * 0.14);
	if (night > 0.0) {
		// night: deep blue, twinkling stars and a moon
		vec3 nc = h > 0.0 ? mix(vec3(0.07, 0.08, 0.2), vec3(0.012, 0.018, 0.06), pow(min(h * 1.4, 1.0), 0.55)) : mix(vec3(0.07, 0.08, 0.2), vec3(0.03, 0.025, 0.07), min(-h * 2.0, 1.0));
		vec3 cell = floor(d * 240.0);
		float r = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		nc += vec3(0.95, 0.95, 1.0) * step(0.9962, r) * smoothstep(-0.02, 0.2, h) * (0.55 + 0.45 * sin(TIME * 1.7 + r * 90.0));
		float m = max(dot(d, normalize(vec3(0.55, 0.5, -0.67))), 0.0);
		nc += vec3(0.88, 0.92, 1.0) * (smoothstep(0.99935, 0.9996, m) * 1.5 + pow(m, 80.0) * 0.16);
		c = mix(c, nc, night);
	}
	ALBEDO = c;
}
"""

const LAVA_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform vec3 col_a : source_color = vec3(1.0, 0.29, 0.07);
uniform vec3 col_b : source_color = vec3(1.0, 0.827, 0.302);
uniform vec3 col_c : source_color = vec3(0.525, 0.078, 0.0);
varying vec2 w;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), u.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), u.x), u.y);
}
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	vec2 p = w * 0.22;
	float t = TIME * 0.3;
	float a = n(p + vec2(t, -t * 0.7)) * 0.6 + n(p * 2.3 - vec2(t * 1.3, t)) * 0.4;
	float crack = 1.0 - smoothstep(0.0, 0.06, abs(a - 0.5));
	vec3 c = mix(col_c, col_a, smoothstep(0.2, 0.75, a));
	c = mix(c, col_b, clamp(crack * 0.9 + pow(a, 5.0), 0.0, 1.0));
	ALBEDO = c;
}
"""

## (build 89) which map: "old" (there from the start, until the Christmas
## ending) or "new" (made by tools/map2, from then on)
var map := "old"
const NEW_MAP := "res://data/map2/"
var data: Dictionary
## Christmas season look (snow) and a lighter version for the Quest 2
var xmas := false
var water_mat: ShaderMaterial
## (build 93) the water you can swim in
var pool := Pool.new()
var low_end := false
var meshes := {}
## world_solid's triangles (3 verts each), kept for the pickaxe's rock lookups
var solid_verts := PackedVector3Array()
var solid_norms := PackedVector3Array()
var wreck: Wreck
var wreck_ms := 0.0
var solid_cols := PackedColorArray()
var phys := Phys.new()
var nav := Nav.new()
var spawn := Vector3(0, 1.5, 17.5)
var sun_dir := Vector3(-0.62, 0.42, 0.66).normalized()
var env: Environment
var sky: MeshInstance3D
var lava: MeshInstance3D
var lava_y := -40.0
var ground_fill: DirectionalLight3D
var sun: DirectionalLight3D
var sky_fill: DirectionalLight3D
var sky_mat: ShaderMaterial
var glow_mat: ShaderMaterial
var cloud_mat: StandardMaterial3D
var sea_mat: StandardMaterial3D
var fireflies: MultiMeshInstance3D
## 0 = day, 1 = night
var night := 0.0
## (build 86) you're on the island after the ending: only it and the sky, no
## fireflies, no light from the lava of the map below
var bare := false
var lava_k := 0.0

## Lantern mushrooms and crystals: their own colours, glowing brighter at night.
const GLOW_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform float glow = 0.0;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	EMISSION = vec3(0.066, 0.066, 0.16) + COLOR.rgb * glow;
}
"""
## Fireflies: one multimesh of tiny glowing dots that drift, blink and wrap
## around wherever you are, so there are always some near you at night.
## V2.0: world-space detail on everything (from data/detail.png): bigger soft
## patches, fine grain, and little flowers dotted in the grass
const DETAIL_PIC := "res://data/detail.png"
## (build 82) FIN's SHARK FIN hat: his model's fin, gray-blue, in the fuzz
## body's space like the other hats
const SHARK_FIN_MESH := "res://data/shark_fin.res"
## (SteamVR copy) every part of the map gets its own texture (made by
## tools/make_textures.py): ten tileable tint pictures in one texture array
## (grass, leaves, bark, dirt, planks, stone, path stones, sand, mushroom
## cap, mushroom stem), and which one each triangle of the map gets (from
## what it's part of and its color). The class rides in the vertex color's
## alpha: 0.5 + (class + 0.5) / 64 (class 15: no texture). Off with the
## STEAMVR tab's TEXTURES.
const WORLD_TEX := "res://data/tex/world_tex.png"
const WORLD_CLASSES := "res://data/tex/world_classes.bin"
const TEX_FN := """// (SteamVR copy) the map's textures: a tint on each part's own color
uniform sampler2DArray world_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_on = 1.0;
uniform float BUMP_K = 6.0;
const float TEX_SCALE[10] = {0.9, 0.8, 0.7, 0.45, 0.42, 0.4, 0.55, 0.5, 0.8, 0.9};
int tex_class(vec3 c, float a, vec3 wn) {
	int cls = -1;
	if (a > 0.5 && a < 0.74) {
		cls = int((a - 0.5) * 64.0);
	} else if (a > 0.99 || a < 0.01) {
		// (anything else on the map's material, like the mine island: by color)
		bool green = c.g > c.r * 1.08 && c.g > c.b * 1.08;
		float mx = max(c.r, max(c.g, c.b));
		float mn = min(c.r, min(c.g, c.b));
		float sat = mx > 0.0 ? (mx - mn) / mx : 0.0;
		if (green && wn.y > 0.5) {
			cls = 0;
		} else if (c.r > c.b * 1.3 && c.r >= c.g && mx < 0.45) {
			cls = 3;
		} else if (sat < 0.3 && mx < 0.9) {
			cls = 5;
		}
	}
	return (cls < 0 || cls > 9) ? -1 : cls;
}
vec3 textured(vec3 c, float a, vec3 wn, vec3 wp) {
	vec2 uv = detail_uv(wp, wn);
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	if (tex_on < 0.5) {
		return c;
	}
	int cls = tex_class(c, a, wn);
	if (cls < 0) {
		return c;
	}
	float k = TEX_SCALE[cls];
	vec3 t = textureGrad(world_tex, vec3(uv * k, float(cls)), dx * k, dy * k).rgb;
	return c * t * 2.0;
}
// (MORE REALISTIC SHADERS) each texture's bumps (from its own light and
// dark), and how rough or shiny it is (the mushroom caps shine)
const float TEX_BUMP[10] = {0.5, 0.7, 1.0, 0.6, 0.8, 1.0, 1.1, 0.25, 0.35, 0.4};
const float TEX_ROUGH[10] = {0.85, 0.55, 0.9, 0.95, 0.72, 0.68, 0.75, 0.95, 0.32, 0.7};
vec3 textured_hi(vec3 c, float a, vec3 wn, vec3 wp, out vec3 bn, out float rough) {
	bn = wn;
	rough = 0.85;
	vec2 uv = detail_uv(wp, wn);
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	if (tex_on < 0.5) {
		return c;
	}
	int cls = tex_class(c, a, wn);
	if (cls < 0) {
		return c;
	}
	float k = TEX_SCALE[cls];
	vec2 tu = uv * k;
	float layer = float(cls);
	vec3 t = textureGrad(world_tex, vec3(tu, layer), dx * k, dy * k).rgb;
	float e = 1.0 / 256.0;
	float h0 = dot(t, vec3(0.3333));
	float hu = dot(textureGrad(world_tex, vec3(tu + vec2(e, 0.0), layer), dx * k, dy * k).rgb, vec3(0.3333));
	float hv = dot(textureGrad(world_tex, vec3(tu + vec2(0.0, e), layer), dx * k, dy * k).rgb, vec3(0.3333));
	vec3 aw = abs(wn);
	vec3 ta = vec3(1.0, 0.0, 0.0);
	vec3 tb = vec3(0.0, 0.0, 1.0);
	if (aw.y <= 0.6) {
		ta = aw.x > aw.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		tb = vec3(0.0, 1.0, 0.0);
	}
	bn = normalize(wn - ((hu - h0) * ta + (hv - h0) * tb) * TEX_BUMP[cls] * BUMP_K);
	rough = TEX_ROUGH[cls];
	return c * t * 2.0;
}
"""
const DETAIL_FN := """// V2.0: patches, grain and meadow flowers, in world space
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float detail_k = 1.0;
vec2 detail_uv(vec3 wp, vec3 wn) {
	vec3 a = abs(wn);
	return a.y > 0.6 ? wp.xz : (a.x > a.z ? wp.zy : wp.xy);
}
vec3 detailed(vec3 c, vec3 wn, vec3 wp, bool flowers) {
	vec2 uv = detail_uv(wp, wn);
	float big = texture(detail, uv * 0.045).r;
	float fine = texture(detail, uv * 0.55).g;
	bool green = c.g > c.r * 1.08 && c.g > c.b * 1.08;
	float k = (green ? 0.34 : 0.17) * detail_k;
	c *= 1.0 + (big - 0.5) * k * 1.4 + (fine - 0.5) * k;
	if (flowers && green && wn.y > 0.75) {
		float f = texture(detail, uv * 0.2).b;
		float pick = texture(detail, uv * 0.013 + vec2(0.37, 0.71)).g;
		vec3 petal = pick > 0.56 ? vec3(1.0, 0.93, 0.45) : (pick > 0.46 ? vec3(1.0, 0.68, 0.86) : vec3(0.98, 0.98, 1.0));
		c = mix(c, petal, smoothstep(0.5, 0.68, f) * detail_k);
	}
	return c;
}
"""
## (build 90) The lamps shine at night: where their light falls on the new map
## is a little 3D picture (tools/map2/light.mjs works it out, with shadows), and
## all it takes is looking it up: real lights would be far too much for a
## Quest. (Looked up a bit in front of a wall, so what's behind it stays dark.)
const LAMP_FN := """
uniform sampler3D lamps : filter_linear, repeat_disable;
uniform vec3 lamps_at = vec3(0.0);
uniform vec3 lamps_size = vec3(1.0);
uniform float lamps_on = 0.0;
vec3 lamp_light(vec3 c, vec3 wn, vec3 wp) {
	if (lamps_on <= 0.0) {
		return vec3(0.0);
	}
	vec3 q = texture(lamps, (wp + wn * 0.35 - lamps_at) / lamps_size).rgb;
	return c * q * q * 2.0 * lamps_on;
}
"""
const WORLD_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
%s
void fragment() {
	ALBEDO = detailed(COLOR.rgb, normalize(wnorm), wpos, true);
	ROUGHNESS = 1.0;
	EMISSION = lamp_light(ALBEDO, normalize(wnorm), wpos);
}
"""
## (build 90) things built by the game that the lamps shine on (the boards'
## frames): their own colors, plain light
const LIT_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
%s
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	EMISSION = lamp_light(ALBEDO, normalize(wnorm), wpos);
}
"""
## where the lamps' light is, how much they shine now (0 by day), and every
## look they shine on
static var lamps_tex: Texture3D = null
static var lamps_box := AABB(Vector3.ZERO, Vector3.ONE)
static var lamps_k := 0.0
static var lamp_mats: Array = []
static var lit_mat: ShaderMaterial = null


## This look is lit by the lamps from now on.
static func under_lamps(m: ShaderMaterial) -> ShaderMaterial:
	lamp_mats.append(weakref(m))
	_tell_lamps(m)
	return m


static func _tell_lamps(m: ShaderMaterial) -> void:
	m.set_shader_parameter("lamps", lamps_tex)
	m.set_shader_parameter("lamps_at", lamps_box.position)
	m.set_shader_parameter("lamps_size", lamps_box.size)
	m.set_shader_parameter("lamps_on", lamps_k if lamps_tex else 0.0)


static func set_lamps(k: float) -> void:
	lamps_k = k
	for w in lamp_mats:
		var m = (w as WeakRef).get_ref()
		if m != null:
			(m as ShaderMaterial).set_shader_parameter("lamps_on", k if lamps_tex else 0.0)


## The look of the boards' frames (one for all of them).
static func lit() -> ShaderMaterial:
	if lit_mat == null:
		lit_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = LIT_SHADER % LAMP_FN
		lit_mat.shader = sh
		under_lamps(lit_mat)
	return lit_mat


## The map's lamps' light, as pictures one behind the other (this part can be
## done in the background).
static func read_lamps(p_data: Dictionary) -> Array[Image]:
	var out: Array[Image] = []
	if not p_data.has("light"):
		return out
	var n: Array = p_data["light"]["n"]
	var w := int(n[0])
	var h := int(n[1])
	var one := w * h * 4
	var f := FileAccess.open_compressed(NEW_MAP + "light.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return out
	for z in range(int(n[2])):
		var b := f.get_buffer(one)
		if b.size() != one:
			return []
		out.append(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, b))
	return out


## The map's lamps (none on the old map).
func _find_lamps(pics: Array[Image] = []) -> void:
	lamps_tex = null
	if map == "new" and data.has("light"):
		if pics.is_empty():
			pics = read_lamps(data)
		if not pics.is_empty():
			var t := ImageTexture3D.new()
			if t.create(Image.FORMAT_RGBA8, pics[0].get_width(), pics[0].get_height(), pics.size(), false, pics) == OK:
				lamps_tex = t
				var at: Array = data["light"]["at"]
				lamps_box = AABB(Vector3(at[0], at[1], at[2]), Vector3(pics[0].get_width(), pics[0].get_height(), pics.size()) * float(data["light"]["cell"]))
	var there := []
	for w in lamp_mats:
		var m = (w as WeakRef).get_ref()
		if m != null:
			there.append(w)
			_tell_lamps(m)
	lamp_mats = there
var detail_tex: Texture2D
var world_mat: ShaderMaterial
## (SteamVR copy) the map has its textures (set before build()), they're on,
## and every material that draws them
var textured := false
var textures_on := true
var tex_mats: Array = []
## (SteamVR copy) MORE REALISTIC SHADERS on, and each material's two shaders
## {material: [as it is, realistic]}
var realistic := false
var tex_codes := {}
## Christmas season: the whole map under snow
## (build 89) Running water: a stream over the ground (UV2.x 0), a waterfall
## (1), one falling off the island into the sky (2: it fades away). UV: across
## it, and how many meters along.
const FLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float night = 0.0;
// (the ERROR world: it stands still, dark and gray)
uniform float dead = 0.0;
varying float kind;
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), u.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), u.x), u.y);
}
void vertex() { kind = UV2.x; }
void fragment() {
	float fall = step(0.5, kind);
	float speed = mix(1.1, 4.2, fall);
	vec2 p = vec2(UV.x * mix(3.0, 7.0, fall), UV.y * mix(1.6, 0.55, fall) - TIME * (1.0 - dead) * speed * mix(1.6, 0.55, fall));
	float a = n2(p) * 0.6 + n2(p * vec2(2.3, 2.1) + 7.7) * 0.4;
	float edge = min(UV.x, 1.0 - UV.x) * 2.0;
	vec3 deep = vec3(0.10, 0.42, 0.66);
	vec3 light = vec3(0.42, 0.78, 0.93);
	vec3 c = mix(deep, light, smoothstep(0.25, 0.75, a));
	float foam = smoothstep(0.64, 0.80, a + (1.0 - smoothstep(0.0, 0.35, edge)) * 0.22 + fall * 0.08);
	c = mix(c, vec3(0.93, 0.98, 1.0), foam * mix(0.55, 0.85, fall));
	c *= mix(1.0, 0.32, night);
	c = mix(c, vec3(dot(c, vec3(0.08, 0.14, 0.05))) + vec3(0.012, 0.0, 0.0), dead);
	float gone = step(1.5, kind) * smoothstep(3.0, 14.5, UV.y);
	ALBEDO = c;
	ALPHA = mix(0.78, 0.86, fall) * smoothstep(0.0, 0.10, edge) * (1.0 - gone);
}
"""
var flow_mat: ShaderMaterial
const SNOW_FN := """// Christmas: grass and leaves turn white, and snow sits on whatever faces up
vec3 snowy(vec3 c, vec3 wn, vec3 wp) {
	bool green = c.g > c.r * 1.08 && c.g > c.b * 1.08;
	float n = fract(sin(dot(floor(wp * 4.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float up = smoothstep(0.5, 0.75, wn.y + (n - 0.5) * 0.2);
	vec3 flake = vec3(0.86, 0.9, 0.97) * (0.92 + 0.08 * n);
	return mix(c, flake, green ? 1.0 : up);
}
"""
const SNOW_WORLD_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
%s
%s
void fragment() {
	vec3 n = normalize(wnorm);
	vec3 base = detailed(COLOR.rgb, n, wpos, false);
	vec3 c = snowy(base, n, wpos);
	// V2.0: the snow sparkles (the glints move as you do)
	float on_snow = smoothstep(0.74, 0.82, min(c.r, min(c.g, c.b)));
	vec2 suv = detail_uv(wpos, n);
	// soft drifts in the snow, and glints that twinkle as you move
	c *= 1.0 + (texture(detail, suv * 0.05).r - 0.5) * 0.12 * on_snow * detail_k;
	float tw = texture(detail, suv * 0.3 + CAMERA_POSITION_WORLD.xz * 0.06).b;
	c = mix(c, vec3(1.3, 1.3, 1.35), smoothstep(0.62, 0.85, tw) * on_snow * detail_k);
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
"""
## ...and snowflakes falling all around you
const SNOWFALL_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec3 box = vec3(30.0, 14.0, 30.0);
varying float fade;
void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	float t = TIME;
	vec3 fall = vec3(sin(t * 0.5 + seed.x * 30.0) * 0.6, -t * (0.9 + seed.y * 0.6), cos(t * 0.4 + seed.z * 40.0) * 0.6);
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 rel = mod(seed * box + fall - cam + box * 0.5, box) - box * 0.5;
	fade = 1.0 - smoothstep(10.0, 14.0, length(rel.xz));
	vec4 vc = VIEW_MATRIX * vec4(cam + rel, 1.0);
	vc.xy += VERTEX.xy * 0.075;
	POSITION = PROJECTION_MATRIX * vc;
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(1.0);
	ALPHA = smoothstep(1.0, 0.25, r) * 0.9 * fade;
}
"""
var snowfall: MultiMeshInstance3D

const FIREFLY_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float night = 0.0;
uniform vec3 box = vec3(26.0, 9.0, 26.0);
varying float glow;
void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	float t = TIME;
	vec3 drift = vec3(sin(t * 0.31 + seed.x * 40.0), sin(t * 0.47 + seed.y * 30.0) * 0.6, cos(t * 0.27 + seed.z * 50.0)) * 1.6;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 rel = mod(seed * box + drift - cam + box * 0.5, box) - box * 0.5;
	float blink = 0.5 + 0.5 * sin(t * (1.4 + seed.x * 2.2) + seed.z * 20.0);
	glow = night * smoothstep(0.1, 1.0, blink) * (1.0 - smoothstep(9.0, 13.0, length(rel.xz)));
	vec4 vc = VIEW_MATRIX * vec4(cam + rel, 1.0);
	vc.xy += VERTEX.xy * 0.16;
	POSITION = PROJECTION_MATRIX * vc;
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float a = smoothstep(1.0, 0.0, r);
	ALBEDO = vec3(0.8, 1.0, 0.4) * (a * a * 1.3 + smoothstep(0.3, 0.0, r) * 1.5) * glow;
}
"""
var load_ms := 0


func build() -> void:
	var t0 := Time.get_ticks_msec()
	for s in build_steps():
		(s as Callable).call()
	load_ms = Time.get_ticks_msec() - t0


## (build 90) The map's list and its lamps' light: can be read in the
## background, before build().
var read := {}
var read_pics: Array[Image] = []


func read_ahead() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/level.json" if map == "old" else "res://data/level2.json"))
	read_pics = read_lamps(d)
	read = d


## The looks (fuzzes, hats and all): the start's loading screen has you on it.
func load_looks() -> void:
	if meshes.is_empty():
		_load_meshes()
		_build_christmas_meshes()
		# (build 82) FIN's SHARK FIN (from his model, already in the body's space)
		meshes["hatonly_" + Vents.SHARK_FIN] = load(SHARK_FIN_MESH)
		set_new_hats(map == "new")


## The map, a piece at a time.
func build_steps() -> Array:
	return [
		func() -> void:
			Net.on_new = map == "new"
			if read.is_empty():
				read_ahead()
			data = read
			read = {}
			phys.load_level(data)
			set_pool(true),
		func() -> void:
			nav.load_level(data)
			if map == "old":
				nav.round_the_pool()
			var sp: Array = data["spawn"]
			spawn = Vector3(sp[0], sp[1], sp[2])
			var sd: Array = data["sunDir"]
			sun_dir = Vector3(sd[0], sd[1], sd[2]).normalized(),
		load_looks,
		func() -> void:
			if map == "new":
				_load_new_map(),
		_build_static,
		_build_environment,
	]


func _load_meshes() -> void:
	var header: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/meshes.json"))
	var bytes := FileAccess.get_file_as_bytes("res://data/meshes.bin")
	for h in header:
		if map == "new" and String(h["name"]).begins_with("world_"):
			continue
		var cnt := int(h["n"])
		var off := int(h["off"])
		var pa := bytes.slice(off, off + cnt * 12).to_float32_array()
		var na := bytes.slice(off + cnt * 12, off + cnt * 24).to_float32_array()
		var ca := bytes.slice(off + cnt * 24, off + cnt * 36).to_float32_array()
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var cols := PackedColorArray()
		verts.resize(cnt)
		norms.resize(cnt)
		cols.resize(cnt)
		# (SteamVR copy) which texture each triangle of the map gets
		var cls := PackedByteArray()
		if textured and String(h["name"]) == "world_solid":
			cls = FileAccess.get_file_as_bytes(WORLD_CLASSES)
			if cls.size() * 3 != cnt:
				cls = PackedByteArray()
		if cls.is_empty():
			for i in range(cnt):
				var j := i * 3
				verts[i] = Vector3(pa[j], pa[j + 1], pa[j + 2])
				norms[i] = Vector3(na[j], na[j + 1], na[j + 2])
				cols[i] = Color(ca[j], ca[j + 1], ca[j + 2])
		else:
			var alphas := PackedFloat32Array()
			alphas.resize(256)
			for c in range(256):
				alphas[c] = 0.5 + (float(mini(c, 15)) + 0.5) / 64.0
			for i in range(cnt):
				var j := i * 3
				verts[i] = Vector3(pa[j], pa[j + 1], pa[j + 2])
				norms[i] = Vector3(na[j], na[j + 1], na[j + 2])
				cols[i] = Color(ca[j], ca[j + 1], ca[j + 2], alphas[cls[i / 3]])
		if String(h["name"]) == "world_solid":
			_dig_old_pond(verts, norms, cols, not cls.is_empty())
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes[String(h["name"])] = am
		if String(h["name"]) == "world_solid":
			solid_verts = verts
			solid_norms = norms
			solid_cols = cols
		elif String(h["name"]).begins_with("hat_"):
			_split_hat(String(h["name"]).substr(4), verts, norms, cols)
	# V2.0: the new fuzz (body, eyes, mouth, paws, arms with elbows) over the
	# old web models (the old "mouth" stays: it's not used for the fuzz any more)
	var fm := FuzzModel.meshes()
	for k in fm:
		meshes[k] = fm[k]
	meshes["player_mitt"] = fm["player_mitt_r"]


## (build 93) The old map's pond is a pool you can swim in: its ground gets the
## hole (tools/dig_old_pond.mjs worked it out: which triangles go, and the ones
## round the hole, which come last, so every other piece keeps its number).
func _dig_old_pond(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, classes: bool) -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/old_pool.json"))
	for t in d["gone"]:
		for k in range(1, 3):
			verts[int(t) * 3 + k] = verts[int(t) * 3]
	for i in range(d["ring"].size()):
		var q: Array = d["ring"][i]
		var c: Array = d["cols"][i]
		var up := (float(q[2]) - float(q[0])) * (float(q[5]) - float(q[1])) - (float(q[3]) - float(q[1])) * (float(q[4]) - float(q[0])) > 0.0
		for k in ([0, 1, 2] if up else [0, 2, 1]):
			verts.append(Vector3(q[k * 2], 0.0, q[k * 2 + 1]))
			norms.append(Vector3.UP)
			cols.append(Color(c[0], c[1], c[2], 0.5 + 0.5 / 64.0 if classes else 1.0))


## (build 93) The pool's water and the hole it's in (off: flat ground, like it
## was: the ending's white map).
func set_pool(there: bool) -> void:
	Pool.put(Pool.PLACES[map] if there else [], Pool.TOP, data["places"]["stream"] if map == "new" else {})
	Pool.dig(phys)
	pool.tell()


## (build 89) Where something stands on the new map (on the floor), and which
## way it faces.
func place(n: String) -> Transform3D:
	return spot(data, n)


## Where the tutorial's elevator lets you out: over the spawn, or in front of
## the house if that has a roof over it.
func drop_spot() -> Vector3:
	return place("drop").origin if map == "new" else spawn


static func spot(d: Dictionary, n: String) -> Transform3D:
	var p: Array = d["places"][n]
	return Transform3D(Basis(Vector3.UP, float(p[3]) if p.size() > 3 else 0.0), Vector3(p[0], p[1], p[2]))


## (build 89) The new map's meshes come ready-made.
func _load_new_map() -> void:
	for n in NextMap.FILES:
		meshes["world_" + n] = load(NEW_MAP + n + ".res")
	_keep_solid()


func _keep_solid() -> void:
	var arr := (meshes["world_solid"] as ArrayMesh).surface_get_arrays(0)
	solid_verts = arr[Mesh.ARRAY_VERTEX]
	solid_norms = arr[Mesh.ARRAY_NORMAL]
	solid_cols = arr[Mesh.ARRAY_COLOR]


## (build 89) Another map while the game runs (NextMap): first what you see...
func switch_meshes(ready: Dictionary) -> void:
	for n in ready:
		meshes[n] = ready[n]
	_keep_solid()
	_static_nodes()


## ...then what's solid, the bots' paths and where things are. The main island
## (the first KEEP colliders) is the same on both maps.
const KEEP := 2
var col_shift := 0


func switch_map(to: String, p_data: Dictionary, lamp_pics: Array[Image] = []) -> void:
	var was_hard := hard_on
	set_hard(true)
	map = to
	Net.on_new = map == "new"
	data = p_data
	col_shift = phys.switch_level(data, KEEP)
	set_pool(true)
	nav.load_level(data)
	for o in data.get("objects", []):
		o["c"][0] = _col(int(o["c"][0]))
	var sp: Array = data["spawn"]
	spawn = Vector3(sp[0], sp[1], sp[2])
	_find_lamps(lamp_pics)
	_new_map_extras()
	hard_cols = PackedInt32Array()
	hard_nodes = PackedInt32Array()
	hard_y = PackedFloat64Array()
	hard_on = true
	_find_hard_clouds()
	set_hard(was_hard)


## A collider's number, from its place in the map's own list.
func _col(i: int) -> int:
	return i if i < KEEP else i + col_shift


## Christmas cosmetics (built every time, so owned ones work all year): a
## Santa hat and a candy cane sticking up from the head, in body space like
## the shrmonks' hats.
func _build_christmas_meshes() -> void:
	var red := Color("#d62828")
	var white := Color("#f8f9fa")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.25
	cone.height = 0.36
	cone.radial_segments = 14
	var cx := Transform3D(Basis(Vector3.RIGHT, -0.4), Vector3(0, 0.45, -0.05))
	_add_prim(st, cone, cx, red)
	var band := TorusMesh.new()
	band.inner_radius = 0.21
	band.outer_radius = 0.31
	band.rings = 18
	band.ring_segments = 8
	_add_prim(st, band, Transform3D(Basis(), Vector3(0, 0.29, -0.01)), white)
	var pom := SphereMesh.new()
	pom.radius = 0.06
	pom.height = 0.12
	pom.radial_segments = 10
	pom.rings = 6
	_add_prim(st, pom, Transform3D(Basis(), cx * Vector3(0, 0.19, 0)), white)
	meshes["hatonly_santa"] = st.commit()
	# candy cane: red and white bands up a stick, then round the hook
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := PackedVector3Array()
	for i in range(7):
		pts.append(Vector3(0, 0.3 + i * 0.05, 0))
	var c := Vector3(0.075, 0.6, 0)
	for i in range(1, 9):
		var a := PI - i * (PI + 0.5) / 8.0
		pts.append(c + Vector3(cos(a), sin(a), 0) * 0.075)
	var tilt := Transform3D(Basis(Vector3.FORWARD, 0.22), Vector3(0.05, 0.0, 0.0))
	for i in range(pts.size() - 1):
		var a: Vector3 = tilt * pts[i]
		var b: Vector3 = tilt * pts[i + 1]
		var seg := CylinderMesh.new()
		seg.top_radius = 0.03
		seg.bottom_radius = 0.03
		seg.height = a.distance_to(b) + 0.012
		seg.radial_segments = 10
		seg.rings = 1
		var d := (b - a).normalized()
		_add_prim(st2, seg, Transform3D(Basis(Quaternion(Vector3.UP, d)), (a + b) * 0.5), red if i % 2 == 0 else white)
	meshes["hatonly_candycane"] = st2.commit()


func _add_prim(st: SurfaceTool, prim: PrimitiveMesh, xf: Transform3D, color: Color) -> void:
	var arr := prim.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in idx:
		st.set_color(color)
		st.set_normal((xf.basis * n[i]).normalized())
		st.add_vertex(xf * v[i])


## The shrmonks' hat models carry their mouth too. Split them so a hat can be
## shown on its own (shop cards, the player) and the mouth worn without a hat.
func _split_hat(id: String, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var parts := [[PackedVector3Array(), PackedVector3Array(), PackedColorArray()], [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]]
	for t in range(verts.size() / 3):
		var cy := (verts[t * 3].y + verts[t * 3 + 1].y + verts[t * 3 + 2].y) / 3.0
		var part: Array = parts[1 if cy < 0.0 else 0]
		for k in range(3):
			part[0].append(verts[t * 3 + k])
			part[1].append(norms[t * 3 + k])
			part[2].append(cols[t * 3 + k])
	for i in range(2):
		if i == 1 and meshes.has("mouth"):
			break
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = parts[i][0]
		arrays[Mesh.ARRAY_NORMAL] = parts[i][1]
		arrays[Mesh.ARRAY_COLOR] = parts[i][2]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes["hatonly_" + id if i == 0 else "mouth"] = am


## (build 91) The new map has new hats (tools/hats makes them): every one is a
## single solid thing now. The shroom hat is still the same one, only bigger.
## The old map keeps the old hats.
const HAT_FILES := "res://data/hats/"
const NEW_HATS := ["horns", "tuft", "leaf", "bow", "antenna", "santa", "candycane"]
const SHROOM_BIGGER := 1.22
## their colors, how glossy (UV.x) and how much light of their own (UV.y);
## tint: a role's cap is made in white
const HAT_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
uniform vec3 tint : source_color = vec3(1.0);
void fragment() {
	// (at the very edge of a thin triangle these can go past their ends: below
	// 0 the power below is nonsense, a black dot, and far over 1 it's a glare)
	vec3 c = pow(clamp(COLOR.rgb, 0.0, 1.0), vec3(2.2)) * tint;
	vec2 s = clamp(UV, 0.0, 1.0);
	// (and at a hair's tip, where every side meets, "outwards" can be nothing)
	vec3 n = dot(NORMAL, NORMAL) > 0.5 ? NORMAL : VIEW;
	NORMAL = n;
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = c * (1.0 + 0.35 * edge);
	ROUGHNESS = mix(0.95, 0.24, s.x);
	SPECULAR = mix(0.05, 0.55, s.x);
	EMISSION = c * (0.05 + s.y * 0.9);
}
"""
static var hat_shader: Shader
static var hat_plain: ShaderMaterial
## the old map's hats, while the new ones are on
var old_hats := {}


static func hat_mat(tint := Color.WHITE) -> ShaderMaterial:
	if hat_shader == null:
		hat_shader = Shader.new()
		hat_shader.code = HAT_SHADER
	if tint == Color.WHITE and hat_plain:
		return hat_plain
	var m := ShaderMaterial.new()
	m.shader = hat_shader
	m.set_shader_parameter("tint", tint)
	if tint == Color.WHITE:
		hat_plain = m
	return m


## The same, see-through: for someone who's away.
static var hat_see: ShaderMaterial


static func hat_ghost() -> ShaderMaterial:
	if hat_see == null:
		var sh := Shader.new()
		sh.code = HAT_SHADER.replace("	EMISSION = ", "	ALPHA = %.2f;\n	EMISSION = " % RemoteAvatar.GHOST_ALPHA)
		hat_see = ShaderMaterial.new()
		hat_see.shader = sh
	return hat_see


## The new hats on (the new map), or the old ones back.
func set_new_hats(on: bool) -> void:
	if on == not old_hats.is_empty():
		return
	if not on:
		for k in old_hats:
			meshes[k] = old_hats[k]
		old_hats.clear()
		Badges.new_cap = null
		return
	for id in NEW_HATS + ["cap"]:
		old_hats["hatonly_" + id] = meshes["hatonly_" + id]
	for id in NEW_HATS:
		var m: ArrayMesh = load(HAT_FILES + id + ".res")
		m.surface_set_material(0, hat_mat())
		meshes["hatonly_" + id] = m
	meshes["hatonly_cap"] = _bigger(meshes["hatonly_cap"], SHROOM_BIGGER)
	Badges.new_cap = load(HAT_FILES + "role_cap.res")


## A hat this much bigger, still sitting where it sat.
static func _bigger(m: ArrayMesh, k: float) -> ArrayMesh:
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var foot := m.get_aabb().position.y
	for i in range(v.size()):
		v[i] = Vector3(v[i].x * k, foot + (v[i].y - foot) * k, v[i].z * k)
	arr[Mesh.ARRAY_VERTEX] = v
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## A hat on a head (or a card): the new ones bring their own look.
static func put_hat(mi: MeshInstance3D, m: Mesh, plain: Material, ghost := false) -> void:
	mi.mesh = m
	var own := m != null and m.get_surface_count() > 0 and m.surface_get_material(0) != null
	mi.material_override = (hat_ghost() if ghost else null) if own else plain


## The fuzz's fur: lambert with the fur's light and dark (vertex colors),
## and soft, lighter edges.
static func fur(color := Color.WHITE) -> StandardMaterial3D:
	var m := lambert(color, true)
	m.rim_enabled = true
	m.rim = 0.22
	m.rim_tint = 0.8
	return m


static func lambert(color := Color.WHITE, vertex_colors := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = vertex_colors
	m.roughness = 1.0
	m.metallic_specular = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	return m


## A cartoon sword for SWORD FIGHT: the blade runs along -Z from the grip at
## the origin (turn it round for the bots, whose hands face +Z).
static func make_sword() -> Node3D:
	var root := Node3D.new()
	var parts := [
		[Vector3(0.035, 0.035, 0.16), Vector3(0, 0, 0.02), Color("#7a4a2c")],   # grip
		[Vector3(0.2, 0.035, 0.04), Vector3(0, 0, -0.08), Color("#ffd166")],    # guard
		[Vector3(0.055, 0.014, 0.66), Vector3(0, 0, -0.43), Color("#dfe7f5")],  # blade
		[Vector3(0.03, 0.016, 0.62), Vector3(0, 0, -0.43), Color("#9ad7ff")],   # glowing edge
	]
	for pt in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pt[0]
		mi.mesh = bm
		mi.position = pt[1]
		var mat := lambert(pt[2])
		mat.emission_enabled = true
		mat.emission = (pt[2] as Color) * 0.35
		mi.material_override = mat
		root.add_child(mi)
	return root


static func unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## (SteamVR copy) the snow shader's line that colors the map, and with the
## textures in
const SNOW_BASE := "vec3 base = detailed(COLOR.rgb, n, wpos, false);"
const SNOW_BASE_TEX := "vec3 base = detailed(textured(COLOR.rgb, COLOR.a, n, wpos), n, wpos, false);"


## (SteamVR copy) A map shader with the textures in: TEX_FN after the
## detail, and the line that colors the map swapped for one that uses it.
static func with_textures(code: String, line: String, textured_line: String) -> String:
	return code.replace(DETAIL_FN, DETAIL_FN + TEX_FN).replace(line, textured_line)


## (SteamVR copy) A material that draws the map's textures: the texture
## array, and on or off like the rest. Its shader as it is now, and the more
## realistic one (MORE REALISTIC SHADERS), are kept to swap between.
func add_tex_mat(m: ShaderMaterial) -> void:
	m.set_shader_parameter("world_tex", MissingTexture.layers_of(WORLD_TEX))
	m.set_shader_parameter("tex_on", 1.0 if textures_on else 0.0)
	if not tex_mats.has(m):
		tex_mats.append(m)
	if m.shader and not tex_codes.has(m):
		var lo: String = m.shader.code
		tex_codes[m] = [lo, realistic_code(lo)]
		if realistic:
			m.shader.code = tex_codes[m][1]


## (MORE REALISTIC SHADERS) A map shader made more realistic: softer light
## (Burley) and shine (GGX), the textures' bumps, how rough each one is.
static func realistic_code(code: String) -> String:
	var hi := code.replace("render_mode diffuse_lambert, specular_disabled;", "render_mode diffuse_burley, specular_schlick_ggx;")
	# the map: its color, bumps and shine
	hi = hi.replace("ALBEDO = detailed(textured(COLOR.rgb, COLOR.a, normalize(wnorm), wpos), normalize(wnorm), wpos, true);\n\tROUGHNESS = 1.0;",
		"vec3 bn_hi;\n\tfloat rg_hi;\n\tALBEDO = detailed(textured_hi(COLOR.rgb, COLOR.a, normalize(wnorm), wpos, bn_hi, rg_hi), normalize(wnorm), wpos, true);\n"
		+ "\tNORMAL = normalize((VIEW_MATRIX * vec4(bn_hi, 0.0)).xyz);\n\tROUGHNESS = rg_hi;")
	# under the snow: the same, and the snow a little glossy
	hi = hi.replace(SNOW_BASE_TEX, "vec3 bn_hi;\n\tfloat rg_hi;\n\tvec3 base = detailed(textured_hi(COLOR.rgb, COLOR.a, n, wpos, bn_hi, rg_hi), n, wpos, false);")
	if hi.contains("textured_hi(COLOR.rgb, COLOR.a, n, wpos"):
		hi = hi.replace("\tALBEDO = c;\n\tROUGHNESS = 1.0;", "\tALBEDO = c;\n\tNORMAL = normalize((VIEW_MATRIX * vec4(mix(bn_hi, n, on_snow * 0.6), 0.0)).xyz);\n"
			+ "\tROUGHNESS = mix(rg_hi, 0.5, on_snow);")
	return hi


## (SteamVR copy, the STEAMVR tab) MORE REALISTIC SHADERS: the map's shaders
## swapped for the realistic ones (bumps, shine, softer light), richer colors,
## softer and sharper shadows (for strong graphics cards: GTX 1080 Ti, RTX
## and up).
func set_realistic(on: bool) -> void:
	realistic = on
	for m in tex_mats:
		var mm := m as ShaderMaterial
		if mm.shader and tex_codes.has(mm):
			var want: String = tex_codes[mm][1 if on else 0]
			if mm.shader.code != want:
				mm.shader.code = want
	if env:
		# (a little more contrast and color; the renderer's tonemappers and glow
		# only washed it out, so not those)
		env.adjustment_enabled = on
		env.adjustment_contrast = 1.1
		env.adjustment_saturation = 1.08
		env.fog_sun_scatter = 0.18 if on else 0.0
	if sun:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if on else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.shadow_blur = 1.5 if on else 1.0


## (SteamVR copy) The textures on or off (the STEAMVR tab).
func set_textures(on: bool) -> void:
	textures_on = on
	for m in tex_mats:
		(m as ShaderMaterial).set_shader_parameter("tex_on", 1.0 if on else 0.0)


const SUN_ENERGY := 1.15
## (test renders: --sunk=) how far the sun is turned down with shadows on
var shadow_sun_k := 0.62


## (SteamVR copy) Shadows from the sun (the STEAMVR tab): the map, the
## fuzzes and everything else cast them (off: nothing does, like on Quest).
func set_shadows(on: bool) -> void:
	if sun == null:
		return
	sun.shadow_enabled = on
	# (with shadows the sunny parts come out brighter: the sun turned down so
	# they look like they do without)
	sun.light_energy = SUN_ENERGY * (shadow_sun_k if on else 1.0)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if realistic else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.6
	for n in ["world_solid"]:
		var mi := get_node_or_null(n) as MeshInstance3D
		if mi:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The map's own look (no snow).
func _plain_look() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var wsh := Shader.new()
	wsh.code = WORLD_SHADER % (DETAIL_FN + LAMP_FN)
	if textured:
		wsh.code = with_textures(wsh.code, "ALBEDO = detailed(COLOR.rgb, normalize(wnorm), wpos, true);",
			"ALBEDO = detailed(textured(COLOR.rgb, COLOR.a, normalize(wnorm), wpos), normalize(wnorm), wpos, true);")
	m.shader = wsh
	m.set_shader_parameter("detail", detail_tex)
	under_lamps(m)
	if textured:
		add_tex_mat(m)
	return m


## (build 84) The Christmas season just ended (XmasEnd): the snow's gone, the
## pond's water and the lava's lava again.
func end_christmas() -> void:
	if not xmas:
		return
	xmas = false
	var old := world_mat
	tex_mats.erase(old)
	tex_codes.erase(old)
	world_mat = _plain_look()
	_swap_look(self, old, world_mat)
	if textured:
		set_textures(textures_on)
		set_realistic(realistic)
	if water_mat:
		water_mat.set_shader_parameter("ice", 0.0)
	if snowfall:
		snowfall.queue_free()
		snowfall = null
	var lmat := lava.material_override as ShaderMaterial
	if lmat:
		for k in ["col_a", "col_b", "col_c"]:
			lmat.set_shader_parameter(k, null)
	set_night(night)


static func _swap_look(n: Node, old: Material, new_one: Material) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D and (c as GeometryInstance3D).material_override == old:
			(c as GeometryInstance3D).material_override = new_one
		_swap_look(c, old, new_one)


## The map's meshes, each with its look (their nodes stay when the map changes).
func _static_nodes() -> void:
	for pair in [["world_solid", world_mat], ["world_glow", glow_mat], ["world_cloud", cloud_mat], ["world_hardcloud", cloud_mat], ["world_bed", pool.bed_mat], ["world_water", water_mat], ["world_flow", flow_mat]]:
		if not meshes.has(pair[0]):
			continue
		var mi := get_node_or_null(pair[0]) as MeshInstance3D
		if mi == null:
			mi = MeshInstance3D.new()
			mi.material_override = pair[1]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.name = pair[0]
			add_child(mi)
		mi.mesh = meshes[pair[0]]


func _build_static() -> void:
	detail_tex = MissingTexture.of(DETAIL_PIC)
	_find_lamps(read_pics)
	read_pics = []
	world_mat = _plain_look()
	var solid: Material = world_mat
	glow_mat = ShaderMaterial.new()
	var gsh := Shader.new()
	gsh.code = GLOW_SHADER
	glow_mat.shader = gsh
	var glow := glow_mat
	var cloud := lambert(Color.WHITE, true)
	cloud.emission_enabled = true
	cloud.emission = Color8(0x6a, 0x5a, 0x78)
	cloud_mat = cloud
	pool.setup(self)
	water_mat = pool.water
	if map == "old":
		meshes["world_bed"] = Pool.bed_mesh(Pool.PLACES[map])
	flow_mat = ShaderMaterial.new()
	var flsh := Shader.new()
	flsh.code = FLOW_SHADER
	flow_mat.shader = flsh
	_static_nodes()
	if map == "new":
		_new_map_extras()
	_find_hard_clouds()
	set_hard(false)


## (build 89) The new map's campfire burns, and its signs say where things are.
const FIRE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec2 p;
varying float seed;
void vertex() { p = UV; seed = COLOR.r * 10.0; }
float h2(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), u.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), u.x), u.y);
}
void fragment() {
	float up = 1.0 - p.y;
	float n = n2(vec2(p.x * 4.0 + seed, up * 3.2 - TIME * 2.6)) * 0.65 + n2(vec2(p.x * 9.0 - seed, up * 7.0 - TIME * 4.2)) * 0.35;
	float wide = (1.0 - up) * 0.42 + 0.05;
	float d = abs(p.x - 0.5 + (n - 0.5) * 0.35 * up) / wide;
	float f = smoothstep(1.0, 0.25, d) * smoothstep(1.02, 0.35, up + n * 0.45) * smoothstep(0.0, 0.08, up);
	vec3 c = mix(vec3(1.0, 0.22, 0.03), vec3(1.0, 0.78, 0.25), smoothstep(0.15, 0.85, f));
	ALBEDO = c * f * 1.25;
}
"""


var fires: Array = []


## The ERROR world: the campfire's out, and the streams stand still.
func dead_extras(on: bool) -> void:
	for f in fires:
		(f as Node3D).visible = not on
	if flow_mat:
		flow_mat.set_shader_parameter("dead", 1.0 if on else 0.0)
	pool.set_dead(on)


func _new_map_extras() -> void:
	var sh := Shader.new()
	sh.code = FIRE_SHADER
	var fm := ShaderMaterial.new()
	fm.shader = sh
	for f in data.get("fires", []):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in range(4):
			var a := k * PI / 4.0
			var side := Vector3(cos(a), 0, sin(a)) * 0.42 * float(f[3])
			var top := Vector3(0, 1.35 * float(f[3]), 0)
			st.set_color(Color(k * 0.23, 0, 0))
			for v in [[-side, Vector2(0, 1)], [side, Vector2(1, 1)], [side + top, Vector2(1, 0)], [-side, Vector2(0, 1)], [side + top, Vector2(1, 0)], [-side + top, Vector2(0, 0)]]:
				st.set_uv(v[1])
				st.add_vertex(v[0])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = fm
		mi.position = Vector3(f[0], f[1], f[2])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		fires.append(mi)
	var font: Font = null
	for s in data.get("signs", []):
		if font == null:
			var fv := FontVariation.new()
			fv.base_font = load("res://data/fonts/Fredoka.ttf")
			# (the weight only takes the tag's number)
			fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
			font = fv
		var l := Label3D.new()
		l.font = font
		l.font_size = 48
		l.outline_size = 10
		l.outline_modulate = Color("#3a1f10")
		l.text = ("%s >" if float(s["arrow"]) > 0.0 else "< %s") % s["t"]
		l.modulate = Color("#fff3d6")
		l.double_sided = false
		l.pixel_size = minf(0.0040, float(s["w"]) / maxf(font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x, 1.0))
		add_child(l)
		var n := Vector3(s["n"][0], s["n"][1], s["n"][2])
		l.global_transform = Transform3D(Basis.looking_at(-n, Vector3.UP), Vector3(s["p"][0], s["p"][1], s["p"][2]))


## HARD's sky stairs: their colliders, the nav spots on top of them, and where
## each collider really sits (moved far away while switched off).
var hard_cols := PackedInt32Array()
var hard_nodes := PackedInt32Array()
var hard_y := PackedFloat64Array()
var hard_on := true


func _find_hard_clouds() -> void:
	var cols: Array = data["colliders"]
	for k in range(cols.size()):
		if String(cols[k].get("tag", "")) == "hardcloud":
			var i := _col(k)
			hard_cols.append(i)
			hard_y.append(phys.cy[i])
	for j in range(nav.n):
		for i in hard_cols:
			var o := i * 13
			var top: float = phys.cy[i] + phys.cp[o + 1]
			if absf(nav.ny[j] - top) < 0.4 and Vector2(nav.nx[j] - phys.cx[i], nav.nz[j] - phys.cz[i]).length() < phys.cp[o]:
				hard_nodes.append(j)
				break


## The sky stairs are only there on HARD (seen, solid, and on the bots' map).
func set_hard(on: bool) -> void:
	if on == hard_on:
		return
	hard_on = on
	if has_node("world_hardcloud"):
		(get_node("world_hardcloud") as Node3D).visible = on
	for k in range(hard_cols.size()):
		phys.cy[hard_cols[k]] = hard_y[k] + (0.0 if on else 5000.0)
	nav.set_nodes_enabled(hard_nodes, on)


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color8(0xf7, 0xc9, 0xad)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(0xd9, 0xd4, 0xe0)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color8(0xf7, 0xc9, 0xad)
	env.fog_light_energy = 1.0
	env.fog_density = 1.0
	env.fog_depth_begin = 55.0
	env.fog_depth_end = 240.0
	env.fog_depth_curve = 1.0
	env.fog_sky_affect = 0.0
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.light_color = Color8(0xff, 0xe2, 0xbf)
	sun.light_energy = SUN_ENERGY
	sun.basis = Basis.looking_at(-sun_dir, Vector3.UP)
	add_child(sun)
	sky_fill = DirectionalLight3D.new()
	sky_fill.light_color = Color8(0xd6, 0xec, 0xff)
	sky_fill.light_energy = 0.45
	sky_fill.basis = Basis.looking_at(Vector3(0.25, -1.0, 0.15).normalized(), Vector3.FORWARD)
	add_child(sky_fill)
	ground_fill = DirectionalLight3D.new()
	ground_fill.light_color = Color8(0x9a, 0x70, 0x55)
	ground_fill.light_energy = 0.3
	ground_fill.basis = Basis.looking_at(Vector3(-0.1, 1.0, 0.05).normalized(), Vector3.FORWARD)
	add_child(ground_fill)

	sky = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 420.0
	sm.height = 840.0
	sm.radial_segments = 32
	sm.rings = 16
	sky.mesh = sm
	var skym := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	skym.shader = sh
	skym.set_shader_parameter("sun_dir", sun_dir)
	skym.set_shader_parameter("detail", detail_tex)
	skym.render_priority = -100
	sky_mat = skym
	sky.material_override = skym
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.extra_cull_margin = 16384.0
	add_child(sky)

	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(800, 800)
	sea.mesh = pm
	sea_mat = unshaded(Color8(0xf6, 0xdb, 0xe8))
	sea.material_override = sea_mat
	sea.position.y = -38.0
	add_child(sea)

	lava = MeshInstance3D.new()
	var lm := PlaneMesh.new()
	lm.size = Vector2(600, 600)
	lm.subdivide_width = 8
	lm.subdivide_depth = 8
	lava.mesh = lm
	var lmat := ShaderMaterial.new()
	var lsh := Shader.new()
	lsh.code = LAVA_SHADER
	lmat.shader = lsh
	lava.material_override = lmat
	lava.position.y = -40.0
	lava.visible = false
	add_child(lava)

	fireflies = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = 140
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in range(mm.instance_count):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
	fireflies.multimesh = mm
	var fm := ShaderMaterial.new()
	var fsh := Shader.new()
	fsh.code = FIREFLY_SHADER
	fm.shader = fsh
	fm.render_priority = 10
	fireflies.material_override = fm
	fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fireflies.extra_cull_margin = 16384.0
	fireflies.visible = false
	add_child(fireflies)
	if xmas:
		_make_christmas()
	set_night(0.0)


## December 1-24: snow on everything, snow falling, and the lava turns to ice.
func _make_christmas() -> void:
	if water_mat:
		water_mat.set_shader_parameter("ice", 1.0)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SNOW_WORLD_SHADER % [SNOW_FN, DETAIL_FN]
	if textured:
		sh.code = with_textures(sh.code, SNOW_BASE, SNOW_BASE_TEX)
	sm.shader = sh
	sm.set_shader_parameter("detail", detail_tex)
	if textured:
		tex_mats.erase(world_mat)
		add_tex_mat(sm)
	world_mat = sm
	(get_node("world_solid") as MeshInstance3D).material_override = sm
	snowfall = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = 220 if low_end else 420
	var rng := RandomNumberGenerator.new()
	rng.seed = 1225
	for i in range(mm.instance_count):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
	snowfall.multimesh = mm
	var fm := ShaderMaterial.new()
	var fsh := Shader.new()
	fsh.code = SNOWFALL_SHADER
	fm.shader = fsh
	fm.render_priority = 10
	snowfall.material_override = fm
	snowfall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	snowfall.extra_cull_margin = 16384.0
	add_child(snowfall)
	var lmat := lava.material_override as ShaderMaterial
	lmat.set_shader_parameter("col_a", Color(0.55, 0.8, 1.0))
	lmat.set_shader_parameter("col_b", Color(0.95, 0.98, 1.0))
	lmat.set_shader_parameter("col_c", Color(0.12, 0.28, 0.55))


const DAY_BG := Color8(0xf7, 0xc9, 0xad)
const NIGHT_BG := Color8(0x14, 0x18, 0x36)


## Day (0) to night (1): sky, lights, fog, sea, glowing lanterns and fireflies.
## The Hollow One's ERROR world: black sky, everything gray and dim.
const GRAY_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float g = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	vec3 col = vec3(g * 0.5);
	float mx = max(COLOR.r, max(COLOR.g, COLOR.b));
	float mn = min(COLOR.r, min(COLOR.g, COLOR.b));
	float sat = (mx - mn) / max(mx, 0.001);
	if (sat > 0.42 && mx > 0.6 && !(COLOR.g > COLOR.r && COLOR.g > COLOR.b)) {
		// a mushroom cap: dead, rotten brown and blotchy
		float n = fract(sin(dot(floor(wpos * 3.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		col = mix(vec3(0.15, 0.09, 0.05), vec3(0.3, 0.2, 0.11), n);
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
"""

## ...where every crystal (and glowing lantern) burns a pulsing deep red
const RED_GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float g = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	float pulse = 0.72 + 0.28 * sin(TIME * 2.0 + wpos.x * 0.25 + wpos.z * 0.2);
	ALBEDO = vec3(0.95, 0.05, 0.04) * (0.45 + 0.6 * g) * pulse;
}
"""
## the blood-red sun hanging in the black sky
var error_sun: Node3D
var error_dir := Vector3(0.25, 0.3, -1.0).normalized()
var red_glow_mat: ShaderMaterial


## (V2.8.0) called just before the wreck (the Developer menu puts the map's
## objects back first: the wreck is made from the map as it was)
var before_wreck: Callable


func set_error_world(on: bool) -> void:
	if not on:
		return
	if before_wreck.is_valid():
		before_wreck.call()
	var t0 := Time.get_ticks_usec()
	wreck = Wreck.new()
	wreck.apply(self)
	wreck_ms = (Time.get_ticks_usec() - t0) / 1000.0
	var gm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GRAY_SHADER
	gm.shader = sh
	for n in ["world_solid", "world_cloud", "world_hardcloud"]:
		if has_node(n):
			(get_node(n) as MeshInstance3D).material_override = gm
	red_glow_mat = ShaderMaterial.new()
	var rs := Shader.new()
	rs.code = RED_GLOW_SHADER
	red_glow_mat.shader = rs
	(get_node("world_glow") as MeshInstance3D).material_override = red_glow_mat
	if snowfall:
		snowfall.visible = false
	error_sun = Node3D.new()
	add_child(error_sun)
	for layer in [[24.0, Color(1.0, 0.1, 0.06), 1.0], [40.0, Color(0.7, 0.02, 0.02), 0.28]]:
		var disc := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = layer[0]
		sm.height = layer[0] * 2.0
		sm.radial_segments = 32
		sm.rings = 16
		disc.mesh = sm
		var m := Level.unshaded(layer[1])
		m.disable_fog = true
		if layer[2] < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = layer[2]
		disc.material_override = m
		error_sun.add_child(disc)
	sun.global_transform = Transform3D(Basis.looking_at(-error_dir, Vector3.UP), Vector3.ZERO)
	sky.visible = false
	env.background_color = Color.BLACK
	env.fog_light_color = Color.BLACK
	env.fog_depth_begin = 12.0
	env.fog_depth_end = 85.0
	env.ambient_light_color = Color(0.6, 0.6, 0.66)
	env.ambient_light_energy = 0.45
	sun.light_color = Color(1.0, 0.16, 0.1)
	sun.light_energy = 0.55
	sky_fill.light_energy = 0.04
	ground_fill.light_energy = 0.0
	sea_mat.albedo_color = Color.BLACK
	fireflies.visible = false
	lava.visible = false
	dead_extras(true)
	set_lamps(0.0)


func set_night(n: float) -> void:
	night = clampf(n, 0.0, 1.0)
	var k := night
	env.background_color = DAY_BG.lerp(NIGHT_BG, k)
	env.fog_light_color = DAY_BG.lerp(NIGHT_BG, k)
	env.ambient_light_color = Color8(0xd9, 0xd4, 0xe0).lerp(Color8(0x5a, 0x66, 0xa8), k)
	env.ambient_light_energy = lerpf(0.5, 0.55, k)
	sun.light_color = Color8(0xff, 0xe2, 0xbf).lerp(Color8(0xa8, 0xbc, 0xff), k)
	sun.light_energy = lerpf(1.15, 0.3, k)
	sky_fill.light_color = Color8(0xd6, 0xec, 0xff).lerp(Color8(0x70, 0x84, 0xd0), k)
	sky_fill.light_energy = lerpf(0.45, 0.15, k)
	sky_mat.set_shader_parameter("night", k)
	glow_mat.set_shader_parameter("glow", k * 1.9)
	set_lamps(k)
	cloud_mat.emission = Color8(0x6a, 0x5a, 0x78).lerp(Color8(0x26, 0x28, 0x4a), k)
	if flow_mat:
		flow_mat.set_shader_parameter("night", k)
	sea_mat.albedo_color = Color8(0xf6, 0xdb, 0xe8).lerp(Color8(0x1c, 0x22, 0x44), k)
	fireflies.visible = k > 0.02 and not xmas and not bare
	(fireflies.material_override as ShaderMaterial).set_shader_parameter("night", k)
	_apply_ground_fill()


func _apply_ground_fill() -> void:
	ground_fill.light_color = Color8(0x9a, 0x70, 0x55).lerp(Color8(0x9a, 0xd4, 0xff) if xmas else Color8(0xff, 0x6a, 0x2a), lava_k)
	ground_fill.light_energy = 0.3 * (1.0 - 0.75 * night) + lava_k * 0.6


func set_lava(y: float, visible_now: bool) -> void:
	lava_y = y
	lava.position.y = y
	lava.visible = visible_now
	lava_k = clampf((y + 4.0) / 8.0, 0.0, 0.8) if visible_now and not bare else 0.0
	_apply_ground_fill()


func follow_camera(cam_pos: Vector3) -> void:
	sky.global_position = cam_pos
	if error_sun:
		error_sun.global_position = cam_pos + error_dir * 300.0
