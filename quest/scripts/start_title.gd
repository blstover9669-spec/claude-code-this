class_name StartTitle
extends Node3D
## (build 90) The loading screen the game opens with: SHROOM SCRAMBLE, three of
## you (one eats a mushroom, one holds a pickaxe, one a sword), and the bar,
## which shows how far the game really is. When it's full it goes black for a
## moment and you're in the game. Nothing else is seen meanwhile: the camera
## only sees this screen's own layer.

const ONLY := 1 << 17
## the three are there for at least this long (a quick computer), the full bar
## for this long, and how long going black and coming out of it take
const AT_LEAST := 2.2
const FULL := 0.35
const TO_BLACK := 0.22
const HOLD := 0.16
const FROM_BLACK := 0.65
## the light on them, like by day (Level): which way, its color, how strong
const LIGHTS := [[Vector3(0.62, -0.42, -0.66), Color8(0xff, 0xe2, 0xbf), 1.15], [Vector3(0.25, -1.0, 0.15), Color8(0xd6, 0xec, 0xff), 0.45], [Vector3(-0.1, 1.0, 0.05), Color8(0x9a, 0x70, 0x55), 0.3]]
## how long the black takes to go away from the three
const SEE_TIME := 0.35
const TITLE_SKY := Color(0.006, 0.018, 0.095)
const ORANGE := Color("#ffb347")
const BLUE := Color("#7bdff2")
## the title and the bar: how far in front and how high (from your eyes)
const TITLE_Z := -2.35
const TITLE_Y := 0.78
const TITLE_W := 2.55
const LOAD_Y := 0.46
const BAR_Y := 0.325
const NOTE_Y := 0.208
const BAR := Vector2(1.55, 0.085)
## the three of you (build 91: a bit lower, and the title and the bar a bit
## higher, so the new hats fit under them)
const YOU_Z := -3.55
const YOU_Y := -0.585
const YOU_X := [-1.12, 0.0, 1.12]
const FLOOR_Y := -1.025
## the black between the title and everything behind it
const SHELL := 2.95
## eating: a mouthful at these moments of every go, and a new one after
const BITES := [0.9, 2.1, 3.3]
const MEAL := 5.4

