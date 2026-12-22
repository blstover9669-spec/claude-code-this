class_name RealSky
extends Node3D
## REAL SCRAMBLE's sky and light: the sun really goes across the sky, and the
## colors come from how real air scatters its light (worked out by
## tools/real/make_sky.py). Day, sunset, a moonlit night, sunrise, again.

const AZ := 32
const EL := 48
const SU := 48
const S_MIN := -9.0
const S_MAX := 75.0
## seconds from sunrise to sunset, and through the night (the sun moves
## enough to see the shadows creep)
const DAY := 600.0
const NIGHT := 260.0
## the highest the sun gets (degrees)
const NOON := 54.0
## a pound of light: the air's numbers times this are the picture's
const K := 9.0

const SKY := """
shader_type sky;
render_mode use_debanding;
uniform sampler3D air : filter_linear, repeat_disable;
uniform sampler3D haze : filter_linear, repeat_disable;
uniform sampler2D noise2 : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.5, 0.5, 0.5);
uniform vec3 moon_dir = vec3(-0.5, 0.5, -0.5);
uniform float sun_01 = 0.5;
uniform vec3 sun_col = vec3(1.0);
uniform vec3 below = vec3(0.5);
uniform vec3 night_col = vec3(0.01);
uniform float night = 0.0;
uniform float k = 9.0;
uniform vec2 drift = vec2(0.0);
uniform float cover = 0.45;
float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
vec3 air_at(vec3 d) {
	float up = asin(clamp(d.y, 0.0, 1.0)) / 1.5707963;
	vec2 a = normalize(d.xz + vec2(1e-5));
	vec2 b = normalize(sun_dir.xz + vec2(1e-5));
	float az = acos(clamp(dot(a, b), -1.0, 1.0)) / 3.14159265;
	vec3 u = vec3(az * 31.0 / 32.0 + 0.5 / 32.0, sqrt(up) * 47.0 / 48.0 + 0.5 / 48.0, sun_01);
	float c = dot(d, sun_dir);
	float g = 0.78;
	float ph = 0.1193662 * ((1.0 - g * g) * (1.0 + c * c)) / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * c, 1.5));
	return (texture(air, u).rgb + texture(haze, u).rgb * ph) * k;
}
void sky() {
	vec3 d = EYEDIR;
	vec3 c = air_at(d) + night_col * (1.0 - 0.45 * max(d.y, 0.0));
	float h = d.y;
	if (!AT_CUBEMAP_PASS) {
		// stars, the moon with its seas, and the sun itself
		float s = dot(d, sun_dir);
		if (night > 0.01 && h > 0.0) {
			vec3 q = d * 190.0;
			vec3 ce = floor(q);
			float r = hash(ce);
			if (r > 0.968) {
				vec3 at = ce + 0.3 + 0.4 * vec3(hash(ce + 1.3), hash(ce + 2.7), hash(ce + 4.1));
				float di = length(q - normalize(at) * 190.0);
				float mag = pow((r - 0.968) / 0.032, 8.0) * 1.3 + 0.030;
				float tw = 0.78 + 0.22 * sin(TIME * (2.0 + 5.0 * hash(ce + 9.0)) + r * 900.0);
				vec3 sc = mix(vec3(1.0, 0.80, 0.62), vec3(0.72, 0.83, 1.0), hash(ce + 6.6));
				c += sc * mag * tw * smoothstep(0.55, 0.0, di) * night * smoothstep(0.0, 0.25, h);
			}
			// the milky way
			float mw = exp(-pow(dot(d, normalize(vec3(0.45, 0.30, 0.84))) * 3.4, 2.0));
			float mn = texture(noise2, d.xz * 0.55 / (d.y + 0.5) + 0.3).r * texture(noise2, d.xz * 1.7 / (d.y + 0.5)).g * 3.2;
			c += vec3(0.020, 0.021, 0.028) * mw * mn * night * smoothstep(0.02, 0.35, h);
		}
		float m = dot(d, moon_dir);
		if (m > 0.99965 && night > 0.0) {
			vec3 mu = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
			vec3 mv = cross(mu, moon_dir);
			vec2 q = vec2(dot(d, mu), dot(d, mv)) / 0.0170;
			float rr = length(q);
			float z = sqrt(max(1.0 - rr * rr, 0.0));
			float lit = smoothstep(-0.05, 0.35, dot(vec3(q, z), normalize(vec3(0.45, 0.25, 0.86))));
			float sea = smoothstep(0.40, 0.62, texture(noise2, q * 0.085 + 0.21).r);
			float cr = texture(noise2, q * 0.42 + 0.6).b;
			c = mix(c, vec3(1.35, 1.30, 1.18) * mix(1.0, 0.52, sea) * (0.82 + 0.25 * cr) * lit + c * 0.3, smoothstep(1.0, 0.95, rr) * night);
		}
		c += vec3(0.55, 0.62, 0.80) * 0.030 * pow(max(m, 0.0), 260.0) * night;
		if (s > 0.99992) {
			float e = sqrt(max(1.0 - s * s, 0.0)) / 0.0085;
			c += sun_col * 60.0 * smoothstep(1.0, 0.92, e) * (0.45 + 0.55 * sqrt(max(1.0 - e * e, 0.0)));
		}
	}
	if (h > 0.004) {
		// high, thin clouds, lit by the sun from the side it's on
		vec2 cu = d.xz / (h + 0.09);
		vec2 u1 = cu * 0.115 + drift;
		float n = texture(noise2, u1).r * 0.62 + texture(noise2, u1 * 3.1 + drift * 1.4).g * 0.27 + texture(noise2, u1 * 9.3).g * 0.11;
		float wisp = texture(noise2, cu * vec2(0.045, 0.055) + drift * 0.55 + 0.37).a * 0.72 + texture(noise2, cu * vec2(0.21, 0.25) + drift * 0.8).a * 0.28;
		float a1 = smoothstep(1.0 - cover, 1.0 - cover + 0.24, n);
		float a2 = smoothstep(0.50, 0.86, wisp) * 0.42;
		float fade = smoothstep(0.004, 0.16, h);
		float cs = max(dot(d, sun_dir), 0.0);
		vec2 toward = normalize(sun_dir.xz + 1e-5) * 0.020;
		float n2 = texture(noise2, u1 + toward).r * 0.62 + texture(noise2, (u1 + toward) * 3.1 + drift * 1.4).g * 0.38;
		float shade = exp(-max(n2 - (1.0 - cover), 0.0) * 5.5);
		vec3 amb = air_at(vec3(0.0, 1.0, 0.0)) * 2.4 + night_col * 1.6;
		vec3 lit = sun_col * (0.10 + 0.34 * shade + 0.75 * pow(cs, 9.0) * shade + 1.6 * pow(cs, 60.0) * (1.0 - a1));
		vec3 cc = lit + amb;
		vec3 far = c;
		c = mix(c, mix(far, cc, 0.35 + 0.65 * fade), a1 * 0.88 * fade);
		c = mix(c, lit * 1.05 + amb * 0.75, a2 * (1.0 - a1) * fade);
	}
	// under the horizon: the bright top of the clouds, into the haze
	float g = smoothstep(0.0, -0.10, h);
	vec3 hz = air_at(vec3(d.x, 0.004, d.z)) + night_col;
	c = mix(c, mix(hz, below, smoothstep(0.0, -0.35, h)), step(h, 0.0));
	COLOR = c;
}
"""

