extends SceneTree
## REAL SCRAMBLE: a little stage to look at one thing quickly (no map).
## godot --rendering-method forward_plus --path quest --script ../tools/real/stage.gd -- <what> <picture> [x,y,z x,y,z seconds]
##   what: fuzz (three players), paws, rope

var sky: RealSky
var fuzz: RealFuzz


func _initialize() -> void:
	_go.call_deferred()


func _v(s: String) -> Vector3:
	var f := s.split(",")
	return Vector3(float(f[0]), float(f[1]), float(f[2]))


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	RealLib.add_globals()
	RenderingServer.global_shader_parameter_set("real_snow", 1.0 if "--snow" in a else 0.0)
	sky = RealSky.new()
	root.add_child(sky)
	sky.build("--snow" in a)
	sky.clock = float(a[4]) if a.size() > 4 else 150.0
	sky.env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	sky.sun.directional_shadow_max_distance = 14.0
	sky.apply()
	var we := WorldEnvironment.new()
	we.environment = sky.env
	root.add_child(we)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.30, 0.34, 0.20)
	gm.roughness = 0.95
	floor_.material_override = gm
	root.add_child(floor_)
	var cam := Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	cam.current = true
	var from := _v(a[2]) if a.size() > 2 else Vector3(0, 1.0, 2.2)
	var at := _v(a[3]) if a.size() > 3 else Vector3(0, 0.85, 0)
	cam.look_at_from_position(from, at, Vector3.UP)
	root.msaa_3d = Viewport.MSAA_4X
	fuzz = RealFuzz.new()
	root.add_child(fuzz)
	fuzz.load_parts()
	if a[0] == "lava" or a[0] == "ice":
		floor_.queue_free()
		var lv := MeshInstance3D.new()
		var lp := PlaneMesh.new()
		lp.size = Vector2(600, 600)
		lv.mesh = lp
		lv.material_override = RealLib.mat(RealLib.LAVA, {}, {"ice": 1.0 if a[0] == "ice" else 0.0})
		root.add_child(lv)
	if a[0] == "shroom":
		var sc: Node = (load(RealEat.SCENE) as PackedScene).instantiate()
		var mesh: Mesh = (sc.get_child(0) as MeshInstance3D).mesh
		for k in range(4):
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = RealLib.mat(RealEat.SHROOM, {}, {"kind": float(k % 2), "glow": 0.012 + sky.night * 0.16})
			mi.transform = [Transform3D(Basis(Vector3.UP, 0.4), Vector3(-0.10, 0, 0)), Transform3D(Basis(Vector3(0, 0, 1), 0.12), Vector3(0.09, 0, -0.03)),
				Transform3D(Basis(Vector3(1, 0, 0), -1.9), Vector3(-0.09, 0.075, 0.18)), Transform3D(Basis(Vector3(1, 0, 0), -2.2), Vector3(0.10, 0.075, 0.16))][k]
			root.add_child(mi)
	var base: Font = load("res://data/fonts/Fredoka.ttf")
	var fonts := {"bold": base, "semibold": base, "regular": base}
	var ms := FuzzModel.meshes()
	ms["player_mitt"] = ms["player_mitt_r"]
	var list := []
	var cols := [0, 3, 2]
	for k in range(3 if a[0] == "fuzz" else (1 if a[0] == "paws" else 0)):
		var av := RemoteAvatar.new()
		root.add_child(av)
		av.setup(ms, fonts, null, null)
		av.set_profile(["SKY", "ROSE", "MINT"][k], cols[k], "", "", false)
		var h := Vector3((k - 1) * 0.95 if a[0] == "fuzz" else 0.0, 0.92, 0.0)
		var q := Quaternion(Vector3.UP, PI + [0.25, 0.0, -0.3][k])
		var b := Basis(q)
		var l: Vector3 = h + b * [Vector3(-0.42, 0.22, -0.12), Vector3(-0.30, -0.30, -0.42), Vector3(-0.38, -0.60, -0.15)][k]
		var r: Vector3 = h + b * [Vector3(0.45, 0.30, -0.1), Vector3(0.26, -0.12, -0.55), Vector3(0.35, 0.33, -0.3)][k]
		if a[0] == "paws":
			l = h + b * Vector3(-0.16, 0.02, -0.55)
			r = h + b * Vector3(0.16, 0.02, -0.55)
		for t in range(6):
			av.push_pose(100.0 + t * 0.066, {"h": h, "hq": q, "l": l, "lq": q * Quaternion(Vector3.FORWARD, 0.9) if a[0] == "paws" else q, "r": r, "rq": q, "rope": [-1, 0, 0.0]})
		av.blink_at = 1e9
		if k == 1:
			av.set_talk(1.0, 100.5)
		av.update(0.016, 100.6)
		av.name_tag.visible = false
		av.id_tag.visible = false
		fuzz.dress_avatar(av)
		list.append(av)
	for i in range(4):
		fuzz.update(0.05, from, sky.night)
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[1])
	print("STAGE ", a[1], " %.1f s" % (Time.get_ticks_msec() / 1000.0))
	# (straight out: tidying up takes ages without a graphics card)
	OS.kill(OS.get_process_id())
