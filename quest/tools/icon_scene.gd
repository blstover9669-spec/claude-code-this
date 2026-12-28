extends Node3D
## (P2) The game's icon and the headset's splash screen, drawn by the game
## itself: a fuzz as it looks now, with the shroom hat, hanging off a big red
## mushroom at night. Not in any export (quest/tools stays out). Pictures:
##   --view=icon --resolution 1024x1024     --view=splash --resolution 1024x1024

const AT := Vector3(0, 900, 0)
const NIGHT := Color("#0c1238")

var main
var av: RemoteAvatar


func build(p_main, splash: bool) -> void:
	main = p_main
	top_level = true
	global_position = AT
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#03040c") if splash else NIGHT
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8ea2ff")
	env.ambient_light_energy = 0.75
	main.camera.environment = env
	main.level.visible = false
	for q in [[Vector3(-0.45, -0.55, -0.7), Color("#fff0dc"), 1.25], [Vector3(0.8, -0.1, 0.35), Color("#5f8dff"), 0.9], [Vector3(-0.2, 0.9, -0.4), Color("#7b4dff"), 0.35]]:
		var l := DirectionalLight3D.new()
		l.basis = Basis.looking_at((q[0] as Vector3).normalized())
		l.light_color = q[1]
		l.light_energy = q[2]
		add_child(l)
	if not splash:
		_sky()
	_mushroom(splash)
	_fuzz()
	var cam: Camera3D = main.camera
	cam.fov = 36.0
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0.02, -1), Vector3.UP), AT + (Vector3(0.06, -0.31, 4.05) if splash else Vector3(0, -0.02, 2.88)))
	if splash:
		_title()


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
	mi.transform = xf
	add_child(mi)
	return mi