var lut_direct := PackedFloat32Array()
var sky_mat: ShaderMaterial
var env: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var fill: DirectionalLight3D
## where in the day it is (seconds since sunrise; it starts in the morning)
var clock := 105.0
## 0 day to 1 night, for everything that glows in the dark
var night := 0.0
var sun_dir := Vector3.UP
var moon_dir := Vector3.UP
var sun_el := 45.0
var sun_col := Color.WHITE
## the BRIGHTNESS setting (1: normal)
var bright := 1.0
## how much moonlight there is (0 to 1)
var moon_k := 0.0
## the clouds blow across with the wind
var drift := Vector2.ZERO
var snowy := false


func build(snow: bool) -> void:
	snowy = snow
	_load_luts()
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.ssao_light_affect = 0.10
	# a little more contrast and color than the film curve leaves
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.16
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.95
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.35
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	# far things fade into the sky's own color behind them
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0016
	env.fog_aerial_perspective = 1.0
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.10
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.light_angular_distance = 0.53
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_split_1 = 0.05
	sun.directional_shadow_split_2 = 0.15
	sun.directional_shadow_split_3 = 0.42
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.035
	sun.shadow_normal_bias = 1.1
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.shadow_enabled = false
	moon.light_angular_distance = 0.6
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.directional_shadow_max_distance = 70.0
	moon.shadow_bias = 0.05
	moon.shadow_normal_bias = 1.4
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)


