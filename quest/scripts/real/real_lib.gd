class_name RealLib
extends RefCounted
## REAL SCRAMBLE (the SteamVR copy): the realistic map's materials. The
## pictures are scans of real ground, bark, rock, wood and leaves (all CC0:
## free for anyone; see tools/real), the rest is worked out here.
##
## Every point of the real map carries four paint numbers (its color): how
## much of the sky it sees, and three that mean something else per material.

const DIR := "res://data/real/"

## Numbers every material shares, changed once a frame:
##   real_wind   x, z: which way and how strong; y: how gusty; w: its clock
##   real_sun    xyz: to the sun (or moon); w: 0 night to 1 day
##   real_bounce the light coming back up off the ground
##   real_snow   1 at Christmas
const GLOBALS := {
	"real_wind": [RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.3, 0.3, 0.1, 0.0)],
	"real_sun": [RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.3, 0.8, 0.3, 1.0)],
	"real_bounce": [RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.1, 0.1, 0.05, 0.0)],
	"real_snow": [RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
	"real_push0": [RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, -999, 0, 0.1)],
	"real_push1": [RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, -999, 0, 0.1)],
	"real_push2": [RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, -999, 0, 0.1)],
	"real_push3": [RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, -999, 0, 0.1)],
}

const LIB := """
global uniform vec4 real_wind;
global uniform vec4 real_sun;
global uniform vec4 real_bounce;
global uniform float real_snow;
uniform sampler3D noise3 : filter_linear_mipmap, repeat_enable;
float n3(vec3 p) { return texture(noise3, p).r; }
// how its value changes across space (for bumps)
vec3 n3g(vec3 p) { return texture(noise3, p).gba * 2.0 - 1.0; }
vec3 bump(vec3 n, vec3 g, float k) { return normalize(n - (g - n * dot(g, n)) * k); }
float lum(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }
// put a layer over another where w says, the higher bumps coming through first
float over(float h0, float h1, float w, float soft) {
	float a = h0 + (1.0 - w) * (1.0 + soft);
	float b = h1 + w * (1.0 + soft);
	float m = max(a, b) - soft;
	float ka = max(a - m, 0.0);
	float kb = max(b - m, 0.0);
	return kb / max(ka + kb, 1e-4) * smoothstep(0.0, 0.04, w);
}
// the snow on anything that faces up (less under a roof of leaves)
float snow_on(vec3 wn, vec3 wp, float v) {
	float n = n3(wp * 0.21) * 0.5 + n3(wp * 0.83) * 0.3 + n3(wp * 3.7) * 0.2;
	return real_snow * smoothstep(0.34, 0.58, wn.y + (n - 0.5) * 0.9 - (1.0 - smoothstep(0.0, 0.55, v)) * 0.55);
}
// light off the ground and everything around, where the sky is hidden
vec3 bounced(vec3 albedo, vec3 wn, float v) {
	return albedo * real_bounce.rgb * (1.0 - v) * (0.75 - 0.35 * wn.y);
}
"""

const TRI := """
// a picture laid on from three sides (nothing stretches)
vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(5.0));
	return w / (w.x + w.y + w.z);
}
vec4 tri(sampler2D t, vec3 p, vec3 w) {
	vec4 c = vec4(0.0);
	if (w.x > 0.02) c += textureGrad(t, vec2(p.z, -p.y), vec2(dFdx(p.z), -dFdx(p.y)), vec2(dFdy(p.z), -dFdy(p.y))) * w.x;
	if (w.y > 0.02) c += textureGrad(t, p.xz, dFdx(p.xz), dFdy(p.xz)) * w.y;
	if (w.z > 0.02) c += textureGrad(t, vec2(p.x, -p.y), vec2(dFdx(p.x), -dFdx(p.y)), vec2(dFdy(p.x), -dFdy(p.y))) * w.z;
	return c;
}
// its bumps the same way: turns the surface's own direction n
vec4 tri_n(sampler2D t, vec3 p, vec3 w, inout vec3 n, float k) {
	vec4 c = vec4(0.0);
	vec3 d = vec3(0.0);
	if (w.x > 0.02) {
		vec4 s = textureGrad(t, vec2(p.z, -p.y), vec2(dFdx(p.z), -dFdx(p.y)), vec2(dFdy(p.z), -dFdy(p.y)));
		d += vec3(0.0, s.y * 2.0 - 1.0, s.x * 2.0 - 1.0) * w.x;
		c += s * w.x;
	}
	if (w.y > 0.02) {
		vec4 s = textureGrad(t, p.xz, dFdx(p.xz), dFdy(p.xz));
		d += vec3(s.x * 2.0 - 1.0, 0.0, -(s.y * 2.0 - 1.0)) * w.y;
		c += s * w.y;
	}
	if (w.z > 0.02) {
		vec4 s = textureGrad(t, vec2(p.x, -p.y), vec2(dFdx(p.x), -dFdx(p.y)), vec2(dFdy(p.x), -dFdy(p.y)));
		d += vec3(s.x * 2.0 - 1.0, s.y * 2.0 - 1.0, 0.0) * w.z;
		c += s * w.z;
	}
	n = normalize(n + d * k);
	return c;
}
"""

## where things are: in the map's own place (op, on: pictures stick to an
## object that's moved) and in the world (wp, wn)
const VARY := """
varying vec3 op;
varying vec3 on;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	op = VERTEX;
	on = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
"""

const SNOW_TEX := """
uniform sampler2D snow_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_n : filter_linear_mipmap_anisotropic, repeat_enable;
// lays the snow on: color, direction, roughness
void snowed(inout vec3 c, inout vec3 n, inout float r, vec3 p, vec3 view_pos, float s) {
	if (s < 0.003) return;
	vec4 sn = texture(snow_n, p.xz * 0.55);
	vec3 sc = texture(snow_a, p.xz * 0.55).rgb;
	float k = smoothstep(0.05, 0.6, s + (sn.a - 0.5) * 0.35);
	vec3 up = normalize(mix(n, vec3(0.0, 1.0, 0.0), 0.45) + vec3(sn.x * 2.0 - 1.0, 0.0, 1.0 - sn.y * 2.0) * 0.55);
	c = mix(c, sc * vec3(0.79, 0.81, 0.835), k);
	n = normalize(mix(n, up, k));
	// tiny crystals flash as you move
	vec3 cell = floor(p * 260.0);
	float h = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float dist = length(view_pos);
	float g = step(0.9975, h) * smoothstep(7.0, 1.5, dist);
	r = mix(r, mix(0.62, 0.12, g), k);
}
"""

