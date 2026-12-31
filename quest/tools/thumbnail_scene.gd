extends Node3D
## The thumbnail (the picture for videos and pages, 16:9), staged by the game
## itself: Lava Rise on the map. One hangs from a giant mushroom and reaches for
## you, IT comes out of the lava behind, one swings on a rope, one falls in. Not
## in any export (quest/tools stays out). The picture:
##   RES=2560x1440 tools/test/shot.sh thumbnail /abs/out.png --frames=12
## (then smaller, 1920 x 1080: smooth edges)
## And a square one for a server's picture (Discord cuts it into a circle: all
## that matters is inside it):
##   RES=2048x2048 tools/test/shot.sh thumbnail /abs/out.png --square --frames=12

const FROM := Vector3(-9.0, 6.0, 9.5)
const TO := Vector3(0.0, 7.9, -6.0)
const LAVA := 4.95
## (the square one looks down a little: more lava, and his hat's dots)
const FROM_SQUARE := Vector3(-9.0, 7.6, 9.5)
const TO_SQUARE := Vector3(0.0, 5.7, -6.0)
const NAVY := Color("#10163f")

var main
## the picture's own directions: right, up, and toward you
var look := Transform3D.IDENTITY
var clock := 100.0
var players: Array = []
var square := false


func build(p_main) -> void:
	main = p_main
	process_priority = 1000 # (after the game: it keeps the lava down)
	var cam: Camera3D = main.camera
	square = "--square" in main.args
	cam.fov = 40.0 if square else 52.0
	cam.cull_mask |= 2
	main._look(FROM_SQUARE if square else FROM, TO_SQUARE if square else TO)
	look = cam.global_transform
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var env: Environment = main.level.env
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.16
	env.adjustment_contrast = 1.06
	_lights()
	if square:
		_glow()
		_player(0, "cap", Vector3(0.0, 0.105, -1.52), Vector3(0.0, 0.0, 0.06), Vector3(0.345, 0.205, -1.36), Vector3(2.2, 0.0, -0.45), Vector3(-0.345, 0.185, -1.34), Vector3(2.2, 0.0, 0.45), 1.0)
		_sparks()
		_title()
		return
	_mushroom()
	# the one it's about, very near: one hand on the mushroom, one for you
	_player(0, "cap", Vector3(0.68, -0.20, -1.78), Vector3(0.03, -0.20, 0.13), Vector3(0.99, 0.47, -1.80), Vector3(1.1, 0.0, 0.25), Vector3(0.10, -0.24, -1.02), Vector3(2.3, 0.2, 0.3), 0.9)
	# IT, out of the lava
	_player(1, "horns", Vector3(-0.72, -1.27, -3.55), Vector3(-0.24, -0.36, -0.10), Vector3(-0.08, -0.70, -3.20), Vector3(1.0, 0.0, -0.3), Vector3(-1.38, -0.70, -3.40), Vector3(1.0, 0.0, 0.35), 1.0, "it")
	# on a rope
	var rope := Vector3(-0.10, 0.20, -6.2)
	_rope(rope + Vector3(0.75, 5.0, -0.6), rope + Vector3(-0.30, -1.3, 0.1))
	_player(2, "leaf", rope + Vector3(-0.30, -0.62, 0.05), Vector3(0.05, 0.45, 0.35), rope + Vector3(0.02, 0.10, 0.06), Vector3(1.3, 0.0, 0.2), rope + Vector3(-0.08, -0.22, 0.10), Vector3(1.3, 0.0, 0.2), 0.7)
	# falling in
	_player(3, "bow", Vector3(-3.05, -0.66, -5.2), Vector3(0.10, 0.35, 0.42), Vector3(-2.45, -0.04, -5.0), Vector3(1.4, 0.0, -0.4), Vector3(-3.75, -0.22, -5.1), Vector3(1.4, 0.0, 0.8), 1.0)
	_sparks()
	_title()


## A spot in the picture (right, up, toward you) -> in the world.
func _w(p: Vector3) -> Vector3:
	return look * p


func _q(turn: Vector3) -> Quaternion:
	return (look.basis * Basis.from_euler(turn)).get_rotation_quaternion()


