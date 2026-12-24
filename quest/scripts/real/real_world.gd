class_name RealWorld
extends Node3D
## REAL SCRAMBLE (the SteamVR copy's last setting): the realistic map in place
## of the normal one. Same places, same collisions, so it climbs the same and
## you can play with people who don't have it.

const MAP := "res://data/real/map.scn"
## (build 89) the new map's (tools/real/make_map.py --new)
const MAP_NEW := "res://data/real/map2.scn"

var main
var level: Level
var mats := {}
## every mesh of the map: name -> MeshInstance3D; and the ones that belong to
## an object (a tree, a boulder...): its number -> them
var meshes := {}
var objects := {}
var sky: RealSky
var snowy := false
var clock := 0.0
## how far the loading has got (0 to 1) and what it's on
var progress := 0.0
var doing := ""
var ready_now := false
var shown := false
var moved := {}
var hole_was := Vector4(0, 0, 0, -1)
var small := {}
var map_root: Node3D
var lava_mat: ShaderMaterial
var lava_plain: Material
var lava_light: DirectionalLight3D
var grass: RealGrass
var water: RealWater
var clouds: RealClouds
var ropes: RealRopes
var fuzz: RealFuzz
var sound: RealSound
var eat: RealEat
var wind_now := RealWind.new()
var wind := Vector3(0.6, 0.0, 0.35)


func setup(p_main) -> void:
	main = p_main
	level = main.level
	snowy = level.xmas


## Builds it all, a step at a time (the loading screen shows how far it is).
func build() -> void:
	var step := func(p: float, what: String) -> void:
		progress = p
		doing = what
		print("REAL %3d%% %s (%.1f s)" % [int(p * 100.0), what, Time.get_ticks_msec() / 1000.0])
	step.call(0.02, "the light")
	await get_tree().process_frame
	RealLib.add_globals()
	RenderingServer.global_shader_parameter_set("real_snow", 1.0 if snowy else 0.0)
	sky = RealSky.new()
	add_child(sky)
	sky.build(snowy)
	step.call(0.10, "bark, moss and stone")
	await get_tree().process_frame
	mats = RealLib.map_mats()
	step.call(0.35, "the trees")
	await _load_map(0.35, 0.35)
	step.call(0.75, "every blade of grass")
	await _grow_grass()
	step.call(0.92, "the pond and its fish")
	await get_tree().process_frame
	_fill_pond()
	step.call(0.96, "the clouds")
	await get_tree().process_frame
	clouds = RealClouds.new()
	add_child(clouds)
	clouds.build(level)
	_light_lamps()
	_mine_look()
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	# lava lights everything from underneath
	lava_plain = level.lava.material_override
	lava_mat = RealLib.mat(RealLib.LAVA, {}, {"ice": 1.0 if snowy else 0.0})
	lava_light = DirectionalLight3D.new()
	lava_light.rotation = Vector3(PI * 0.5, 0, 0)
	lava_light.light_color = Color(1.0, 0.30, 0.06)
	lava_light.light_specular = 0.2
	lava_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	lava_light.visible = false
	add_child(lava_light)
	step.call(0.98, "the ropes")
	await get_tree().process_frame
	ropes = RealRopes.new()
	add_child(ropes)
	ropes.build(main.ropes, wind_now, mats["rope"])
	step.call(0.99, "fur and eyes")
	await get_tree().process_frame
	fuzz = RealFuzz.new()
	add_child(fuzz)
	fuzz.build(main)
	step.call(0.995, "listening to the birds")
	await get_tree().process_frame
	sound = RealSound.new()
	add_child(sound)
	sound.build(self)
	eat = RealEat.new()
	add_child(eat)
	eat.build(self)
	step.call(1.0, "ready")
	ready_now = true
	_test_args()


