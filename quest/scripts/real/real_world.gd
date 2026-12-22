class_name RealWorld
extends Node3D
## REAL SCRAMBLE (the SteamVR copy's last setting): the realistic map in place
## of the normal one. Same places, same collisions, so it climbs the same and
## you can play with people who don't have it.

const MAP := "res://data/real/map.scn"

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
var small := {}
var grass: RealGrass
var water: RealWater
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
	ResourceLoader.load_threaded_request(MAP)
	var pr := []
	while true:
		var st := ResourceLoader.load_threaded_get_status(MAP, pr)
		if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			break
		progress = 0.35 + 0.35 * float(pr[0])
		await get_tree().process_frame
	var scn: PackedScene = ResourceLoader.load_threaded_get(MAP)
	var map := scn.instantiate()
	add_child(map)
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
		if bits[1] == "leaf" or bits[1] == "plant" or bits[1] == "gill":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if bits[1] in ["leaf", "plant"]:
			mi.extra_cull_margin = 0.6
		meshes[n] = mi
		if n.begins_with("o"):
			var i := int(bits[0].substr(1))
			if not objects.has(i):
				objects[i] = []
			objects[i].append(mi)
	step.call(0.75, "every blade of grass")
	grass = RealGrass.new()
	add_child(grass)
	await grass.build(small, snowy)
	print("REAL grass: ", grass.count)
	step.call(0.92, "the pond and its fish")
	await get_tree().process_frame
	water = RealWater.new()
	add_child(water)
	water.build(small["q1"], level.phys, snowy)
	step.call(1.0, "done")
	ready_now = true
	_test_args()


## (test pictures) --noshadow, --nossao, --time= (seconds since sunrise)
func _test_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--noshadow":
			sky.sun.shadow_enabled = false
		elif a == "--nossao":
			sky.env.ssao_enabled = false
		elif a == "--smallshadow":
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			sky.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		elif a == "--slowsky":
			sky.env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
			sky.env.sky.radiance_size = Sky.RADIANCE_SIZE_64
		elif a.begins_with("--time="):
			sky.clock = float(a.substr(7))
		elif a.begins_with("--tour="):
			tour.call_deferred(a.substr(7))


## The normal map goes away, this one's here instead (and back).
func show_real(on: bool) -> void:
	visible = on
	for n in ["world_solid", "world_glow", "world_cloud", "world_water"]:
		var mi := level.get_node_or_null(n) as MeshInstance3D
		if mi:
			mi.visible = not on
	level.sun.visible = not on
	level.sky_fill.visible = not on
	level.ground_fill.visible = not on
	level.sky.visible = not on
	for c in level.get_children():
		if c is WorldEnvironment:
			(c as WorldEnvironment).environment = sky.env if on else level.env


## (test pictures) --tour=FILE: a list of [picture, from, at, seconds since
## sunrise] to take one after the other; then it closes.
func tour(path: String) -> void:
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	main.mode = "freecam"
	if "--nobots" in OS.get_cmdline_user_args():
		for b in main.bots:
			b.visible = false
			b.position.y = -500.0
	for v in list:
		var a := Vector3(v[1][0], v[1][1], v[1][2])
		var b := Vector3(v[2][0], v[2][1], v[2][2])
		main._look(a, b)
		if v.size() > 3:
			sky.clock = float(v[3])
		for i in range(int(v[4]) if v.size() > 4 else 2):
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(v[0])
		print("TOUR %s (%.1f s)" % [v[0], Time.get_ticks_msec() / 1000.0])
	get_tree().quit()


func update(dt: float, cam: Vector3) -> void:
	if not ready_now:
		return
	clock += dt
	RenderingServer.global_shader_parameter_set("real_wind", Vector4(wind.x, 0.55, wind.z, clock))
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
