class_name RealFuzz
extends Node3D
## REAL SCRAMBLE's fuzzes (you in the mirror and your hands, the shrmonks,
## other players): real fur (thin layers of hairs over sculpted skin, combed
## back, darker at the roots), wet eyes with an iris inside them and lids that
## blink, a leathery nose, a mouth, and paws with pads and claws.
## It goes over the normal fuzz, whose parts are only hidden: hats, badges,
## colors, glowing while IT, talking and blinking all go on working. Special
## looks (the monster, the Monk, see-through ones, someone fading away) are
## the normal ones.

const SCENE := "res://data/real/fuzz.scn"
const EYE := Vector3(0.112, 0.078, 0.276)
const FAR := 1.0e6

const SKIN := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 tint : source_color = vec3(0.5);
uniform vec3 glow : source_color = vec3(0.0);
uniform vec3 stretch = vec3(1.0);
//LIB
varying vec3 op;
void vertex() { op = VERTEX * stretch; }
void fragment() {
	float kind = COLOR.g;
	float a = n3(op * 9.0);
	float b = n3(op * 31.0);
	vec3 under = mix(tint * 0.26, vec3(0.10, 0.055, 0.045), 0.35);
	vec3 c = under * (0.75 + 0.5 * a);
	float r = 0.85;
	float bk = 0.15;
	// bare skin where the fur's short
	c = mix(vec3(0.13, 0.075, 0.068) * (0.7 + 0.6 * a), c, smoothstep(0.0, 0.25, COLOR.r));
	float nose = smoothstep(0.80, 0.95, kind);
	float claw = smoothstep(0.50, 0.62, kind) * (1.0 - smoothstep(0.70, 0.82, kind));
	float pad = smoothstep(0.12, 0.26, kind) * (1.0 - smoothstep(0.42, 0.52, kind));
	// the nose: black, wet, pebbled like leather
	float cell = abs(n3(op * 21.0) - 0.5) * 2.0;
	c = mix(c, vec3(0.030, 0.019, 0.020) * (0.7 + 0.7 * cell), nose);
	r = mix(r, 0.24 + 0.18 * b, nose);
	// pads: thick dark skin with fine lines
	c = mix(c, mix(vec3(0.115, 0.066, 0.062), vec3(0.27, 0.155, 0.145), smoothstep(0.3, 0.75, a)) * (0.65 + 0.5 * cell), pad);
	r = mix(r, 0.58, pad);
	// claws: horn, paler at the tip
	c = mix(c, mix(vec3(0.060, 0.045, 0.035), vec3(0.34, 0.28, 0.21), smoothstep(0.35, 0.7, a)), claw);
	r = mix(r, 0.26, claw);
	bk = mix(mix(bk, 0.55, max(nose, pad)), 0.05, claw);
	vec3 g = NORMAL;
	vec3 gr = n3g(op * 21.0) * 0.75 + n3g(op * 47.0) * 0.45;
	vec3 wg = normalize((INV_VIEW_MATRIX * vec4(g, 0.0)).xyz);
	vec3 ow = mat3(MODEL_MATRIX) * gr;
	vec3 nn = normalize(wg - (ow - wg * dot(ow, wg)) * bk);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = r;
	SPECULAR = mix(0.35, 0.6, nose);
	AO = COLOR.a * mix(0.55, 1.0, max(max(nose, pad), claw));
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = bounced(c, nn, 0.55) + glow * 0.10;
}
"""

const FUR := """
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform vec3 tint : source_color = vec3(0.5);
uniform vec3 glow : source_color = vec3(0.0);
uniform float shells = 24.0;
uniform float fur_len = 0.044;
uniform float dens = 17.0;
uniform vec3 stretch = vec3(1.0);
uniform vec3 comb = vec3(0.0, -0.45, -1.0);
uniform vec3 lag = vec3(0.0);
uniform sampler3D hair3 : filter_linear, repeat_enable;
//LIB
varying float h;
varying vec3 op;
varying vec3 strand;
varying float len;
varying float belly;
varying float crease;
void vertex() {
	h = (float(INSTANCE_ID) + 1.0) / shells;
	len = COLOR.r;
	belly = COLOR.b;
	crease = COLOR.a;
	float l = fur_len * len;
	vec3 n = NORMAL;
	op = VERTEX * stretch;
	// which way it lies: combed back, hanging a little, trailing behind when
	// the fuzz moves, and in tufts
	vec3 down = normalize(transpose(mat3(MODEL_MATRIX)) * vec3(0.0, -1.0, 0.0));
	vec3 tuft = (textureLod(noise3, op * 2.1, 1.0).gba * 2.0 - 1.0) * 0.55;
	vec3 b = comb + down * 0.35 + tuft + lag;
	b -= n * dot(b, n);
	float bl = length(b);
	b *= min(1.0, 1.15 / max(bl, 0.001));
	VERTEX += (n * h * (1.0 - 0.22 * h * min(bl, 1.0)) + b * h * h * 0.85) * l / stretch;
	strand = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * (n + b * 1.6 * h));
}
void fragment() {
	if (len < 0.03) discard;
	// the hairs: thick at the foot, thin at the tip, some shorter than others
	// (never finer than you can see: further off, thicker tufts of it)
	float fp = length(fwidth(op)) * dens * 13.0;
	float lv = max(log2(fp * 1.9 + 0.0001), 0.0);
	float l0 = floor(lv);
	float lf = lv - l0;
	float d0 = dens * exp2(-l0);
	float a = mix(texture(hair3, op * d0).r, texture(hair3, op * d0 * 0.5 + 0.37).r, lf);
	a = clamp(0.5 + (a - 0.5) * (1.0 + 0.38 * sin(lf * PI)), 0.0, 1.0);
	float b = mix(n3(op * d0 * 1.3 + 0.31), n3(op * d0 * 0.65 + 0.31), lf);
	float cl = n3(op * 5.3 + 0.7);
	float v = a;
	float need = 0.30 + pow(h, 1.35) * (0.64 + 0.42 * (0.5 - cl) + 0.5 * (0.5 - b));
	if (v < need && h > 0.06) discard;
	float t = h;
	vec3 c = tint;
	// a little less like paint, the belly and muzzle paler
	c = mix(vec3(lum(c)) * vec3(1.05, 1.0, 0.92), c, 0.70) * 0.60;
	c = mix(c, mix(vec3(0.46, 0.39, 0.29), c, 0.30), belly * 0.80);
	// dark roots, paler tips, every hair its own shade
	c *= mix(0.10, 1.05, pow(t, 0.85)) * (0.62 + 0.76 * b);
	c = mix(c, c * 1.45 + 0.010, smoothstep(0.70, 1.0, t) * 0.55);
	c *= 0.86 + 0.28 * cl;
	ALBEDO = c;
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
	AO = mix(0.18, 1.0, t) * mix(0.6, 1.0, crease);
	AO_LIGHT_AFFECT = 0.0;
	vec3 wn_ = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	EMISSION = bounced(c, wn_, 0.45) + glow * t * t * 0.30;
}
void light() {
	// light on hair: round each strand, a soft shine along it, and through it
	vec3 T = normalize(strand);
	float tl = dot(T, LIGHT);
	float sl = sqrt(max(1.0 - tl * tl, 0.0));
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.35) / 1.35, 0.0, 1.0);
	vec3 li = LIGHT_COLOR * ATTENUATION / PI;
	DIFFUSE_LIGHT += li * (sl * 0.45 + 0.50) * wrap * mix(0.35, 0.95, h);
	vec3 H = normalize(LIGHT + VIEW);
	float th = dot(T, H);
	float sh = pow(sqrt(max(1.0 - th * th, 0.0)), 46.0);
	SPECULAR_LIGHT += li * sh * 0.055 * wrap * h;
	float thru = pow(clamp(dot(-LIGHT, VIEW) * 0.5 + 0.5, 0.0, 1.0), 5.0) * clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	DIFFUSE_LIGHT += li * thru * 0.7 * h;
}
"""

const EYE_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 iris : source_color = vec3(0.45, 0.24, 0.08);
uniform float wide = 0.5;
uniform float id = 0.0;
//LIB
varying vec3 op;
void vertex() { op = VERTEX; }
void fragment() {
	const float R = 0.053;
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	mat3 m = mat3(MODEL_MATRIX);
	vec3 v = normalize(transpose(m) * -vw);
	vec3 n = normalize(op);
	// the light bends going in: the iris sits inside, under the clear front
	vec3 r = refract(v, n, 1.0 / 1.37);
	float zi = R * 0.80;
	vec2 q = op.xy;
	if (op.z > zi * 0.7 && r.z < -0.05) q = (op + r * (zi - op.z) / r.z).xy;
	float d = length(q) / R;
	float an = atan(q.y, q.x);
	float pu = mix(0.46, 0.62, wide);
	float ir = 0.90;
	// threads of color round the pupil
	float f1 = n3(vec3(cos(an) * 1.3, sin(an) * 1.3, d * 0.35 + id));
	float f2 = n3(vec3(cos(an) * 4.0, sin(an) * 4.0, d * 0.9 + id * 3.0));
	vec3 ic = iris * mix(0.45, 1.75, f1 * 0.55 + f2 * 0.65) * mix(0.75, 1.35, smoothstep(pu, ir, d));
	ic = mix(ic * vec3(1.35, 1.05, 0.65), ic, smoothstep(pu, pu + 0.16, d));
	ic *= 1.0 - 0.78 * smoothstep(ir - 0.13, ir, d);
	vec3 white = mix(vec3(0.42, 0.36, 0.32), vec3(0.24, 0.12, 0.10), smoothstep(0.78, 1.0, d));
	float vein = smoothstep(0.03, 0.0, abs(n3(vec3(op.xy * 26.0, id)) - 0.5)) * smoothstep(0.80, 0.95, d);
	white = mix(white, vec3(0.45, 0.10, 0.08), vein * 0.5);
	vec3 c = mix(ic, white, smoothstep(ir - 0.015, ir + 0.045, d));
	c = mix(vec3(0.004), c, smoothstep(pu - 0.025, pu + 0.020, d));
	// shaded by the lids
	float sh = smoothstep(1.02, 0.55, length(op.xy * vec2(1.0, 1.12)) / R) * mix(0.72, 1.0, smoothstep(0.75, -0.2, op.y / R));
	ALBEDO = c * sh;
	ROUGHNESS = 0.035;
	SPECULAR = 0.55;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.02;
	AO = sh;
	AO_LIGHT_AFFECT = 0.5;
	EMISSION = ic * step(pu, d) * step(d, ir) * real_bounce.rgb * 0.25;
}
"""