const GROUND := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebbles_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebbles_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float water_y = -0.10;
//LIB
//SNOW
//VARY
void mixin(inout vec3 c, inout vec4 n, vec3 c2, vec4 n2, float w) {
	float k = over(n.a, n2.a, w, 0.22);
	c = mix(c, c2, k);
	n = mix(n, n2, k);
}
void fragment() {
	vec2 uv = UV;
	float big = n3(vec3(uv.x, 3.0, uv.y) * 0.031);
	float mid = n3(vec3(uv.x, 9.0, uv.y) * 0.17);
	// short grass, in two sizes so it never lines up with itself
	vec2 u2 = mat2(vec2(0.79, 0.61), vec2(-0.61, 0.79)) * uv;
	vec4 n = texture(grass_n, uv * 0.52);
	vec3 c = texture(grass_a, uv * 0.52).rgb;
	float alt = smoothstep(0.42, 0.58, mid);
	vec4 nb = texture(grass_n, u2 * 0.31);
	c = mix(c, texture(grass_a, u2 * 0.31).rgb, alt);
	n = mix(n, nb, alt);
	c *= mix(vec3(0.62, 0.80, 0.50), vec3(1.05, 1.02, 0.78), smoothstep(0.3, 0.7, big));
	mixin(c, n, texture(moss_a, u2 * 0.62).rgb * vec3(0.82, 0.88, 0.72), texture(moss_n, u2 * 0.62), COLOR.g);
	mixin(c, n, texture(soil_a, uv * 0.47).rgb * 0.85, texture(soil_n, uv * 0.47), smoothstep(0.12, 0.62, COLOR.b));
	mixin(c, n, texture(path_a, u2 * 0.41).rgb * 0.9, texture(path_n, u2 * 0.41), smoothstep(0.50, 1.0, COLOR.b));
	float under = smoothstep(water_y + 0.06, water_y - 0.10, wp.y) * step(0.01, COLOR.a);
	mixin(c, n, texture(pebbles_a, uv * 0.72).rgb, texture(pebbles_n, uv * 0.72), max(under, smoothstep(0.62, 1.0, COLOR.a) * 0.8));
	vec3 g = normalize(wn);
	vec3 nn = normalize(g + vec3(n.x * 2.0 - 1.0, 0.0, 1.0 - n.y * 2.0) * 0.95);
	float r = clamp(n.b * 0.9 + 0.08, 0.35, 1.0);
	float v = COLOR.r;
	if (under > 0.01) {
		// sunlight through the ripples draws a moving net on the bed
		float ct = real_wind.w * 0.045;
		float n1 = n3(vec3(wp.xz * 0.52, ct)) - n3(vec3(wp.xz * 0.50 + 0.37, 0.5 - ct));
		float n2 = n3(vec3(wp.xz * 0.95 + 0.2, ct * 1.3 + 0.2)) - n3(vec3(wp.xz * 0.90 + 0.71, 0.8 - ct * 1.2));
		float net = smoothstep(0.050, 0.0, abs(n1)) * 0.75 + smoothstep(0.045, 0.0, abs(n2)) * 0.45;
		float dp = max(water_y - wp.y, 0.0);
		c *= mix(vec3(1.0), (0.80 + 1.7 * net * exp(-dp * 0.7)) * exp(-dp * vec3(0.95, 0.42, 0.55)), under);
	}
	// wet near the water: darker and shinier
	float wet = clamp(max(COLOR.a * 1.1, under), 0.0, 1.0) * (1.0 - n.a * 0.5);
	c *= mix(1.0, 0.55, wet);
	r = mix(r, 0.22, wet * 0.8);
	float s = snow_on(g, wp, v) * (1.0 - under);
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.35;
	float cav = mix(0.55, 1.0, smoothstep(0.0, 0.55, n.a));
	AO = v * mix(cav, 1.0, s);
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = bounced(c, nn, v);
}
"""

const ROCK := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D green_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D green_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float size = 0.62;
uniform float cliff = 0.0;
uniform float moss_k = 1.0;
// the hole a pickaxe makes (under the Meadow), and the red light in it
uniform vec4 hole = vec4(0.0, 0.0, 0.0, -1.0);
uniform float hole_glow = 0.0;
//LIB
//SNOW
//TRI
//VARY
void fragment() {
	if (distance(wp, hole.xyz) < hole.w) discard;
	vec3 g = normalize(on);
	vec3 w = tri_w(g);
	vec3 p = op * size;
	vec3 nn = g;
	vec4 n = tri_n(rock_n, p, w, nn, 1.0);
	vec3 c = tri(rock_a, p, w).rgb;
	// every rock a little different, stains and streaks
	float big = n3(op * 0.083 + 0.2);
	float mid = n3(op * 0.37);
	float rnd = mix(COLOR.b, 0.5, cliff);
	c *= mix(vec3(0.78, 0.80, 0.86), vec3(1.14, 1.06, 0.93), clamp(rnd * 0.65 + big * 0.7 - 0.2, 0.0, 1.0));
	c *= mix(0.78, 1.12, smoothstep(0.3, 0.7, mid));
	float streak = n3(vec3(op.x * 0.5, op.y * 0.05, op.z * 0.5));
	c *= mix(1.0, 0.62, smoothstep(0.52, 0.66, streak) * (1.0 - abs(wn.y)) * 0.8);
	float h = n.a;
	float r = clamp(n.b * 0.75 + 0.28, 0.0, 1.0);
	// (cliffs) earth near the top
	float e = COLOR.b * cliff;
	if (e > 0.01) {
		float k = over(h, 0.5, smoothstep(0.1, 0.9, e), 0.25);
		vec3 ne = g;
		vec4 sn = tri_n(soil_n, op * 0.5, w, ne, 1.0);
		c = mix(c, tri(soil_a, op * 0.5, w).rgb * mix(0.55, 0.95, mid), k);
		nn = normalize(mix(nn, ne, k));
		r = mix(r, 0.95, k);
		h = mix(h, sn.a, k);
	}
	vec3 wnn = normalize(mat3(MODEL_MATRIX) * nn);
	// lichen, in round blotches
	float li = n3(op * 1.7 + 0.31);
	float li2 = n3(op * 0.61 + 0.77);
	float ll = smoothstep(0.60, 0.66, li + (li2 - 0.5) * 0.7) * smoothstep(-0.3, 0.4, wn.y) * (1.0 - e) * moss_k;
	c = mix(c, mix(vec3(0.42, 0.45, 0.33), vec3(0.52, 0.40, 0.14), step(0.56, n3(op * 0.29))) * (0.7 + 0.6 * h), ll * 0.62);
	// moss on top, and in the damp cracks
	float up = wn.y + (li2 - 0.5) * 1.5 + (mid - 0.5) * 0.8;
	float m = smoothstep(0.42, 0.80, up + (0.5 - h) * 0.35) * COLOR.g * moss_k;
	if (m > 0.01) {
		vec4 gn = texture(green_n, op.xz * 0.9);
		vec3 gc = texture(green_a, op.xz * 0.9).rgb * mix(vec3(0.75, 0.8, 0.6), vec3(1.25, 1.12, 0.75), li2);
		float k = over(h, gn.a, m, 0.25);
		c = mix(c, gc, k);
		wnn = normalize(mix(wnn, normalize(normalize(wn) + vec3(gn.x * 2.0 - 1.0, 0.0, 1.0 - gn.y * 2.0) * 0.9), k));
		r = mix(r, 0.92, k);
		h = mix(h, gn.a, k);
	}
	float v = COLOR.r;
	float s = snow_on(normalize(wn), wp, v);
	snowed(c, wnn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(wnn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.4;
	AO = v * mix(mix(0.45, 1.0, smoothstep(0.0, 0.5, h)), 1.0, s);
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = bounced(c, wnn, v);
	float gl = clamp(1.0 - (distance(wp, hole.xyz) - hole.w) / 1.3, 0.0, 1.0);
	EMISSION += vec3(3.0, 0.25, 0.1) * gl * gl * hole_glow;
}
"""