func _player(color: int, hat: String, at: Vector3, turn: Vector3, l: Vector3, lt: Vector3, r: Vector3, rt: Vector3, mouth: float, kind := "") -> void:
	var av := RemoteAvatar.new()
	add_child(av)
	av.setup(main.level.meshes, main.fonts, main.level.phys, main.fx)
	av.set_profile("", color, hat, "", false)
	if kind != "":
		av.set_status_look(kind)
	var hq := _q(Vector3(turn.x, PI + turn.y, turn.z))
	var pose := {"h": _w(at) + Basis(hq) * RemoteAvatar.EYE_SPOT, "hq": hq, "l": _w(l), "lq": _q(Vector3(lt.x, PI + lt.y, lt.z)), "r": _w(r), "rq": _q(Vector3(rt.x, PI + rt.y, rt.z))}
	players.append([av, pose, mouth])
	for i in range(30):
		av.push_pose(i * 0.05, pose)
		av.update(0.05, i * 0.05)
	for t: Label3D in [av.name_tag, av.id_tag, av.role_tag]:
		t.visible = false


func _process(_dt: float) -> void:
	clock += 0.05
	main.level.set_lava(LAVA, true)
	# (the shrmonks have the day off: their hats, arms and names, too)
	for b: Node3D in main.bots:
		b.global_position = Vector3(0, -500, 0)
		b.visible = false
		for v: Dictionary in b.get_property_list():
			# (parts that hang somewhere else in the game: arms, hands)
			if int(v["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var x = b.get(v["name"])
				for y in (x if typeof(x) == TYPE_ARRAY else [x]):
					if typeof(y) == TYPE_OBJECT and is_instance_valid(y) and (y is MeshInstance3D or y is Label3D):
						y.visible = false
		for c: Node in b.find_children("*", "Node3D", true, false):
			if (c as Node3D).top_level:
				(c as Node3D).visible = false
	for q in players:
		var av: RemoteAvatar = q[0]
		av.blink_at = 1e9
		av.set_talk(q[2], clock)
		av.visible = true
		av._show_pose(q[1], clock)
		for t: Label3D in [av.name_tag, av.id_tag, av.role_tag]:
			t.visible = false


## The lava lights everybody from below, and the sun from the side.
func _lights() -> void:
	for q in [[Vector3(0.1, -1.25, -1.5), Color("#ff5a10"), 2.2, 2.6], [Vector3(-1.6, -2.0, -3.2), Color("#ff6a18"), 2.0, 4.5]]:
		var o := OmniLight3D.new()
		o.light_color = q[1]
		o.light_energy = q[2]
		o.omni_range = q[3]
		o.light_cull_mask = 1 # (not on the giant mushroom)
		add_child(o)
		o.global_position = _w(q[0])


func _mat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.metallic_specular = 0.0
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _add(mesh: Mesh, m: Material, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	add_child(mi)
	mi.global_transform = look * xf
	return mi


## The giant mushroom in the corner (like the one on the icon).
func _mushroom() -> void:
	var R := 1.0
	var c := Vector3(1.66, 0.66, -2.35)
	var tilt := Basis(Vector3(0, 0, 1), -0.12)
	var spot := func(a: float, t: float) -> Vector3:
		return Vector3(cos(t) * cos(a) * R, sin(a) * R * 0.62, sin(t) * cos(a) * R * 0.92)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 22
	for r in range(7):
		for i in range(n):
			var a0 := r / 7.0 * PI * 0.5
			var a1 := (r + 1) / 7.0 * PI * 0.5
			var t0 := i / float(n) * TAU
			var t1 := (i + 1) / float(n) * TAU
			for tri in [[spot.call(a0, t0), spot.call(a1, t0), spot.call(a0, t1)], [spot.call(a0, t1), spot.call(a1, t0), spot.call(a1, t1)]]:
				var nn := ((tri[2] as Vector3) - (tri[0] as Vector3)).cross((tri[1] as Vector3) - (tri[0] as Vector3)).normalized()
				if nn.dot(tri[0]) < 0.0:
					nn = -nn
					tri = [tri[0], tri[2], tri[1]]
				for v in tri:
					st.set_normal(nn)
					st.add_vertex(v)
	var red := _mat(Color("#ff2f26"), 0.10)
	red.cull_mode = BaseMaterial3D.CULL_DISABLED
	var from := get_child_count()
	_add(st.commit(), red, Transform3D(tilt, c))
	# (the gills under it)
	for i in range(44):
		var g := BoxMesh.new()
		g.size = Vector3(0.40, 0.012, 0.016)
		var t := i / 44.0 * TAU
		var out := Vector3(cos(t), 0, sin(t) * 0.92)
		_add(g, _mat(Color("#d99e72"), 0.03), Transform3D(tilt * Basis(Vector3.UP, -t) * Basis(Vector3(0, 0, 1), 0.41), c + tilt * (out * R * 0.79 + Vector3(0, -0.079, 0))))
	var under := CylinderMesh.new()
	under.top_radius = R * 0.97
	under.bottom_radius = R * 0.60
	under.height = 0.16
	under.radial_segments = 22
	_add(under, _mat(Color("#ffe2c0"), 0.06), Transform3D(tilt * Basis.from_scale(Vector3(1, 1, 0.92)), c + tilt * Vector3(0, -0.07, 0)))
	var stem := CylinderMesh.new()
	stem.top_radius = 0.23
	stem.bottom_radius = 0.33
	stem.height = 4.0
	stem.radial_segments = 14
	_add(stem, _mat(Color("#fff0dc"), 0.04), Transform3D(Basis(Vector3(0, 0, 1), -0.04), c + Vector3(0.14, -2.05, -0.12)))
	for q in [[0.78, 1.75, 0.17], [0.40, 2.35, 0.13], [0.36, 1.45, 0.14], [1.20, 2.9, 0.13], [0.14, 1.95, 0.08], [0.62, 3.05, 0.13], [0.16, 2.75, 0.08], [0.98, 1.0, 0.13]]:
		var d: Vector3 = spot.call(float(q[0]), float(q[1]))
		var s := SphereMesh.new()
		s.radius = q[2]
		s.height = float(q[2]) * 2.0
		var up := Vector3(d.x, d.y / (0.62 * 0.62), d.z / (0.92 * 0.92)).normalized()
		_add(s, _mat(Color("#fff8ee"), 0.15), Transform3D(tilt * Basis(Quaternion(Vector3.UP, up)) * Basis.from_scale(Vector3(1, 0.28, 1)), c + tilt * d))
	for i in range(from, get_child_count()):
		(get_child(i) as MeshInstance3D).layers = 2


## A light behind him, so he stands out even when the picture's tiny.
func _glow() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 0.72, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.96, 0.66, 0.95), Color(1.0, 0.86, 0.36, 0.72), Color(1.0, 0.66, 0.16, 0.20), Color(1.0, 0.45, 0.05, 0.0)])
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.width = 512
	tx.height = 512
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tx
	m.disable_fog = true
	var qm := QuadMesh.new()
	qm.size = Vector2(2.75, 2.75)
	_add(qm, m, Transform3D(Basis(), Vector3(0, 0.16, -3.2)))


