class_name Glowshrooms
extends Node3D
## Glowshrooms: little glowing mushrooms growing on the islands. Touch one to
## grab it, bring it to your mouth and eat it... and things get weird. You turn
## dark purple and your vision goes red at the edges. Every 3-5 seconds you're
## pulled into strange yellow hallways for 4-6 seconds (buzzing lights, far
## away is dark, the halls sway and jump), then back again. After three weird
## places the red fades and your colour slowly comes back.
## (While you're away your body stays where you were, so you can still be
## tagged or melted.)

const COUNT := 12
const REGROW := 30.0
const PICK_R := 0.15
const MOUTH_R := 0.17
const PLACES := 3
const DREAM_AT := Vector3(0, 900, 0)
const PURPLE := Color("#3b1650")
const FADE := 0.45
## the Gear Void (place 3): a 50% chance each time you're pulled away
const VOID := 3
const GRID_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = abs(fract(wpos.xz / 2.0) - 0.5);
	float line = smoothstep(0.465, 0.5, max(g.x, g.y));
	float d = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	float fade = clamp(1.0 - d / 75.0, 0.0, 1.0);
	ALBEDO = vec3(0.12, 0.5, 1.0) * line * (0.35 + 0.65 * fade) * (0.85 + 0.15 * sin(TIME * 2.0 - d * 0.35)) + vec3(0.0, 0.008, 0.03);
}
"""

const HALL_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;
uniform vec3 base : source_color = vec3(0.84, 0.77, 0.42);
uniform float stripes = 1.0;
uniform float glow = 0.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = length(wpos - CAMERA_POSITION_WORLD);
	vec3 c = base;
	if (stripes > 0.5) { c *= 0.88 + 0.12 * step(0.5, fract((wpos.x + wpos.z) * 2.5)); }
	float light = 0.72 + 0.28 * sin(wpos.x * 0.8 + 1.3) * sin(wpos.z * 0.8);
	float flick = 0.9 + 0.1 * sin(TIME * 31.0 + floor(wpos.x * 0.25) * 7.0 + floor(wpos.z * 0.25) * 3.0);
	float fall = pow(clamp(1.15 - d / 15.0, 0.0, 1.0), 1.6);
	ALBEDO = (c * light * flick + glow * vec3(1.0, 0.98, 0.82)) * fall;
}
"""
const RED_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float amount = 0.0;
void fragment() {
	vec3 v = normalize(VERTEX);
	float edge = smoothstep(0.85, 0.2, clamp(-v.z, 0.0, 1.0));
	ALBEDO = vec3(0.85, 0.02, 0.04);
	ALPHA = amount * (0.16 + 0.5 * edge) * (0.88 + 0.12 * sin(TIME * 2.2));
}
"""

var player: VRPlayer
var nav: Nav
var sfx: Sfx
var fx: FX
var shrooms: Array = []
var held := [-1, -1]
var eaten := 0
# the trip
var tripping := false
var phase := ""
var phase_t := 0.0
var visits := 0
var tint := 0.0
var red := 0.0
var fade := 0.0
var away := false
var saved_rig := Vector3.ZERO
var saved_yaw := 0.0
var saved_body := Vector3.ZERO
var saved_sph := PackedVector3Array()
var places: Array[Node3D] = []
var void_chance := 0.5
var here := 0
var phys: Phys
var meshes: Dictionary
var gear: Node3D
var fuzz: Node3D
## each weird place has its own weird music (made by tools/make_dream_music.py)
var music: AudioStreamPlayer
var tracks: Array[AudioStreamWAV] = []
var music_gain := 0.0
var heard := {}
var red_mat: ShaderMaterial
var fade_mat: StandardMaterial3D
var red_ball: MeshInstance3D
var fade_ball: MeshInstance3D
## online (set by NetGame): tell the room you grabbed or ate one, or (host)
## where one grew back: net_hook.call("grab", k, side) / ("eat", k) / ("plant", k)
var net_hook: Callable
## asked when you eat one: true means the DEATH dream (1 in 10) took over
var special_trip: Callable
## (REAL SCRAMBLE, the SteamVR copy) asked first: true means it did what eating
## a mushroom does in real life
var real_eat: Callable
## online, in someone else's room: shrooms only grow back where the host says
var regrow_here := true
## shrooms other players are holding: index -> [their fuzz, which hand]
var others_hold := {}
var clock := 0.0


func setup(p_player: VRPlayer, p_nav: Nav, p_sfx: Sfx, p_fx: FX, p_phys: Phys, p_meshes: Dictionary) -> void:
	phys = p_phys
	meshes = p_meshes
	player = p_player
	nav = p_nav
	sfx = p_sfx
	fx = p_fx
	sfx.streams["chomp"] = _make_chomp()
	var spots := []
	for i in nav.good_list:
		if nav.nkind[i] == 0:
			spots.append(i)
	spots.shuffle()
	for k in range(mini(COUNT, spots.size())):
		var col := Color("#ffe066") if k % 2 == 0 else Color("#7df9ff")
		var node := _mushroom(col)
		add_child(node)
		var s := {"node": node, "spot": -1, "pos": Vector3.ZERO, "alive": false, "regrow": 0.0, "phase": randf() * TAU}
		shrooms.append(s)
		_plant(s, spots[k])
	# red vision and the fade, worn like goggles (only your eyes see them)
	red_mat = ShaderMaterial.new()
	var rs := Shader.new()
	rs.code = RED_SHADER
	red_mat.shader = rs
	red_mat.render_priority = 120
	red_ball = _goggle(0.3, red_mat)
	fade_mat = Level.unshaded(Color(0, 0, 0, 0))
	fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fade_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	fade_mat.no_depth_test = true
	fade_mat.render_priority = 127
	fade_ball = _goggle(0.25, fade_mat)
	for i in range(PLACES):
		places.append(_build_place(i))
	places.append(_build_void())
	_load_music()


func _goggle(r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 24
	sm.rings = 12
	mi.mesh = sm
	mi.material_override = m
	mi.layers = Mirror.EYES_ONLY
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	player.camera.add_child(mi)
	return mi


func _mushroom(col: Color) -> Node3D:
	var root := Node3D.new()
	var stem := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.022
	cm.bottom_radius = 0.03
	cm.height = 0.11
	cm.radial_segments = 8
	stem.mesh = cm
	stem.material_override = Level.lambert(Color("#efe6d2"))
	stem.position.y = 0.055
	root.add_child(stem)
	var cap := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.07
	sm.is_hemisphere = true
	sm.radial_segments = 10
	sm.rings = 4
	cap.mesh = sm
	var m := Level.lambert(col)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.9
	cap.material_override = m
	cap.position.y = 0.105
	cap.scale = Vector3(1, 0.75, 1)
	root.add_child(cap)
	return root


func _plant(s: Dictionary, spot: int) -> void:
	var p := nav.pos(spot)
	s["spot"] = spot
	s["pos"] = _dry(p, randf_range(-0.6, 0.6), randf_range(-0.6, 0.6))
	s["alive"] = true
	s["node"].visible = true
	s["node"].global_position = s["pos"]


## One of the weird places: a maze of yellow hallways under buzzing ceiling
## lights, inside a black ball (far away is just dark). Each one is a bit off.
func _build_place(i: int) -> Node3D:
	var root := Node3D.new()
	root.position = DREAM_AT + Vector3(i * 300.0, 0, 0)
	add_child(root)
	var dark := MeshInstance3D.new()
	var ds := SphereMesh.new()
	ds.radius = 45.0
	ds.height = 90.0
	dark.mesh = ds
	var dm := Level.unshaded(Color.BLACK)
	dm.cull_mode = BaseMaterial3D.CULL_FRONT
	dark.material_override = dm
	root.add_child(dark)
	var place := Node3D.new()
	root.add_child(place)
	if i == 1:
		place.rotation = Vector3(0.12, 0.0, 0.32)
	elif i == 2:
		place.rotation = Vector3(PI, 0.4, 0.0)
		place.scale = Vector3(1.0, 1.6, 1.0)
	var cells := 7
	var cs := 4.0
	var size := cells * cs
	var h := 3.0
	_slab(place, Vector3(size, 0.1, size), Vector3(0, -0.05, 0), Color("#8a7a3a"), 0.0, 0.0)
	_slab(place, Vector3(size, 0.1, size), Vector3(0, h + 0.05, 0), Color("#d9d2a0"), 0.0, 0.0)
	# a random maze (a different one in each place)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + i * 31
	var open := {}
	var seen := {Vector2i(3, 3): true}
	var stack := [Vector2i(3, 3)]
	while not stack.is_empty():
		var c: Vector2i = stack[stack.size() - 1]
		var nb := []
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x >= 0 and n.y >= 0 and n.x < cells and n.y < cells and not seen.has(n):
				nb.append(n)
		if nb.is_empty():
			stack.pop_back()
			continue
		var nx: Vector2i = nb[rng.randi() % nb.size()]
		seen[nx] = true
		open[_edge(c, nx)] = true
		stack.append(nx)
	# knock out a few extra walls so it loops around (more confusing)
	for k in range(10):
		var a := Vector2i(rng.randi() % (cells - 1), rng.randi() % cells)
		open[_edge(a, a + Vector2i(1, 0))] = true
	var walls := []
	for x in range(cells):
		for z in range(cells):
			var c := Vector2i(x, z)
			var cx := (x - cells / 2.0 + 0.5) * cs
			var cz := (z - cells / 2.0 + 0.5) * cs
			if x < cells - 1 and not open.has(_edge(c, c + Vector2i(1, 0))):
				walls.append(Transform3D(Basis.from_scale(Vector3(0.2, h, cs)), Vector3(cx + cs / 2.0, h / 2.0, cz)))
			if z < cells - 1 and not open.has(_edge(c, c + Vector2i(0, 1))):
				walls.append(Transform3D(Basis.from_scale(Vector3(cs, h, 0.2)), Vector3(cx, h / 2.0, cz + cs / 2.0)))
	for k in range(cells):
		var off := (k - cells / 2.0 + 0.5) * cs
		walls.append(Transform3D(Basis.from_scale(Vector3(0.2, h, cs)), Vector3(-size / 2.0, h / 2.0, off)))
		walls.append(Transform3D(Basis.from_scale(Vector3(0.2, h, cs)), Vector3(size / 2.0, h / 2.0, off)))
		walls.append(Transform3D(Basis.from_scale(Vector3(cs, h, 0.2)), Vector3(off, h / 2.0, -size / 2.0)))
		walls.append(Transform3D(Basis.from_scale(Vector3(cs, h, 0.2)), Vector3(off, h / 2.0, size / 2.0)))
	_many(place, walls, Color("#d6c46a"), 1.0, 0.0)
	var lights := []
	for x in range(cells):
		for z in range(cells):
			if (x + z + i) % 2 == 0:
				lights.append(Transform3D(Basis.from_scale(Vector3(1.2, 0.04, 0.6)), Vector3((x - cells / 2.0 + 0.5) * cs, h - 0.02, (z - cells / 2.0 + 0.5) * cs)))
	_many(place, lights, Color("#fffbe0"), 0.0, 1.2)
	root.visible = false
	return root


func _edge(a: Vector2i, b: Vector2i) -> String:
	var lo := a if (a.x < b.x or (a.x == b.x and a.y < b.y)) else b
	var hi := b if lo == a else a
	return "%d,%d-%d,%d" % [lo.x, lo.y, hi.x, hi.y]


func _hall_mat(col: Color, stripes: float, glow: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = HALL_SHADER
	m.shader = sh
	m.set_shader_parameter("base", col)
	m.set_shader_parameter("stripes", stripes)
	m.set_shader_parameter("glow", glow)
	return m


func _slab(parent: Node3D, size: Vector3, pos: Vector3, col: Color, stripes: float, glow: float) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _hall_mat(col, stripes, glow)
	parent.add_child(mi)


func _many(parent: Node3D, xforms: Array, col: Color, stripes: float, glow: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = xforms.size()
	for k in range(xforms.size()):
		mm.set_instance_transform(k, xforms[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _hall_mat(col, stripes, glow)
	parent.add_child(mi)


## The Gear Void: pitch dark, a glowing blue grid floor you can run around on,
## big floating blue outline cubes, a giant turning gear far away, and a huge
## blue fuzz with glowing blue eyes on the horizon, watching you.
func _build_void() -> Node3D:
	var root := Node3D.new()
	root.position = DREAM_AT + Vector3(VOID * 300.0, 0, 0)
	add_child(root)
	var dark := MeshInstance3D.new()
	var ds := SphereMesh.new()
	ds.radius = 160.0
	ds.height = 320.0
	dark.mesh = ds
	var dm := Level.unshaded(Color.BLACK)
	dm.cull_mode = BaseMaterial3D.CULL_FRONT
	dark.material_override = dm
	root.add_child(dark)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(170, 170)
	floor.mesh = pm
	var gm := ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = GRID_SHADER
	gm.shader = gs
	floor.material_override = gm
	root.add_child(floor)
	# a solid floor, so you can run about on it with your arms
	phys.add_box(root.global_position + Vector3(0, -0.5, 0), Vector3(85, 0.5, 85), Basis.IDENTITY, "stone")
	var blue := Level.unshaded(Color("#3a8bff"))
	# floating blue outline cubes
	var edges := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for k in range(7):
		var c := Vector3(rng.randf_range(-30, 30), rng.randf_range(3, 14), rng.randf_range(-45, 10))
		if absf(c.x) < 6.0 and c.z > -10.0:
			c.x += 14.0
		var e := rng.randf_range(2.5, 6.0)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0, TAU), rng.randf_range(-0.6, 0.6)))
		for ax in range(3):
			for u in [-1.0, 1.0]:
				for v in [-1.0, 1.0]:
					var off := Vector3.ZERO
					var sz := Vector3(0.12, 0.12, 0.12)
					sz[ax] = e * 2.0
					off[(ax + 1) % 3] = u * e
					off[(ax + 2) % 3] = v * e
					edges.append(Transform3D(b * Basis.from_scale(sz), c + b * off))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = edges.size()
	for k in range(edges.size()):
		mm.set_instance_transform(k, edges[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = blue
	root.add_child(mmi)
	# the giant gear, far away, slowly turning
	gear = Node3D.new()
	gear.position = Vector3(18, 22, -80)
	root.add_child(gear)
	var steel := Level.unshaded(Color("#222b3d"))
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 15.0
	cm.bottom_radius = 15.0
	cm.height = 3.0
	cm.radial_segments = 40
	disc.mesh = cm
	disc.rotation.x = PI / 2.0
	disc.material_override = steel
	gear.add_child(disc)
	for k in range(18):
		var a := k * TAU / 18.0
		var tooth := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(3.6, 4.0, 3.0)
		tooth.mesh = tb
		tooth.material_override = steel
		tooth.position = Vector3(cos(a) * 16.6, sin(a) * 16.6, 0)
		tooth.rotation.z = a - PI / 2.0
		gear.add_child(tooth)
	for r in [15.1, 6.0]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r - 0.35
		tm.outer_radius = r
		tm.rings = 48
		ring.mesh = tm
		ring.rotation.x = PI / 2.0
		ring.position.z = 1.6
		ring.material_override = blue
		gear.add_child(ring)
	# the big blue fuzz with glowing blue eyes, on the horizon, watching you
	fuzz = Node3D.new()
	fuzz.position = Vector3(-40, 11, -95)
	fuzz.scale = Vector3.ONE * 30.0
	root.add_child(fuzz)
	var body := MeshInstance3D.new()
	body.mesh = meshes["bot_body"]
	var fm := Level.lambert(Color("#2f6bff"))
	fm.emission_enabled = true
	fm.emission = Color("#1b3aa8")
	body.material_override = fm
	fuzz.add_child(body)
	var eyes := MeshInstance3D.new()
	eyes.mesh = meshes["bot_eyes"]
	var em := Level.lambert(Color("#8fdcff"), true)
	em.emission_enabled = true
	em.emission = Color("#2aa8ff")
	em.emission_energy_multiplier = 1.6
	eyes.material_override = em
	eyes.position = Vector3(0, 0.08, 0)
	fuzz.add_child(eyes)
	# no fog out here: far away is just black, and the gear and fuzz stay crisp
	for m in [dm, blue, steel, fm, em]:
		m.disable_fog = true
	root.visible = false
	return root


func _load_music() -> void:
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	music.volume_db = -80.0
	add_child(music)
	# (its file is gone: no music in there)
	if MissingSound.none or not FileAccess.file_exists("res://data/dream_music.json") or not FileAccess.file_exists("res://data/dream_music.bin"):
		return
	var header = JSON.parse_string(FileAccess.get_file_as_string("res://data/dream_music.json"))
	if not (header is Array):
		return
	var bytes := FileAccess.get_file_as_bytes("res://data/dream_music.bin")
	for t in header:
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = int(t["rate"])
		var off := int(t["offset"])
		var frames := int(t["frames"])
		w.data = bytes.slice(off, off + frames * 2)
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = frames
		tracks.append(w)


## A crunchy two-bite chomp, made from shaped noise.
func _make_chomp() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.36)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var prev := 0.0
	for i in range(n):
		var t := float(i) / rate
		var env := 0.0
		for c in [0.0, 0.18]:
			var u: float = t - c
			if u >= 0.0 and u < 0.14:
				env += exp(-u * 28.0) * (1.0 - exp(-u * 500.0))
		prev = prev * 0.5 + rng.randf_range(-1.0, 1.0) * 0.5
		data.encode_s16(i * 2, int(clampf(prev * env * 1.1, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w


func update(dt: float, now: float) -> void:
	clock = now
	# grow, bob, and follow the hand that's holding one
	for k in range(shrooms.size()):
		var s: Dictionary = shrooms[k]
		var node: Node3D = s["node"]
		if not s["alive"]:
			if regrow_here and now > s["regrow"] and held[0] != k and held[1] != k:
				_plant(s, _random_ground())
				if net_hook.is_valid():
					net_hook.call("plant", k)
			continue
		var hand := held.find(k)
		if others_hold.has(k):
			# in someone else's hand
			var who: Array = others_hold[k]
			if is_instance_valid(who[0]):
				var hn: Node3D = who[0].hands[int(who[1])]
				var hb: Basis = hn.global_transform.basis.orthonormalized()
				node.global_transform = Transform3D(hb, hn.global_position + hb * Vector3(0, 0.01, -0.07))
			continue
		if hand >= 0:
			var h = player.hands[hand]
			node.global_transform = Transform3D(h.world_basis.orthonormalized(), h.pos + h.world_basis.orthonormalized() * Vector3(0, 0.01, -0.07))
		else:
			node.global_position = s["pos"] + Vector3(0, 0.02 + sin(now * 2.0 + s["phase"]) * 0.015, 0)
			node.rotation.y = now * 0.8 + s["phase"]
	if not player.room_mode or away:
		_grab_and_eat(now)
	_trip(dt, now)


# ------------------------------------------------------------------ online
## While a trip has you away: maps the weird place back onto the spot you left
## from, so everyone else sees your fuzz still standing there (moving its head
## and hands like you do).
func home_xform() -> Transform3D:
	var here := Transform3D(player.rig_basis, player.rig_pos)
	return Transform3D(Basis(Vector3.UP, saved_yaw), saved_rig) * here.affine_inverse()


## Someone else picked one (the host said so). If you'd grabbed it too, they
## got there first.
func net_grab(k: int, who: Node3D, side: int) -> void:
	if k < 0 or k >= shrooms.size():
		return
	others_hold[k] = [who, side]
	for i in range(2):
		if held[i] == k:
			held[i] = -1


## The host says your grab didn't count (someone got there first).
func net_reject(k: int) -> void:
	for i in range(2):
		if held[i] == k:
			held[i] = -1


## Someone ate one: gone until it grows back (where the host says).
func net_eat(k: int) -> void:
	if k < 0 or k >= shrooms.size():
		return
	others_hold.erase(k)
	var s: Dictionary = shrooms[k]
	s["alive"] = false
	s["regrow"] = INF if not regrow_here else clock + REGROW
	s["node"].visible = false
	for i in range(2):
		if held[i] == k:
			held[i] = -1


## One grew back (or the holder left): on the ground at p.
func net_plant(k: int, p: Vector3) -> void:
	if k < 0 or k >= shrooms.size():
		return
	others_hold.erase(k)
	var s: Dictionary = shrooms[k]
	s["pos"] = p
	s["alive"] = true
	s["node"].visible = true
	s["node"].global_position = p


## Every shroom: [alive, x, y, z] (for someone joining the room).
func net_state() -> Array:
	var out := []
	for s in shrooms:
		var p: Vector3 = s["pos"]
		out.append([1 if s["alive"] else 0, snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)])
	return out


func net_apply(list: Array) -> void:
	for k in range(mini(list.size(), shrooms.size())):
		var e: Array = list[k]
		if e.size() < 4:
			continue
		if int(e[0]) == 1:
			net_plant(k, Vector3(float(e[1]), float(e[2]), float(e[3])))
		else:
			net_eat(k)


## (build 89) The map changed: every shroom grows somewhere on this one (the
## same places for everyone in a room: from the same random numbers).
func scatter(from_seed: int) -> void:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = from_seed
	var spots := []
	for i in nav.good_list:
		if nav.nkind[i] == 0:
			spots.append(i)
	for k in range(shrooms.size()):
		if spots.is_empty():
			break
		var at := rnd.randi() % spots.size()
		_plant(shrooms[k], spots[at])
		var p := nav.pos(spots[at])
		shrooms[k]["pos"] = _dry(p, rnd.randf_range(-0.6, 0.6), rnd.randf_range(-0.6, 0.6))
		spots.remove_at(at)


## (build 94) Round that spot, but never in the water.
func _dry(p: Vector3, x: float, z: float) -> Vector3:
	if Pool.over(p.x + x, p.z + z, 0.35):
		return Vector3(p.x, p.y - 0.38, p.z)
	return Vector3(p.x + x, p.y - 0.38, p.z + z)


func _random_ground() -> int:
	for k in range(20):
		var i := nav.good_list[randi() % nav.good_list.size()]
		if nav.nkind[i] == 0:
			return i
	return nav.good_list[0]


func _grab_and_eat(now: float) -> void:
	var mouth := player.head + player.head_basis * Vector3(0, -0.08, -0.07)
	for side in range(2):
		var h = player.hands[side]
		if held[side] < 0:
			for k in range(shrooms.size()):
				var s: Dictionary = shrooms[k]
				if s["alive"] and held.find(k) < 0 and not others_hold.has(k) and h.pos.distance_to(s["pos"] + Vector3(0, 0.1, 0)) < PICK_R:
					held[side] = k
					player.haptic(h, 0.35, 0.04)
					sfx.click(h.pos)
					if net_hook.is_valid():
						net_hook.call("grab", k, side)
					break
		elif not away:
			var node: Node3D = shrooms[held[side]]["node"]
			if node.global_position.distance_to(mouth) < MOUTH_R:
				_eat(side, now)


func _eat(side: int, now: float) -> void:
	var s: Dictionary = shrooms[held[side]]
	if net_hook.is_valid():
		net_hook.call("eat", held[side])
	held[side] = -1
	s["alive"] = false
	s["regrow"] = now + REGROW
	s["node"].visible = false
	eaten += 1
	var mouth := player.head + player.head_basis * Vector3(0, -0.08, -0.1)
	sfx._play2d("chomp", 0.8)
	fx.burst(mouth, Color("#f3d6b0"), 10, 1.2, 0.4)
	for h in player.hands:
		player.haptic(h, 0.6, 0.08)
	if not tripping:
		if real_eat.is_valid() and real_eat.call():
			return
		if special_trip.is_valid() and special_trip.call():
			return
		tripping = true
		visits = 0
		_set_phase("wait", randf_range(3.0, 5.0))


func _set_phase(p: String, length: float) -> void:
	phase = p
	phase_t = length


func _trip(dt: float, now: float) -> void:
	if tripping and phase != "restore":
		tint = minf(1.0, tint + dt / 1.5)
		red = minf(1.0, red + dt / 1.5)
	elif not tripping or phase == "restore":
		red = maxf(0.0, red - dt / 3.0)
		tint = maxf(0.0, tint - dt / 4.0)
	if tripping:
		phase_t -= dt
		match phase:
			"wait":
				if phase_t <= 0.0:
					_set_phase("out", FADE)
			"out":
				fade = 1.0 - maxf(phase_t, 0.0) / FADE
				if phase_t <= 0.0:
					if away:
						_go_home()
						visits += 1
					else:
						here = VOID if randf() < void_chance else visits
						_go_away(here)
					_set_phase("in", FADE)
			"in":
				fade = maxf(phase_t, 0.0) / FADE
				if phase_t <= 0.0:
					fade = 0.0
					if away:
						_set_phase("stay", randf_range(6.0, 8.0) if here == VOID else randf_range(4.0, 6.0))
					elif visits < PLACES:
						_set_phase("wait", randf_range(3.0, 5.0))
					else:
						_set_phase("restore", 4.0)
			"stay":
				if here == VOID:
					# the gear turns, and the big blue fuzz breathes and watches you
					gear.rotation.z = now * 0.15
					var to_you := player.head - fuzz.global_position
					fuzz.rotation.y = atan2(to_you.x, to_you.z)
					fuzz.position.y = 11.0 + sin(now * 0.7) * 0.8
				else:
					# the halls sway and jump about while you're there
					var place: Node3D = places[here].get_child(1)
					place.position = Vector3(0, 0, 0) + (Vector3(randf_range(-0.25, 0.25), randf_range(-0.15, 0.15), randf_range(-0.25, 0.25)) if fmod(now, 0.8) < dt else place.position)
				if phase_t <= 0.0:
					_set_phase("out", FADE)
			"restore":
				if phase_t <= 0.0 and red <= 0.0 and tint <= 0.0:
					tripping = false
					phase = ""
		if away:
			# your body stays where you were (you can still be tagged or melted)
			player.body_pos = saved_body
			player.sph_pos = saved_sph.duplicate()
	# the place's music fades in while you're there and out when you leave
	music_gain = move_toward(music_gain, 0.85 if away else 0.0, dt / 0.6)
	music.volume_db = linear_to_db(maxf(music_gain, 0.0001))
	if music_gain <= 0.0 and music.playing:
		music.stop()
	red_ball.visible = red > 0.0
	red_mat.set_shader_parameter("amount", red)
	fade_ball.visible = fade > 0.0
	fade_mat.albedo_color.a = fade
	if tint > 0.0:
		var c := player.look_color().lerp(PURPLE, tint)
		player.hand_mat.albedo_color = Color(c.r, c.g, c.b, player.hand_mat.albedo_color.a)
		player.arm_mat.albedo_color = Color(c.r * 0.8, c.g * 0.8, c.b * 0.8, player.arm_mat.albedo_color.a)
		player.body_mat.albedo_color = Color(c.r, c.g, c.b, player.body_mat.albedo_color.a)
	elif not tripping and player.hand_mat.albedo_color != player.look_color() and player.hand_mat.albedo_color.a >= 1.0:
		player.set_color(player.color_idx)


func _go_away(i: int) -> void:
	away = true
	saved_rig = player.rig_pos
	saved_yaw = player.yaw
	saved_body = player.body_pos
	saved_sph = player.sph_pos.duplicate()
	var place: Node3D = places[i]
	place.visible = true
	if i < tracks.size():
		music.stream = tracks[i]
		music.play()
		heard[i] = true
	var f := player.head_basis_local * Vector3(0, 0, -1)
	if i == VOID:
		# here you're free: stand on the blue grid and go where you like,
		# starting out facing the gear and the big blue fuzz
		player.room_mode = false
		player.pinned = false
		player.yaw = -atan2(-f.x, -f.z)
		player.rig_basis = Basis(Vector3.UP, player.yaw)
		var start := place.global_position + Vector3(0, 1.45, 0)
		player.rig_pos = start - player.rig_basis * player.head_local
		player.vel = Vector3.ZERO
		player.reset_hands()
		return
	player.room_mode = true
	player.yaw = -atan2(-f.x, -f.z) + randf_range(-1.0, 1.0)
	player.rig_basis = Basis(Vector3.UP, player.yaw)
	var inner: Node3D = place.get_child(1)
	var spot: Vector3 = inner.global_transform * Vector3(0, 1.45, 0)
	player.rig_pos = spot - player.rig_basis * player.head_local
	# float there and can't move (not even by walking around the real room)
	player.pinned = true
	player.pin_at = spot
	player.vel = Vector3.ZERO
	player.reset_hands()


func _go_home() -> void:
	away = false
	for p in places:
		p.visible = false
	player.room_mode = false
	player.pinned = false
	player.yaw = saved_yaw
	player.rig_basis = Basis(Vector3.UP, saved_yaw)
	player.rig_pos = saved_rig
	player.vel = Vector3.ZERO
	player.hist_n = 0
	player.reset_hands()