## the mine island: its painted ground says what each spot is (grass, earth or
## rock), like the normal one's textures
const MINE := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D green_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D green_n : filter_linear_mipmap_anisotropic, repeat_enable;
//LIB
//SNOW
//TRI
//VARY
void fragment() {
	vec3 c0 = COLOR.rgb;
	float mx = max(c0.r, max(c0.g, c0.b));
	bool gr = c0.g > c0.r * 1.08 && c0.g > c0.b * 1.08;
	bool ea = !gr && c0.r > c0.b * 1.3 && c0.r >= c0.g && mx < 0.45;
	vec3 g = normalize(on);
	vec3 w = tri_w(g);
	float mid = n3(op * 0.37);
	vec3 nn = g;
	vec4 n;
	vec3 c;
	float r;
	if (gr) {
		n = tri_n(grass_n, op * 0.52, w, nn, 1.0);
		c = tri(grass_a, op * 0.52, w).rgb * mix(vec3(0.62, 0.80, 0.50), vec3(1.05, 1.02, 0.78), smoothstep(0.3, 0.7, n3(vec3(op.x, 3.0, op.z) * 0.031)));
		r = n.b * 0.9 + 0.08;
	} else if (ea) {
		n = tri_n(soil_n, op * 0.5, w, nn, 1.0);
		c = tri(soil_a, op * 0.5, w).rgb * mix(0.55, 0.95, mid);
		r = 0.95;
	} else {
		n = tri_n(rock_n, op * 0.40, w, nn, 1.0);
		c = tri(rock_a, op * 0.40, w).rgb * mix(0.72, 1.10, smoothstep(0.3, 0.7, mid));
		// ore close by shows in the rock
		float sat = (mx - min(c0.r, min(c0.g, c0.b))) / max(mx, 0.001);
		c = mix(c, c0 * (0.6 + n.a), smoothstep(0.45, 0.8, sat) * 0.6);
		r = n.b * 0.75 + 0.28;
	}
	vec3 wnn = normalize(mat3(MODEL_MATRIX) * nn);
	vec3 gw = normalize(wn);
	float dug = 1.0 - step(0.5, COLOR.a);
	float v = mix(0.30, 1.0, smoothstep(-0.7, 0.75, gw.y)) * mix(1.0, 0.55, dug);
	if (!gr && dug < 0.5) {
		float m = smoothstep(0.35, 0.8, gw.y + (mid - 0.5) * 1.8);
		if (m > 0.01) {
			vec4 gn = texture(green_n, op.xz * 0.9);
			float k = over(n.a, gn.a, m, 0.25);
			c = mix(c, texture(green_a, op.xz * 0.9).rgb, k);
			r = mix(r, 0.92, k);
		}
	}
	float s = snow_on(gw, wp, v) * (1.0 - dug);
	snowed(c, wnn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(wnn, 0.0)).xyz);
	ROUGHNESS = clamp(r, 0.0, 1.0);
	SPECULAR = 0.35;
	AO = v * mix(mix(0.5, 1.0, smoothstep(0.0, 0.5, n.a)), 1.0, s);
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = bounced(c, wnn, v);
}
"""

const BARK := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D bark_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark2_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark2_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D green_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D green_n : filter_linear_mipmap_anisotropic, repeat_enable;
//LIB
//SNOW
//VARY
void fragment() {
	// (the deep cracks really look deep close up: the picture slides with the view)
	vec3 vt = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), max(dot(VIEW, NORMAL), 0.3));
	float close = smoothstep(4.0, 1.2, length(VERTEX));
	vec2 uv = UV;
	if (close > 0.0) {
		float h0 = texture(bark_n, uv).a;
		uv -= vec2(vt.x, -vt.y) / vt.z * (1.0 - h0) * 0.010 * close;
	}
	vec4 n = texture(bark_n, uv);
	vec3 c = texture(bark_a, uv).rgb;
	float big = n3(op * 0.11 + 0.4);
	float mid = n3(op * 0.43);
	float k2 = smoothstep(0.46, 0.60, big + (n.a - 0.5) * 0.25);
	c = mix(c, texture(bark2_a, uv * vec2(1.0, 1.0) * 1.0 + 0.37).rgb, k2);
	n = mix(n, texture(bark2_n, uv + 0.37), k2);
	c *= mix(vec3(0.70, 0.68, 0.70), vec3(1.10, 1.02, 0.92), smoothstep(0.3, 0.7, mid));
	c *= mix(1.0, 0.72, COLOR.b);
	vec3 g = normalize(wn);
	float r = clamp(n.b * 0.45 + 0.52, 0.0, 1.0);
	vec3 t3 = vec3(n.xy * 2.0 - 1.0, 0.0) * 1.55;
	float h = n.a;
	// moss: from the ground up, and on the side the sun never reaches
	float mo = COLOR.g * 0.95 + smoothstep(0.1, -0.9, g.z) * 0.30 + smoothstep(0.35, 0.9, g.y) * 0.45;
	float m = smoothstep(0.42, 0.86, mo + (big - 0.5) * 1.3 + (mid - 0.5) * 0.9 - 0.10);
	float km = 0.0;
	if (m > 0.01) {
		vec4 gn = texture(green_n, UV * 2.1);
		km = over(h, gn.a, m, 0.22);
		c = mix(c, texture(green_a, UV * 2.1).rgb * mix(vec3(0.8, 0.85, 0.65), vec3(1.15, 1.05, 0.7), mid), km);
		t3 = mix(t3, vec3(gn.xy * 2.0 - 1.0, 0.0), km);
		r = mix(r, 0.93, km);
		h = mix(h, gn.a, km);
	}
	vec3 vn = normalize(TANGENT * t3.x + BINORMAL * t3.y + NORMAL);
	vec3 nn = normalize((INV_VIEW_MATRIX * vec4(vn, 0.0)).xyz);
	float v = COLOR.r;
	float s = snow_on(g, wp, v);
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.3;
	AO = v * mix(mix(0.40, 1.0, smoothstep(0.0, 0.6, h)), 1.0, s);
	AO_LIGHT_AFFECT = 0.45;
	EMISSION = bounced(c, nn, v);
}
"""

const WOOD := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D wood_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_n : filter_linear_mipmap_anisotropic, repeat_enable;
//LIB
//SNOW
//VARY
void fragment() {
	vec4 n = texture(wood_n, UV);
	vec3 c = texture(wood_a, UV).rgb;
	float rnd = COLOR.g;
	// every board aged a little differently: silver gray to warm brown
	float gray = lum(c);
	c = mix(vec3(gray) * vec3(1.02, 1.0, 0.97), c * vec3(1.12, 0.98, 0.82), 0.45 + 0.55 * fract(rnd * 7.31));
	c *= 0.78 + 0.42 * rnd;
	c *= 1.0 - COLOR.b * 0.4;
	float mid = n3(op * 0.6);
	c *= mix(0.82, 1.08, smoothstep(0.3, 0.7, mid));
	vec3 g = normalize(wn);
	// green with damp in places
	float al = smoothstep(0.56, 0.72, n3(op * 0.31 + 0.7) + (1.0 - COLOR.r) * 0.10);
	c = mix(c, c * vec3(0.72, 0.95, 0.50), al * 0.6);
	vec3 vn = normalize(TANGENT * (n.x * 2.0 - 1.0) * 1.2 + BINORMAL * (n.y * 2.0 - 1.0) * 1.2 + NORMAL);
	vec3 nn = normalize((INV_VIEW_MATRIX * vec4(vn, 0.0)).xyz);
	float r = clamp(n.b * 0.5 + 0.42, 0.0, 1.0);
	float v = COLOR.r;
	float s = snow_on(g, wp, v);
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.35;
	AO = v * mix(mix(0.45, 1.0, smoothstep(0.0, 0.5, n.a)), 1.0, s);
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = bounced(c, nn, v);
}
"""

## a sawn end: rings, cracks, saw marks (UV: from the middle, 1 at the bark)
const CUT := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
//LIB
//SNOW
//VARY
void fragment() {
	float R = UV2.y;
	vec2 q = UV;
	vec3 sd = vec3(UV2.x * 9.0);
	float wob = n3(vec3(q * 0.35, UV2.x)) - 0.5;
	float rr = length(q) * (1.0 + wob * 0.34);
	float a = atan(q.y, q.x);
	// one ring a year, thick and thin
	float dist = rr * R;
	float yr = dist * 95.0 + n3(vec3(dist * 1.3, UV2.x, 0.5)) * 9.0;
	float fine = clamp(1.0 - fwidth(yr) * 0.8, 0.0, 1.0);
	float ring = pow(abs(sin(yr * 1.5708)), 0.6);
	float band = n3(vec3(dist * 1.9 + UV2.x * 5.0, 0.3, 0.7));
	vec3 c = mix(vec3(0.36, 0.20, 0.10), vec3(0.62, 0.44, 0.26), smoothstep(0.15, 0.95, rr));
	c *= mix(1.0, 0.72 + 0.40 * ring, fine) * (0.72 + 0.56 * band);
	// drying cracks from the middle out
	float ck = 0.0;
	for (int i = 0; i < 5; i++) {
		float f = float(i);
		float ca = fract(UV2.x * 7.7 + f * 0.381) * 6.2832;
		float d = abs(sin((a - ca + wob * 0.5) * 0.5)) * 2.0 * rr * R;
		float len = 0.35 + 0.6 * fract(UV2.x * 3.1 + f * 0.713);
		ck = max(ck, smoothstep(0.012 * (1.0 - rr / len) + 0.002, 0.0, d) * step(rr, len));
	}
	c *= 1.0 - 0.8 * ck;
	float gray = n3(op * 0.9);
	c = mix(c, vec3(lum(c)) * 1.05, smoothstep(0.35, 0.65, gray) * 0.7);
	// the bark round the edge
	float bark = smoothstep(0.955, 0.975, length(q));
	c = mix(c, vec3(0.10, 0.075, 0.05), bark);
	vec3 g = normalize(wn);
	float saw = sin((q.x * cos(UV2.x * 20.0) + q.y * sin(UV2.x * 20.0)) * R * 420.0 + wob * 4.0) * clamp(1.0 - length(VERTEX) * 0.35, 0.0, 1.0);
	vec3 nn = normalize(g + n3g(op * 1.6) * 0.18 + n3g(op * 7.0) * 0.10 + vec3(0.02 * saw));
	float r = 0.82;
	float v = COLOR.r;
	float s = snow_on(g, wp, v);
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.3;
	AO = v * (1.0 - 0.6 * ck);
	AO_LIGHT_AFFECT = 0.3;
	EMISSION = bounced(c, nn, v);
}
"""

