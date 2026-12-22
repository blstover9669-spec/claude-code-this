class_name RealEat
extends Node3D
## REAL SCRAMBLE: the little mushrooms you can pick are real ones, and eating
## one does 3 things that eating a mushroom does to you in real life (instead
## of the hallways): you chew and swallow it, it gives you ENERGY, it's hard
## to digest raw (TUMMY ACHE), and a full tummy makes you SLEEPY. Then you're
## fine again, and it tells you never to eat wild ones.

const SCENE := "res://data/real/shroom.scn"
const CHEW := 5.6
## [what, how long, how strong your pushes are, what it says, its color]
const PARTS := [
	["energy", 14.0, 1.20, "1 of 3   ENERGY!  Food makes you strong", Color("#ffd166")],
	["tummy", 13.0, 0.80, "2 of 3   TUMMY ACHE!  Raw mushrooms are hard to digest", Color("#a7d08c")],
	["sleepy", 15.0, 0.88, "3 of 3   SLEEPY!  A full tummy wants a nap", Color("#9db7ff")]]
const LAST := "Never eat wild mushrooms in real life: some are poison!"
## when your eyes fall shut while you're sleepy: [from, for how long]
const NODS := [[2.6, 0.55], [5.4, 0.8], [8.6, 1.1], [12.2, 1.7]]