func _load_luts() -> void:
	var b := FileAccess.get_file_as_bytes(RealLib.DIR + "sky.bin")
	var one := AZ * EL * 3 * 2
	var texs := []
	for t in range(2):
		var imgs: Array[Image] = []
		for s in range(SU):
			var at := (t * SU + s) * one
			var im := Image.create_from_data(AZ, EL, false, Image.FORMAT_RGBH, b.slice(at, at + one))
			im.convert(Image.FORMAT_RGBAH)
			imgs.append(im)
		var t3 := ImageTexture3D.new()
		t3.create(Image.FORMAT_RGBAH, AZ, EL, SU, false, imgs)
		texs.append(t3)
	var at2 := 2 * SU * one
	for i in range(SU * 3):
		lut_direct.append(b.decode_half(at2 + i * 2))
	sky_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKY
	sky_mat.shader = sh
	sky_mat.set_shader_parameter("air", texs[0])
	sky_mat.set_shader_parameter("haze", texs[1])
	sky_mat.set_shader_parameter("noise2", RealLib.tex("noise2"))
	sky_mat.set_shader_parameter("k", K)


## How bright flat ground is lit right now (sun, sky and moon).
func daylight() -> Vector3:
	var sl := maxf(sun_dir.y, 0.0) * K / PI
	var a := smoothstep(-8.0, 25.0, sun_el)
	return Vector3(sun_col.r * sl + 0.24 * a + night * 0.012, sun_col.g * sl + 0.33 * a + night * 0.017, sun_col.b * sl + 0.46 * a + night * 0.030)


## The color far things fade into: the sky just over the horizon, all round.
func haze_col() -> Vector3:
	var a := smoothstep(-9.0, 14.0, sun_el)
	var warm := 1.0 - smoothstep(2.0, 22.0, sun_el)
	var c := Vector3(0.46, 0.56, 0.70).lerp(Vector3(0.44, 0.30, 0.24), warm) * a
	return c + Vector3(0.0070, 0.0105, 0.0200) * night


## The sun's color once it's come through the air, at this height (degrees).
func direct(el: float) -> Color:
	var x := clampf((el - S_MIN) / (S_MAX - S_MIN), 0.0, 1.0) * (SU - 1)
	var i := mini(int(x), SU - 2)
	var f := x - i
	var o := i * 3
	return Color(lerpf(lut_direct[o], lut_direct[o + 3], f), lerpf(lut_direct[o + 1], lut_direct[o + 4], f), lerpf(lut_direct[o + 2], lut_direct[o + 5], f))


## Where the sun is `t` seconds after sunrise: up in front of the spawn on the
## right, over behind it at noon, down in front on the left. Back under the
## clouds through the night.
static func sun_at(t: float) -> Vector3:
	var c := fposmod(t, DAY + NIGHT)
	var el := 0.0
	var az := 0.0
	if c < DAY:
		var p := c / DAY
		el = -1.5 + sin(p * PI) * (NOON + 1.5)
		az = lerpf(-0.62, PI + 0.62, p)
	else:
		var p := (c - DAY) / NIGHT
		el = -1.5 - sin(p * PI) * 26.0
		az = lerpf(PI + 0.62, TAU - 0.62, p)
	var e := deg_to_rad(el)
	return Vector3(cos(az) * cos(e), sin(e), sin(az) * cos(e))


static func moon_at(t: float) -> Vector3:
	var c := fposmod(t - DAY + 40.0, DAY + NIGHT)
	var p := clampf(c / (NIGHT + 80.0), 0.0, 1.0)
	var e := deg_to_rad(-2.0 + sin(p * PI) * 46.0)
	var az := lerpf(-0.35, PI * 0.80, p) + PI
	return Vector3(cos(az) * cos(e), sin(e), sin(az) * cos(e))