## mushroom caps (UV2.x: which kind; UV: round it, and 0 middle to 1 edge)
const CAP := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
//LIB
//SNOW
//VARY
void fragment() {
	float kind = floor(UV2.x + 0.5);
	float R = UV2.y;
	float t = clamp(UV.y, 0.0, 1.6);
	float an = UV.x * 6.28318;
	float a = n3(op * 0.55);
	float b = n3(op * 2.1);
	float f = n3(op * 9.0);
	float rnd = COLOR.g;
	vec3 c;
	float r = 0.5;
	float bk = 0.10;
	float bf = 0.05;
	float coat = 0.0;
	vec3 sss = vec3(0.25, 0.10, 0.05);
	// fine lines running down to the edge
	float ray = n3(vec3(cos(an) * R * 1.3, 0.13, sin(an) * R * 1.3) * 1.7);
	float ray2 = sin(an * floor(18.0 * R + 40.0) + b * 5.0);
	if (kind < 0.5) {
		// penny bun: brown bread crust, paler at the edge
		c = mix(vec3(0.235, 0.105, 0.040), vec3(0.42, 0.235, 0.105), smoothstep(0.25, 1.0, t + (a - 0.5) * 0.9));
		c = mix(c, vec3(0.60, 0.42, 0.23), smoothstep(0.93, 1.0, t) * 0.7);
		c *= 0.70 + 0.62 * b;
		c = mix(c, c * vec3(0.70, 0.62, 0.56), smoothstep(0.45, 0.85, a + (f - 0.5) * 0.3));
		r = mix(0.50, 0.30, smoothstep(0.35, 0.65, a));
		bk = 0.20;
		bf = 0.10;
	} else if (kind < 1.5) {
		// fly agaric: wet red skin, orange where the rain got at it
		c = mix(vec3(0.46, 0.012, 0.006), vec3(0.62, 0.060, 0.010), smoothstep(0.35, 0.75, a + t * 0.25));
		c = mix(c, vec3(0.70, 0.17, 0.02), smoothstep(0.86, 1.02, t + (a - 0.5) * 0.25) * 0.65);
		c *= 0.82 + 0.36 * b;
		c *= 1.0 - 0.13 * smoothstep(0.80, 1.0, t) * (0.5 + 0.5 * ray2);
		r = 0.36;
		coat = 0.45;
		sss = vec3(0.55, 0.06, 0.02);
	} else if (kind < 2.5) {
		// violet webcap: dark felt, a little scaly
		c = mix(vec3(0.085, 0.030, 0.135), vec3(0.19, 0.085, 0.25), smoothstep(0.3, 0.8, b + t * 0.2));
		c = mix(c, vec3(0.30, 0.18, 0.30), smoothstep(0.52, 0.72, f) * 0.35);
		r = 0.74;
		bk = 0.10;
		bf = 0.30;
	} else if (kind < 3.5) {
		// pink waxcap: smooth, waxy, see-through at the edge
		c = mix(vec3(0.62, 0.13, 0.20), vec3(0.80, 0.36, 0.38), smoothstep(0.1, 1.0, t + (a - 0.5) * 0.5));
		c *= 0.90 + 0.2 * b;
		c *= 1.0 - 0.10 * smoothstep(0.55, 1.0, t) * (0.5 + 0.5 * ray2);
		r = 0.46;
		coat = 0.22;
		sss = vec3(0.70, 0.22, 0.22);
	} else if (kind < 4.5) {
		// bracket: a ring for every spell of growing
		float q = t * (1.0 + (a - 0.5) * 0.16);
		float z = n3(vec3(q * 1.55, 0.21, rnd));
		float zz = n3(vec3(q * 5.3, 0.71, rnd));
		c = mix(vec3(0.115, 0.050, 0.022), vec3(0.43, 0.225, 0.085), smoothstep(0.38, 0.62, z));
		c = mix(c, vec3(0.30, 0.10, 0.035), smoothstep(0.52, 0.66, zz) * 0.7);
		c = mix(c, vec3(0.74, 0.62, 0.42), smoothstep(0.90, 0.985, q));
		c *= 0.80 + 0.4 * b;
		if (UV.y > 1.05) {
			// pores underneath
			vec2 pu = op.xz * 150.0;
			vec2 pc = fract(pu + vec2(step(0.5, fract(pu.y * 0.5)) * 0.5, 0.0)) - 0.5;
			float po = smoothstep(0.42, 0.22, length(pc)) * smoothstep(2.0, 0.5, length(VERTEX));
			c = vec3(0.66, 0.55, 0.38) * (0.85 + 0.3 * b) * (1.0 - 0.45 * po);
			r = 0.9;
		} else {
			r = mix(0.36, 0.72, smoothstep(0.4, 0.6, zz));
		}
		bk = 0.14;
		bf = 0.08;
	} else {
		// the white scraps on a fly agaric
		c = vec3(0.80, 0.72, 0.55) * (0.72 + 0.45 * f);
		r = 0.88;
		bk = 0.12;
		bf = 0.35;
		sss = vec3(0.3, 0.25, 0.2);
	}
	// slugs and time: nicks and dirt
	float nick = smoothstep(0.80, 0.86, n3(op * 2.3 + 0.55) + (f - 0.5) * 0.22) * step(kind, 3.6);
	c = mix(c, vec3(0.50, 0.36, 0.22), nick * 0.55);
	vec3 g = normalize(wn);
	vec3 nn = normalize(g + mat3(MODEL_MATRIX) * (n3g(op * 0.9) * bk + n3g(op * 4.0) * bk * 0.7 + n3g(op * 14.0) * bf));
	float v = COLOR.r;
	float s = snow_on(g, wp, v);
	// drops of dew in the morning, rain-wet patches
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.45;
	CLEARCOAT = coat * (1.0 - s);
	CLEARCOAT_ROUGHNESS = 0.20;
	BACKLIGHT = sss * 0.35 * (1.0 - s);
	AO = v;
	AO_LIGHT_AFFECT = 0.1;
	EMISSION = bounced(c, nn, v);
}
"""

## the thin blades under a cap
const GILL := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
//LIB
//VARY
void fragment() {
	float kind = floor(UV2.x + 0.5);
	vec3 c = vec3(0.78, 0.70, 0.55);
	if (kind < 0.5) c = vec3(0.66, 0.53, 0.33);
	else if (kind > 1.5 && kind < 2.5) c = vec3(0.30, 0.17, 0.33);
	else if (kind > 2.5) c = vec3(0.80, 0.60, 0.55);
	float b = n3(op * 3.1);
	// (a blade seen from its edge: these can go past their ends there, which
	// made black and pink dots)
	vec3 k = clamp(COLOR.rgb, 0.0, 1.0);
	NORMAL = dot(NORMAL, NORMAL) > 0.5 ? NORMAL : VIEW;
	c *= (0.72 + 0.5 * b) * mix(0.42, 1.0, k.b);
	c = mix(c, c * vec3(0.80, 0.70, 0.58), smoothstep(0.40, 0.90, n3(op * 0.7) + (b - 0.5) * 0.35));
	ALBEDO = c;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	vec3 nn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	BACKLIGHT = c * 0.55;
	float v = k.r;
	AO = mix(v, 1.0, 0.12) * mix(0.4, 1.0, k.b);
	AO_LIGHT_AFFECT = 0.3;
	EMISSION = bounced(c, nn, v) * 1.25;
}
"""

