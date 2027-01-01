extends Node3D
## Emojis for Discord: the game's own players, each with a face of its own, on
## a see-through background. Not in any export (quest/tools stays out).
## All of them, small (128 x 128) and with a sheet to look at:
##   tools/emojis.sh /abs/folder
## (This scene writes the big pictures next to the --shot picture.)

const SIZE := 1024
const R := FuzzModel.R
const DARK := Color("#1a0d22")
const MOUTH := Color("#4a0f22")
const TONGUE := Color("#ff6f91")
const WATER := Color("#3db8ff")
const NAVY := Color("#10163f")
const LINE := 30.0 # the dark line around everything (in the big picture)

## name: [color, hat, turn (up, side, tilt) in degrees, the hat's size: a tall
## one is smaller, the face is what counts]
const PLAYERS := {
	"shroom_happy": [0, "cap", Vector3(-4, 0, -7)],
	"shroom_hi": [0, "cap", Vector3(-4, -6, 7)],
	"shroom_cool": [0, "cap", Vector3(-4, 8, -8)],
	"shroom_lol": [5, "tuft", Vector3(-10, 0, 13)],
	"shroom_love": [3, "bow", Vector3(-5, 0, -6)],
	"shroom_cry": [4, "antenna", Vector3(4, 0, 0), 0.62],
	"shroom_it": [1, "horns", Vector3(7, 0, 0)],
	"shroom_scared": [2, "leaf", Vector3(-3, 0, 0), 0.62],
	"shroom_sus": [2, "leaf", Vector3(2, 10, 7), 0.62],
	"shroom_afk": [6, "tuft", Vector3(8, 0, 10)],
}

var main
var views := {}
var lines := {}
var frames := 0
var flat: StandardMaterial3D


func build(p_main) -> void:
	main = p_main
	flat = Level.unshaded(Color.WHITE)
	flat.vertex_color_use_as_albedo = true
	flat.vertex_color_is_srgb = true
	flat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for n: String in PLAYERS:
		_face(n, _player(_view(n), PLAYERS[n]))
	_mushroom(_view("shroom"))
	var gg := GG.new()
	gg.font = main.fonts["bold"]
	_view("shroom_gg", false).add_child(gg)
	for n: String in views:
		_line(n)