## The map itself, out of its file.
func _load_map(from: float, share: float) -> void:
	var file := MAP_NEW if level.map == "new" else MAP
	ResourceLoader.load_threaded_request(file)
	var pr := []
	while true:
		var st := ResourceLoader.load_threaded_get_status(file, pr)
		if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			break
		if share > 0.0:
			progress = from + share * float(pr[0])
		await get_tree().process_frame
	var scn: PackedScene = ResourceLoader.load_threaded_get(file)
	var map := scn.instantiate()
	map.visible = shown or not ready_now
	add_child(map)
	map_root = map
	for mi: MeshInstance3D in map.get_children():
		var n := String(mi.name)
		var bits := n.split("_")
		if n.begins_with("p") or n.begins_with("q"):
			# (one of each small plant: the grass puts them everywhere; a fish)
			small[bits[0]] = mi.mesh
			mi.queue_free()
			continue
		mi.material_override = mats[bits[1]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var leafy := bits[1].begins_with("leaf")
		if leafy or bits[1] == "plant" or bits[1] == "gill":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if leafy or bits[1] == "plant":
			mi.extra_cull_margin = 0.6
		meshes[n] = mi
		if n.begins_with("o"):
			var i := int(bits[0].substr(1))
			if not objects.has(i):
				objects[i] = []
			objects[i].append(mi)


func _grow_grass() -> void:
	grass = RealGrass.new()
	grass.file = "grass2.bin" if level.map == "new" else "grass.bin"
	add_child(grass)
	if not "--nograss" in OS.get_cmdline_user_args():
		await grass.build(small, snowy)
	print("REAL grass: ", grass.count)


func _fill_pond() -> void:
	RealWater.AT = RealWater.NEW_AT if level.map == "new" else RealWater.OLD_AT
	water = RealWater.new()
	add_child(water)
	water.build(small["q1"], level.phys, snowy)


## (build 89) The new map's lamps and its campfire really shine.
var lamps: Array = []


func _light_lamps() -> void:
	for l in lamps:
		(l[0] as Node).queue_free()
	lamps = []
	if level.map != "new":
		return
	for q in level.data["places"].get("lamps", []):
		lamps.append([_lamp(Vector3(q[0], q[1], q[2]), Color(1.0, 0.72, 0.40) if float(q[3]) < 0.5 else Color(0.45, 0.85, 1.0), float(q[5])), 2.4 * float(q[4]), 0.0])
	for f in level.data.get("fires", []):
		lamps.append([_lamp(Vector3(f[0], float(f[1]) + 0.55, f[2]), Color(1.0, 0.45, 0.14), 8.0), 2.2, 1.0])


func _lamp(at: Vector3, color: Color, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = reach
	l.omni_attenuation = 1.3
	l.light_specular = 0.4
	l.shadow_enabled = false
	add_child(l)
	l.global_position = at
	return l


## (build 89) The ending brings the new map (NextMap): this one's real one in
## place of the old one's, loaded while you see something else. Until it's
## all there everything's the normal way.
var changing := false


func change_map() -> void:
	changing = true
	if shown:
		show_real(false)
	for n in [map_root, grass, water, clouds, ropes]:
		if n:
			(n as Node).queue_free()
	map_root = null
	meshes.clear()
	objects.clear()
	moved.clear()
	small.clear()
	level.phys.bowl = PackedFloat64Array()
	main.ropes.real = null
	await _load_map(0.0, 0.0)
	await _grow_grass()
	_fill_pond()
	await get_tree().process_frame
	clouds = RealClouds.new()
	add_child(clouds)
	clouds.build(level)
	_light_lamps()
	ropes = RealRopes.new()
	add_child(ropes)
	ropes.build(main.ropes, wind_now, mats["rope"])
	sound.new_trees()
	for n in [grass, water, clouds, ropes, map_root]:
		(n as Node3D).visible = false
	ropes.set_on(false)
	water.set_deep(false)
	changing = false
	print("REAL: the new map")


## (test pictures) --noshadow, --nossao, --time= (seconds since sunrise)
func _test_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--noshadow":
			sky.sun.shadow_enabled = false
		elif a == "--nossao":
			sky.env.ssao_enabled = false
		elif a == "--smallshadow":
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			sky.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		elif a.begins_with("--eyeshot="):
			# (what the headset gets: both eyes, side by side, after a while)
			get_tree().create_timer(6.0).timeout.connect(func() -> void:
				await RenderingServer.frame_post_draw
				var rd := RenderingServer.get_rendering_device()
				var t := RenderingServer.texture_get_rd_texture(get_viewport().get_texture().get_rid())
				var im: Image = get_viewport().get_texture().get_image()
				print("EYESHOT viewport ", im.get_size() if im else "none", " ", t.is_valid(), " ", rd != null)
				if im:
					im.save_png(a.substr(10)))
		elif a.begins_with("--hear="):
			var f := a.substr(7).split(",")
			_hear.call_deferred(f[0], float(f[1]), f[2] if f.size() > 2 else "")
		elif a == "--slowsky":
			sky.env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
			sky.env.sky.radiance_size = Sky.RADIANCE_SIZE_64
		elif a.begins_with("--time="):
			sky.clock = float(a.substr(7))
		elif a.begins_with("--tour="):
			tour.call_deferred(a.substr(7))


## (tests) --hear=FILE,SECONDS[,what]: records what it sounds like, once
## you're in (what: "taps", something touched every so often).
func _hear(path: String, seconds: float, what: String) -> void:
	while not main.loaded:
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--windy="):
			wind_now.strength = float(a.substr(8))
			wind_now._want = wind_now.strength
			wind_now._next = 1e9
	sound.record(path, seconds)
	if what == "taps":
		var at: Vector3 = sound.cam + Vector3(0.3, -0.5, -0.4)
		for m in ["grass", "stone", "wood", "cap", "leaf", "crystal", "rope", "shroom"]:
			for i in range(3):
				main.sfx.tap(m, 0.35 + 0.3 * i, at)
				await get_tree().create_timer(0.4).timeout


## The SHROOM MINE island: real rock, earth and grass in place of its painted
## ones (its ground is dug and made anew all the time, so it wears a material).
func _mine_look() -> void:
	var mi = main.mine_island
	if mi == null or mi.terrain == null:
		return
	var m: Material = mats["mine"]
	mi.mat = m
	mi.terrain.mat = m
	mi.terrain.smooth = true
	for c in mi.terrain.chunk_mi:
		if c != null:
			var am: ArrayMesh = (c as MeshInstance3D).mesh
			var arr := am.surface_get_arrays(0)
			arr[Mesh.ARRAY_NORMAL] = VoxelTerrain.smoothed(arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL])
			var am2 := ArrayMesh.new()
			am2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			(c as MeshInstance3D).mesh = am2
			(c as MeshInstance3D).material_override = m
			(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for rt in mi.roots:
		(rt["node"] as MeshInstance3D).material_override = m
	if grass.tuft_hi:
		var bm: ShaderMaterial = grass.blade_mat.duplicate()
		bm.set_shader_parameter("open_sky", 0.95)
		mi.blades.multimesh.mesh = grass.tuft_hi
		mi.blades.material_override = bm


## The normal map goes away, this one's here instead (and back). (The normal
## one is only out of sight, on no layer: other parts of the game still turn
## its pieces on and off as they need.)
func show_real(on: bool) -> void:
	shown = on
	if not on and water.murky:
		water.murk(sky.env, false, Vector3.ZERO)
	for n in [sky, grass, water, clouds, ropes]:
		if n:
			(n as Node3D).visible = on
	if map_root:
		map_root.visible = on
	var hide: Array = [level.sky]
	for n in ["world_solid", "world_glow", "world_water", "world_cloud", "world_hardcloud"]:
		var mi := level.get_node_or_null(n) as MeshInstance3D
		if mi:
			hide.append(mi)
			hide.append_array(mi.get_children())
	for c in level.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).material_override == level.sea_mat:
			hide.append(c)
	for mi in hide:
		if mi is VisualInstance3D:
			if on and (mi as VisualInstance3D).layers != 0:
				mi.set_meta("real_layers", (mi as VisualInstance3D).layers)
				(mi as VisualInstance3D).layers = 0
			elif not on and (mi as VisualInstance3D).layers == 0:
				(mi as VisualInstance3D).layers = int(mi.get_meta("real_layers", 1))
	level.lava.material_override = lava_mat if on else lava_plain
	if not on:
		lava_light.visible = false
	# (the stream and the waterfall: real water)
	var running := level.get_node_or_null("world_flow") as MeshInstance3D
	if running:
		running.material_override = mats["running"] if on else level.flow_mat
	for l in lamps:
		(l[0] as Node3D).visible = on
	level.sun.visible = not on
	level.sky_fill.visible = not on
	level.ground_fill.visible = not on
	for c in level.get_children():
		if c is WorldEnvironment:
			(c as WorldEnvironment).environment = sky.env if on else level.env
	water.set_deep(on)
	ropes.set_on(on)
	if not on:
		level.set_night(level.night)


## Places with their own light and look (the wardrobe, the vents, the ERROR
## world, dreams, HORROR...): everything's the normal way there.
func _elsewhere() -> bool:
	var m = main
	if changing or (m.xmas_end and m.xmas_end.world_off):
		return true
	if m.hollow.active or m.death_dream.owns_sky() or (m.horror and m.horror.owns_sky()):
		return true
	if m.mode == "freecam" or m.mode == "attract":
		return false
	var h: Vector3 = m.player.head
	return h.y > 130.0 or absf(h.x) > 260.0 or absf(h.z) > 260.0 or h.y < -600.0


## (build 84) The Christmas season just ended: the snow melts off everything,
## the birds of summer are back, and the ice on the rising sea is lava again.
func end_christmas() -> void:
	snowy = false
	RenderingServer.global_shader_parameter_set("real_snow", 0.0)
	sky.snowy = false
	water.snowy = false
	sound.snowy = false
	sound.lava.stream = Sfx.looped(load(RealSound.DIR + "lava.ogg"))
	if sound.on:
		sound.lava.play()
	lava_mat.set_shader_parameter("ice", 0.0)


## Everything drawn once from all around, still behind the loading screen (so
## nothing stutters the first time you look at it).
func warm_up() -> void:
	if "--nowarm" in OS.get_cmdline_user_args():
		return
	doing = "getting ready"
	var vp := SubViewport.new()
	vp.size = Vector2i(192, 192)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	cam.far = 900.0
	cam.fov = 90.0
	vp.add_child(cam)
	cam.current = true
	for v in [[Vector3(0, 1.6, 17.5), Vector3(0, 2, 0)], [Vector3(-12, 1.6, 4), Vector3(-14.6, 0, 0.4)], [Vector3(0, 6, 0), Vector3(-12, 5, -11)], [Vector3(20, 3, 20), Vector3(34, 6, 30)]]:
		cam.global_transform = Transform3D(Basis.looking_at((v[1] as Vector3) - (v[0] as Vector3), Vector3.UP), v[0])
		grass.look(v[0], clock, true)
		await get_tree().process_frame
		await get_tree().process_frame
	vp.queue_free()
	grass.look(level.spawn, clock, true)


# ------------------------------------------------- as smooth as it can be

## How long the graphics card takes for a frame, and what's turned down if
## it's too long (0 nothing ... 6 everything that can be).
var gpu_ms := 0.0
var steps_down := 0
var scale_was := 1.0
var judge_at := 8.0
const STEPS := ["everything on", "less grass", "softer corners off", "smaller shadows", "a little less sharp", "still less grass", "less sharp"]


func _quality(dt: float) -> void:
	var vp := get_viewport().get_viewport_rid()
	if judge_at == 8.0:
		scale_was = get_viewport().scaling_3d_scale
		RenderingServer.viewport_set_measure_render_time(vp, true)
	var ms := RenderingServer.viewport_get_measured_render_time_gpu(vp)
	gpu_ms = lerpf(gpu_ms, ms, minf(1.0, dt * 1.5)) if gpu_ms > 0.0 else ms
	judge_at -= dt
	if judge_at > 0.0:
		return
	judge_at = 3.0
	var hz := 90.0 if main.xr_on else 60.0
	if main.xr_on and main.xr_interface and float(main.xr_interface.get("display_refresh_rate")) > 1.0:
		hz = clampf(float(main.xr_interface.get("display_refresh_rate")), 60.0, 120.0)
	var room := 1000.0 / hz * 0.86
	if gpu_ms > room and steps_down < STEPS.size() - 1:
		steps_down += 1
		_apply_steps()
	elif gpu_ms > 0.01 and gpu_ms < room * 0.55 and steps_down > 0:
		steps_down -= 1
		judge_at = 8.5
		_apply_steps()


func _apply_steps() -> void:
	var s := steps_down
	grass.amount = 1.0 if s < 1 else (0.7 if s < 5 else 0.4)
	grass.next_look = 0.0
	sky.env.ssao_enabled = s < 2
	RenderingServer.directional_shadow_atlas_set_size(4096 if s < 3 else 2048, true)
	sky.sun.directional_shadow_max_distance = 90.0 if s < 3 else 60.0
	sky.sun.shadow_normal_bias = 1.1 if s < 3 else 2.4
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH if s < 2 else (RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if s < 4 else RenderingServer.SHADOW_QUALITY_SOFT_LOW))
	fuzz.amount = 1.0 if s < 2 else (0.72 if s < 5 else 0.5)
	# (works in the headset too, at once)
	get_viewport().scaling_3d_scale = scale_was * (1.0 if s < 4 else (0.85 if s < 6 else 0.72))
	print("REAL quality: %s (%.1f ms a frame)" % [STEPS[s], gpu_ms])