const STEM := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
//LIB
//SNOW
//VARY
void fragment() {
	float kind = floor(UV2.x + 0.5);
	vec3 c = vec3(0.74, 0.67, 0.53);
	if (kind < 0.5) c = vec3(0.60, 0.47, 0.30);
	else if (kind > 1.5 && kind < 2.5) c = vec3(0.33, 0.23, 0.34);
	else if (kind > 2.5) c = vec3(0.80, 0.62, 0.56);
	// fibres up the stalk
	vec3 q = vec3(op.x * 5.0, op.y * 0.35, op.z * 5.0);
	float a = n3(q);
	float b = n3(q * vec3(3.1, 2.0, 3.1));
	float m = n3(op * 0.8);
	c *= 0.62 + 0.40 * a + 0.36 * b;
	c = mix(c, c * vec3(0.76, 0.66, 0.54), smoothstep(0.38, 0.90, m + (b - 0.5) * 0.4));
	// scaly rings low down, earth at the foot
	float sc = smoothstep(0.35, 0.05, COLOR.b) * (1.0 - COLOR.g * 0.4);
	float rg = sin(op.y * 42.0 + a * 6.0);
	c = mix(c, vec3(0.80, 0.73, 0.58) * (0.75 + 0.4 * b), sc * smoothstep(0.1, 0.8, rg) * 0.55 * step(0.5, kind));
	c = mix(c, vec3(0.16, 0.11, 0.07), smoothstep(0.55, 1.0, COLOR.g + (b - 0.5) * 0.5) * 0.8);
	vec3 g = normalize(wn);
	vec3 vn = NORMAL;
	vec3 fg = normalize((INV_VIEW_MATRIX * vec4(vn, 0.0)).xyz);
	vec3 gr = n3g(q) * vec3(1.0, 0.07, 1.0) * 0.22 + n3g(q * vec3(3.1, 2.0, 3.1)) * vec3(1.0, 0.2, 1.0) * 0.22 + n3g(op * 1.4) * 0.12;
	gr.y += cos(op.y * 42.0 + a * 6.0) * sc * 0.25 * step(0.5, kind);
	vec3 nn = normalize(fg - (gr - fg * dot(gr, fg)));
	float r = 0.78;
	float v = COLOR.r;
	float s = snow_on(g, wp, v);
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.3;
	BACKLIGHT = c * 0.18;
	AO = v * mix(0.6, 1.0, a);
	AO_LIGHT_AFFECT = 0.2;
	EMISSION = bounced(c, nn, v);
}
"""

## (build 89) painted wood, cloth, brass: its own color (UV2.x red, COLOR.gb),
## how shiny in UV2.y, worn a little
const PAINT := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform float bounce_k = 1.0;
//LIB
//SNOW
//VARY
void fragment() {
	vec3 c = vec3(UV2.x, COLOR.g, COLOR.b);
	float a = n3(op * 0.9);
	float b = n3(op * vec3(7.0, 7.0, 7.0));
	float f = n3(op * 31.0);
	c *= 0.74 + 0.34 * a + 0.20 * b;
	// rubbed off here and there
	float worn = smoothstep(0.70, 0.86, b * 0.6 + a * 0.5);
	c = mix(c, vec3(0.36, 0.27, 0.18) * (0.6 + 0.6 * f), worn * 0.45 * step(UV2.y, 0.5));
	vec3 fg = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 nn = bump(fg, n3g(op * 9.0) * 0.10 + n3g(op * 31.0) * 0.14 * UV2.y, 1.0);
	float r = clamp(UV2.y + (b - 0.5) * 0.18, 0.12, 1.0);
	float v = COLOR.r;
	float s = snow_on(normalize(wn), wp, v);
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.45;
	AO = v;
	AO_LIGHT_AFFECT = 0.25;
	EMISSION = bounced(c, nn, v) * bounce_k;
}
"""

## (build 89) the new map's running water: a stream (UV2.x 0), a waterfall
## (1), the end of the stream falling into the sky (2). UV: across it, meters
## along it.
const RUNNING := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx;
//LIB
varying float kind;
varying vec3 wt;
varying vec3 wb;
varying vec3 wn;
void vertex() {
	kind = UV2.x;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	wt = normalize(cross(vec3(0.0, 0.0, 1.0) + wn.yzx * 0.01, wn));
	wb = cross(wn, wt);
}
void fragment() {
	float fall = step(0.5, kind);
	vec3 q = vec3(UV.x * mix(1.1, 1.7, fall), UV.y * mix(0.55, 0.16, fall) - TIME * mix(0.42, 0.85, fall), 0.37 + fall * 0.21);
	float a = n3(q);
	float b = n3(q * vec3(2.6, 2.2, 1.0) + vec3(0.3, -TIME * 0.21, 0.4));
	float c = n3(q * vec3(6.1, 3.0, 1.0) + vec3(0.7, -TIME * 0.55, 0.1));
	float edge = min(UV.x, 1.0 - UV.x) * 2.0;
	float streak = a * 0.45 + b * 0.35 + c * 0.20;
	// white where it falls, breaks and rubs along the stones
	float foam = smoothstep(mix(0.62, 0.40, fall), mix(0.78, 0.66, fall), streak + (1.0 - smoothstep(0.0, 0.30, edge)) * 0.16);
	vec3 g = n3g(q) * 0.5 + n3g(q * vec3(2.6, 2.2, 1.0) + vec3(0.3, -TIME * 0.21, 0.4)) * 0.6 + n3g(q * vec3(6.1, 3.0, 1.0)) * 0.3;
	vec3 fg = normalize((INV_VIEW_MATRIX * vec4(FRONT_FACING ? NORMAL : -NORMAL, 0.0)).xyz);
	vec3 nn = normalize(fg - (wt * g.x + wb * g.y) * mix(0.32, 0.55, fall));
	float gone = step(1.5, kind) * smoothstep(3.0, 14.5, UV.y);
	ALBEDO = mix(vec3(0.020, 0.055, 0.060), vec3(0.80, 0.86, 0.88), foam);
	ROUGHNESS = mix(0.05, 0.55, foam);
	SPECULAR = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	BACKLIGHT = vec3(0.30, 0.38, 0.40) * fall * foam;
	ALPHA = clamp(mix(0.52, 0.42, fall) + foam * 0.5, 0.0, 0.96) * smoothstep(0.0, 0.14, edge) * (1.0 - gone);
}
"""

## little mushrooms that glow in the dark (some really do)
const GLOW := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float glow = 0.0;
//LIB
//SNOW
//VARY
void fragment() {
	float tint = step(6.5, UV2.x);
	vec3 li = mix(vec3(1.0, 0.52, 0.12), vec3(0.16, 1.0, 0.55), tint);
	vec3 c = mix(vec3(0.62, 0.43, 0.22), vec3(0.62, 0.66, 0.56), tint);
	float b = n3(op * 5.0);
	float cap = step(0.5, COLOR.g + 0.5 * step(0.01, UV.y) * 0.0);
	c *= 0.7 + 0.6 * b;
	c = mix(c * vec3(1.0, 0.92, 0.8), c, 0.5);
	vec3 g = normalize(wn);
	vec3 nn = normalize(g + n3g(op * 6.0) * 0.15);
	float r = 0.42;
	float v = COLOR.r;
	float s = snow_on(g, wp, v) * 0.6;
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	BACKLIGHT = c * 0.5;
	AO = v;
	float pulse = 0.85 + 0.15 * sin(TIME * 0.7 + wp.x * 3.0 + wp.z * 2.0);
	float k = COLOR.b * (0.55 + 0.45 * b) * mix(1.0, 1.7, COLOR.a);
	EMISSION = bounced(c, nn, v) + li * glow * k * pulse * (1.0 - s * 0.6);
}
"""