func _rope(a: Vector3, b: Vector3) -> void:
	var m := CylinderMesh.new()
	m.top_radius = 0.035
	m.bottom_radius = 0.035
	m.height = a.distance_to(b)
	_add(m, _mat(Color("#a9743a"), 0.05), Transform3D(Basis(Quaternion(Vector3.UP, (a - b).normalized())), (a + b) * 0.5))


## Would that spot cover a face in the picture? (IT's, the blue one's, the pink one's, the green one's)
func _on_a_face(at: Vector3) -> bool:
	var p := Vector2(at.x, at.y) / -at.z
	return p.distance_to(Vector2(-0.145, -0.300)) < 0.115 or p.distance_to(Vector2(0.352, -0.090)) < 0.19 or p.distance_to(Vector2(-0.56, -0.13)) < 0.09 or p.distance_to(Vector2(-0.095, -0.055)) < 0.075


## Sparks from the lava, near and far, and drops where the two are.
func _sparks() -> void:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 7
	for i in range(90):
		var z := -rnd.randf_range(1.3, 7.0)
		var s := SphereMesh.new()
		s.radius = rnd.randf_range(0.006, 0.020) * (0.6 + -z * 0.22)
		s.height = s.radius * 2.0
		s.radial_segments = 8
		s.rings = 4
		var up := rnd.randf()
		var at := Vector3(rnd.randf_range(-0.95, 0.75) * -z * 0.9, lerpf(-0.52, 0.18, up * up) * -z, z)
		var c := Color("#fff2a0").lerp(Color("#ff6a1a"), rnd.randf())
		if not _on_a_face(at):
			_add(s, Level.unshaded(c), Transform3D(Basis(), at))
	# (the lava glows where IT comes out)
	for q in [[0.50, 0.12, Color("#ffe873")], [0.72, 0.07, Color("#ffc23a")]]:
		var ring := TorusMesh.new()
		ring.inner_radius = float(q[0]) - float(q[1])
		ring.outer_radius = q[0]
		ring.rings = 40
		var mi := _add(ring, Level.unshaded(q[2]), Transform3D.IDENTITY)
		var w := _w(Vector3(-0.47, -1.40, -3.55))
		mi.global_transform = Transform3D(Basis.from_scale(Vector3(1, 0.25, 1)), Vector3(w.x, LAVA + 0.10, w.z))
	for q in [[Vector3(-0.47, -1.36, -3.50), 36, 0.56], [Vector3(-3.05, -1.52, -5.2), 14, 0.45]]:
		for i in range(int(q[1])):
			var t := i / float(q[1]) * TAU
			var h := rnd.randf_range(0.0, 0.62) * (0.3 if sin(t) > -0.2 else 1.0) # (none in front of a face)
			var out := Vector3(cos(t), 0, sin(t) * 0.5) * float(q[2]) * rnd.randf_range(0.8, 1.35)
			var s := SphereMesh.new()
			s.radius = rnd.randf_range(0.018, 0.055)
			s.height = s.radius * 3.0
			s.radial_segments = 10
			s.rings = 6
			var at: Vector3 = (q[0] as Vector3) + out + Vector3(0, h, 0)
			var c := Color("#ffd23f").lerp(Color("#ff5a1f"), rnd.randf_range(0.2, 1.0))
			if not _on_a_face(at):
				_add(s, Level.unshaded(c), Transform3D(Basis(Vector3(0, 0, 1), -cos(t) * 0.6), at))