## (test pictures) --tour=FILE: a list of [picture, from, at, seconds since
## sunrise] to take one after the other; then it closes.
func tour(path: String) -> void:
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	while not main.loaded:
		await get_tree().process_frame
	main.mode = "freecam"
	if "--nobots" in OS.get_cmdline_user_args():
		for b in main.bots:
			b.visible = false
			b.position.y = -500.0
	for v in list:
		var a := Vector3(v[1][0], v[1][1], v[1][2])
		var b := Vector3(v[2][0], v[2][1], v[2][2])
		main._look(a, b)
		if v.size() > 5:
			# (a shrmonk, or the little mushrooms, put where you look)
			if String(v[5]).contains("bot"):
				for i in range(mini(3, main.bots.size())):
					var bt: Bot = main.bots[i]
					bt.set_process(false)
					bt.position = b + Vector3(-0.9 + i * 0.9, 0.0, -0.2 * (i % 2))
					var f := a - bt.position
					bt.rotation = Vector3(0, atan2(f.x, f.z) + 0.25 * (i - 1), 0)
					if v.size() > 6:
						# (with these hats on)
						bt.hat = str(v[6][i])
						bt.new_hats(level.meshes)
			if String(v[5]).contains("shroom"):
				for i in range(4):
					var sh: Dictionary = main.glowshrooms.shrooms[i]
					sh["alive"] = true
					sh["node"].visible = true
					sh["pos"] = Vector3(b.x - 0.24 + i * 0.16, b.y, b.z + 0.10 * (i % 2))
			if String(v[5]) == "me":
				# (out of your own eyes, hands up in front of you)
				var pl: VRPlayer = main.player
				main.mode = "vrsim"
				pl.visible = true
				pl.needs_spawn = false
				var f2 := (b - a).normalized()
				pl.yaw = atan2(-f2.x, -f2.z)
				pl.rig_basis = Basis(Vector3.UP, pl.yaw)
				var tilt := Basis(Vector3.RIGHT, asin(f2.y))
				pl.head_local = Vector3(0, 1.6, 0)
				pl.head_basis_local = tilt
				pl.rig_pos = a - pl.rig_basis * pl.head_local
				pl.reset_hands()
				main.sim_step = func(_t: float, _dt: float) -> void:
					pl.head_basis_local = tilt
					pl.rig_pos = a - pl.rig_basis * pl.head_local
					pl.vel = Vector3.ZERO
					pl.hands[0].local = pl.head_local + tilt * Vector3(-0.24, -0.16, -0.46)
					pl.hands[1].local = pl.head_local + tilt * Vector3(0.22, -0.12, -0.44)
					pl.hands[0].basis_local = tilt * Basis.from_euler(Vector3(1.15, -0.35, -0.25))
					pl.hands[1].basis_local = tilt * Basis.from_euler(Vector3(1.25, 0.45, 0.9))
			if String(v[5]).begins_with("lava"):
				main.game.set_process(false)
				lava_at = float(String(v[5]).substr(4))
		if v.size() > 3:
			sky.clock = float(v[3])
		for i in range(int(v[4]) if v.size() > 4 else 2):
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(v[0])
		print("TOUR %s (%.1f s)" % [v[0], Time.get_ticks_msec() / 1000.0])
	OS.kill(OS.get_process_id())