func _process(_dt: float) -> void:
	frames += 1
	if frames == 3:
		for n: String in lines:
			(lines[n] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	if frames == 5:
		await RenderingServer.frame_post_draw
		var dir: String = main.shot_path.get_base_dir()
		for n: String in lines:
			(lines[n] as SubViewport).get_texture().get_image().save_png(dir.path_join(n + ".png"))
		print("EMOJIS %d" % lines.size())


# ------------------------------------------------------------------ the stage

func _view(n: String, in_3d := true) -> SubViewport:
	var v := SubViewport.new()
	v.size = Vector2i(SIZE, SIZE)
	v.transparent_bg = true
	v.own_world_3d = true
	v.msaa_3d = Viewport.MSAA_4X
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(v)
	views[n] = v
	if not in_3d:
		return v
	var cam := Camera3D.new()
	cam.fov = 20.0
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#dfe4ff")
	env.ambient_light_energy = 0.56
	cam.environment = env
	v.add_child(cam)
	cam.position = Vector3(0.0, 0.12, 4.9)
	cam.make_current()
	for q in [[Vector3(0.45, -0.75, -0.75), Color("#fff6e6"), 0.84], [Vector3(-0.9, 0.25, -0.35), Color("#9fc4ff"), 0.35]]:
		var l := DirectionalLight3D.new()
		v.add_child(l)
		l.basis = Basis.looking_at((q[0] as Vector3).normalized())
		l.light_color = q[1]
		l.light_energy = q[2]
	return v


## The same picture with a dark line around it: it stands out on any background.
func _line(n: String) -> void:
	var v := SubViewport.new()
	v.size = Vector2i(SIZE, SIZE)
	v.transparent_bg = true
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(v)
	lines[n] = v
	var t := TextureRect.new()
	t.texture = (views[n] as SubViewport).get_texture()
	t.size = Vector2(SIZE, SIZE)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
render_mode blend_disabled;
uniform vec4 tint : source_color;
uniform float wide;
void fragment() {
	vec4 f = texture(TEXTURE, UV);
	float a = f.a;
	for (int i = 0; i < 32; i++) {
		float t = float(i) / 32.0 * TAU;
		vec2 d = vec2(cos(t), sin(t)) * wide * TEXTURE_PIXEL_SIZE;
		a = max(a, max(texture(TEXTURE, UV + d).a, texture(TEXTURE, UV + d * 0.55).a));
	}
	float all = f.a + a * (1.0 - f.a);
	COLOR = vec4((f.rgb + tint.rgb * a * (1.0 - f.a)) / max(all, 0.001), all);
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", NAVY)
	m.set_shader_parameter("wide", LINE)
	t.material = m
	v.add_child(t)


func _player(v: SubViewport, q: Array) -> RemoteAvatar:
	var av := RemoteAvatar.new()
	v.add_child(av)
	av.setup(main.level.meshes, main.fonts, main.level.phys, main.fx)
	av.set_profile("", q[0], q[1], "", false)
	var pose := {"h": RemoteAvatar.EYE_SPOT, "hq": Quaternion(Vector3.UP, PI), "l": Vector3(0.3, -0.3, 0), "lq": Quaternion.IDENTITY, "r": Vector3(-0.3, -0.3, 0), "rq": Quaternion.IDENTITY}
	av._show_pose(pose, 0.0)
	av.visible = true
	var t: Vector3 = q[2]
	av.body_root.global_transform = Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(t.z)) * Basis(Vector3.UP, deg_to_rad(t.y)) * Basis(Vector3.RIGHT, deg_to_rad(t.x)), Vector3.ZERO)
	if q[0] == 6:
		av.body_mat.albedo_color = av.color.darkened(0.13)
	if q.size() > 3:
		av.hat_mesh.scale = Vector3.ONE * float(q[3])
		av.hat_mesh.position.y += 0.32 * (1.0 - float(q[3]))
	for x: Node3D in [av.name_tag, av.id_tag, av.role_tag, av.eyes, av.mouth_node, av.hands[0], av.hands[1], av.arms[0], av.arms[1]]:
		x.visible = false
	return av


## A hand (0: on the right in the picture), fingers up, its palm toward you.
func _hand(av: RemoteAvatar, i: int, at: Vector3, tilt: float, size := 1.7) -> void:
	var palm := 1.0 if i == 0 else -1.0
	var b := Basis(Vector3(0, 0, palm), Vector3(0, -1, 0), Vector3(palm, 0, 0))
	var h: Node3D = av.hands[i]
	h.visible = true
	h.global_transform = Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(tilt)) * b, at)
	for c: Node in h.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).visible:
			(c as MeshInstance3D).scale = Vector3.ONE * size
	av._arm(i, Vector3(0.25 * palm, -0.04, 0.05), at, Vector3(palm * 0.6, -1, 0))


# ------------------------------------------------------------------- the faces