const LID := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform vec3 tint : source_color = vec3(0.5);
//LIB
varying vec3 op;
void vertex() { op = VERTEX; }
void fragment() {
	float t = UV.y;
	float a = n3(vec3(op.x * 30.0, op.y * 9.0, op.z * 9.0));
	float b = n3(op * 40.0);
	vec3 fur = mix(vec3(lum(tint)) * vec3(1.05, 1.0, 0.92), tint, 0.70) * 0.60 * (0.20 + 0.70 * a) * mix(0.45, 1.0, smoothstep(0.1, 0.5, t));
	vec3 rim = vec3(0.030, 0.019, 0.018);
	float k = smoothstep(0.075, 0.17, t + (b - 0.5) * 0.06);
	ALBEDO = mix(rim, fur, k);
	ROUGHNESS = mix(0.25, 0.85, k);
	SPECULAR = mix(0.5, 0.2, k);
	AO = mix(0.5, 1.0, COLOR.a);
	vec3 wn_ = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	EMISSION = bounced(ALBEDO, wn_, 0.5);
}
"""

const MOUTH := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
//LIB
varying vec3 op;
void vertex() { op = VERTEX; }
void fragment() {
	vec2 q = UV;
	float r = length(q);
	float b = n3(vec3(op.xy * 34.0, 0.4));
	// dark inside, a wet tongue, two little teeth at the top, dark lips
	vec3 c = mix(vec3(0.020, 0.004, 0.006), vec3(0.16, 0.030, 0.034), smoothstep(0.35, 0.95, r));
	float ro = 0.45;
	float tg = smoothstep(0.78, 0.66, length((q - vec2(0.0, -0.55)) * vec2(1.35, 1.15)));
	vec3 tc = vec3(0.52, 0.15, 0.16) * (0.70 + 0.55 * b) * (1.0 - 0.35 * smoothstep(0.05, 0.0, abs(q.x)));
	c = mix(c, tc, tg);
	ro = mix(ro, 0.22, tg);
	float tx = abs(abs(q.x) - 0.115);
	float th = smoothstep(0.105, 0.085, tx) * smoothstep(0.22, 0.30, q.y) * (1.0 - smoothstep(0.80, 0.88, r));
	c = mix(c, vec3(0.74, 0.68, 0.55), th);
	ro = mix(ro, 0.18, th);
	float lip = smoothstep(0.80, 0.90, r);
	c = mix(c, vec3(0.055, 0.030, 0.030), lip);
	ALBEDO = c;
	ROUGHNESS = mix(ro, 0.35, lip);
	SPECULAR = 0.55;
	AO = mix(0.35, 1.0, lip);
	AO_LIGHT_AFFECT = 0.6;
}
"""