func update(dt: float, wind: Vector3) -> void:
	clock += dt
	apply(wind, dt)


func apply(wind := Vector3.ZERO, dt := 0.0) -> void:
	sun_dir = sun_at(clock)
	moon_dir = moon_at(clock)
	sun_el = rad_to_deg(asin(clampf(sun_dir.y, -1.0, 1.0)))
	var c := direct(sun_el)
	sun_col = c
	var up := smoothstep(-1.2, 1.2, sun_el)
	night = 1.0 - smoothstep(-7.5, -0.5, sun_el)
	sun.visible = up > 0.002
	if sun.visible:
		sun.global_transform = Transform3D(Basis.looking_at(-sun_dir, Vector3.UP), Vector3.ZERO)
		var m := maxf(c.r, maxf(c.g, c.b))
		sun.light_color = Color(c.r / m, c.g / m, c.b / m).linear_to_srgb() if m > 0.001 else Color.BLACK
		sun.light_energy = m * K / PI * up
		sun.light_volumetric_fog_energy = 1.0
	# by moonlight (much brighter than a real one, or you'd see nothing)
	var ml := smoothstep(-5.0, -8.5, sun_el) * smoothstep(-0.5, 7.0, rad_to_deg(asin(moon_dir.y)))
	moon_k = ml
	moon.visible = ml > 0.002
	moon.shadow_enabled = moon.visible
	if moon.visible:
		moon.global_transform = Transform3D(Basis.looking_at(-moon_dir, Vector3.UP), Vector3.ZERO)
		moon.light_color = Color(0.62, 0.74, 1.0)
		moon.light_energy = 0.20 * ml
	var nc := Color(0.0060, 0.0095, 0.0215) * (night * (1.25 if snowy else 1.0))
	drift += Vector2(wind.x, wind.z) * dt * 0.00035
	var sl := maxf(sun_dir.y, 0.0)
	# the clouds far below, in this light
	var amb := Color(0.11, 0.15, 0.22) * smoothstep(-8.0, 25.0, sun_el)
	var below := Color(c.r * K / PI * sl * 0.72 + amb.r + nc.r * 1.6, c.g * K / PI * sl * 0.72 + amb.g + nc.g * 1.6, c.b * K / PI * sl * 0.72 + amb.b + nc.b * 1.6)
	sky_mat.set_shader_parameter("sun_dir", sun_dir)
	sky_mat.set_shader_parameter("moon_dir", moon_dir)
	sky_mat.set_shader_parameter("sun_01", clampf((sun_el - S_MIN) / (S_MAX - S_MIN), 0.0, 1.0) * 47.0 / 48.0 + 0.5 / 48.0)
	sky_mat.set_shader_parameter("sun_col", Vector3(c.r, c.g, c.b) * K / PI)
	sky_mat.set_shader_parameter("below", Vector3(below.r, below.g, below.b))
	sky_mat.set_shader_parameter("night_col", Vector3(nc.r, nc.g, nc.b))
	sky_mat.set_shader_parameter("night", night)
	sky_mat.set_shader_parameter("drift", drift)
	# your eyes get used to the dark
	var seen := lerpf(lerpf(0.74 if snowy else 1.0, 1.35, 1.0 - smoothstep(2.0, 24.0, sun_el)), 2.7, night)
	env.tonemap_exposure = seen * bright
	RenderingServer.global_shader_parameter_set("real_sun", Vector4(sun_dir.x, sun_dir.y, sun_dir.z, 1.0 - night))
	# light off the ground: grass (or snow) lit by the sun and the sky
	var g := Color(0.50, 0.53, 0.60) if snowy else Color(0.095, 0.125, 0.048)
	var e := Color(c.r * K / PI * sl + 0.28, c.g * K / PI * sl + 0.33, c.b * K / PI * sl + 0.40) * smoothstep(-8.0, 12.0, sun_el)
	var mo := 0.020 * ml
	RenderingServer.global_shader_parameter_set("real_bounce", Vector4(g.r * (e.r + mo), g.g * (e.g + mo * 1.2), g.b * (e.b + mo * 1.6), 0.0))