func _face(n: String, av: RemoteAvatar) -> void:
	var f := Face.new()
	f.body = av.color
	match n:
		"shroom_happy":
			f.eye(-1)
			f.eye(1)
			f.smile(-0.085, 0.125, 0.135)
			f.cheeks()
		"shroom_hi":
			f.eye(-1)
			f.eye(1)
			f.smile(-0.10, 0.105, 0.095)
			f.cheeks()
			_hand(av, 0, Vector3(0.325, 0.02, 0.30), -14.0, 2.3)
			for k: float in [1.0, 1.55]:
				f.arc_in_air(Vector3(0.335, 0.10, 0.30), 0.225 + 0.065 * (k - 1.0) / 0.55, 14.0, 58.0, 0.015)
		"shroom_cool":
			f.glasses()
			f.tube([Vector2(-0.055, -0.125), Vector2(-0.015, -0.145), Vector2(0.035, -0.145), Vector2(0.085, -0.120), Vector2(0.118, -0.075)], 0.017)
			f.tube([Vector2(0.098, -0.060), Vector2(0.122, -0.068), Vector2(0.140, -0.085)], 0.013)
		"shroom_lol":
			f.closed(-1, true)
			f.closed(1, true)
			f.smile(-0.035, 0.160, 0.195)
			f.drop(Vector2(-0.262, 0.005), 0.060, 0.085, 42.0)
			f.drop(Vector2(0.262, 0.005), 0.060, 0.085, -42.0)
		"shroom_love":
			for sg: float in [-1.0, 1.0]:
				f.heart(Vector2(0.135 * sg, 0.075), 0.128, Color.WHITE, 0.012)
				f.heart(Vector2(0.135 * sg, 0.075), 0.104, Color("#ff1f3d"), 0.020)
				f.oval(Vector2(0.135 * sg - 0.045, 0.112), 0.020, 0.015, Color("#ffd0d8"), 0.027)
			f.smile(-0.095, 0.115, 0.115)
		"shroom_cry":
			f.eye(-1, Vector2(0.0, 0.020), 0.95, 1.0)
			f.eye(1, Vector2(0.0, 0.020), 0.95, 1.0)
			f.tube([Vector2(-0.215, 0.185), Vector2(-0.135, 0.222), Vector2(-0.060, 0.245)], 0.018)
			f.tube([Vector2(0.215, 0.185), Vector2(0.135, 0.222), Vector2(0.060, 0.245)], 0.018)
			f.stream(-0.150)
			f.stream(0.150)
			f.wail(-0.205, 0.088, 0.105)
		"shroom_it":
			f.eye(-1, Vector2(0.012, -0.010), 0.85, 1.0, 0.30, -30.0)
			f.eye(1, Vector2(-0.012, -0.010), 0.85, 1.0, 0.30, 30.0)
			f.tube([Vector2(-0.040, 0.095), Vector2(-0.125, 0.155), Vector2(-0.215, 0.195)], 0.026)
			f.tube([Vector2(0.040, 0.095), Vector2(0.125, 0.155), Vector2(0.215, 0.195)], 0.026)
			f.grin(-0.090, 0.165, 0.125)
		"shroom_scared":
			f.eye(-1, Vector2(0.0, 0.0), 0.42, 1.14)
			f.eye(1, Vector2(0.0, 0.0), 0.42, 1.14)
			f.oval(Vector2(0.0, -0.165), 0.070, 0.092, MOUTH, 0.008)
			f.oval(Vector2(0.0, -0.215), 0.046, 0.035, TONGUE, 0.014)
			_hand(av, 0, Vector3(0.300, -0.145, 0.29), 20.0, 1.9)
			_hand(av, 1, Vector3(-0.300, -0.145, 0.29), -20.0, 1.9)
			f.drop(Vector2(0.235, 0.190), 0.046, 0.072, -24.0)
			f.tube([Vector2(-0.205, 0.215), Vector2(-0.130, 0.250), Vector2(-0.060, 0.262)], 0.016)
			f.tube([Vector2(0.175, 0.235), Vector2(0.120, 0.254), Vector2(0.060, 0.262)], 0.016)
		"shroom_sus":
			f.eye(-1, Vector2(0.036, -0.012), 0.90, 1.0, 0.08, 0.0)
			f.eye(1, Vector2(0.036, -0.012), 0.90, 1.0, 0.08, 0.0)
			f.tube([Vector2(-0.210, 0.158), Vector2(-0.125, 0.166), Vector2(-0.050, 0.150)], 0.020)
			f.tube([Vector2(0.050, 0.205), Vector2(0.125, 0.248), Vector2(0.210, 0.222)], 0.020)
			f.tube([Vector2(-0.075, -0.150), Vector2(-0.030, -0.138), Vector2(0.025, -0.140), Vector2(0.090, -0.118)], 0.018)
		"shroom_afk":
			f.closed(-1, false)
			f.closed(1, false)
			f.oval(Vector2(0.0, -0.130), 0.042, 0.050, MOUTH, 0.008)
			_z(av, Vector3(0.335, 0.215, 0.60), 0.23, -10.0)
			_z(av, Vector3(0.445, 0.435, 0.60), 0.16, 12.0)
	f.put(av.body_mesh, av, flat)