func _sky() -> void:
	# darker at the top, a warm glow low down, stars and a moon
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := [[-3.0, Color("#6a48bd")], [-1.5, Color("#5a3fa8")], [-0.7, Color("#2b2f86")], [0.5, Color("#121a55")], [3.0, Color("#070b2a")]]
	for i in range(rows.size() - 1):
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for v in [[-3, a], [-3, b], [3, b], [-3, a], [3, b], [3, a]]:
			st.set_color((v[1][1] as Color))
			st.add_vertex(Vector3(v[0], v[1][0], -2.6))
	var m := Level.unshaded(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	_add(st.commit(), m, Transform3D.IDENTITY)
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 12
	for i in range(46):
		var s := SphereMesh.new()
		s.radius = rnd.randf_range(0.006, 0.017)
		s.height = s.radius * 2.0
		_add(s, Level.unshaded(Color("#fff7d8").lerp(Color("#9fc4ff"), rnd.randf())), Transform3D(Basis(), Vector3(rnd.randf_range(-1.7, 1.7), rnd.randf_range(-0.7, 1.7), -2.5)))
	var moon := SphereMesh.new()
	moon.radius = 0.24
	moon.height = 0.48
	_add(moon, Level.unshaded(Color("#fff3c4")), Transform3D(Basis(), Vector3(-1.12, 1.10, -2.4)))


## The big red mushroom it hangs off: its cap over the top right.
func _mushroom(splash: bool) -> void:
	var red := _mat(Color("#ff3b30"), 0.10)
	var c := Vector3(0.40, 0.36, -0.34)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var R := 0.84
	var ring := func(k: float, n: int) -> Array:
		var out := []
		var a := k * PI * 0.5
		for i in range(n):
			var t := (i + 0.5 * fmod(k * 6.0, 2.0)) / n * TAU
			out.append(Vector3(cos(t) * cos(a) * R, sin(a) * R * 0.62, sin(t) * cos(a) * R * 0.92))
		return out
	var n := 18
	for r in range(6):
		var a: Array = ring.call(r / 6.0, n)
		var b: Array = ring.call((r + 1) / 6.0, n)
		for i in range(n):
			var j := (i + 1) % n
			for tri in [[a[i], b[i], a[j]], [a[j], b[i], b[j]]]:
				var nn := ((tri[2] as Vector3) - (tri[0] as Vector3)).cross((tri[1] as Vector3) - (tri[0] as Vector3)).normalized()
				if nn.dot(tri[0]) < 0.0:
					nn = -nn
					tri = [tri[0], tri[2], tri[1]]
				for v in tri:
					st.set_normal(nn)
					st.add_vertex(v)
	red.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tilt := Basis(Vector3(0, 0, 1), -0.16)
	_add(st.commit(), red, Transform3D(tilt, c))
	var under := CylinderMesh.new()
	under.top_radius = R * 0.97
	under.bottom_radius = R * 0.62
	under.height = 0.13
	under.radial_segments = 18
	_add(under, _mat(Color("#ffe3c2"), 0.12), Transform3D(tilt * Basis.from_scale(Vector3(1, 1, 0.92)), c + tilt * Vector3(0, -0.06, 0)))
	var stem := CylinderMesh.new()
	stem.top_radius = 0.21
	stem.bottom_radius = 0.30
	stem.height = 2.6
	stem.radial_segments = 12
	_add(stem, _mat(Color("#ffeed6"), 0.05), Transform3D(Basis(Vector3(0, 0, 1), -0.05), c + Vector3(0.10, -1.36, -0.10)))
	for q in [[0.80, 1.72, 0.15], [0.46, 1.08, 0.115], [0.50, 2.36, 0.10], [1.22, 0.6, 0.12], [0.20, 1.60, 0.07], [0.22, 0.62, 0.08], [0.98, 2.75, 0.10], [0.18, 2.05, 0.06]]:
		var a := float(q[0])
		var t := float(q[1])
		var d := Vector3(cos(t) * cos(a) * R, sin(a) * R * 0.62, sin(t) * cos(a) * R * 0.92)
		var s := SphereMesh.new()
		s.radius = q[2]
		s.height = float(q[2]) * 2.0
		s.radial_segments = 14
		s.rings = 7
		var up := Vector3(d.x / R, d.y / (R * 0.38), d.z / (R * 0.85)).normalized()
		_add(s, _mat(Color("#fff8ee"), 0.22), Transform3D(tilt * Basis(Quaternion(Vector3.UP, up)) * Basis.from_scale(Vector3(1, 0.30, 1)), c + tilt * d))
	# little glowing ones at the bottom
	if splash:
		return
	for q in [[Vector3(0.86, -0.92, -0.1), 0.15, Color("#5dffb0")], [Vector3(0.66, -0.95, 0.12), 0.10, Color("#7be8ff")], [Vector3(-0.92, -0.98, -0.5), 0.13, Color("#ff9de2")]]:
		var k := float(q[1])
		var cs := SphereMesh.new()
		cs.radius = k
		cs.height = k
		cs.is_hemisphere = true
		cs.radial_segments = 12
		cs.rings = 5
		_add(cs, _mat(q[2], 0.9), Transform3D(Basis(), (q[0] as Vector3) + Vector3(0, k * 1.1, 0)))
		var sm := CylinderMesh.new()
		sm.top_radius = k * 0.22
		sm.bottom_radius = k * 0.3
		sm.height = k * 1.6
		_add(sm, _mat(Color("#f3ffe9"), 0.35), Transform3D(Basis(), (q[0] as Vector3) + Vector3(0, k * 0.35, 0)))


## The fuzz, hanging on the cap's edge by one hand, waving with the other.
func _fuzz() -> void:
	av = RemoteAvatar.new()
	add_child(av)
	av.setup(main.level.meshes, main.fonts, main.level.phys, main.fx)
	av.set_profile("", 0, "cap", "", false)
	var head := AT + Vector3(-0.20, -0.30, 0.36)
	var hb := Basis.from_euler(Vector3(0.02, PI + 0.10, 0.10))
	var pose := {"h": head, "hq": hb.get_rotation_quaternion(), "l": AT + Vector3(0.17, 0.32, 0.44), "lq": Basis.from_euler(Vector3(1.1, PI, 0.2)).get_rotation_quaternion(),
		"r": AT + Vector3(-0.62, 0.06, 0.52), "rq": Basis.from_euler(Vector3(1.35, PI, 0.45)).get_rotation_quaternion()}
	for i in range(40):
		av.push_pose(i * 0.05, pose)
		av.update(0.05, i * 0.05)
	for l in [av.name_tag, av.id_tag, av.role_tag]:
		(l as Label3D).visible = false


func _title() -> void:
	for q in [["SHROOM", Color("#ffb347"), -0.94], ["SCRAMBLE", Color("#7bdff2"), -1.27]]:
		var l := Label3D.new()
		l.text = q[0]
		l.font = main.fonts["bold"]
		l.font_size = 160
		l.pixel_size = 0.0024
		l.modulate = q[1]
		l.outline_size = 34
		l.outline_modulate = Color("#10163f")
		l.position = Vector3(0, q[2], 0.3)
		add_child(l)
