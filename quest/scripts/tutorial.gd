class_name Tutorial
extends Node3D
## The tutorial, the first time the game opens (after the rules; just once):
## you fall into a long room far behind the island, with a grass floor and
## walls and a roof of green starry space. When you land, a voice says hi.
## Then walls, one after the other; each shakes a bit and sinks into the grass
## once you're done with it:
##   NAME     a flat keyboard (already open if you had a name before)
##   COLOR    pick one, then the green button (open too if you had a name)
##   CONTINUE TUTORIAL / SKIP TUTORIAL   (skip: straight to the island)
## Then "Click WARDROBE ...", a crate and the WARDROBE button: the wardrobe
## opens with arrows showing what's where. Close it and the button turns into
## START: an elevator comes up around you, the wall ahead opens and it carries
## you through the dark to the island (the room behind you closes and goes,
## and the dark turns into the sky). Over the middle of the spawn it stops,
## its floor opens and you drop in; hold on, and it lets go of you anyway.

## the room's floor, in the middle (the island is toward -z)
const ROOM := Vector3(0, 25, 120)
const W := 12.0
const L := 22.0
const H := 6.0
## where you fall in, the walls, the crate and the wall that opens (along the room)
const FALL_Z := 8.5
const FALL_Y := 4.6
const WALL_Z := {"name": 5.5, "color": 2.0, "choice": -1.5}
const CRATE_Z := -5.5
const FRONT_Z := -11.0
const WALL_T := 0.4
const GRASS := "res://data/tut_grass.png"
const SPACE := "res://data/tut_space.png"
const WOOD := "res://data/wood_wall.png"
const VOICE := "res://data/sfx/tut_voice.ogg"
## a wall shakes this long, then sinks this long
const SHAKE := 0.5
const SINK := 1.4
const KEYS := ["1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
const KEY := 0.13
const PITCH := 0.15
const BTN_D := 0.04
const INK := Color("#2a1640")
const FAR := Vector3(0, -5000, 0)
## the elevator: its size, top speed, how high over the spawn it stops, and how
## long it waits for you to let go before it lets go of you
const CAR := Vector3(2.2, 2.6, 2.2)
const RIDE_SPEED := 9.0
const DROP_ABOVE := 4.0
const LET_GO := 2.5
## your head in the elevator, above its floor
const CAR_HEAD := 0.95
## the dark around you: nothing farther away than this shows
const VOID_R := 60.0

var main
var player: VRPlayer
var phys: Phys
var sfx: Sfx
var font: Font
var btn_shader: Shader
var active := false
## "fall", "walls", "wardrobe", "start", "car", "drop" (or "" when it's not on)
var phase := ""
var clock := 0.0
var room: Node3D
var room_cols := PackedInt32Array()
## the walls still in the way, nearest first: {id, node, col, center, half, t0}
var walls: Array = []
var front: Dictionary = {}
var crate: Dictionary = {}
var buttons := {}
var typed := ""
var name_label: Label3D
var top_text: Label3D
var voice: AudioStreamPlayer
var voiced := false
var void_ball: MeshInstance3D
var void_mat: StandardMaterial3D
var snow_was := true
## the elevator
var car: Node3D
var car_parts: Array = []
var car_floor: Array = []
var car_pos := Vector3.ZERO
var car_t := 0.0
var path: Array = []
var path_len := 0.0
var ride_time := 0.0
var exit_s := 0.0
var drop_t := -1.0
var let_go := false
var room_closing := -1.0
## for the self-test: hands to poke with
var fake_hands: Array = []
var presses := 0


func setup(p_main) -> void:
	main = p_main
	player = main.player
	phys = main.level.phys
	sfx = main.sfx
	font = main.fonts["bold"]
	btn_shader = Shader.new()
	btn_shader.code = GameUI.BTN_SHADER
	voice = AudioStreamPlayer.new()
	voice.stream = load(VOICE)
	add_child(voice)


## Into the tutorial: the room, the dark around it, and you, falling in.
func start() -> void:
	if active:
		return
	active = true
	phase = "fall"
	voiced = false
	typed = ""
	let_go = false
	drop_t = -1.0
	room_closing = -1.0
	_build_room()
	_build_void()
	_snow(true)
	player.needs_spawn = false
	_move_to(ROOM + Vector3(0, FALL_Y, FALL_Z))
	print("Tutorial started")


## Straight to the island (SKIP TUTORIAL).
func skip() -> void:
	_finish()
	main.blink()
	player.needs_spawn = true
	print("Tutorial skipped")


func _finish() -> void:
	active = false
	phase = ""
	main.profile.set_value("tutorial", "done", true)
	main.profile.save(main.profile_path)
	_free_room()
	_free_car()
	if void_ball:
		void_ball.queue_free()
		void_ball = null
	_snow(false)
	player.room_mode = false
	player.pinned = false
	if main.wardrobe.guide:
		main.wardrobe.guide = false


# ===================================================================== build

static func _tex_mat(path: String, per_m: float, flat: bool) -> StandardMaterial3D:
	var m := Level.unshaded(Color.WHITE) if flat else Level.lambert(Color.WHITE)
	m.albedo_texture = load(path)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * per_m
	return m


## A solid box in the room (center from the room's floor middle).
func _solid(parent: Node3D, center: Vector3, size: Vector3, mat: Material, kind: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	parent.add_child(mi)
	room_cols.append(phys.add_box(ROOM + center, size * 0.5, Basis.IDENTITY, kind))
	return mi


func _build_room() -> void:
	room = Node3D.new()
	room.top_level = true
	add_child(room)
	room.global_position = ROOM
	var grass := _tex_mat(GRASS, 0.5, false)
	var space := _tex_mat(SPACE, 0.12, true)
	var hw := W * 0.5
	var hl := L * 0.5
	# the floor, the roof, the sides and the back (the front opens for the elevator)
	_solid(room, Vector3(0, -0.2, 0), Vector3(W + 0.8, 0.4, L + 0.8), grass, "grass")
	_solid(room, Vector3(0, H + 0.2, 0), Vector3(W + 0.8, 0.4, L + 0.8), space, "stone")
	for s in [-1.0, 1.0]:
		_solid(room, Vector3(s * (hw + 0.2), H * 0.5, 0), Vector3(0.4, H, L + 0.8), space, "stone")
	_solid(room, Vector3(0, H * 0.5, hl + 0.2), Vector3(W + 0.8, H, 0.4), space, "stone")
	front = _wall("front", FRONT_Z - WALL_T * 0.5, space)
	walls.clear()
	# (players who had a name before this: those two are already open)
	if not main.has_saved_name:
		walls.append(_wall("name", WALL_Z["name"], space))
		walls.append(_wall("color", WALL_Z["color"], space))
	walls.append(_wall("choice", WALL_Z["choice"], space))
	_build_crate()


## A wall across the room (it can shake and sink); its board faces you.
func _wall(id: String, z: float, mat: Material) -> Dictionary:
	var node := Node3D.new()
	room.add_child(node)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(W, H, WALL_T)
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3(0, H * 0.5, z)
	node.add_child(mi)
	var center := ROOM + Vector3(0, H * 0.5, z)
	var half := Vector3(W, H, WALL_T) * 0.5
	var w := {"id": id, "node": node, "col": phys.add_box(center, half, Basis.IDENTITY, "stone"), "center": center,
		"half": half, "t0": -1.0, "up": false}
	var f := Node3D.new()
	node.add_child(f)
	f.position = Vector3(0, 0, z + WALL_T * 0.5 + 0.005)
	w["frame"] = f
	match id:
		"name":
			_board(f, Vector2(0, 1.27), Vector2(1.9, 1.6))
			_text(f, "NAME", 0.0042, Vector3(0, 1.88, 0.03), Color("#ffd166"))
			name_label = _text(f, "", 0.0026, Vector3(0, 1.6, 0.03), Color("#fff7ec"))
			for r in range(KEYS.size()):
				var row: String = KEYS[r]
				var y := 1.35 - r * PITCH
				var x0 := -(row.length() - 1) * PITCH / 2.0
				for c in range(row.length()):
					_btn(f, "K:" + row[c], row[c], Vector2(x0 + c * PITCH, y), Vector2(KEY, KEY), Color("#e9d9ff"))
			_btn(f, "DEL", "DEL", Vector2((KEYS[3].length() - 1) * PITCH / 2.0 + PITCH * 1.25, 1.35 - 3 * PITCH),
				Vector2(KEY * 1.9, KEY), Color("#ffa94d"))
			_btn(f, "ENTER", "ENTER", Vector2(0, 1.35 - 4 * PITCH - 0.02), Vector2(PITCH * 5, KEY), Color("#51cf66"))
		"color":
			_board(f, Vector2(0, 1.27), Vector2(1.7, 1.6))
			_text(f, "PICK YOUR COLOR", 0.0032, Vector3(0, 1.88, 0.03), Color("#ffd166"))
			for i in range(VRPlayer.COLORS.size()):
				_btn(f, "C%d" % i, "", Vector2(-0.54 + (i % 4) * 0.36, 1.5 - (i / 4) * 0.36), Vector2(0.3, 0.3), VRPlayer.COLORS[i])
			_btn(f, "OK", "OK", Vector2(0, 0.76), Vector2(0.7, 0.22), Color("#51cf66"))
			_paint_colors()
		"choice":
			_board(f, Vector2(0, 1.15), Vector2(1.9, 1.1))
			_btn(f, "CONTINUE", "CONTINUE TUTORIAL", Vector2(0, 1.37), Vector2(1.6, 0.3), Color("#51cf66"))
			_btn(f, "SKIP", "SKIP TUTORIAL", Vector2(0, 0.93), Vector2(1.6, 0.3), Color("#ff9f43"))
	return w


## The wardrobe spot: a crate with the WARDROBE button, and what to do above it.
func _build_crate() -> void:
	var node := Node3D.new()
	room.add_child(node)
	var wood := _tex_mat(WOOD, 1.2, false)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.9, 0.9)
	mi.mesh = bm
	mi.material_override = wood
	mi.position = Vector3(0, 0.45, CRATE_Z)
	node.add_child(mi)
	# darker wood along its edges
	var edge := Level.lambert(Color("#4a2f1c"))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(0.08, 0.92, 0.08)
			p.mesh = pb
			p.material_override = edge
			p.position = Vector3(sx * 0.43, 0.46, CRATE_Z + sz * 0.43)
			node.add_child(p)
	var center := ROOM + Vector3(0, 0.45, CRATE_Z)
	crate = {"id": "crate", "node": node, "col": phys.add_box(center, Vector3(0.45, 0.45, 0.45), Basis.IDENTITY, "wood"),
		"center": center, "half": Vector3(0.45, 0.45, 0.45), "t0": -1.0, "up": false}
	var f := Node3D.new()
	node.add_child(f)
	f.position = Vector3(0, 0, CRATE_Z + 0.455)
	crate["frame"] = f
	_btn(f, "WARDROBE", "WARDROBE", Vector2(0, 0.5), Vector2(0.7, 0.24), Color("#ff8cc6"))
	top_text = _text(node, "Click WARDROBE to open it and change your cosmetics, colors or name", 0.0024,
		Vector3(0, 1.75, CRATE_Z + 0.5), Color("#fff7ec"))
	top_text.width = 900
	top_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _board(f: Node3D, at: Vector2, size: Vector2) -> void:
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y, 0.03)
	back.mesh = bm
	back.material_override = Level.unshaded(Color("#1c1034"))
	back.position = Vector3(at.x, at.y, 0.0)
	f.add_child(back)
	var rim := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(size.x + 0.06, size.y + 0.06, 0.02)
	rim.mesh = rm
	rim.material_override = Level.unshaded(Color("#7b5cd6"))
	rim.position = Vector3(at.x, at.y, -0.01)
	f.add_child(rim)