func _z(av: RemoteAvatar, at: Vector3, high: float, turn: float) -> void:
	var l := Label3D.new()
	l.text = "Z"
	l.font = main.fonts["bold"]
	l.font_size = 200
	l.pixel_size = high / 145.0
	l.outline_size = 0
	l.modulate = Color("#c9f4ff")
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	av.get_parent().add_child(l)
	l.position = at
	l.rotation_degrees = Vector3(0, 0, turn)


## All the parts of one face: lying on the ball (x: right, y: up in the picture).
class Face:
	var body := Color.WHITE
	var lit := SurfaceTool.new()
	var plain := SurfaceTool.new()
	var air := SurfaceTool.new()
	var used := [false, false, false]

	func _init() -> void:
		for st in [lit, plain, air]:
			st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func put(on: Node3D, av: RemoteAvatar, flat_mat: Material) -> void:
		for q in [[lit, Level.lambert(Color.WHITE, true), on, 0], [plain, flat_mat, on, 1], [air, flat_mat, av.get_parent(), 2]]:
			if used[q[3]]:
				var mi := MeshInstance3D.new()
				mi.mesh = (q[0] as SurfaceTool).commit()
				var m: StandardMaterial3D = q[1]
				m.vertex_color_is_srgb = true
				mi.material_override = m
				(q[2] as Node).add_child(mi)

	func at(p: Vector2, lift: float) -> Vector3:
		return Vector3(p.x, p.y, sqrt(maxf(R * R - p.length_squared(), 0.0009))).normalized() * (R + lift)

	## A flat shape: its edge, all around c.
	func shape(c: Vector2, edge: PackedVector2Array, col: Color, lift: float, free := Vector3.INF) -> void:
		lift += 0.024 # (over the fur)
		var st := plain if free == Vector3.INF else air
		used[1 if free == Vector3.INF else 2] = true
		st.set_color(col)
		var n := edge.size()
		var rings := 5
		for k in range(rings):
			for i in range(n):
				var q := []
				for z in [[i, k], [i, k + 1], [(i + 1) % n, k + 1], [(i + 1) % n, k]]:
					var p := c.lerp(edge[z[0]], float(z[1]) / rings)
					q.append(at(p, lift) if free == Vector3.INF else free + Vector3(p.x, p.y, lift))
				for t in [0, 1, 2, 0, 2, 3]:
					st.set_normal(Vector3.BACK)
					st.add_vertex(q[t])

	func oval(c: Vector2, rx: float, ry: float, col: Color, lift: float) -> void:
		var e := PackedVector2Array()
		for i in range(36):
			var a := i / 36.0 * TAU
			e.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		shape(c, e, col, lift)

	func tube(pts: Array, r: float, col := DARK, lift := 0.022) -> void:
		used[0] = true
		# (a soft curve through the points)
		var c := Curve2D.new()
		for i in range(pts.size()):
			var a: Vector2 = pts[maxi(i - 1, 0)]
			var b: Vector2 = pts[mini(i + 1, pts.size() - 1)]
			var d := (b - a) / 6.0
			c.add_point(pts[i], -d if i > 0 else Vector2.ZERO, d if i < pts.size() - 1 else Vector2.ZERO)
		var long := c.get_baked_length()
		var last := at(c.sample_baked(0.0), lift)
		for i in range(1, 15):
			var p := at(c.sample_baked(long * i / 14.0), lift)
			FuzzModel._capsule(lit, last, p, r, col)
			last = p

	## An open eye. look: where the pupil goes; lid: how far it's shut (-1: not
	## at all, 0: half), turn: the lid's slant.
	func eye(sg: float, look := Vector2.ZERO, pupil := 1.0, size := 1.0, lid := INF, turn := 0.0) -> void:
		used[0] = true
		var c := Vector3(0.126 * sg, 0.078, 0.296)
		var r := Vector3(0.094, 0.114, 0.052) * size
		FuzzModel._ellipsoid(lit, c, r, 32, 20, Color.WHITE)
		var p := Vector2(-0.008 * sg, -0.006) + look
		var deep := func(q: Vector2) -> float:
			return c.z + r.z * sqrt(maxf(1.0 - pow(q.x / r.x, 2) - pow(q.y / r.y, 2), 0.0))
		FuzzModel._ellipsoid(lit, Vector3(c.x + p.x, c.y + p.y, deep.call(p) - 0.006), Vector3(0.058, 0.074, 0.018) * pupil, 28, 16, DARK)
		var s := p + Vector2(0.021, 0.032) * pupil
		FuzzModel._ellipsoid(lit, Vector3(c.x + s.x, c.y + s.y, deep.call(s) + 0.012), Vector3(0.021, 0.024, 0.006) * pupil, 16, 10, Color.WHITE)
		var s2 := p + Vector2(-0.020, -0.034) * pupil
		FuzzModel._ellipsoid(lit, Vector3(c.x + s2.x, c.y + s2.y, deep.call(s2) + 0.012), Vector3(0.010, 0.011, 0.005) * pupil, 12, 8, Color(0.92, 0.92, 1.0))
		if lid != INF:
			_lid(c, r * 1.12, lid, turn)

	## The part of an egg above a (slanted) cut: an eyelid.
	func _lid(c: Vector3, r: Vector3, cut: float, turn: float) -> void:
		var b := Basis(Vector3(0, 0, 1), deg_to_rad(turn))
		var full := acos(cut)
		var col := body.darkened(0.16)
		for j in range(14):
			for i in range(40):
				var q := []
				for z in [[j, i], [j + 1, i], [j + 1, i + 1], [j, i + 1]]:
					var v: float = full * z[0] / 14.0
					var u: float = TAU * z[1] / 40.0
					var d := b * Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
					q.append([c + d * r, (d / r).normalized()])
				FuzzModel._tri(lit, [q[0][0], q[1][0], q[2][0]], [q[0][1], q[1][1], q[2][1]], [col, col, col], c)
				if j > 0:
					FuzzModel._tri(lit, [q[0][0], q[2][0], q[3][0]], [q[0][1], q[2][1], q[3][1]], [col, col, col], c)

	## A closed eye: laughing (up) or asleep (down).
	func closed(sg: float, up: bool) -> void:
		var pts := []
		for i in range(5):
			var t := i / 2.0 - 1.0
			pts.append(Vector2(0.135 * sg + 0.082 * t, (0.060 + 0.070 * (1.0 - t * t)) if up else (0.085 - 0.052 * (1.0 - t * t))))
		tube(pts, 0.022)

	func cheeks() -> void:
		for sg: float in [-1.0, 1.0]:
			oval(Vector2(0.232 * sg, -0.060), 0.040, 0.024, body.lerp(Color("#ff6fa3"), 0.55), 0.018)

	## An open smile: y (its top), how wide, how deep.
	func smile(y: float, w: float, h: float) -> void:
		var top := func(x: float) -> float:
			return y - h * 0.16 * (1.0 - pow(x / w, 2))
		var e := PackedVector2Array()
		for i in range(25):
			var a := PI + PI * i / 24.0
			e.append(Vector2(cos(a) * w, y + sin(a) * h))
		for i in range(1, 16):
			var x := w * (1.0 - i / 8.0)
			e.append(Vector2(x, top.call(x)))
		var c := Vector2(0, y - h * 0.5)
		shape(c, e, MOUTH, 0.010)
		# the tongue (it stays inside)
		var t := PackedVector2Array()
		for i in range(30):
			var a := i / 30.0 * TAU
			var p := Vector2(cos(a) * w * 0.62, -h * 0.98 + sin(a) * h * 0.46)
			var far := Vector2(p.x / w, p.y / h).length()
			if far > 0.92:
				p *= 0.92 / far
			t.append(p + Vector2(0, y))
		shape(Vector2(0, y - h * 0.75), t, TONGUE, 0.016)
		# the teeth
		var u := PackedVector2Array()
		for i in range(17):
			var x := w * 0.80 * (i / 8.0 - 1.0)
			u.append(Vector2(x, top.call(x) - 0.002))
		for i in range(17):
			var x := w * 0.76 * (1.0 - i / 8.0)
			u.append(Vector2(x, top.call(x) - h * 0.20 * sqrt(maxf(1.0 - pow(x / (w * 0.80), 4), 0.0)) - 0.004))
		shape(Vector2(0, y - h * 0.26), u, Color.WHITE, 0.018)

	## A mouth that cries: round on top.
	func wail(y: float, w: float, h: float) -> void:
		var e := PackedVector2Array()
		for i in range(25):
			var a := PI * i / 24.0
			e.append(Vector2(cos(a) * w, y + sin(a) * h))
		for i in range(1, 12):
			var x := w * (i / 6.0 - 1.0)
			e.append(Vector2(x, y + h * 0.14 * (1.0 - pow(x / w, 2))))
		shape(Vector2(0, y + h * 0.5), e, MOUTH, 0.012)
		oval(Vector2(0, y + h * 0.30), w * 0.55, h * 0.18, TONGUE, 0.018)

	## A wide grin with all the teeth.
	func grin(y: float, w: float, h: float) -> void:
		for k in range(2):
			var g := 0.0 if k == 0 else 0.017
			var e := PackedVector2Array()
			for i in range(31):
				var a := PI + PI * i / 30.0
				e.append(Vector2(cos(a) * (w - g * 1.3), y - g * 0.2 + sin(a) * (h - g)))
			for i in range(1, 30):
				var x := (w - g * 1.3) * (1.0 - i / 15.0)
				e.append(Vector2(x, y - g - h * 0.38 * (1.0 - pow(x / (w - g * 1.3), 2)) + g * 0.8))
			shape(Vector2(0, y - h * 0.70), e, DARK if k == 0 else Color.WHITE, 0.008 if k == 0 else 0.016)
		for i in range(-2, 3):
			var x := i * w * 0.29
			tube([Vector2(x, y - h * 0.38 * (1.0 - pow(x / w, 2))), Vector2(x * 0.97, y - h * 0.97 * sqrt(1.0 - pow(x / w, 2)))], 0.0055, DARK, 0.040)

	func heart(c: Vector2, s: float, col: Color, lift: float) -> void:
		var e := PackedVector2Array()
		for i in range(48):
			var t := i / 48.0 * TAU
			e.append(c + Vector2(16.0 * pow(sin(t), 3), 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t) + 2.5) / 16.0 * s)
		shape(c, e, col, lift)

	func _drop_edge(w: float, h: float, turn: float) -> PackedVector2Array:
		var e := PackedVector2Array()
		for i in range(40):
			var t := i / 40.0 * TAU
			e.append(Vector2(sin(t) * pow(absf(sin(t * 0.5)), 1.4) * w, cos(t) * h).rotated(deg_to_rad(turn)))
		return e

	func drop(c: Vector2, w: float, h: float, turn: float) -> void:
		var e := _drop_edge(w, h, turn)
		var b := _drop_edge(w * 1.28, h * 1.20, turn)
		for i in range(e.size()):
			e[i] += c
			b[i] += c
		shape(c, b, Color.WHITE, 0.036)
		shape(c, e, WATER, 0.041)
		oval(c + Vector2(-w * 0.32, -h * 0.35).rotated(deg_to_rad(turn)), w * 0.16, h * 0.20, Color("#e6f8ff"), 0.046)

	func arc_in_air(c: Vector3, r: float, from: float, to: float, thick: float) -> void:
		var e := PackedVector2Array()
		for i in range(13):
			var a := deg_to_rad(lerpf(from, to, i / 12.0))
			e.append(Vector2(cos(a), sin(a)) * (r + thick))
		for i in range(13):
			var a := deg_to_rad(lerpf(to, from, i / 12.0))
			e.append(Vector2(cos(a), sin(a)) * (r - thick))
		var mid := deg_to_rad((from + to) * 0.5)
		shape(Vector2(cos(mid), sin(mid)) * r, e, Color("#c9f4ff"), 0.0, c)

	## Tears that run down all the way.
	func stream(x: float) -> void:
		var e := PackedVector2Array()
		var w := 0.040
		for i in range(13):
			e.append(Vector2(x + w, lerpf(0.0, -0.222, i / 12.0)))
		for i in range(1, 12):
			var a := -PI * i / 12.0
			e.append(Vector2(x + cos(a) * w, -0.222 + sin(a) * w * 0.9))
		for i in range(13):
			e.append(Vector2(x - w, lerpf(-0.222, 0.0, i / 12.0)))
		var b := PackedVector2Array()
		for q in e:
			b.append(Vector2(x + (q.x - x) * 1.30, q.y - (0.011 if q.y < -0.215 else 0.0)))
		shape(Vector2(x, -0.14), b, Color.WHITE, 0.041)
		shape(Vector2(x, -0.14), e, WATER, 0.045)
		var s := PackedVector2Array()
		for q in [[0.35, -0.05], [0.35, -0.19], [-0.05, -0.19], [-0.05, -0.05]]:
			s.append(Vector2(x - 0.018 + w * float(q[0]) * 0.8, q[1]))
		shape(Vector2(x - 0.013, -0.11), s, Color("#bfeaff"), 0.050)

	func glasses() -> void:
		for sg: float in [-1.0, 1.0]:
			var c := Vector2(0.130 * sg, 0.070)
			var e := PackedVector2Array()
			for i in range(48):
				var a := i / 48.0 * TAU
				var k := 0.30 if sin(a) < 0.0 else 0.18
				var p := Vector2(signf(cos(a)) * pow(absf(cos(a)), k * 1.6), signf(sin(a)) * pow(absf(sin(a)), k * 1.6))
				p = Vector2(p.x * (0.116 if p.y > -0.2 else 0.104), p.y * (0.070 if p.y > 0.0 else 0.100))
				e.append(c + p)
			shape(c, e, Color("#120c1c"), 0.030)
			for q in [[-0.050, 0.030], [0.002, 0.013]]:
				var s := PackedVector2Array()
				for z in [[0.5, 0.052], [-0.5, 0.052], [-2.3, -0.060], [-1.3, -0.060]]:
					s.append(c + Vector2(float(q[0]) + 0.028 + float(z[0]) * float(q[1]) + (0.012 if float(z[1]) > 0.0 else -0.012), z[1]))
				shape(c + Vector2(float(q[0]) + 0.010, 0.0), s, Color("#6f6a8c"), 0.036)
		tube([Vector2(-0.06, 0.125), Vector2(0.0, 0.130), Vector2(0.06, 0.125)], 0.016, Color("#120c1c"), 0.048)
		for sg: float in [-1.0, 1.0]:
			tube([Vector2(0.230 * sg, 0.118), Vector2(0.285 * sg, 0.125), Vector2(0.325 * sg, 0.115)], 0.014, Color("#120c1c"), 0.046)