# ------------------------------------------------------------------- the title

func _title() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	# (a bit darker at the edges)
	var v := ColorRect.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.46)) * vec2(1.0, 0.9);
	COLOR = vec4(0.10, 0.02, 0.10, smoothstep(0.38, 0.78, length(p)) * 0.55);
}"""
	var vm := ShaderMaterial.new()
	vm.shader = sh
	v.material = vm
	layer.add_child(v)
	var t := Title.new()
	t.square = square
	t.font = main.fonts["bold"]
	layer.add_child(t)


## SHROOM SCRAMBLE in the game's colors, on a slant, with a mushroom's cap on
## both Os. Drawn for 1920 x 1080, whatever the picture's size is.
class Title extends Control:
	var font: Font
	var square := false

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var k := get_viewport_rect().size.x / 1920.0
		draw_set_transform(Vector2(66, 84) * k, -0.055, Vector2.ONE * k)
		if square:
			# (in the middle of the lower part, inside the circle)
			k = get_viewport_rect().size.x / 1024.0
			draw_set_transform(Vector2(198, 612) * k, -0.035, Vector2.ONE * k * 0.575)
		var lines := [["SHROOM", Color("#ffb52e"), Color("#ff7a1a"), Vector2(0, 236), 262], ["SCRAMBLE", Color("#a5f0ff"), Color("#35b8f2"), Vector2(6, 446), 218]]
		# (behind it all: a white edge and a shadow; then dark blue; then the letters)
		for q in lines:
			draw_string_outline(font, q[3] + Vector2(10, 16), q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, q[4], 74, Color(0.03, 0.02, 0.10, 0.45))
		for q in lines:
			draw_string_outline(font, q[3], q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, q[4], 76, Color.WHITE)
		for q in lines:
			draw_string_outline(font, q[3] + Vector2(0, 7), q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, q[4], 50, Color("#10163f"))
		for q in lines:
			draw_string(font, q[3] + Vector2(0, 7), q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, q[4], q[2])
			draw_string(font, q[3], q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, q[4], q[1])
		var fs: int = lines[0][4]
		for i in [3, 4]:
			var x := font.get_string_size("SHROOM".left(i), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var w := font.get_string_size("O", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			_cap(Vector2(x + w * 0.5, 84), w * 0.47, -0.10 if i == 3 else 0.10)

	func _cap(at: Vector2, r: float, turn: float) -> void:
		var shape := func(g: float) -> PackedVector2Array:
			var p := PackedVector2Array()
			for i in range(33):
				var a := PI + i / 32.0 * PI
				p.append(at + (Vector2(cos(a) * (r + g), sin(a) * (r * 0.92 + g))).rotated(turn))
			for i in range(1, 16):
				var a := i / 16.0 * PI
				p.append(at + (Vector2(cos(a) * (r + g), sin(a) * (r * 0.26 + g))).rotated(turn))
			return p
		draw_colored_polygon(shape.call(17.0), Color.WHITE)
		draw_colored_polygon(shape.call(9.0), Color("#10163f"))
		draw_colored_polygon(shape.call(0.0), Color("#ff3b30"))
		for q in [[-0.48, -0.30, 0.17], [0.10, -0.56, 0.21], [0.58, -0.20, 0.15], [-0.05, -0.08, 0.12]]:
			draw_circle(at + Vector2(q[0] * r, q[1] * r).rotated(turn), q[2] * r, Color("#fff8ee"))