func _text(parent: Node3D, text: String, pix: float, pos: Vector3, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = color
	l.outline_size = 12
	l.outline_modulate = Color(0.08, 0.05, 0.12, 0.9)
	l.position = pos
	parent.add_child(l)
	return l


func _btn(f: Node3D, id: String, text: String, at: Vector2, size: Vector2, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(size.x, size.y, BTN_D)
	mesh.mesh = bx
	var mat := ShaderMaterial.new()
	mat.shader = btn_shader
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("color", color)
	mesh.material_override = mat
	mesh.position = Vector3(at.x, at.y, 0.015 + BTN_D * 0.5)
	f.add_child(mesh)
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.modulate = INK
	l.outline_size = 0
	l.text = text
	l.position = Vector3(0, 0, BTN_D * 0.5 + 0.002)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	l.pixel_size = minf(size.y * 0.45 / 64.0, size.x * 0.86 / maxf(tw, 1.0))
	mesh.add_child(l)
	buttons[id] = {"frame": f, "x": at.x, "y": at.y, "w": size.x, "h": size.y, "mesh": mesh, "mat": mat, "label": l,
		"base": color, "inside": [false, false], "cool": 0.0}


## The color you have, bigger.
func _paint_colors() -> void:
	for i in range(VRPlayer.COLORS.size()):
		var b: Variant = buttons.get("C%d" % i)
		if b:
			var s := 1.15 if i == player.color_idx else 1.0
			(b["mesh"] as Node3D).scale = Vector3(s, s, 1.0)


## The dark all around (it hides anything farther away than VOID_R).
func _build_void() -> void:
	void_mat = Level.unshaded(Color(0, 0, 0, 1))
	void_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	void_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	# drawn just after the sky (which is drawn first, at -100), over it, and
	# hiding anything see-through farther away
	void_mat.render_priority = -99
	void_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	void_ball = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = VOID_R
	sm.height = VOID_R * 2.0
	sm.radial_segments = 24
	sm.rings = 12
	void_ball.mesh = sm
	void_ball.material_override = void_mat
	void_ball.layers = Mirror.EYES_ONLY
	void_ball.extra_cull_margin = 16384.0
	main.camera.add_child(void_ball)


## No snow falling in here (it's put back as it was after).
func _snow(hide: bool) -> void:
	var sf: MultiMeshInstance3D = main.level.snowfall
	if sf == null:
		return
	if hide:
		snow_was = sf.visible
		sf.visible = false
	else:
		sf.visible = snow_was


func _free_room() -> void:
	for i in room_cols:
		phys.set_box(i, FAR, Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)
	room_cols.clear()
	for w in walls + [front, crate]:
		if not (w as Dictionary).is_empty():
			phys.set_box(w["col"], FAR, Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)
	walls.clear()
	front = {}
	crate = {}
	buttons.clear()
	if room:
		room.queue_free()
		room = null


# ============================================================= every frame

func update(dt: float, now: float) -> void:
	clock = now
	if not active:
		return
	# (the wardrobe's open: it has your hands)
	if main.wardrobe.active:
		return
	if not voiced and player.head.y < ROOM.y + 1.4 and phase == "fall":
		# landed: the voice, and the walls are yours
		voiced = true
		voice.play()
		phase = "walls" if not walls.is_empty() else "wardrobe"
		if main.mode == "desktop" and typing():
			main.ui.toast("Type your name, then press ENTER", Color("#ffd166"), true, 4.0)
	if name_label:
		name_label.text = typed + ("_" if fmod(now, 1.0) < 0.55 else " ")
	_pokes(now)
	for w in walls.duplicate() + [front, crate]:
		if not (w as Dictionary).is_empty():
			_wall_step(w, now)
	match phase:
		"car":
			_car_step(dt)
		"drop":
			_drop_step()
	# (fell out somehow before the elevator: back in)
	if phase in ["fall", "walls", "wardrobe", "start"] and player.head.y < ROOM.y - 6.0:
		_move_to(ROOM + Vector3(0, FALL_Y, FALL_Z))


func _hand(i: int) -> Vector3:
	return fake_hands[i] if fake_hands.size() == 2 else player.hands[i].pos


func _pokes(now: float) -> void:
	for id in buttons.keys():
		var b: Dictionary = buttons[id]
		var frame: Node3D = b["frame"]
		var mesh: MeshInstance3D = b["mesh"]
		if not is_instance_valid(frame) or not mesh.visible:
			continue
		mesh.position.z = 0.015 + BTN_D * (0.2 if now < float(b.get("down", 0.0)) else 0.5)
		var inv := frame.global_transform.affine_inverse()
		for hi in range(2):
			var lp: Vector3 = inv * _hand(hi)
			var inside: bool = absf(lp.x - b["x"]) < b["w"] * 0.5 + 0.01 and absf(lp.y - b["y"]) < b["h"] * 0.5 + 0.01 \
				and lp.z < 0.015 + BTN_D + VRPlayer.HAND_R + 0.01 and lp.z > -0.12
			if inside and not b["inside"][hi] and now > float(b["cool"]):
				b["cool"] = now + 0.3
				b["down"] = now + 0.12
				b["inside"][hi] = true
				sfx.click(mesh.global_position)
				press(id)
				return
			b["inside"][hi] = inside


func press(id: String) -> void:
	presses += 1
	if id.begins_with("K:"):
		if typed.length() < Wardrobe.MAX_LEN:
			typed += id.substr(2)
		return
	match id:
		"DEL":
			typed = typed.left(-1)
		"ENTER":
			var nm := typed.strip_edges()
			if nm == "":
				main.ui.toast("Type a name first!", Color("#ffa94d"))
				return
			player.pname = nm
			main.save_profile()
			_open(_find("name"))
		"OK":
			main.save_profile()
			_open(_find("color"))
		"CONTINUE":
			_open(_find("choice"))
			phase = "wardrobe"
		"SKIP":
			skip()
		"WARDROBE":
			main.wardrobe.guide = true
			main.wardrobe.enter(false)
		"START":
			_start_car()
		_:
			if id.begins_with("C") and id.length() == 2:
				player.set_color(int(id.substr(1)))
				_paint_colors()


## The NAME wall is up (a computer's keys type into it, not walk you around).
func typing() -> bool:
	return active and not walls.is_empty() and (walls[0] as Dictionary)["id"] == "name" and float(walls[0]["t0"]) < 0.0 \
		and phase == "walls"


## Typing your name on a computer's keyboard.
func key(kc: Key) -> bool:
	if not typing():
		return false
	if (kc >= KEY_A and kc <= KEY_Z) or (kc >= KEY_0 and kc <= KEY_9):
		press("K:" + char(kc))
	elif kc == KEY_BACKSPACE:
		press("DEL")
	elif kc == KEY_ENTER or kc == KEY_KP_ENTER:
		press("ENTER")
	else:
		return false
	return true


func _find(id: String) -> Dictionary:
	for w in walls:
		if w["id"] == id:
			return w
	return {}


## (screenshots and the self-test: a wall gone at once)
func remove_now(w: Dictionary) -> void:
	if w.is_empty():
		return
	phys.set_box(w["col"], FAR, Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)
	var f: Node3D = w.get("frame")
	for id in buttons.keys():
		if buttons[id]["frame"] == f:
			buttons.erase(id)
	(w["node"] as Node).queue_free()
	walls.erase(w)


## Done with a wall: it shakes a bit, then sinks into the grass (its buttons go at once).
func _open(w: Dictionary) -> void:
	if w.is_empty() or float(w["t0"]) >= 0.0:
		return
	w["t0"] = clock
	w["up"] = false
	var f: Node3D = w.get("frame")
	for id in buttons.keys():
		if buttons[id]["frame"] == f:
			buttons.erase(id)
	sfx._play2d("whoosh", 0.5, 0.6)


## Shaking, sinking (or, the front wall, rising back up to close).
func _wall_step(w: Dictionary, now: float) -> void:
	var t0: float = w["t0"]
	if t0 < 0.0:
		return
	var node: Node3D = w["node"]
	if not is_instance_valid(node):
		return
	var e := now - t0
	var down := 0.0
	if w["up"]:
		var k := clampf(e / SINK, 0.0, 1.0)
		down = (H + 0.1) * (1.0 - k) * (1.0 - k)
		if k >= 1.0:
			w["t0"] = -1.0
	elif e < SHAKE:
		node.position.x = sin(e * 70.0) * 0.05
	else:
		node.position.x = 0.0
		var k := clampf((e - SHAKE) / SINK, 0.0, 1.0)
		down = (H + 0.1) * k * k
		if k >= 1.0:
			w["t0"] = -1.0
			if w["id"] != "front":
				phys.set_box(w["col"], FAR, Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)
				node.queue_free()
				walls.erase(w)
				if w["id"] == "crate":
					crate = {}
				return
	node.position.y = -down
	phys.set_box(w["col"], w["center"] - Vector3(0, down, 0), w["half"], Basis.IDENTITY)


## The wardrobe's closed: the button turns into START.
func wardrobe_closed() -> void:
	main.wardrobe.guide = false
	if crate.is_empty() or not buttons.has("WARDROBE"):
		return
	var b: Dictionary = buttons["WARDROBE"]
	(b["mesh"] as Node).queue_free()
	buttons.erase("WARDROBE")
	_btn(crate["frame"], "START", "START", Vector2(0, 0.5), Vector2(0.7, 0.24), Color("#51cf66"))
	top_text.text = "Press START"
	phase = "start"


# ============================================================ the elevator

func _move_to(head_at: Vector3) -> void:
	var f := player.head_basis_local * Vector3(0, 0, -1)
	player.room_mode = false
	player.pinned = false
	player.vel = Vector3.ZERO
	if main.mode == "desktop":
		player.desk_body = head_at - Vector3(0, VRPlayer.DESK_EYE, 0)
		main.desk["yaw"] = 0.0
		main.desk["pitch"] = -0.1
	player.yaw = -atan2(-f.x, -f.z)
	player.rig_basis = Basis(Vector3.UP, player.yaw)
	player.rig_pos = head_at - player.rig_basis * player.head_local
	player.reset_hands()
	player.hist_n = 0


## Held in place while the elevator carries you (your head here).
func _pin(at: Vector3) -> void:
	player.pin_at = at
	if main.mode == "desktop":
		player.rig_pos = at - player.rig_basis * player.head_local


## START: the crate goes, an elevator comes up around you, and off you go.
func _start_car() -> void:
	phase = "car"
	car_t = 0.0
	_open(crate)
	top_text.visible = false
	var h := player.head
	# (its floor a bit over the grass, so the two don't flicker)
	var at := Vector3(clampf(h.x, ROOM.x - W * 0.5 + 1.3, ROOM.x + W * 0.5 - 1.3), ROOM.y + 0.03,
		clampf(h.z, ROOM.z + FRONT_Z + 1.4, ROOM.z + L * 0.5 - 1.3))
	_build_car(at)
	player.room_mode = true
	player.pinned = true
	player.vel = Vector3.ZERO
	_pin(car_pos + Vector3(0, CAR_HEAD, 0))
	# out of the front, then on to just over the middle of the spawn
	var sp: Vector3 = main.level.spawn
	var out := Vector3(at.x, at.y, ROOM.z + FRONT_Z - 4.0)
	path = [at, out, Vector3(sp.x, at.y, sp.z + 22.0), Vector3(sp.x, main.ground_y(sp.x, sp.z) + DROP_ABOVE, sp.z)]
	path_len = 0.0
	for i in range(1, path.size()):
		path_len += (path[i] as Vector3).distance_to(path[i - 1])
	exit_s = (path[1] as Vector3).distance_to(path[0])
	ride_time = path_len / RIDE_SPEED + 2.5
	sfx._play2d("whoosh", 0.7, 0.7)


func _build_car(at: Vector3) -> void:
	car = Node3D.new()
	car.top_level = true
	add_child(car)
	car_pos = at
	car.global_position = at
	car_parts.clear()
	car_floor.clear()
	var glass := Level.unshaded(Color(0.55, 0.8, 1.0, 0.12))
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var metal := Level.lambert(Color("#8d939b"))
	var dark := Level.lambert(Color("#4b4f57"))
	var hx := CAR.x * 0.5
	var hz := CAR.z * 0.5
	# the floor, in two halves that swing open at the end
	for s in [-1.0, 1.0]:
		var hinge := Node3D.new()
		car.add_child(hinge)
		hinge.position = Vector3(s * hx, 0, 0)
		_car_box(hinge, Vector3(-s * hx * 0.5, -0.05, 0), Vector3(hx, 0.1, CAR.z), dark, true)
		car_floor.append(hinge)
	# glass all round, a metal roof and corners
	for s in [-1.0, 1.0]:
		_car_box(car, Vector3(0, CAR.y * 0.5, s * hz), Vector3(CAR.x, CAR.y, 0.05), glass, false)
		_car_box(car, Vector3(s * hx, CAR.y * 0.5, 0), Vector3(0.05, CAR.y, CAR.z), glass, false)
	_car_box(car, Vector3(0, CAR.y + 0.05, 0), Vector3(CAR.x + 0.1, 0.1, CAR.z + 0.1), metal, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(0.08, CAR.y, 0.08)
			post.mesh = pb
			post.material_override = metal
			post.position = Vector3(sx * hx, CAR.y * 0.5, sz * hz)
			car.add_child(post)


## One part of the elevator: how it looks, and solid (made where it stops).
func _car_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, is_floor: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	car_parts.append({"mesh": mi, "half": size * 0.5, "floor": is_floor, "col": -1})


func _path_at(s: float) -> Vector3:
	for i in range(1, path.size()):
		var a: Vector3 = path[i - 1]
		var b: Vector3 = path[i]
		var d := a.distance_to(b)
		if s <= d or i == path.size() - 1:
			return a.lerp(b, clampf(s / maxf(d, 0.001), 0.0, 1.0))
		s -= d
	return path[path.size() - 1]


## Riding: it comes up, the front wall opens, then off through the dark (the
## room behind closes and goes, and the dark turns into the sky).
func _car_step(dt: float) -> void:
	car_t += dt
	if car_t < 0.8:
		car.scale = Vector3.ONE * lerpf(0.85, 1.0, car_t / 0.8)
		return
	car.scale = Vector3.ONE
	if not front.is_empty() and not front.get("opened", false):
		front["opened"] = true
		_open(front)
	var rt := car_t - 3.0
	if rt < 0.0:
		return
	var k := clampf(rt / ride_time, 0.0, 1.0)
	var s := path_len * k * k * (3.0 - 2.0 * k)
	car_pos = _path_at(s)
	car.global_position = car_pos
	_pin(car_pos + Vector3(0, CAR_HEAD, 0))
	# out of the room: its wall closes behind you, then it's gone
	if s > exit_s + 2.0 and room_closing < 0.0 and not front.is_empty():
		room_closing = clock
		front["t0"] = clock
		front["up"] = true
	if room_closing >= 0.0 and clock - room_closing > SINK + 0.5 and room != null:
		_free_room()
	# the dark turns into the sky on the way
	var f := clampf((s - exit_s) / maxf(path_len - exit_s, 0.001) / 0.85, 0.0, 1.0)
	if void_mat:
		void_mat.albedo_color.a = 1.0 - f * f * (3.0 - 2.0 * f)
		if void_ball:
			void_ball.visible = f < 1.0
	if k >= 1.0:
		_stop_car()


## Over the middle of the spawn: you're on your own feet again, and the floor opens.
func _stop_car() -> void:
	phase = "drop"
	drop_t = clock
	if void_ball:
		void_ball.queue_free()
		void_ball = null
	player.room_mode = false
	player.pinned = false
	player.vel = Vector3.ZERO
	player.reset_hands()
	player.hist_n = 0
	for p in car_parts:
		var mi: MeshInstance3D = p["mesh"]
		if not p["floor"]:
			p["col"] = phys.add_box(mi.global_position, p["half"], Basis.IDENTITY, "stone")
	sfx._play2d("whoosh", 0.6, 1.2)


func _drop_step() -> void:
	var e := clock - drop_t
	# the floor halves swing down
	var a := clampf(e / 0.35, 0.0, 1.0) * PI * 0.5
	if car_floor.size() == 2:
		(car_floor[0] as Node3D).rotation.z = a
		(car_floor[1] as Node3D).rotation.z = -a
	# still holding on? it lets go of you
	var floor_y := car_pos.y
	if e > LET_GO and not let_go and player.head.y > floor_y - 0.4:
		let_go = true
		for p in car_parts:
			if int(p["col"]) >= 0:
				phys.set_box(p["col"], FAR, Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)
	if player.head.y < floor_y - 2.0 or e > LET_GO + 6.0:
		_finish()
		main.ui.toast("Welcome to Shroom Scramble!", Color("#ffd166"), true, 3.0)
		print("Tutorial done")


func _free_car() -> void:
	for p in car_parts:
		if int(p["col"]) >= 0:
			phys.set_box(p["col"], FAR, Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)
	car_parts.clear()
	car_floor.clear()
	if car:
		car.queue_free()
		car = null