const SHROOM_LOOK := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
uniform float bites = 0.0;
varying vec3 p;
void vertex() { p = VERTEX; }
float gone(vec3 c, float r) { return step(length(p - c), r); }
void fragment() {
	// (every bite's a round piece out of it, from the side of your mouth)
	float g = 0.0;
	if (bites > 0.5) g = max(g, gone(vec3(0.0, 0.080, 0.075), 0.052));
	if (bites > 1.5) g = max(g, max(gone(vec3(0.045, 0.078, 0.035), 0.050), gone(vec3(-0.045, 0.078, 0.035), 0.050)));
	if (g > 0.5) discard;
	vec3 c = FRONT_FACING ? COLOR.rgb : vec3(1.0, 0.93, 0.80);
	ALBEDO = c;
	EMISSION = c * 0.16;
	ROUGHNESS = 1.0;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
"""
const FLOOR_LOOK := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform float lin = 0.0;
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	vec3 c = mix(vec3(0.10, 0.26, 0.85), vec3(0.01, 0.03, 0.14), smoothstep(0.0, 0.9, d));
	ALBEDO = mix(c, pow(c, vec3(2.2)), lin);
	ALPHA = (1.0 - smoothstep(0.75, 1.0, d)) * 0.95;
}
"""
const WORDS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
uniform vec3 front : source_color = vec3(1.0);
uniform vec3 side : source_color = vec3(0.10, 0.25, 0.62);
uniform vec3 sky : source_color = vec3(0.13, 0.42, 0.95);
uniform float gone = 0.0;
uniform float glitch = 0.0;
uniform float high = 1.0;
varying vec3 op;
varying float fr;
float h1(float x) { return fract(sin(x * 91.345) * 47453.5453); }
void vertex() {
	op = VERTEX;
	fr = abs(NORMAL.z);
	// slices of it out of place while it glitches in
	float s = floor(VERTEX.y / high * 14.0);
	VERTEX.x += (h1(s + floor(TIME * 9.0)) - 0.5) * glitch * high * 3.0;
}
void fragment() {
	vec3 c = mix(side, front, smoothstep(0.4, 0.8, fr));
	ALBEDO = mix(c, sky, gone);
}
"""

var main
var t := 0.0
var clock := 0.0
var yous: Array[RemoteAvatar] = []
var shell: MeshInstance3D
var shell_mat: StandardMaterial3D
var title: Node3D
var bar: Node3D
var fill: MeshInstance3D
var words: Label3D
var note: Label3D
var shroom: MeshInstance3D
var shroom_mat: ShaderMaterial
var bites := 0
var meals := 0
var shown := 0.0
var cam: Camera3D
var cam_mask := 0
## how you looked when you last played
var look := {}
## how far the loading is (0 to 1)
var goal := 0.0
var seen := -1.0
var full := 0.0
var veil: MeshInstance3D
var veil_mat: StandardMaterial3D
var out := -1.0
var frames := 0
var began := 0
## since when the headset knows where it is
var knows := 0.0


## 1 in the engine that works with light (REAL SCRAMBLE's), 0 in the usual one.
static func lin() -> float:
	return 0.0 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0


static func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var s := Shader.new()
	s.code = code
	m.shader = s
	return m


func setup_start(p_main, p_look: Dictionary) -> void:
	main = p_main
	look = p_look
	began = Time.get_ticks_msec()
	cam = main.camera
	top_level = true
	_title()
	_bar()
	bar.visible = true
	_shell()
	_floor()
	for q in LIGHTS:
		var l := DirectionalLight3D.new()
		l.light_color = q[1]
		l.light_energy = q[2]
		l.basis = Basis.looking_at((q[0] as Vector3).normalized(), Vector3.UP if absf((q[0] as Vector3).normalized().y) < 0.9 else Vector3.FORWARD)
		add_child(l)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = TITLE_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(0xd9, 0xd4, 0xe0)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam.environment = env
	cam_mask = cam.cull_mask
	cam.cull_mask = ONLY
	veil = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.4
	s.height = 0.8
	veil.mesh = s
	veil_mat = Level.unshaded(Color(0, 0, 0, 0))
	veil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	veil_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	veil_mat.no_depth_test = true
	veil_mat.disable_fog = true
	veil_mat.render_priority = 126
	veil.material_override = veil_mat
	veil.visible = false
	cam.add_child(veil)
	veil.layers = 0xFFFFF
	_only(self)
	_follow(1.0)


func _only(n: Node) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = ONLY
	for c in n.get_children():
		_only(c)


## In front of you, wherever you're looking (it turns after you when you look
## far to the side).
func _follow(k: float) -> void:
	var f := -cam.global_basis.z
	f.y = 0.0
	if f.length() < 0.05:
		f = -global_basis.z
	f = f.normalized()
	var b := Basis.looking_at(f, Vector3.UP)
	if k < 1.0:
		b = Basis(global_basis.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), k))
	global_transform = Transform3D(b, cam.global_position if k >= 1.0 else global_position.lerp(cam.global_position, 0.2))


func _watch() -> Vector3:
	return cam.global_position


func _me() -> Dictionary:
	return look


func _pick() -> Node3D:
	var mm := Mining.new()
	var p := mm._build_pick()
	mm.free()
	return p


## (no sounds yet)
func _munch(_at: Vector3) -> void:
	pass


## The looks are loaded: the three of you.
func show_you() -> void:
	if not yous.is_empty():
		return
	for i in range(3):
		_you(i)
	for a in yous:
		_only(a)
	_only(shroom)
	seen = 0.0
	t = 0.0


func start_step(dt: float) -> void:
	if out >= 0.0:
		# out of the black, into the game
		out += dt
		var a := 1.0 - clampf((out - HOLD) / FROM_BLACK, 0.0, 1.0)
		veil_mat.albedo_color.a = a
		if a <= 0.0:
			veil.queue_free()
			queue_free()
		return
	# (while it loads, a frame can take long: time goes on all the same)
	dt = minf(main.get_process_delta_time(), 0.3)
	frames += 1
	t += dt
	clock += dt
	# (the headset may only know where it is a moment later)
	if cam.transform.is_equal_approx(Transform3D.IDENTITY):
		knows = clock
	var off := absf(angle_difference(cam.global_rotation.y, global_rotation.y))
	_follow(1.0 if clock - knows < 0.4 else (minf(1.0, dt * 3.0) if off > 0.75 else 0.0))
	if seen >= 0.0:
		seen += dt
	var see := smoothstep(0.0, SEE_TIME, seen)
	shell_mat.albedo_color.a = 1.0 - see
	shell.visible = see < 1.0
	title.position.y = TITLE_Y + 0.012 * sin(clock * 1.6)
	for i in range(yous.size()):
		_pose_you(i, clock)
	_set_fill(move_toward(shown, goal, dt * (1.4 if goal >= 1.0 else 0.9)))
	if shown >= 0.999:
		full += dt
	words.text = "LOADING" + ".".repeat(1 + int(clock * 2.5) % 3)


## It's all loaded: the bar fills up, it goes black, and the game's there
## behind the black.
func finish() -> void:
	goal = 1.0
	while shown < 0.999 or full < FULL or (seen >= 0.0 and seen < AT_LEAST):
		await get_tree().process_frame
	veil.visible = true
	var k := 0.0
	while k < 1.0:
		k = minf(1.0, k + minf(get_process_delta_time(), 0.1) / TO_BLACK)
		veil_mat.albedo_color.a = k
		await get_tree().process_frame
	let_go()


## The camera sees the game again (it's still black).
func let_go() -> void:
	cam.cull_mask = cam_mask
	cam.environment = null
	veil.visible = true
	veil_mat.albedo_color.a = 1.0
	if main.level:
		main.level.visible = true
	for c in get_children():
		c.queue_free()
	yous.clear()
	out = 0.0
	print("Loaded in %.1f s (%d pictures)" % [(Time.get_ticks_msec() - began) / 1000.0, frames])


func _floor() -> void:
	var f := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.4, 6.4)
	f.mesh = pm
	var fm := _shader(FLOOR_LOOK)
	fm.set_shader_parameter("lin", lin())
	f.material_override = fm
	f.position = Vector3(0, FLOOR_Y, YOU_Z)
	add_child(f)


func _title() -> void:
	title = Node3D.new()
	add_child(title)
	var parts := []
	var wide := 0.0
	for w in [["SHROOM", ORANGE], ["SCRAMBLE", BLUE]]:
		var tm := TextMesh.new()
		tm.text = w[0]
		tm.font = main.fonts["bold"]
		tm.font_size = 64
		tm.pixel_size = 0.01
		tm.depth = 0.16
		tm.curve_step = 1.5
		var bb := tm.get_aabb()
		parts.append([tm, bb, w[1], wide])
		wide += bb.size.x + 0.20
	wide -= 0.20
	var k := TITLE_W / wide
	for q in parts:
		var bb: AABB = q[1]
		var mi := MeshInstance3D.new()
		mi.mesh = q[0]
		mi.scale = Vector3.ONE * k
		mi.position = Vector3((float(q[3]) - wide * 0.5 - bb.position.x) * k, -(bb.position.y + bb.size.y * 0.5) * k, 0)
		var m := _shader(WORDS_SHADER)
		m.set_shader_parameter("front", q[2])
		m.set_shader_parameter("side", (q[2] as Color).darkened(0.62))
		m.set_shader_parameter("high", bb.size.y)
		mi.material_override = m
		title.add_child(mi)
	title.position = Vector3(0, TITLE_Y, TITLE_Z)


func _box(size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	var m := Level.unshaded(color)
	m.disable_fog = true
	mi.material_override = m
	mi.position = at
	bar.add_child(mi)
	return mi


func _bar() -> void:
	bar = Node3D.new()
	bar.position = Vector3(0, 0, TITLE_Z)
	bar.visible = false
	add_child(bar)
	_box(Vector3(BAR.x + 0.045, BAR.y + 0.045, 0.02), Color("#e8f4ff"), Vector3(0, BAR_Y, -0.012))
	_box(Vector3(BAR.x + 0.012, BAR.y + 0.012, 0.02), Color("#0b1430"), Vector3(0, BAR_Y, -0.006))
	fill = _box(Vector3(1.0, BAR.y - 0.016, 0.022), Color("#4d9dff"), Vector3(0, BAR_Y, 0.0))
	words = Label3D.new()
	words.text = "LOADING..."
	words.font = main.fonts["bold"]
	words.font_size = 64
	words.pixel_size = 0.0021
	words.outline_size = 12
	words.outline_modulate = Color(0.02, 0.05, 0.16)
	words.modulate = Color("#fff7ec")
	words.position = Vector3(0, LOAD_Y, 0)
	bar.add_child(words)
	# (P2) what it's loading now
	note = Label3D.new()
	note.text = "Map and sounds"
	note.font = main.fonts["semibold"]
	note.font_size = 64
	note.pixel_size = 0.00115
	note.outline_size = 10
	note.outline_modulate = Color(0.02, 0.05, 0.16)
	note.modulate = Color("#9fd0ff")
	note.position = Vector3(0, NOTE_Y, 0)
	bar.add_child(note)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--say="):
			note.text = a.substr(6) # (pictures)
	_set_fill(0.0)


func say(text: String) -> void:
	note.text = text
	note.layers = ONLY


func _set_fill(k: float) -> void:
	shown = k
	var w := maxf(0.002, (BAR.x - 0.012) * k)
	fill.scale.x = w
	fill.position.x = -(BAR.x - 0.012) * 0.5 + w * 0.5


## The black behind the title.
func _shell() -> void:
	shell = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = SHELL
	s.height = SHELL * 2.0
	s.radial_segments = 32
	s.rings = 16
	shell.mesh = s
	shell_mat = Level.unshaded(Color(0, 0, 0, 1))
	shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	shell_mat.disable_fog = true
	shell_mat.render_priority = 60
	shell.material_override = shell_mat
	add_child(shell)


## One of the three: your color, hat, badge and looks.
func _you(i: int) -> void:
	var a := RemoteAvatar.new()
	add_child(a)
	a.setup(main.level.meshes, main.fonts, main.level.phys, main.fx)
	var me := _me()
	a.set_role("", true, str(me["role"]), Color(str(me["rc"])), false, bool(me["fin"]))
	a.set_profile("", int(me["color"]), str(me["hat"]), str(me["badge"]), bool(me["black"]))
	a.set_vent_look(bool(me["death"]), "")
	a.set_monk(bool(me["mk"]))
	a.name_tag.visible = false
	a.id_tag.visible = false
	yous.append(a)
	if main.real != null and main.real.get("fuzz") != null:
		main.real.fuzz.dress_avatar(a)
	if i == 0:
		a.hands[1].add_child(_pick())
	elif i == 2:
		# (in the hand on the outside, clear of the loading bar)
		a.hands[0].add_child(Level.make_sword())
	else:
		shroom = MeshInstance3D.new()
		shroom.mesh = _mushroom()
		shroom_mat = _shader(SHROOM_LOOK)
		shroom.material_override = shroom_mat
		shroom.visible = false
		add_child(shroom)
		shroom.top_level = true


## A little red mushroom with white spots, 13 cm tall, its stem at 0.
static func _mushroom() -> ArrayMesh:
	var st := GiftLooks._st()
	GiftLooks.add(st, GiftLooks.can(0.022, 0.075, 10, 0.017), GiftLooks.at(Vector3(0, 0.0375, 0)), Color("#fff1dc"))
	var dome := SphereMesh.new()
	dome.radius = 0.072
	dome.height = 0.072
	dome.is_hemisphere = true
	dome.radial_segments = 18
	dome.rings = 8
	GiftLooks.add(st, dome, GiftLooks.at(Vector3(0, 0.062, 0)), Color("#e03131"))
	GiftLooks.add(st, GiftLooks.can(0.070, 0.004, 18, 0.071), GiftLooks.at(Vector3(0, 0.062, 0)), Color("#ffe3c2"))
	for k in range(8):
		var a := k * 2.4 + 0.4
		var q := 0.018 + 0.040 * float(k % 3) / 2.0
		var y := 0.062 + sqrt(maxf(0.0, 0.072 * 0.072 - q * q))
		GiftLooks.add(st, GiftLooks.ball(0.011 if k % 2 == 0 else 0.008, 7), Transform3D(Basis.from_scale(Vector3(1, 0.5, 1)), Vector3(cos(a) * q, y, sin(a) * q)), Color.WHITE)
	return st.commit()


## Where the three stand and what they do with their hands.
func _pose_you(i: int, now: float) -> void:
	var a := yous[i]
	var b := global_transform.basis
	var bob := sin(t * 1.9 + i * 1.7) * 0.012
	var mid := global_transform * Vector3(YOU_X[i], YOU_Y + bob, YOU_Z + (0.12 if i == 1 else 0.0))
	# they look at you
	var to := _watch() - mid
	to.y *= 0.45
	var hb := Basis.looking_at(to.normalized() if to.length() > 0.1 else b.z, Vector3.UP)
	var head := mid + hb * Vector3(0, 0.08, -0.3)
	var fwd := hb * Vector3(0, 0, -1)
	fwd.y = 0.0
	var fb := Basis.looking_at(fwd.normalized(), Vector3.UP)
	var l := mid + fb * Vector3(-0.44, -0.24 + 0.02 * sin(t * 2.2 + i), -0.12)
	var r := mid + fb * Vector3(0.44, -0.24 + 0.02 * sin(t * 2.4 + i), -0.12)
	var lq := (fb * Basis(Vector3.RIGHT, 0.2)).get_rotation_quaternion()
	var rq := lq
	if i == 0:
		# the pickaxe up over the shoulder, a little swing now and then
		var sw := pow(maxf(0.0, sin(t * 1.5)), 6.0)
		r = mid + fb * Vector3(0.46, 0.02 + 0.06 * sw, -0.22 - 0.08 * sw)
		rq = (fb * Basis(Vector3.RIGHT, 1.25 - 0.9 * sw) * Basis(Vector3.BACK, 0.25)).get_rotation_quaternion()
	elif i == 2:
		# the sword held up, swaying
		l = mid + fb * Vector3(-0.45, 0.04, -0.26)
		lq = (fb * Basis(Vector3.BACK, 0.42 + 0.10 * sin(t * 1.7)) * Basis(Vector3.RIGHT, 1.30 + 0.08 * sin(t * 2.1))).get_rotation_quaternion()
	else:
		r = _eat(a, mid, hb, fb, r, now)
		rq = (fb * Basis(Vector3.RIGHT, 0.5)).get_rotation_quaternion()
	a.push_pose(now, {"h": head, "hq": hb.get_rotation_quaternion(), "l": l, "lq": lq, "r": r, "rq": rq})
	a.snaps = [a.snaps[-1]]
	a.update(0.016, now)
	a.name_tag.visible = false
	a.id_tag.visible = false
	a.role_tag.visible = false


## The middle one eats: the mushroom to the mouth, a bite, chewing, again; the
## last mouthful, and then another mushroom.
func _eat(a: RemoteAvatar, mid: Vector3, hb: Basis, fb: Basis, rest: Vector3, now: float) -> Vector3:
	var m := fposmod(t, MEAL)
	var go := int(t / MEAL)
	if go != meals:
		meals = go
		bites = 0
	var mouth := mid + hb * Vector3(0, -0.075, -0.42)
	var low := mid + fb * Vector3(0.24, -0.20, -0.44)
	# how near the mouth it is
	var near := 0.0
	for q in BITES:
		near = maxf(near, 1.0 - smoothstep(0.0, 0.34, absf(m - float(q))))
	var had := 0
	for q in BITES:
		if m >= float(q):
			had += 1
	if had > bites:
		bites = had
		_munch(mouth)
	# chewing after every bite
	for q in BITES:
		var c := m - float(q)
		if c > 0.0 and c < 0.85:
			a.set_talk(0.30 + 0.30 * absf(sin(c * 13.0)), now)
		elif c > -0.22 and c <= 0.0:
			a.set_talk(0.85, now)
	var at := low.lerp(mouth, near)
	# the hand holds its stem, the cap toward the mouth
	var gone := bites >= BITES.size()
	shroom.visible = not gone or m < float(BITES[-1])
	shroom_mat.set_shader_parameter("bites", float(mini(bites, 2)))
	var lean := lerpf(0.25, 0.95, near)
	var sb := fb * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, lean)
	shroom.global_transform = Transform3D(sb.scaled(Vector3.ONE * 1.35), at - sb * Vector3(0, 0.085, 0.02) * 1.35)
	if gone and m > float(BITES[-1]) + 0.2:
		# empty: the hand goes down (and comes back with the next one)
		return low.lerp(rest, smoothstep(float(BITES[-1]) + 0.2, float(BITES[-1]) + 0.7, m) * (1.0 - smoothstep(MEAL - 0.35, MEAL, m)))
	return at - sb * Vector3(0, 0.055, 0.02) * 1.35


func _exit_tree() -> void:
	if main != null and main.real != null and main.real.get("fuzz") != null:
		for a in yous:
			main.real.fuzz.suits.erase(a)