var lava_at := INF


func update(dt: float, cam: Vector3) -> void:
	if not ready_now:
		return
	if lava_at != INF:
		level.set_lava(lava_at, true)
	clock += dt
	var there := _elsewhere()
	if there == shown:
		show_real(not there)
	# (your look and everyone's is the real one everywhere)
	fuzz.update(dt, cam, sky.night)
	if changing:
		return
	sound.update(dt, cam, shown and main.loaded)
	eat.update(dt)
	if not shown:
		return
	if main.shot_path == "":
		_quality(dt)
	_follow_objects()
	wind_now.update(dt)
	wind = wind_now.dir() * wind_now.strength
	RenderingServer.global_shader_parameter_set("real_wind", wind_now.packed())
	ropes.cam = cam
	# hands and bodies push the grass aside
	var push := [Vector4(0, -999, 0, 0.1), Vector4(0, -999, 0, 0.1), Vector4(0, -999, 0, 0.1), Vector4(0, -999, 0, 0.1)]
	if main.mode != "freecam" and main.mode != "attract":
		var pl: VRPlayer = main.player
		for i in range(2):
			var hp: Vector3 = pl.hands[i].pos
			push[i] = Vector4(hp.x, hp.y, hp.z, 0.17)
		push[2] = Vector4(pl.body_pos.x, pl.body_pos.y - 0.1, pl.body_pos.z, 0.42)
	var close := 30.0
	for b in main.bots:
		var bd: float = b.global_position.distance_squared_to(cam)
		if b.visible and bd < close:
			close = bd
			push[3] = Vector4(b.global_position.x, b.global_position.y - 0.12, b.global_position.z, 0.45)
	for i in range(4):
		RenderingServer.global_shader_parameter_set("real_push%d" % i, push[i])
	sky.update(dt, wind)
	grass.look(cam, clock)
	var movers := {}
	if main.mode != "freecam" and main.mode != "attract":
		movers["h0"] = main.player.hands[0].pos
		movers["h1"] = main.player.hands[1].pos
		movers["me"] = main.player.head - Vector3(0, 0.35, 0)
	for b in main.bots:
		if b.visible and b.position.distance_squared_to(RealWater.AT) < 60.0:
			movers[b] = b.position
	water.update(dt, sky.daylight(), movers, cam)
	var n := sky.night
	(mats["glow"] as ShaderMaterial).set_shader_parameter("glow", 0.10 + n * 1.5)
	(mats["crystal"] as ShaderMaterial).set_shader_parameter("glow", n * 0.35)
	clouds.update(cam, sky, level.hard_on)
	if water.murky or RealWater.in_pond(cam):
		water.murk(sky.env, RealWater.in_pond(cam), sky.daylight())
	if main.mode == "vr" or main.mode == "vrsim" or main.mode == "desktop":
		main.player.vel = RealWater.swim(main.player.vel, main.player.head - Vector3(0, 0.25, 0), dt)
	lava_mat.set_shader_parameter("power", lerpf(1.0, 0.30, n))
	lava_light.visible = level.lava_k > 0.01 and not snowy
	lava_light.light_energy = level.lava_k * (1.5 + 0.10 * sin(clock * 2.1) + 0.06 * sin(clock * 5.3))
	level.fireflies.visible = n > 0.05 and not snowy and not level.bare
	(level.fireflies.material_override as ShaderMaterial).set_shader_parameter("night", n)
	# the lamps: brighter at night; the fire flickers
	for l in lamps:
		var li: OmniLight3D = l[0]
		var k: float = 1.0 if float(l[2]) < 0.5 else 0.82 + 0.13 * sin(clock * 9.1) + 0.10 * sin(clock * 14.7 + 1.3) + 0.06 * sin(clock * 23.0)
		li.light_energy = float(l[1]) * (1.0 if float(l[2]) < 0.5 else lerpf(0.55, 1.0, n)) * k