# ------------------------------------------------- the mushroom, with a face

func _mushroom(v: SubViewport) -> void:
	var tilt := Basis(Vector3(0, 0, 1), deg_to_rad(-8.0)) * Basis(Vector3.RIGHT, deg_to_rad(8.0))
	var root := Node3D.new()
	v.add_child(root)
	root.basis = tilt
	var add := func(mesh: Mesh, c: Color, xf: Transform3D) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = Level.lambert(c)
		root.add_child(mi)
		mi.transform = xf
	# the stem (an egg, cut off by the cap) and the cap with its dots
	var stem := SphereMesh.new()
	stem.radius = 0.25
	stem.height = 0.62
	add.call(stem, Color("#fff0d8"), Transform3D(Basis(), Vector3(0, -0.14, 0)))
	var cap := SphereMesh.new()
	cap.radius = 0.46
	cap.height = 0.46
	cap.is_hemisphere = true
	add.call(cap, Color("#ff2f2a"), Transform3D(Basis(), Vector3(0, 0.02, 0)))
	var under := SphereMesh.new()
	under.radius = 0.455
	under.height = 0.11
	add.call(under, Color("#e8524a"), Transform3D(Basis(), Vector3(0, 0.022, 0)))
	for q in [[0.0, 0.62, 0.115], [-0.72, 0.52, 0.088], [0.74, 0.50, 0.092], [-0.36, 1.10, 0.075], [0.45, 1.12, 0.070], [-0.30, 0.20, 0.055], [0.36, 0.20, 0.052]]:
		var d := Vector3(sin(q[0]) * cos(q[1]) * 0.46, sin(q[1]) * 0.46, cos(q[0]) * cos(q[1]) * 0.46)
		var s := SphereMesh.new()
		s.radius = q[2]
		s.height = float(q[2]) * 2.0
		add.call(s, Color("#fffaf2"), Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())) * Basis.from_scale(Vector3(1, 0.20, 1)), d + Vector3(0, 0.02, 0)))
	# the face
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sg: float in [-1.0, 1.0]:
		FuzzModel._ellipsoid(st, Vector3(0.088 * sg, -0.145, 0.232), Vector3(0.034, 0.052, 0.022), 24, 14, DARK)
		FuzzModel._ellipsoid(st, Vector3(0.088 * sg + 0.010, -0.124, 0.254), Vector3(0.012, 0.015, 0.006), 14, 8, Color.WHITE)
		FuzzModel._ellipsoid(st, Vector3(0.155 * sg, -0.205, 0.185), Vector3(0.030, 0.019, 0.016), 18, 10, Color("#ffa0b0"))
	var last := Vector3.INF
	for i in range(11):
		var t := i / 5.0 - 1.0
		var p := Vector3(0.050 * t, -0.215 - 0.030 * (1.0 - t * t), 0.250)
		if last != Vector3.INF:
			FuzzModel._capsule(st, last, p, 0.0115, DARK)
		last = p
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := Level.lambert(Color.WHITE, true)
	m.vertex_color_is_srgb = true
	mi.material_override = m
	root.add_child(mi)