const IRISES := [Color(0.27, 0.15, 0.07), Color(0.36, 0.22, 0.10), Color(0.20, 0.12, 0.08), Color(0.24, 0.26, 0.16), Color(0.30, 0.17, 0.08), Color(0.21, 0.25, 0.31)]


## One fuzz's realistic parts.
class Suit:
	var who: Node
	var body: MeshInstance3D
	var body_mat: StandardMaterial3D
	var hand_mat: StandardMaterial3D
	var arm_mat: StandardMaterial3D
	var eyes: Node3D
	## what's hidden under it, and what's on: [the normal part, the new ones]
	var pairs: Array = []
	var skins := {"body": [], "hand": [], "arm": []}
	var furs := {"body": [], "hand": [], "arm": []}
	var lids: Array = []
	var balls: Array = []
	var eye_mats: Array = []
	var on := false
	var cols := {}
	var glow := Color(-1, 0, 0)
	var shells := 0
	var was := Vector3.INF
	var lag := Vector3.ZERO
	var blink := 0.0
	var gaze := Vector2.ZERO
	var gaze_to := Vector2.ZERO
	var gaze_at := 0.0
	var stretchy: Array = []
	var paws: Array = []
	var lips: MeshInstance3D


var main
var meshes := {}
var arm_mesh: ArrayMesh
var ball_mesh: ArrayMesh
var suits := {}
var clock := 0.0
var rng := RandomNumberGenerator.new()
var amount := 1.0
## your own face after eating something: eyelids heavy, looking ill, chewing
var my_droop := 0.0
var my_ill := 0.0
var my_chew := 0.0