## The Developer menu moved, turned, sized or deleted something: the real one
## goes with it. A hole somebody digs under the island shows here too.
func _follow_objects() -> void:
	var dev = main.devmenu.objects if main.devmenu else null
	var now_moved := {}
	if dev:
		for i in dev.parts:
			if objects.has(i):
				now_moved[i] = true
				var part: Dictionary = dev.parts[i]
				var st: Dictionary = dev.state(i)
				var b: Basis = (part["turn"] as Basis) * Basis.from_scale(st["s"])
				var t := Transform3D(b, (part["shown"] as Vector3) - b * dev.pivots[i])
				for mi: MeshInstance3D in objects[i]:
					mi.transform = t
					mi.visible = not bool(st["d"])
	for i in moved:
		if not now_moved.has(i):
			for mi: MeshInstance3D in objects[i]:
				mi.transform = Transform3D.IDENTITY
				mi.visible = true
	moved = now_moved
	var h: Vector4 = main.mining.hole_mat.get_shader_parameter("hole") if main.mining.cave != null else Vector4(0, 0, 0, -1)
	if h != hole_was:
		hole_was = h
		(mats["cliff"] as ShaderMaterial).set_shader_parameter("hole", h)
		(mats["cliff"] as ShaderMaterial).set_shader_parameter("hole_glow", float(main.mining.hole_mat.get_shader_parameter("glow")) if h.w > 0.0 else 0.0)