const SHROOM := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform float kind = 0.0;
uniform float glow = 0.0;
uniform float held = 0.0;
//LIB
//SNOW
varying vec3 op;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	op = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = mat3(MODEL_MATRIX) * NORMAL;
}
void fragment() {
	float part = COLOR.g;
	float t = COLOR.b;
	float a = n3(op * 9.0);
	float b = n3(op * 34.0);
	float f = n3(op * 90.0);
	float an = UV.x * 6.28318;
	// honey (0) or ghost (1)
	vec3 mid = mix(vec3(0.135, 0.048, 0.014), vec3(0.120, 0.128, 0.105), kind);
	vec3 rim = mix(vec3(0.40, 0.195, 0.055), vec3(0.36, 0.385, 0.32), kind);
	vec3 pale = mix(vec3(0.56, 0.42, 0.25), vec3(0.52, 0.52, 0.44), kind);
	vec3 c;
	float r = 0.5;
	float coat = 0.0;
	float bk = 0.15;
	float lit = 0.0;
	if (part < 0.20) {
		c = mix(mid, rim, smoothstep(0.15, 1.0, t + (a - 0.5) * 0.45));
		c *= 0.80 + 0.40 * b;
		// lines at the edge where the gills show through
		float ln = 0.5 + 0.5 * sin(an * 96.0 + a * 3.0);
		c *= 1.0 - 0.20 * ln * smoothstep(0.62, 0.98, t);
		// little dark scales in the middle
		c = mix(c, mid * 0.45, smoothstep(0.60, 0.74, f + (0.5 - t) * 0.28) * 0.65);
		r = mix(0.30, 0.42, b);
		coat = 0.45;
		lit = 0.20 * smoothstep(0.5, 1.0, t);
	} else if (part < 0.62) {
		c = pale * (0.70 + 0.45 * COLOR.a) * (0.80 + 0.35 * b) * mix(0.55, 1.0, step(0.4, part) * UV.y);
		r = 0.7;
		lit = mix(0.25, 1.0, UV.y * step(0.4, part)) * (0.55 + 0.6 * COLOR.a);
	} else if (part < 0.88) {
		float s = n3(vec3(op.x * 60.0, op.y * 7.0, op.z * 60.0));
		c = mix(pale * 0.75, pale, s) * (0.65 + 0.5 * s);
		c = mix(c, vec3(0.15, 0.10, 0.06), smoothstep(0.24, 0.02, t + (b - 0.5) * 0.16) * 0.85);
		r = 0.72;
		bk = 0.35;
		lit = 0.35 * smoothstep(0.4, 1.0, t);
	} else {
		c = pale * (0.75 + 0.4 * b);
		c = mix(c, mid, smoothstep(0.7, 1.0, t) * 0.5);
		r = 0.8;
		lit = 0.2;
	}
	vec3 g = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 nn = normalize(g + mat3(MODEL_MATRIX) * (n3g(op * 34.0) * bk + n3g(op * 90.0) * bk * 0.6) * (part < 0.4 || part > 0.62 ? 1.0 : 0.0));
	float v = COLOR.r;
	float s = snow_on(g, wp, v) * (1.0 - held) * (part < 0.2 ? 1.0 : 0.0);
	vec3 vv = VERTEX;
	snowed(c, nn, r, wp, vv, s);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = 0.45;
	CLEARCOAT = coat * (1.0 - s);
	CLEARCOAT_ROUGHNESS = 0.16;
	BACKLIGHT = c * (part < 0.62 ? 0.22 : 0.10);
	AO = mix(0.35, 1.0, v);
	AO_LIGHT_AFFECT = 0.25;
	// real ones of these glow at night, too: their gills most
	vec3 li = mix(vec3(0.75, 1.0, 0.20), vec3(0.20, 1.0, 0.55), kind);
	EMISSION = bounced(c, nn, v) + li * lit * glow * (0.7 + 0.5 * b);
}
"""

## Your eyelids (and feeling ill): worn like goggles, only your eyes see them.
const LIDS := """
shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float open = 1.0;
uniform float ill = 0.0;
uniform vec3 inside : source_color = vec3(0.07, 0.012, 0.006);
void fragment() {
	vec3 d = -normalize(VIEW);
	float e = degrees(asin(clamp(d.y, -1.0, 1.0)));
	float side = d.x * d.x;
	float up = mix(-9.0, 64.0, open) + side * 14.0 * (1.0 - open);
	float dn = mix(-9.0, -66.0, open) + side * 10.0 * (1.0 - open);
	float soft = mix(2.0, 9.0, open);
	float lid = max(smoothstep(up - soft, up + soft, e), smoothstep(dn + soft, dn - soft, e));
	// blurry lashes at the edge
	float shut = 1.0 - open;
	vec3 c = inside * (0.35 + 0.65 * smoothstep(20.0, 0.0, abs(e + 9.0))) * shut;
	// ill: pale and closing in from the sides
	float off = degrees(acos(clamp(-d.z, -1.0, 1.0)));
	float v = smoothstep(14.0, 52.0, off) * ill;
	vec3 g = vec3(0.09, 0.115, 0.045);
	float al = max(lid, v * 0.62 + ill * 0.05);
	ALBEDO = mix(g, c, lid / max(al, 0.001) * step(0.001, lid));
	ALPHA = clamp(al, 0.0, 1.0);
}
"""

var world
var main
var gl: Glowshrooms
var sound: RealSound
var rng := RandomNumberGenerator.new()
## since the bite (-1: you haven't had one)
var t := -1.0
var part := -1
var done := {}
var lids: MeshInstance3D
var lid_mat: ShaderMaterial
var open := 1.0
var ill := 0.0
var next_gurgle := 0.0
var chewing := 0.0
var looks: Array = []


func build(p_world) -> void:
	world = p_world
	main = world.main
	gl = main.glowshrooms
	sound = world.sound
	rng.randomize()
	var s: Node = (load(SCENE) as PackedScene).instantiate()
	var mesh: Mesh = (s.get_child(0) as MeshInstance3D).mesh
	s.free()
	for k in range(gl.shrooms.size()):
		var node: Node3D = gl.shrooms[k]["node"]
		var m := RealLib.mat(SHROOM, {}, {"kind": float(k % 2)})
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.top_level = true
		mi.visible = false
		node.add_child(mi)
		looks.append({"mi": mi, "m": m, "yaw": rng.randf() * TAU, "size": rng.randf_range(0.9, 1.15), "at": Vector3.INF, "y": 0.0, "lean": Vector3.UP})
	lids = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	sm.radial_segments = 24
	sm.rings = 12
	lids.mesh = sm
	lid_mat = ShaderMaterial.new()
	lid_mat.shader = Shader.new()
	lid_mat.shader.code = LIDS
	lid_mat.render_priority = 127
	lids.material_override = lid_mat
	lids.layers = VRPlayer.EYES_ONLY
	lids.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lids.extra_cull_margin = 4.0
	lids.visible = false
	add_child(lids)
	gl.real_eat = start


## You bit into one. (false: not in the realistic world, so the normal things
## happen)
func start() -> bool:
	if not world.shown:
		return false
	if t >= 0.0:
		# (one at a time: you're still full of the last one)
		chewing = 2.0
		sound.at("eat_chew", _mouth(), 1.0)
		main.ui.toast("You're still full from the last one", Color("#fff7ec"), false, 2.5)
		return true
	t = 0.0
	part = -1
	done.clear()
	return true


func _mouth() -> Vector3:
	return main.player.head + main.player.head_basis * Vector3(0, -0.09, -0.08)


func _tummy() -> Vector3:
	return main.player.head - Vector3(0, 0.45, 0)


## True the first time it's past `at` seconds.
func _once(what: String, at: float) -> bool:
	if t >= at and not done.has(what):
		done[what] = true
		return true
	return false


func _pulse(k: float, seconds: float) -> void:
	for h in main.player.hands:
		main.player.haptic(h, k, seconds)


func update(dt: float) -> void:
	_mushrooms()
	chewing = maxf(0.0, chewing - dt)
	if t < 0.0:
		_eyes(dt, 1.0, 0.0)
		return
	t += dt
	var pl: VRPlayer = main.player
	var want_open := 1.0
	var want_ill := 0.0
	if t < CHEW:
		if _once("chew0", 0.35):
			sound.at("eat_chew", _mouth(), 1.2)
			chewing = 1.7
		if _once("chew1", 2.25):
			sound.at("eat_chew", _mouth(), 1.1)
			chewing = 1.8
		if _once("gulp", 4.45):
			sound.at("eat_gulp", _mouth() - Vector3(0, 0.12, 0), 1.3)
			_pulse(0.25, 0.03)
	else:
		var u := t - CHEW
		var i := 0
		while i < PARTS.size() and u >= float(PARTS[i][1]):
			u -= float(PARTS[i][1])
			i += 1
		if i >= PARTS.size():
			_finish()
			return
		var p: Array = PARTS[i]
		if i != part:
			part = i
			pl.food_mult = float(p[2])
			main.ui.toast(p[3], p[4], false, 4.5)
			_pulse(0.5, 0.06)
			next_gurgle = 0.5
		var long := float(p[1])
		var hill := smoothstep(0.0, 2.0, u) * smoothstep(long, long - 2.0, u)
		match p[0]:
			"tummy":
				want_ill = hill * (0.62 + 0.18 * sin(u * 1.7))
				next_gurgle -= dt
				if next_gurgle <= 0.0:
					next_gurgle = rng.randf_range(2.2, 3.8)
					sound.at("eat_tummy", _tummy(), 1.5, rng.randf_range(0.9, 1.1))
					for k in range(3):
						get_tree().create_timer(0.2 + k * 0.35).timeout.connect(_pulse.bind(0.22, 0.05))
			"sleepy":
				if u > 0.8 and not done.has("yawn0"):
					done["yawn0"] = true
					sound.at("eat_yawn", _mouth(), 1.4, 1.0)
					chewing = -1.0
				if u > 9.9 and not done.has("yawn1"):
					done["yawn1"] = true
					sound.at("eat_yawn", _mouth(), 1.2, 0.93)
				# heavier and heavier
				want_open = lerpf(1.0, 0.62, hill * clampf(u / 8.0, 0.35, 1.0))
				for n in NODS:
					var q := (u - float(n[0])) / float(n[1])
					if q > 0.0 and q < 1.0:
						want_open = 0.0
	_eyes(dt, want_open, want_ill)


func _finish() -> void:
	t = -1.0
	part = -1
	main.player.food_mult = 1.0
	main.ui.toast(LAST, Color("#fff7ec"), false, 6.0)
	_pulse(0.3, 0.05)


## (lids fall slowly and snap open)
func _eyes(dt: float, want_open: float, want_ill: float) -> void:
	open = move_toward(open, want_open, dt * (2.6 if want_open < open else 3.6))
	ill = move_toward(ill, want_ill, dt * 0.8)
	var on: bool = (open < 0.995 or ill > 0.004) and main.mode != "freecam" and main.mode != "attract"
	lids.visible = on
	if on:
		var c := get_viewport().get_camera_3d()
		if c:
			lids.global_position = c.global_position
		lid_mat.set_shader_parameter("open", open)
		lid_mat.set_shader_parameter("ill", ill)
	# your own face shows it too (in mirrors)
	if world.fuzz:
		world.fuzz.my_droop = 1.0 - open
		world.fuzz.my_ill = ill
		world.fuzz.my_chew = 1.0 if chewing > 0.0 else 0.0


## The mushrooms: standing in the ground as they grew (or in a hand).
func _mushrooms() -> void:
	var on: bool = world.shown
	var night: float = world.sky.night
	for k in range(looks.size()):
		var l: Dictionary = looks[k]
		var s: Dictionary = gl.shrooms[k]
		var node: Node3D = s["node"]
		var mi: MeshInstance3D = l["mi"]
		if mi.visible != on:
			mi.visible = on
			for c in node.get_children():
				if c is MeshInstance3D and c != mi:
					(c as MeshInstance3D).visible = not on
		if not on or not s["alive"]:
			continue
		var held: bool = gl.held.has(k) or gl.others_hold.has(k)
		if held:
			mi.global_transform = Transform3D(node.global_transform.basis.orthonormalized() * Basis(Vector3.UP, l["yaw"]).scaled(Vector3.ONE * l["size"]), node.global_position)
		else:
			if l["at"] != s["pos"]:
				# a new place: where the ground really is there
				l["at"] = s["pos"]
				var p: Vector3 = s["pos"]
				var hit: Dictionary = world.level.phys.ray(p + Vector3(0, 0.7, 0), Vector3.DOWN, 2.0)
				l["y"] = (hit["p"] as Vector3).y - 0.004 if not hit.is_empty() else p.y
				l["lean"] = (Vector3.UP * 2.0 + (hit["n"] as Vector3 if not hit.is_empty() else Vector3.UP) + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))).normalized()
			var up: Vector3 = l["lean"]
			var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, l["yaw"])
			mi.global_transform = Transform3D(b.scaled(Vector3.ONE * l["size"]), Vector3(s["pos"].x, l["y"], s["pos"].z))
		var m: ShaderMaterial = l["m"]
		m.set_shader_parameter("glow", 0.012 + night * 0.16)
		m.set_shader_parameter("held", 1.0 if held else 0.0)