func build(p_main) -> void:
	main = p_main
	load_parts()
	dress_player()
	for b in main.bots:
		dress_bot(b)


func load_parts() -> void:
	rng.seed = 31
	var s: PackedScene = load(SCENE)
	var r := s.instantiate()
	for mi: MeshInstance3D in r.get_children():
		var n := String(mi.name)
		if n == "q4_lid":
			lid_up = mi.mesh
		elif n == "q5_lid":
			lid_down = mi.mesh
		else:
			meshes[n.split("_")[1]] = mi.mesh
	r.free()
	arm_mesh = _limb()
	ball_mesh = _ball()


## An arm piece like the normal one (0 to 1 up, stretched to length), smoother.
static func _limb() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	var rows := 14
	var seg := 18
	for j in range(rows + 1):
		var t := float(j) / rows
		var r := 0.040 * (1.0 + 0.16 * sin(t * PI) + 0.05 * sin(t * 9.0))
		for s in range(seg + 1):
			var a := TAU * s / seg
			var d := Vector3(cos(a), 0, sin(a))
			v.append(Vector3(d.x * r, t, d.z * r))
			n.append(d)
			c.append(Color(1, 0, 0, 1))
	var w := seg + 1
	for j in range(rows):
		for s in range(seg):
			var a := j * w + s
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	return _mesh(v, n, c, idx)


static func _ball() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	var rows := 12
	var seg := 18
	for j in range(rows + 1):
		var p := PI * j / rows
		for s in range(seg + 1):
			var a := TAU * s / seg
			var d := Vector3(sin(p) * cos(a), cos(p), sin(p) * sin(a))
			v.append(d * 0.043)
			n.append(d)
			c.append(Color(1, 0, 0, 1))
	var w := seg + 1
	for j in range(rows):
		for s in range(seg):
			var a := j * w + s
			idx.append_array([a, a + w, a + 1, a + 1, a + w, a + w + 1])
	return _mesh(v, n, c, idx)