const CRYSTAL := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float glow = 0.0;
//LIB
//VARY
void fragment() {
	// quartz: clear with a tint, veils and cracks inside it
	vec3 tint = mix(vec3(0.26, 0.62, 0.80), vec3(0.44, 0.20, 0.78), UV2.x);
	vec3 g = normalize(wn);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 rd = refract(-vw, g, 1.0 / 1.45);
	float d = 0.0;
	float veil = 0.0;
	float bright = 0.0;
	for (int i = 0; i < 6; i++) {
		d += UV2.y * 0.30;
		vec3 q = op + rd * d;
		float n = n3(q * vec3(1.1, 0.35, 1.1));
		float fr = abs(n3(q * 0.8 + 0.4) - 0.5);
		veil += smoothstep(0.50, 0.72, n) * exp(-d * 0.7);
		bright += smoothstep(0.022, 0.0, fr) * exp(-d * 0.6);
	}
	veil = veil / 6.0 + mix(0.55, 0.0, smoothstep(0.0, 0.55, COLOR.b));
	bright /= 6.0;
	// lines across every face, as they grow
	float st = n3(vec3(0.3, UV.y * 3.7, COLOR.g * 5.0));
	vec3 nn = normalize(g + n3g(op * 1.1) * 0.05 + vec3(0.0, (st - 0.5) * 0.10, 0.0));
	ALBEDO = mix(tint * 0.12, mix(vec3(0.80, 0.84, 0.90), tint * 1.1, 0.62), clamp(veil * 0.95, 0.0, 0.70));
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = mix(0.05, 0.28, clamp(veil + smoothstep(0.55, 0.7, st) * 0.3, 0.0, 1.0));
	SPECULAR = 0.65;
	RIM = 0.25;
	BACKLIGHT = tint * 0.8;
	AO = mix(COLOR.r, 1.0, 0.3);
	// the light that gets inside comes back out
	vec3 inside = tint * (0.35 + 0.65 * tint) * (real_bounce.rgb * 1.6 + vec3(0.06, 0.08, 0.11) * real_sun.w);
	EMISSION = inside * (0.25 + veil * 0.8 + bright * 3.0) + tint * glow * (0.10 + bright * 1.4 + veil * 0.25);
}
"""

const ROPE := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
//LIB
//SNOW
//VARY
void fragment() {
	// three strands twisted together, each of little fibres
	float x = UV.x * 3.0 + UV.y * 3.0;
	float s1 = fract(x) - 0.5;
	float h = sqrt(max(1.0 - s1 * s1 * 4.0, 0.0));
	float fib = n3(vec3(UV.x * 1.7 - UV.y * 1.2, UV.y * 0.25 + UV.x, 0.3) * 3.0);
	float fa = clamp(2.2 - length(VERTEX) * 0.5, 0.0, 1.0);
	vec3 c = vec3(0.46, 0.35, 0.205) * (0.55 + 0.55 * h) * mix(1.0, 0.65 + 0.7 * fib, fa);
	c = mix(c, vec3(lum(c)) * vec3(0.98, 1.0, 0.92), 0.35);
	vec3 vn = normalize(NORMAL + (TANGENT * 0.7 + BINORMAL * 0.55) * -s1 * 1.7 * h);
	vec3 nn = normalize((INV_VIEW_MATRIX * vec4(vn, 0.0)).xyz);
	nn = normalize(nn + n3g(op * 9.0) * 0.22 * fa);
	float r = 0.92;
	float v = COLOR.r;
	float s = snow_on(normalize(wn), wp, v) * 0.7;
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.2;
	AO = v * mix(0.35, 1.0, h);
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = bounced(c, nn, v);
}
"""

