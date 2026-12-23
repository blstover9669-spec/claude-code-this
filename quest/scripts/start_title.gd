class_name StartTitle
extends EndTitle
## (build 90) From the revamp on, the game opens with the ending's loading
## screen: SHROOM SCRAMBLE, three of you (one eats a mushroom, one holds a
## pickaxe, one a sword), and the bar, which now shows how far the game really
## is. When it's full it goes black for a moment and you're in the game.
## Nothing else is seen meanwhile: the camera only sees this screen's own layer.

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
	env.background_color = XmasEnd.TITLE_SKY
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
	# (they start where you'd see them after the title in the ending)
	t = SEE_AT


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