static func _mesh(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	# (front faces: clockwise)
	var a := v[idx[0]]
	var fn := (v[idx[1]] - a).cross(v[idx[2]] - a)
	if fn.dot(n[idx[0]] + n[idx[1]] + n[idx[2]]) > 0.0:
		for i in range(0, idx.size(), 3):
			var q := idx[i + 1]
			idx[i + 1] = idx[i + 2]
			idx[i + 2] = q
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# ============================================================= putting it on

## Skin and its fur over one normal part (`where` body, hand or arm).
func _cover(s: Suit, part: MeshInstance3D, mesh: Mesh, where: String, fur: Dictionary) -> void:
	var kids := []
	var sm := RealLib.mat(SKIN)
	var skin := MeshInstance3D.new()
	skin.mesh = mesh
	skin.material_override = sm
	skin.layers = part.layers
	kids.append(skin)
	s.skins[where].append(sm)
	var fm := RealLib.mat(FUR, {}, fur)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = int(fur["shells"])
	for i in range(mm.instance_count):
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	var ab := mesh.get_aabb().grow(0.06)
	mm.custom_aabb = ab
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = fm
	mmi.layers = part.layers
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kids.append(mmi)
	s.furs[where].append([fm, mm, int(fur["shells"])])
	for k in kids:
		part.add_child(k)
	s.pairs.append([part, kids])
	if where == "arm":
		s.stretchy.append([part, sm, fm])


func _face(s: Suit, mouth: Node3D, layers: int) -> void:
	var kids := []
	for i in range(2):
		var at := Vector3(EYE.x * (1.0 if i == 0 else -1.0), EYE.y, EYE.z)
		var hold := Node3D.new()
		hold.position = at
		# (each eye turned out to its own side a little)
		hold.rotation = Vector3(-0.06, 0.20 * signf(at.x), 0)
		s.body.add_child(hold)
		var em := RealLib.mat(EYE_SHADER)
		em.set_shader_parameter("iris", IRISES[rng.randi() % IRISES.size()] if i == 0 else s.eye_mats[0].get_shader_parameter("iris"))
		em.set_shader_parameter("id", rng.randf())
		s.eye_mats.append(em)
		var ball := _mi(meshes["eye"], em, layers)
		hold.add_child(ball)
		s.balls.append(ball)
		var pair := []
		for k in ["lid", "lid2"]:
			var lm := RealLib.mat(LID)
			s.skins["body"].append(lm)
			var l := _mi(lid_up if k == "lid" else lid_down, lm, layers)
			hold.add_child(l)
			pair.append(l)
		s.lids.append(pair)
		kids.append(hold)
	s.pairs.append([s.eyes, kids])
	if mouth is MeshInstance3D:
		var mo := _mi(meshes["mouth"], RealLib.mat(MOUTH), layers)
		mo.position = Vector3(0, -0.082, 0) - FuzzModel.MOUTH_AT
		mouth.add_child(mo)
		s.lips = mo
		s.pairs.append([mouth, [mo]])


var lid_up: Mesh
var lid_down: Mesh


func _mi(mesh: Mesh, m: Material, layers: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.layers = layers
	return mi


const BODY_FUR := {"shells": 24, "fur_len": 0.048, "dens": 21.0}
const HAND_FUR := {"shells": 18, "fur_len": 0.012, "dens": 30.0, "comb": Vector3(0.2, -1.0, 0.0)}
const ARM_FUR := {"shells": 22, "fur_len": 0.022, "dens": 25.0, "comb": Vector3(0.0, 1.0, 0.0)}


func dress_player() -> void:
	var p: VRPlayer = main.player
	var s := Suit.new()
	s.who = p
	s.body = p.body_mesh
	s.body_mat = p.body_mat
	s.hand_mat = p.hand_mat
	s.arm_mat = p.arm_mat
	s.eyes = p.body_eyes
	_cover(s, p.body_mesh, meshes["fuzz"], "body", BODY_FUR)
	_face(s, p.mouth_node, p.body_mesh.layers)
	for side in range(p.paws.size()):
		var paw: MeshInstance3D = p.paws[side]
		paw.mesh = meshes["pawr" if side == 1 else "pawl"]
		_cover(s, paw, paw.mesh, "hand", HAND_FUR)
		s.paws.append([paw, s.pairs[-1]])
	for h in p.hands:
		_cover(s, h.arm, arm_mesh, "arm", ARM_FUR)
	for a in p.mirror_arms:
		_arm(s, a)
	_ready_suit(s)


func dress_bot(b: Bot) -> void:
	var s := Suit.new()
	s.who = b
	s.body = b.body
	s.body_mat = b.body_mat
	s.hand_mat = b.limb_mat
	s.arm_mat = b.limb_mat
	s.eyes = b.eyes
	_cover(s, b.body, meshes["fuzz"], "body", BODY_FUR)
	_face(s, b.mouth_mi, b.body.layers)
	for h in b.hand_nodes:
		_cover(s, h, meshes["bpaw"], "hand", HAND_FUR.merged({"comb": Vector3(0, 0, 1)}, true))
	for a in b.arm_nodes:
		_arm(s, a)
	_ready_suit(s)


func dress_avatar(a: RemoteAvatar) -> void:
	var s := Suit.new()
	s.who = a
	s.body = a.body_mesh
	s.body_mat = a.body_mat
	s.hand_mat = a.hand_mat
	s.arm_mat = a.arm_mat
	s.eyes = a.eyes
	_cover(s, a.body_mesh, meshes["fuzz"], "body", BODY_FUR)
	_face(s, a.mouth_node, a.body_mesh.layers)
	for side in range(2):
		var paw := (a.hands[side] as Node3D).get_child(0) as MeshInstance3D
		_cover(s, paw, meshes["pawr" if side == 1 else "pawl"], "hand", HAND_FUR)
	for x in a.arms:
		_arm(s, x)
	_ready_suit(s)


func _arm(s: Suit, a: MeshInstance3D) -> void:
	_cover(s, a, arm_mesh, "arm", ARM_FUR)
	for n in ["Forearm", "Elbow"]:
		var q := a.get_node_or_null(n) as MeshInstance3D
		if q:
			_cover(s, q, arm_mesh if n == "Forearm" else ball_mesh, "arm", ARM_FUR)


func _ready_suit(s: Suit) -> void:
	suits[s.who] = s
	_show(s, true)


## The new parts on and the normal ones out of sight, or back.
func _show(s: Suit, on: bool) -> void:
	s.on = on
	for p in s.pairs:
		_pair(p, on)


func _pair(p: Array, on: bool) -> void:
	if not is_instance_valid(p[0]):
		return
	# (only its own shape stops being drawn: what hangs on it stays)
	(p[0] as GeometryInstance3D).visibility_range_begin = FAR if on else 0.0
	for k in p[1]:
		(k as Node3D).visible = on


## Is it a look only the normal fuzz has (the monster, see-through, fading)?
func _plain(s: Suit) -> bool:
	if MonsterLook.is_on(s.body) or s.body.material_override != s.body_mat:
		return true
	return s.body_mat.albedo_color.a < 0.99


func update(dt: float, cam: Vector3, dark: float) -> void:
	clock += dt
	if main and main.net:
		for k in main.net.avatars:
			var a = main.net.avatars[k]
			if is_instance_valid(a) and not suits.has(a) and a.body_mesh != null:
				dress_avatar(a)
	for who in suits.keys():
		if not is_instance_valid(who):
			suits.erase(who)
			continue
		var s: Suit = suits[who]
		var real := not _plain(s)
		if real != s.on:
			_show(s, real)
		if not real or (not s.body.is_visible_in_tree() and (main == null or s.who != main.player)):
			continue
		_dress_up(s, dt, cam, dark)
		# (a paw drawn over a menu: the plain one, which can do that)
		for q in s.paws:
			_pair(q[1], real and (q[0] as MeshInstance3D).material_override == s.hand_mat)


func _dress_up(s: Suit, dt: float, cam: Vector3, dark: float) -> void:
	var me: bool = main != null and s.who == main.player
	# its colors, and glowing while IT or with spores
	for w in [["body", s.body_mat], ["hand", s.hand_mat], ["arm", s.arm_mat]]:
		var c: Color = (w[1] as StandardMaterial3D).albedo_color
		if me and my_ill > 0.01 and w[0] == "body":
			c = c.lerp(Color(0.50, 0.62, 0.30), my_ill * 0.45)
		if s.cols.get(w[0]) != c:
			s.cols[w[0]] = c
			for m in s.skins[w[0]]:
				m.set_shader_parameter("tint", c)
			for f in s.furs[w[0]]:
				f[0].set_shader_parameter("tint", c)
	var g := s.body_mat.emission * s.body_mat.emission_energy_multiplier if s.body_mat.emission_enabled else Color.BLACK
	if g != s.glow:
		s.glow = g
		for w in ["body", "hand", "arm"]:
			for f in s.furs[w]:
				f[0].set_shader_parameter("glow", g)
	var at := s.body.global_position
	var d := at.distance_to(cam)
	# fewer layers of hair further off
	var k := 1.0 if d < 2.6 else (0.6 if d < 6.0 else (0.36 if d < 14.0 else 0.2))
	k *= amount
	var n := int(k * 100.0)
	if n != s.shells:
		s.shells = n
		for w in ["body", "hand", "arm"]:
			for f in s.furs[w]:
				var c := maxi(3, roundi(int(f[2]) * k))
				(f[1] as MultiMesh).visible_instance_count = c
				f[0].set_shader_parameter("shells", float(c))
	for q in s.stretchy:
		var b := (q[0] as Node3D).global_transform.basis
		var st := Vector3(1.0, maxf(b.y.length(), 0.02), 1.0)
		q[1].set_shader_parameter("stretch", st)
		q[2].set_shader_parameter("stretch", st)
	# the fur trails behind as it moves
	if s.was != Vector3.INF:
		var v := (at - s.was) / maxf(dt, 0.004)
		if v.length() < 40.0:
			var want := s.body.global_transform.basis.orthonormalized().inverse() * (-v * 0.16).limit_length(0.95)
			s.lag = s.lag.lerp(want, minf(1.0, dt * 9.0))
			for f in s.furs["body"]:
				f[0].set_shader_parameter("lag", s.lag)
	s.was = at
	# blinking, looking about
	var shut := 1.0 if s.eyes.scale.y < 0.5 else 0.0
	s.blink = move_toward(s.blink, maxf(shut, my_droop) if me else shut, dt * (16.0 if shut > 0.5 else 9.0))
	if me and s.lips:
		# (jaws going round while you chew)
		var k2 := absf(sin(clock * 7.5)) * my_chew
		s.lips.scale = Vector3(1.0 - k2 * 0.10, 1.0 + k2 * 0.55, 1.0)
	if clock > s.gaze_at:
		s.gaze_at = clock + rng.randf_range(0.5, 2.8)
		s.gaze_to = Vector2(rng.randf_range(-0.30, 0.30), rng.randf_range(-0.16, 0.18))
		if d < 5.0 and rng.randf() < 0.65:
			# (at you, if you're in front of it)
			var l := s.body.global_transform.affine_inverse() * cam
			if l.z > 0.35:
				s.gaze_to = Vector2(clampf(atan2(l.x, l.z), -0.42, 0.42), clampf(atan2(l.y - EYE.y, l.z), -0.30, 0.30))
	s.gaze = s.gaze.lerp(s.gaze_to, minf(1.0, dt * 22.0))
	for i in range(s.balls.size()):
		(s.balls[i] as Node3D).rotation = Vector3(-s.gaze.y, s.gaze.x - (s.balls[i] as Node3D).get_parent().rotation.y * 0.6, 0)
		var open := s.gaze.y * 0.45
		(s.lids[i][0] as Node3D).rotation.x = lerpf(-open, deg_to_rad(58.0), s.blink)
		(s.lids[i][1] as Node3D).rotation.x = lerpf(-open * 0.6, deg_to_rad(-26.0), s.blink)
		s.eye_mats[i].set_shader_parameter("wide", clampf(0.35 + dark * 0.6, 0.0, 1.0))