## GG, like the game's title.
class GG extends Control:
	var font: Font

	func _draw() -> void:
		draw_set_transform(Vector2(120, 340), -0.06)
		for q in [[90, Color.WHITE, Vector2.ZERO], [44, NAVY, Vector2(0, 8)]]:
			draw_string_outline(font, Vector2(0, 430) + (q[2] as Vector2), "GG", HORIZONTAL_ALIGNMENT_LEFT, -1, 520, q[0], q[1])
		var w := font.get_string_size("G", HORIZONTAL_ALIGNMENT_LEFT, -1, 520).x
		for i in range(2):
			var at := Vector2(w * i, 430)
			draw_string(font, at + Vector2(0, 14), "G", HORIZONTAL_ALIGNMENT_LEFT, -1, 520, [Color("#ff7a1a"), Color("#35b8f2")][i])
			draw_string(font, at, "G", HORIZONTAL_ALIGNMENT_LEFT, -1, 520, [Color("#ffb52e"), Color("#a5f0ff")][i])
		for i in range(2):
			_cap(Vector2(w * (i + 0.5), 92), w * 0.47, -0.10 if i == 0 else 0.10)

	func _cap(at: Vector2, r: float, turn: float) -> void:
		for z in [[34.0, Color.WHITE], [20.0, NAVY], [0.0, Color("#ff3b30")]]:
			var g: float = z[0]
			var p := PackedVector2Array()
			for i in range(33):
				var a := PI + i / 32.0 * PI
				p.append(at + Vector2(cos(a) * (r + g), sin(a) * (r * 0.92 + g)).rotated(turn))
			for i in range(1, 16):
				var a := i / 16.0 * PI
				p.append(at + Vector2(cos(a) * (r + g), sin(a) * (r * 0.26 + g)).rotated(turn))
			draw_colored_polygon(p, z[1])
		for q in [[-0.48, -0.30, 0.17], [0.10, -0.56, 0.21], [0.58, -0.20, 0.15], [-0.05, -0.08, 0.12]]:
			draw_circle(at + Vector2(q[0] * r, q[1] * r).rotated(turn), q[2] * r, Color("#fff8ee"))