## giant flowers, lily pads, water lilies and cattails (UV2.x: which)
const PETAL := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
//LIB
//SNOW
//VARY
void fragment() {
	float kind = floor(UV2.x + 0.5);
	vec3 c = vec3(0.8);
	vec3 bl = vec3(0.3);
	float r = 0.55;
	float veins = 0.0;
	float b = n3(op * 2.3);
	float f = n3(op * 11.0);
	vec3 extra = vec3(0.0);
	if (kind < 2.5 || kind == 7.0) {
		// petals: fine veins from the foot to the tip
		float u = UV.x - 0.5;
		veins = sin(u * 70.0 * (1.0 - 0.4 * UV.y) + sin(UV.y * 9.0 + u * 20.0) * 0.6);
		vec3 tipc = kind < 0.5 ? vec3(0.78, 0.20, 0.40) : (kind < 1.5 ? vec3(0.20, 0.34, 0.78) : vec3(0.88, 0.86, 0.80));
		vec3 foot = kind < 0.5 ? vec3(0.52, 0.04, 0.16) : (kind < 1.5 ? vec3(0.62, 0.66, 0.85) : vec3(0.70, 0.72, 0.38));
		if (kind == 7.0) {
			tipc = vec3(0.86, 0.45, 0.60);
			foot = vec3(0.90, 0.82, 0.72);
		}
		c = mix(foot, tipc, smoothstep(0.0, 0.55, COLOR.b + (b - 0.5) * 0.3));
		c = mix(c, c * 1.35, smoothstep(0.7, 1.0, COLOR.b) * 0.4);
		c *= 0.90 + 0.10 * veins;
		c *= 0.88 + 0.24 * f;
		bl = c * 0.7;
		r = 0.5;
	} else if (kind < 3.5) {
		// a big leaf
		float u = UV.x - 0.5;
		float side = sin((UV.y - abs(u) * 0.9) * 75.0);
		float mid = smoothstep(0.035, 0.0, abs(u));
		c = mix(vec3(0.10, 0.20, 0.045), vec3(0.19, 0.30, 0.07), b);
		c = mix(c, vec3(0.38, 0.45, 0.20), max(mid, smoothstep(0.86, 1.0, side) * 0.55));
		veins = side;
		bl = vec3(0.20, 0.30, 0.04);
		r = 0.42;
	} else if (kind < 4.5) {
		// the hairy stalk
		c = mix(vec3(0.13, 0.22, 0.06), vec3(0.24, 0.30, 0.11), n3(vec3(op.x * 6.0, op.y * 0.5, op.z * 6.0)));
		c = mix(c, vec3(0.28, 0.12, 0.10), smoothstep(0.55, 0.0, COLOR.b) * 0.5);
		bl = vec3(0.10, 0.14, 0.03);
		r = 0.7;
	} else if (kind < 5.5) {
		// the middle: florets in two sets of spirals
		vec2 q = UV;
		float rr = length(q);
		float an = atan(q.y, q.x);
		float sp1 = sin(an * 21.0 + pow(rr, 0.6) * 42.0);
		float sp2 = sin(an * 34.0 - pow(rr, 0.6) * 58.0);
		float dot1 = smoothstep(-0.4, 1.0, sp1 * 0.5 + sp2 * 0.5);
		c = mix(vec3(0.34, 0.17, 0.02), vec3(0.86, 0.52, 0.05), dot1);
		c = mix(c, vec3(0.30, 0.34, 0.06), smoothstep(0.35, 0.0, rr) * 0.75);
		c *= 0.8 + 0.4 * f;
		veins = dot1 * 2.0 - 1.0;
		bl = c * 0.2;
		r = 0.8;
	} else if (kind < 6.5) {
		// a lily pad: veins from the notch, waxy
		float rr = length(UV);
		float an = atan(UV.y, UV.x);
		float ve = smoothstep(0.93, 1.0, cos(an * 13.0 + (b - 0.5) * 1.5));
		c = mix(vec3(0.085, 0.17, 0.035), vec3(0.19, 0.27, 0.06), smoothstep(0.3, 0.7, b + rr * 0.2));
		c = mix(c, vec3(0.30, 0.35, 0.13), ve * (1.0 - rr) * 0.8);
		c = mix(c, vec3(0.32, 0.14, 0.07), smoothstep(0.90, 1.0, rr + (f - 0.5) * 0.12) * 0.7);
		c = mix(c, vec3(0.42, 0.33, 0.09), smoothstep(0.66, 0.74, n3(op * 1.9 + COLOR.g)) * 0.7);
		veins = ve;
		bl = vec3(0.12, 0.2, 0.02);
		r = 0.24;
	} else {
		// a cattail
		c = vec3(0.17, 0.085, 0.035) * (0.65 + 0.7 * f);
		r = 0.95;
		bl = vec3(0.0);
	}
	vec3 vn = NORMAL;
	vec3 fg = normalize((INV_VIEW_MATRIX * vec4(vn, 0.0)).xyz);
	vec3 gr = n3g(op * 3.0) * 0.16 + n3g(op * 12.0) * (kind > 3.5 && kind < 5.5 ? 0.30 : 0.10);
	vec3 nn = normalize(fg - (gr - fg * dot(gr, fg)));
	float v = COLOR.r;
	float s = snow_on(fg, wp, v) * (kind > 5.5 && kind < 6.5 ? 0.55 : 0.8);
	snowed(c, nn, r, wp, VERTEX, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.4;
	BACKLIGHT = bl * (1.0 - s);
	AO = v * (0.8 + 0.2 * veins);
	AO_LIGHT_AFFECT = 0.15;
	EMISSION = bounced(c, nn, v);
}
"""

const METAL := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
//LIB
//VARY
void fragment() {
	float b = n3(op * 9.0);
	ALBEDO = mix(vec3(0.20, 0.19, 0.18), vec3(0.24, 0.10, 0.04), smoothstep(0.45, 0.6, b));
	METALLIC = mix(0.9, 0.1, smoothstep(0.45, 0.6, b));
	ROUGHNESS = mix(0.35, 0.85, smoothstep(0.45, 0.6, b));
}
"""

## The wind, the same everywhere (the sounds and ropes work it out the same
## way: see RealWind): gusts that travel across the map.
const WIND := """
// how hard it blows at p right now (0 to about 1.6)
float gust_at(vec3 p) {
	vec2 d = real_wind.xz;
	float s = length(d);
	d /= max(s, 0.001);
	float a = dot(p.xz, d);
	float c = dot(p.xz, vec2(-d.y, d.x));
	float t = real_wind.w;
	float g = 0.5 + 0.5 * sin(a * 0.19 - t * 1.25 + 1.6 * sin(c * 0.11 + t * 0.23));
	float g2 = 0.5 + 0.5 * sin(a * 0.47 - t * 2.3 + 2.1 * sin(c * 0.27 - t * 0.41));
	return s * (1.0 - real_wind.y + real_wind.y * (g * g * 1.5 + g2 * 0.45));
}
vec3 wind_dir() { return vec3(real_wind.x, 0.0, real_wind.z) / max(length(real_wind.xz), 0.001); }
"""

const LEAF := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx, world_vertex_coords, alpha_to_coverage, depth_prepass_alpha;
uniform sampler2D leaf_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_n : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float snow_k = 1.0;
uniform vec4 bloom = vec4(0.0);
//LIB
//WIND
varying vec3 sn;
varying vec3 wp;
varying vec3 vt;
varying vec3 vb;
varying float gu;
void vertex() {
	vec3 p = VERTEX;
	sn = NORMAL;
	float g = gust_at(p);
	gu = g;
	vec3 d = wind_dir();
	float t = real_wind.w;
	float ph = UV2.x * 6.28 + dot(p, vec3(0.7, 0.3, 0.9));
	// the whole top leans with the gusts and swings back
	float sway = COLOR.a * COLOR.a;
	vec3 mv = d * g * sway * (0.055 + 0.035 * sin(t * 1.7 + p.x * 0.4 + p.z * 0.3));
	// each branch bobs, its end the most, and shivers when it blows hard
	float e = COLOR.b * COLOR.b;
	mv += (d * (0.045 + 0.06 * sin(t * (2.6 + UV2.y) + ph)) + vec3(0.0, 0.045, 0.0) * sin(t * (3.3 + UV2.y * 1.4) + ph * 1.7)) * g * e;
	mv += sn * sin(t * (9.0 + UV2.y * 5.0) + ph * 3.0 + UV.x * 14.0) * 0.012 * g * g * COLOR.b;
	VERTEX = p + mv;
	wp = VERTEX;
	vt = TANGENT;
	vb = BINORMAL;
}
void fragment() {
	vec4 a = texture(leaf_a, UV);
	// (small copies of the picture get thinner: keep the leaves as full far away)
	float mip = textureQueryLod(leaf_a, UV).x;
	float al = a.a * (1.0 + max(mip, 0.0) * 0.25);
	ALPHA = clamp(al, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALPHA_ANTIALIASING_EDGE = 0.30;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(leaf_a, 0));
	vec4 n = texture(leaf_n, UV);
	vec2 nt = n.xy * 2.0 - 1.0;
	vec3 g = normalize(sn);
	vec3 nn = normalize(g + (normalize(vt) * nt.x + normalize(vb) * nt.y) * 0.85);
	vec3 c = a.rgb;
	// every branch its own green, a few turning
	float hue = COLOR.g;
	c *= mix(vec3(0.66, 0.80, 0.52), vec3(1.16, 1.10, 0.78), hue);
	// (the new map's blossoms, and trees in autumn colors)
	vec3 petal = bloom.rgb * mix(vec3(0.72, 0.60, 0.72), vec3(1.15, 1.12, 1.08), hue) * (0.42 + 2.3 * lum(a.rgb));
	c = mix(c, petal, bloom.a);
	c *= 0.80 + 0.36 * n3(wp * 0.07);
	float v = COLOR.r * mix(0.55, 1.0, n.b);
	float s = real_snow * snow_k * smoothstep(0.28, 0.62, g.y + nt.y * 0.10 + (n3(wp * 0.9) - 0.5) * 0.9 + (a.r - 0.3) * 0.4 - (1.0 - COLOR.r) * 0.35);
	// frost, then lying snow
	c = mix(c, c * 0.55 + vec3(0.28, 0.31, 0.35), real_snow * snow_k * 0.35);
	c = mix(c, vec3(0.86, 0.89, 0.94), s * 0.92);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = mix(0.58, 0.78, s);
	SPECULAR = 0.22 * COLOR.r;
	BACKLIGHT = c * mix(vec3(1.05, 1.15, 0.45), vec3(1.05, 0.75, 0.80), bloom.a) * mix(0.95, 0.35, s) * mix(0.35, 1.0, COLOR.r);
	AO = v;
	AO_LIGHT_AFFECT = 0.45;
	EMISSION = bounced(c, nn, COLOR.r) * 0.55;
}
"""


static var _globals := false
static var _tex := {}
static var _shaders := {}
static var _noise: ImageTexture3D
static var _hair: ImageTexture3D


## Everything the shaders share, there before any of them is made.
static func add_globals() -> void:
	if _globals:
		return
	_globals = true
	for k in GLOBALS:
		RenderingServer.global_shader_parameter_add(k, GLOBALS[k][0], GLOBALS[k][1])


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		# (build 97: a missing picture shows MISSING TEXTURE; the bumps that go
		# with it are flat then)
		var file := DIR + "tex/" + name + ".webp"
		_tex[name] = MissingTexture.of(file) if name.ends_with("_a") else MissingTexture.bumps_of(file)
	return _tex[name]


## Smooth noise in 3 directions, with its slopes (64 cubed, repeats).
static func noise3() -> ImageTexture3D:
	if _noise == null:
		var b := FileAccess.get_file_as_bytes(DIR + "noise3.bin")
		var n := 64
		var imgs: Array[Image] = []
		for z in range(n):
			imgs.append(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, b.slice(z * n * n * 4, (z + 1) * n * n * 4)))
		# (and smaller copies of it, for far away)
		var all: Array[Image] = imgs.duplicate()
		var prev := imgs
		var m := n
		while m > 1:
			var next: Array[Image] = []
			for z in range(m / 2):
				var a: Image = prev[z * 2].duplicate()
				var a2: Image = prev[z * 2 + 1].duplicate()
				a.resize(m / 2, m / 2, Image.INTERPOLATE_BILINEAR)
				a2.resize(m / 2, m / 2, Image.INTERPOLATE_BILINEAR)
				var pa := a.get_data()
				var pb := a2.get_data()
				for i in range(pa.size()):
					pa[i] = (pa[i] + pb[i]) >> 1
				next.append(Image.create_from_data(m / 2, m / 2, false, Image.FORMAT_RGBA8, pa))
			all.append_array(next)
			prev = next
			m /= 2
		_noise = ImageTexture3D.new()
		_noise.create(Image.FORMAT_RGBA8, n, n, n, true, all)
	return _noise


## The rising lava: black crust in drifting plates, glowing where it tears
## open. (`ice`, in winter: ice floes on black, freezing water.)
const LAVA := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform float ice = 0.0;
uniform float power = 1.0;
//LIB
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float tm = TIME * mix(1.0, 0.35, ice);
	mat2 r1 = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	vec2 drift = vec2(0.012, 0.007) * tm;
	vec3 w = n3g(vec3(p * 0.019, 0.3 + tm * 0.0020));
	float big = n3(vec3(p * 0.043 + w.xy * 0.040 + drift * 0.30, tm * 0.0030));
	float mid = n3(vec3(r1 * p * 0.117 + w.yz * 0.050 + drift * 0.55, 0.4 + tm * 0.0060));
	float sml = n3(vec3(r1 * p * 0.53 + w.xz * 0.05 + drift * 1.6, 0.7 + tm * 0.0100));
	float tiny = n3(vec3(p * 2.9 + drift * 3.0, 0.2));
	// where two plates meet
	float c1 = 1.0 - abs(big - 0.5) * 9.0;
	float c2 = 1.0 - abs(mid - 0.52) * 11.0;
	float heat = max(c1, c2 * 0.80 * smoothstep(0.30, 0.55, big + (sml - 0.5) * 0.3)) + (sml - 0.5) * 0.70 + (tiny - 0.5) * 0.22;
	float d = length(VERTEX);
	float far = smoothstep(35.0, 150.0, d);
	float open = mix(smoothstep(0.10, 0.85, heat), 0.20, far);
	vec3 g = n3g(vec3(r1 * p * 0.53 + w.xz * 0.05 + drift * 1.6, 0.7 + tm * 0.0100)) * 0.55 + n3g(vec3(p * 2.9 + drift * 3.0, 0.2)) * 0.45;
	g.xz *= 1.0 - far;
	vec3 nn = normalize(vec3(-g.x, 1.6, -g.y) * vec3(1.0 - open * 0.7, 1.0, 1.0 - open * 0.7));
	vec3 c;
	float r;
	vec3 e = vec3(0.0);
	if (ice < 0.5) {
		// ropes of cooled crust, still a bit glassy
		float rope_ = 0.5 + 0.5 * sin((big * 60.0 + sml * 9.0));
		c = mix(vec3(0.012, 0.010, 0.010), vec3(0.055, 0.047, 0.043), sml * 0.7 + tiny * 0.3) * (0.7 + 0.5 * rope_);
		r = mix(0.52, 0.80, tiny);
		float o2 = open * open;
		e = vec3(0.090, 0.0045, 0.0) * smoothstep(-0.45, 0.45, mix(heat, 0.0, far))
			+ vec3(1.05, 0.125, 0.008) * o2
			+ vec3(0.95, 0.46, 0.065) * o2 * o2 * o2;
		e *= (0.80 + 0.35 * tiny + 0.10 * sin(tm * 1.3 + big * 30.0)) * power;
		r = mix(r, 0.35, open);
	} else {
		float sn = smoothstep(0.35, 0.7, sml + tiny * 0.3);
		c = mix(vec3(0.17, 0.29, 0.35), vec3(0.47, 0.53, 0.58), sn);
		r = mix(0.22, 0.85, sn);
		c = mix(c, vec3(0.006, 0.020, 0.028), open);
		r = mix(r, 0.04, open);
		nn = normalize(mix(nn, normalize(vec3(-g.x * 0.12, 1.0, -g.y * 0.12)), open));
		// a raised rim round each floe
		c = mix(c, vec3(0.55, 0.60, 0.64), smoothstep(0.0, 0.35, open) * smoothstep(0.62, 0.35, open) * (1.0 - far));
	}
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn * (FRONT_FACING ? 1.0 : -1.0), 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.5;
	EMISSION = e;
}
"""

## Where hairs grow: fine, evenly spaced specks in 3 directions (repeats).
static func hair3() -> ImageTexture3D:
	if _hair == null:
		var b := FileAccess.get_file_as_bytes(DIR + "hair3.bin")
		var n := 64
		var imgs: Array[Image] = []
		for z in range(n):
			imgs.append(Image.create_from_data(n, n, false, Image.FORMAT_R8, b.slice(z * n * n, (z + 1) * n * n)))
		_hair = ImageTexture3D.new()
		_hair.create(Image.FORMAT_R8, n, n, n, false, imgs)
	return _hair


## A material: its shader with the shared parts put in, its pictures.
static func mat(code: String, pics := {}, params := {}) -> ShaderMaterial:
	# (everything that looks the same shares one shader: it's only made once)
	var sh: Shader = _shaders.get(code)
	if sh == null:
		sh = Shader.new()
		sh.code = code.replace("//LIB", LIB).replace("//SNOW", SNOW_TEX).replace("//TRI", TRI).replace("//VARY", VARY).replace("//WIND", WIND)
		_shaders[code] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	if code.contains("//LIB"):
		m.set_shader_parameter("noise3", noise3())
	if code.contains("sampler3D hair3"):
		m.set_shader_parameter("hair3", hair3())
	if code.contains("//SNOW"):
		m.set_shader_parameter("snow_a", tex("snow_a"))
		m.set_shader_parameter("snow_n", tex("snow_n"))
	for k in pics:
		m.set_shader_parameter(k + "_a", tex(pics[k] + "_a"))
		m.set_shader_parameter(k + "_n", tex(pics[k] + "_n"))
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## All the map's materials, by the name each mesh ends with.
static func map_mats() -> Dictionary:
	add_globals()
	return {
		"ground": mat(GROUND, {"grass": "grass", "moss": "moss", "path": "path", "soil": "soil", "pebbles": "pebbles"}),
		"cliff": mat(ROCK, {"rock": "cliff", "green": "green", "soil": "soil"}, {"size": 0.34, "cliff": 1.0}),
		"rock": mat(ROCK, {"rock": "rock", "green": "green", "soil": "soil"}, {"size": 0.62, "cliff": 0.0}),
		"mine": mat(MINE, {"rock": "cliff", "grass": "grass", "soil": "soil", "green": "green"}),
		"bark": mat(BARK, {"bark": "bark", "bark2": "bark2", "green": "green"}),
		"wood": mat(WOOD, {"wood": "wood"}),
		"cut": mat(CUT),
		"cap": mat(CAP),
		"gill": mat(GILL),
		"stem": mat(STEM),
		"glow": mat(GLOW),
		"crystal": mat(CRYSTAL),
		"rope": mat(ROPE),
		"petal": mat(PETAL),
		"metal": mat(METAL),
		"leaf": mat(LEAF, {"leaf": "leaves"}),
		"leafp": mat(LEAF, {"leaf": "leaves"}, {"bloom": Vector4(0.86, 0.20, 0.42, 0.94)}),
		"leafg": mat(LEAF, {"leaf": "leaves"}, {"bloom": Vector4(0.80, 0.42, 0.07, 0.85)}),
		"leaft": mat(LEAF, {"leaf": "leaves"}, {"bloom": Vector4(0.10, 0.52, 0.44, 0.85)}),
		"running": mat(RUNNING),
		"paint": mat(PAINT),
		"wall": mat(PAINT, {}, {"bounce_k": 0.45}),
		"plant": mat(LEAF, {"leaf": "plants"}, {"snow_k": 0.7}),
	}
