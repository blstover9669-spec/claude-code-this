class_name Tutorial
extends Node3D
## The tutorial, the first time the game opens (after the rules; just once):
## you fall into a long room far behind the island, with a grass floor and
## walls and a roof of green starry space. When you land, a voice says hi, and
## Sprout (a little yellow fuzz with a leaf on its head) hops along ahead of
## you with tips. Then walls, one after the other; each shakes a bit and sinks
## into the grass once you're done with it:
##   NAME     a flat keyboard (already open if you had a name before)
##   COLOR    pick one, then the green button (open too if you had a name)
##   CONTINUE TUTORIAL / SKIP TUTORIAL   (skip: straight to the island)
## V2.0.1: then five lessons, each a sign on the next wall and a glowing ring
## to reach (SKIP LESSON jumps you to the next one):
##   MOVE    push the grass to walk to the ring
##   JUMP    jump onto a step
##   CLIMB   climb a wall onto a block
##   BOUNCE  slap a pink mushroom up onto a high ledge
##   SWING   grab the rope hooked at the ledge, swing over the goo, let go on
##           the far side (fall in the goo: back to the ledge)
## Then "Click WARDROBE ...", a crate and the WARDROBE button: the wardrobe
## opens with arrows showing what's where. Close it and the button turns into
## START: an elevator comes up around you, the wall ahead opens and it carries
## you through the dark to the island (the room behind you closes and goes,
## and the dark turns into the sky). Over the middle of the spawn it stops,
## its floor opens and you drop in; hold on, and it lets go of you anyway.

## which tutorial this is (2: with the lessons). A save from an older one
## gets this one once.
const VERSION := 2
## the room's floor, in the middle (the island is toward -z)
const ROOM := Vector3(0, 25, 120)
const W := 12.0
const L := 52.0
const H := 6.0
## where you fall in, the walls, the crate and the wall that opens (along the room)
const FALL_Z := 22.5
const FALL_Y := 4.6
const WALL_Z := {"name": 19.5, "color": 16.0, "choice": 12.5}
const CRATE_Z := -24.0
const FRONT_Z := -26.0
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

## V2.0.1: the lessons, in order. Each ends at a wall with its sign (`board`:
## how high on the wall). You start it with your head at `start` (for "try
## again" and SKIP LESSON), and it's done when your head is in its goal box
## (two corners, room coordinates). `ring`: its glowing goal; `guide`: where
## Sprout stands for it; texts for VR and for a computer, and Sprout's tip.
const STEP_H := 0.55
const BLOCK_H := 2.0
const LEDGE_H := 2.8
## the far platform you swing to (lower than the ledge: you hang below the rope)
const FAR_H := 2.2
const LESSONS := [
	{"id": "move", "title": "MOVE", "wall": 6.0, "board": 1.5, "start": Vector3(0, 1.0, 11.0),
		"goal": [Vector3(1.2, 0.0, 7.0), Vector3(3.2, 2.6, 9.0)], "ring": Vector3(2.2, 0.0, 8.0), "guide": Vector3(-3.7, 0.0, 7.2),
		"vr": "PUSH the grass with your hands to move.\nGo to the glowing ring!",
		"desk": "Walk with W A S D.\nGo to the glowing ring!", "tip": "Push the grass to go!"},
	{"id": "jump", "title": "JUMP", "wall": 0.0, "board": 1.75, "start": Vector3(0, 1.0, 4.6),
		"goal": [Vector3(-6.0, STEP_H + 0.15, 0.8), Vector3(6.0, 4.0, 2.6)], "ring": Vector3(-2.6, STEP_H, 1.7), "guide": Vector3(3.9, STEP_H, 1.7),
		"vr": "Push DOWN on the grass, then let go and\nswing your arms UP. Jump onto the step!",
		"desk": "Press SPACE to jump.\nJump onto the step!", "tip": "Push down, then UP!"},
	{"id": "climb", "title": "CLIMB", "wall": -7.0, "board": 3.4, "start": Vector3(0, 1.0, -1.2),
		"goal": [Vector3(-6.0, BLOCK_H + 0.15, -5.6), Vector3(6.0, 5.0, -3.4)], "ring": Vector3(-2.6, BLOCK_H, -4.5), "guide": Vector3(3.9, BLOCK_H, -4.5),
		"vr": "GRAB the wall and pull yourself up,\none hand over the other!",
		"desk": "Walk into the wall\nto climb up it!", "tip": "Pull, pull, pull!"},
	{"id": "bounce", "title": "BOUNCE", "wall": -14.0, "board": 4.15, "start": Vector3(0, 1.0, -7.9),
		"goal": [Vector3(-6.0, LEDGE_H + 0.15, -13.6), Vector3(6.0, 5.8, -11.6)], "ring": Vector3(-2.6, LEDGE_H, -12.6), "guide": Vector3(3.9, LEDGE_H, -12.6),
		"vr": "SLAP the pink mushroom to bounce\nup high. Bounce onto the ledge!",
		"desk": "Jump onto the pink mushroom to bounce.\nBounce onto the ledge!", "tip": "Slap it! BOING!"},
	{"id": "swing", "title": "SWING", "wall": -22.0, "board": 4.2, "start": Vector3(0, LEDGE_H + 0.95, -12.3),
		"goal": [Vector3(-6.0, FAR_H + 0.15, -21.4), Vector3(6.0, 5.8, -17.4)], "ring": Vector3(-2.6, FAR_H, -19.4), "guide": Vector3(3.9, FAR_H, -19.4),
		"vr": "Hold GRIP on the rope and swing over the\ngoo. Let go over the far side!",
		"desk": "Run and JUMP over the goo\nto the far side!", "tip": "Grab, swing, let go!"},
]
## the swing lesson: the goo between the ledge and the far platform, the rope
## (from the roof, its end hooked at the ledge's edge until you grab it)
const GOO_Z := [-17.4, -13.6]
## the pink mushroom's middle (along the room): its edge just into the ledge,
## so there's no gap there for a hand to get stuck in
const CAP_Z := -10.45
const ROPE_AT := Vector3(0, H - 0.05, -16.3)
const ROPE_LEN := 3.4
## the crate area, where you land after the last lesson (or skipping it)
const CRATE_START := Vector3(0, 1.0, -22.8)
## Sprout: its body's middle above its feet, and what it says when you do it
const GUIDE_UP := 0.42
const CHEERS := ["Nice!", "Great job!", "Awesome!", "You got it!", "Wow!"]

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
## (P2) since when a name's looked at (-1: none is), which, and what it is
var looking := -1.0
var looked_name := ""
var is_gibberish := false
var wait_plate: MeshInstance3D
var no_label: Label3D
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
## V2.0.1: which lesson you're on (in "lessons"), their goal rings, the tutorial
## rope (its number in Ropes), colliders that aren't boxes, the goo's look
var lesson := -1
var markers: Array = []
var tut_rope := -1
var extra_cols := PackedInt32Array()
var lessons_done := 0
var goo_resets := 0
## Sprout: its node, parts and where it is / is going
var guide: Node3D
var guide_body: Node3D
var guide_eyes: Node3D
var guide_mouth: Node3D
var guide_hands: Array = []
var guide_bubble: Label3D
var guide_from := Vector3.ZERO
var guide_to := Vector3.ZERO
var guide_hop := -1.0
var guide_wave := -1.0
var guide_talk := -1.0
var guide_blink := 2.0
## when Sprout gives the next lesson's tip (after cheering the last one)
var next_tip := -1.0
var grass_mat: Material
## the rope's post (shown at the SWING lesson) and its end moving onto the peg
var hook_post: Node3D
var hook_from := Vector3.ZERO
var hook_t0 := -1.0


func setup(p_main) -> void:
	main = p_main
	player = main.player
	phys = main.level.phys
	sfx = main.sfx
	font = main.fonts["bold"]
	btn_shader = Shader.new()
	btn_shader.code = GameUI.BTN_SHADER
	voice = AudioStreamPlayer.new()
	voice.bus = "Sfx"
	voice.stream = MissingSound.of(VOICE)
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
	lesson = -1
	lessons_done = 0
	goo_resets = 0
	_build_room()
	_build_void()
	_snow(true)
	player.needs_spawn = false
	_move_to(ROOM + Vector3(0, FALL_Y, FALL_Z))
	NameCheck.read_ahead()
	print("Tutorial started")


## Straight to the island (SKIP TUTORIAL).
func skip() -> void:
	_finish()
	main.blink()
	player.needs_spawn = true
	print("Tutorial skipped")


func _finish() -> void:
	active = false
	NameCheck.forget()
	phase = ""
	main.profile.set_value("tutorial", "done", true)
	main.profile.set_value("tutorial", "version", VERSION)
	main.profile.save(main.profile_path)
	_free_room()
	_free_car()
	if void_ball:
		void_ball.queue_free()
		void_ball = null
	_snow(false)
	lesson = -1
	player.room_mode = false
	player.pinned = false
	if main.wardrobe.guide:
		main.wardrobe.guide = false


# ===================================================================== build

static func _tex_mat(path: String, per_m: float, flat: bool) -> StandardMaterial3D:
	var m := Level.unshaded(Color.WHITE) if flat else Level.lambert(Color.WHITE)
	m.albedo_texture = MissingTexture.of(path)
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
	for l in LESSONS:
		walls.append(_wall(l["id"], l["wall"] - WALL_T * 0.5, space))
	_build_course()
	_build_guide()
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
			name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			for r in range(KEYS.size()):
				var row: String = KEYS[r]
				var y := 1.35 - r * PITCH
				var x0 := -(row.length() - 1) * PITCH / 2.0
				for c in range(row.length()):
					_btn(f, "K:" + row[c], row[c], Vector2(x0 + c * PITCH, y), Vector2(KEY, KEY), Color("#e9d9ff"))
			_btn(f, "DEL", "DEL", Vector2((KEYS[3].length() - 1) * PITCH / 2.0 + PITCH * 1.25, 1.35 - 3 * PITCH),
				Vector2(KEY * 1.9, KEY), Color("#ffa94d"))
			_btn(f, "ENTER", "ENTER", Vector2(0, 1.35 - 4 * PITCH - 0.02), Vector2(PITCH * 5, KEY), Color("#51cf66"))
			# (P2) while a name's looked at, and when it was gibberish
			wait_plate = Announcement.plate(Vector2(1.06, 0.19), 0.045, Color("#2a1640"))
			wait_plate.position = Vector3(0, 1.35 - 1.6 * PITCH, 0.015 + BTN_D + 0.03)
			wait_plate.visible = false
			f.add_child(wait_plate)
			_text(wait_plate, NameCheck.WAIT_TEXT, 0.0014, Vector3(0, 0, 0.004), Color("#fff7ec"))
			no_label = _text(f, NameCheck.NO_TEXT, 0.00125, Vector3(0, 1.475, 0.03), NameCheck.RED)
			no_label.visible = false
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
		_:
			for i in range(LESSONS.size()):
				if LESSONS[i]["id"] == id:
					_lesson_board(f, i)
	return w


## A lesson's sign: LESSON n OF 5, its name, what to do, how far you are (a dot
## each, green when done), and SKIP LESSON.
func _lesson_board(f: Node3D, i: int) -> void:
	var l: Dictionary = LESSONS[i]
	var y: float = l["board"]
	_board(f, Vector2(0, y), Vector2(3.0, 1.45))
	_text(f, "LESSON %d OF %d" % [i + 1, LESSONS.size()], 0.0022, Vector3(0, y + 0.56, 0.03), Color("#c9b8ff"))
	_text(f, l["title"], 0.0058, Vector3(0, y + 0.3, 0.03), Color("#ffd166"))
	var how := _text(f, l["desk"] if main.mode == "desktop" else l["vr"], 0.0021, Vector3(0, y - 0.1, 0.03), Color("#fff7ec"))
	how.width = 1300
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for k in range(LESSONS.size()):
		var dot := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.05
		cm.height = 0.02
		cm.radial_segments = 12
		dot.mesh = cm
		dot.rotation.x = PI * 0.5
		dot.position = Vector3(-1.3 + k * 0.16, y - 0.55, 0.025)
		var c := Color("#51cf66") if k < i else (Color("#ffd166") if k == i else Color("#5a4a7a"))
		dot.material_override = Level.unshaded(c)
		f.add_child(dot)
	_btn(f, "SKIP_" + l["id"], "SKIP LESSON", Vector2(1.05, y - 0.55), Vector2(0.7, 0.18), Color("#ff9f43"))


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


## A block of wood across the room (z0..z1, from the floor up to `top`), with
## darker trim on its top edges; solid.
func _block(z0: float, z1: float, top: float, mat: Material, trim: Material) -> void:
	_solid(room, Vector3(0, top * 0.5, (z0 + z1) * 0.5), Vector3(W, top, absf(z1 - z0)), mat, "wood")
	# grass on top
	var turf := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(W, 0.05, absf(z1 - z0) + 0.04)
	turf.mesh = tb
	turf.material_override = grass_mat
	turf.position = Vector3(0, top + 0.012, (z0 + z1) * 0.5)
	room.add_child(turf)
	for z in [z0, z1]:
		var e := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(W, 0.08, 0.08)
		e.mesh = bm
		e.material_override = trim
		e.position = Vector3(0, top - 0.03, z)
		room.add_child(e)


## The lessons' course: the step, the climbing block (with holds), the pink
## mushroom and the high ledge, the goo, the far platform and the rope.
func _build_course() -> void:
	grass_mat = _tex_mat(GRASS, 0.5, false)
	var wood := _tex_mat(WOOD, 1.2, false)
	var trim := Level.lambert(Color("#4a2f1c"))
	# JUMP: a step across the room
	_block(0.8, 2.6, STEP_H, wood, trim)
	# CLIMB: a tall block with colored holds on its face
	_block(-5.6, -3.4, BLOCK_H, wood, trim)
	var hold_cols := [Color("#ff6b9a"), Color("#ffd166"), Color("#5ec8ff"), Color("#7bed9f"), Color("#c59bff")]
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in range(22):
		var hold := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.12
		sm.radial_segments = 8
		sm.rings = 4
		hold.mesh = sm
		hold.material_override = Level.lambert(hold_cols[i % hold_cols.size()])
		hold.position = Vector3(rng.randf_range(-W * 0.5 + 0.6, W * 0.5 - 0.6), rng.randf_range(0.35, BLOCK_H - 0.25), -3.4 + 0.03)
		hold.rotation.x = PI * 0.5
		room.add_child(hold)
	# BOUNCE: a pink mushroom, and the high ledge it bounces you onto
	# (right against the ledge: bounce up beside it and grab its top, or off
	# the mushroom's far side, which throws you onto it)
	var cap_at := Vector3(0, 0.3, CAP_Z)
	extra_cols.append(phys.add_ellipsoid(ROOM + cap_at, Vector3(1.2, 0.45, 1.2), "shroom", 1.0))
	# (its stem: a ball under the cap, no higher than the cap's rim)
	extra_cols.append(phys.add_capsule(ROOM + Vector3(0, -0.26, CAP_Z), ROOM + Vector3(0, -0.25, CAP_Z), 0.55, "cap"))
	var stem := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.62
	cm.height = 0.36
	stem.mesh = cm
	stem.material_override = Level.lambert(Color("#f6e9d3"))
	stem.position = Vector3(0, 0.16, CAP_Z)
	room.add_child(stem)
	var cap := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 1.0
	dome.is_hemisphere = true
	dome.radial_segments = 28
	dome.rings = 8
	cap.mesh = dome
	cap.material_override = Level.lambert(Color("#ff5fa8"))
	cap.scale = Vector3(1.21, 0.46, 1.21)
	cap.position = cap_at
	room.add_child(cap)
	var spot_mat := Level.lambert(Color("#fff7f0"))
	for i in range(9):
		var a := float(i) / 9.0 * TAU + 0.3
		var r := 0.0 if i == 8 else 0.72 + 0.12 * float(i % 2)
		var y := 0.45 * sqrt(maxf(0.0, 1.0 - (r / 1.2) * (r / 1.2)))
		var sp := MeshInstance3D.new()
		var ss := SphereMesh.new()
		ss.radius = 0.14
		ss.height = 0.06
		sp.mesh = ss
		sp.material_override = spot_mat
		sp.position = cap_at + Vector3(cos(a) * r, y, sin(a) * r)
		room.add_child(sp)
	_block(-13.6, -11.6, LEDGE_H, wood, trim)
	# SWING: the goo (fall in: back to the ledge), the far platform, the rope
	var goo := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(W, 0.06, absf(GOO_Z[1] - GOO_Z[0]))
	goo.mesh = gb
	var gm := ShaderMaterial.new()
	var gsh := Shader.new()
	gsh.code = GOO_SHADER
	gm.shader = gsh
	goo.material_override = gm
	goo.position = Vector3(0, 0.03, (GOO_Z[0] + GOO_Z[1]) * 0.5)
	room.add_child(goo)
	_block(-21.4, -17.4, FAR_H, wood, trim)
	var hook := _hook_at()
	# (it hangs behind the BOUNCE wall until the SWING lesson, then swings up
	# onto the post's peg)
	tut_rope = main.ropes.add_rope(ROOM + ROPE_AT, ROPE_LEN)
	main.ropes.hooks.clear()
	hook_t0 = -1.0
	# a wooden post with a peg, holding the rope's end at the ledge
	hook_post = Node3D.new()
	hook_post.visible = false
	room.add_child(hook_post)
	var post := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 0.05
	pc.bottom_radius = 0.06
	pc.height = hook.y - LEDGE_H + 0.15
	post.mesh = pc
	post.material_override = trim
	post.position = Vector3(0.32, LEDGE_H + pc.height * 0.5, hook.z + 0.1)
	hook_post.add_child(post)
	var peg := MeshInstance3D.new()
	var pg := CylinderMesh.new()
	pg.top_radius = 0.03
	pg.bottom_radius = 0.03
	pg.height = 0.32
	peg.mesh = pg
	peg.material_override = trim
	peg.rotation.z = PI * 0.5
	peg.position = Vector3(0.17, hook.y + 0.02, hook.z + 0.1)
	hook_post.add_child(peg)
	# the goal rings
	markers.clear()
	for l in LESSONS:
		markers.append(_marker(l["ring"]))


const GOO_SHADER := """
shader_type spatial;
render_mode unshaded;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float t = TIME * 0.7;
	float a = sin(wp.x * 2.1 + t * 1.3) * sin(wp.z * 1.7 - t) + sin((wp.x - wp.z) * 3.3 + t * 2.0) * 0.5;
	vec3 c = mix(vec3(0.05, 0.004, 0.09), vec3(0.16, 0.6, 0.05), smoothstep(-0.7, 1.0, a) * 0.7);
	c += vec3(0.45, 0.9, 0.25) * smoothstep(0.6, 1.1, a) * 0.6;
	ALBEDO = c;
}
"""


## Where the rope's end waits (room coordinates): over the ledge's edge, the
## rope straight from the roof.
static func _hook_at() -> Vector3:
	var dz := GOO_Z[1] - ROPE_AT.z
	return Vector3(ROPE_AT.x, ROPE_AT.y - sqrt(ROPE_LEN * ROPE_LEN - dz * dz), GOO_Z[1])


## The rope's end swings up onto the post's peg (from wherever it is now).
func _hook_rope() -> void:
	if tut_rope < 0 or main.ropes.swing_rope == tut_rope:
		return
	if hook_post:
		hook_post.visible = true
	var p: PackedVector3Array = main.ropes.pts[tut_rope]
	hook_from = p[p.size() - 1]
	hook_t0 = clock


## (screenshots and the self-test) the rope on its peg right away, straight.
func hook_now() -> void:
	if tut_rope < 0:
		return
	if hook_post:
		hook_post.visible = true
	hook_t0 = -1.0
	var a := ROOM + ROPE_AT
	var e := ROOM + _hook_at()
	var p := PackedVector3Array()
	for i in range(Ropes.SEGS + 1):
		p.append(a.lerp(e, float(i) / Ropes.SEGS))
	main.ropes.pts[tut_rope] = p
	main.ropes.old[tut_rope] = p.duplicate()
	main.ropes.hooks = [[tut_rope, ROPE_LEN, e]]
	main.ropes._draw()


## Moving the rope's end up onto the peg (an arc, about a second).
func _hook_step(now: float) -> void:
	if hook_t0 < 0.0 or tut_rope < 0:
		return
	if main.ropes.swing_rope == tut_rope:
		hook_t0 = -1.0
		return
	var k := clampf((now - hook_t0) / 1.0, 0.0, 1.0)
	var e := ROOM + _hook_at()
	var s := k * k * (3.0 - 2.0 * k)
	main.ropes.hooks = [[tut_rope, ROPE_LEN, hook_from.lerp(e, s) + Vector3(0, sin(s * PI) * 0.4, 0)]]
	if k >= 1.0:
		hook_t0 = -1.0


## A glowing ring on a goal, with a soft column of light over it.
func _marker(at: Vector3) -> Dictionary:
	var node := Node3D.new()
	room.add_child(node)
	node.position = at + Vector3(0, 0.03, 0)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.6
	tm.outer_radius = 0.78
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	var rmat := Level.unshaded(Color("#ffd166"))
	ring.material_override = rmat
	node.add_child(ring)
	var beam := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.6
	bc.bottom_radius = 0.72
	bc.height = 1.4
	bc.cap_top = false
	bc.cap_bottom = false
	beam.mesh = bc
	var bmat := Level.unshaded(Color(1.0, 0.85, 0.4, 0.16))
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = bmat
	beam.position.y = 0.7
	node.add_child(beam)
	return {"node": node, "ring": ring, "rmat": rmat, "beam": beam, "bmat": bmat, "done": -1.0}


## Sprout: a little yellow fuzz with a leaf on its head, who hops along ahead
## of you, waves and says what to do.
func _build_guide() -> void:
	var meshes: Dictionary = main.level.meshes
	guide = Node3D.new()
	room.add_child(guide)
	guide_body = Node3D.new()
	guide.add_child(guide_body)
	guide_body.position.y = GUIDE_UP
	var color := Color("#ffd23f")
	var vc := Level.lambert(Color.WHITE, true)
	var body := MeshInstance3D.new()
	body.mesh = meshes.get("bot_body")
	body.material_override = Level.fur(color)
	guide_body.add_child(body)
	guide_eyes = MeshInstance3D.new()
	(guide_eyes as MeshInstance3D).mesh = meshes.get("bot_eyes")
	(guide_eyes as MeshInstance3D).material_override = vc
	guide_eyes.position = FuzzModel.EYES_AT
	guide_body.add_child(guide_eyes)
	if meshes.has("fuzz_mouth"):
		guide_mouth = MeshInstance3D.new()
		(guide_mouth as MeshInstance3D).mesh = meshes["fuzz_mouth"]
		(guide_mouth as MeshInstance3D).material_override = vc
		guide_mouth.position = FuzzModel.MOUTH_AT
		guide_body.add_child(guide_mouth)
	if meshes.has("hatonly_leaf"):
		var hat := MeshInstance3D.new()
		Level.put_hat(hat, meshes["hatonly_leaf"], vc)
		guide_body.add_child(hat)
	guide_hands.clear()
	var hm := Level.lambert(color * 0.78)
	for i in range(2):
		var h := MeshInstance3D.new()
		h.mesh = meshes.get("bot_hand")
		h.material_override = hm
		guide.add_child(h)
		guide_hands.append(h)
	guide_bubble = Label3D.new()
	guide_bubble.font = font
	guide_bubble.font_size = 64
	guide_bubble.pixel_size = 0.0028
	guide_bubble.outline_size = 14
	guide_bubble.outline_modulate = Color(0.1, 0.06, 0.18, 0.9)
	guide_bubble.modulate = Color("#fff7ec")
	guide_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	guide_bubble.position.y = GUIDE_UP + 0.78
	guide.add_child(guide_bubble)
	var tag := Label3D.new()
	tag.font = font
	tag.font_size = 48
	tag.pixel_size = 0.0018
	tag.outline_size = 10
	tag.outline_modulate = Color(0.1, 0.06, 0.18, 0.85)
	tag.modulate = Color("#ffd166")
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.text = "SPROUT"
	tag.position.y = GUIDE_UP + 0.56
	guide.add_child(tag)
	var first: float = WALL_Z["name"] if not main.has_saved_name else WALL_Z["choice"]
	guide_to = Vector3(3.7, 0.0, first + 0.9)
	guide_from = guide_to
	guide.position = guide_to
	guide_hop = -1.0
	say("Hi! I'm Sprout!")


## A board in the V2.0 look: a glowing rim and a gradient face.
func _board(f: Node3D, at: Vector2, size: Vector2) -> void:
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y, 0.03)
	back.mesh = bm
	var face := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GameUI.PANEL_SHADER
	face.shader = sh
	face.set_shader_parameter("color", Color("#1c1034"))
	face.set_shader_parameter("size", size)
	back.material_override = face
	back.position = Vector3(at.x, at.y, 0.0)
	f.add_child(back)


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
	l.set_meta("room", size.x * 0.88)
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
	for i in extra_cols:
		phys.park(i)
	extra_cols.clear()
	if tut_rope >= 0:
		main.ropes.hooks.clear()
		main.ropes.remove_rope(tut_rope)
		tut_rope = -1
	markers.clear()
	guide = null
	guide_hands.clear()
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
	if looking >= 0.0:
		if now - looking >= NameCheck.LOOKS and NameCheck.done():
			_looked()
	else:
		_pokes(now)
	for w in walls.duplicate() + [front, crate]:
		if not (w as Dictionary).is_empty():
			_wall_step(w, now)
	match phase:
		"lessons":
			_lesson_step()
		"car":
			_car_step(dt)
		"drop":
			_drop_step()
	_guide_step(dt, now)
	_markers_step(now)
	_hook_step(now)
	# (fell out somehow before the elevator: back in, where you were)
	if phase in ["fall", "walls", "lessons", "wardrobe", "start"] and player.head.y < ROOM.y - 6.0:
		if phase == "lessons":
			_move_to(ROOM + LESSONS[lesson]["start"])
		elif phase in ["wardrobe", "start"] and lessons_done > 0:
			_move_to(ROOM + CRATE_START)
		else:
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


## (P2) The keyboard's gray, and nothing works.
func _gray(on: bool) -> void:
	for id in buttons:
		if (id.begins_with("K:") or id == "DEL" or id == "ENTER") and is_instance_valid(buttons[id]["frame"]):
			(buttons[id]["mat"] as ShaderMaterial).set_shader_parameter("color", NameCheck.GRAY if on else buttons[id]["base"])


## (P2) A second after ENTER: the name's yours, or it was gibberish.
func _looked() -> void:
	looking = -1.0
	wait_plate.visible = false
	_gray(false)
	var bad := NameCheck.rude(looked_name)
	if is_gibberish or bad or NameCheck.gibberish(looked_name):
		is_gibberish = false
		no_label.text = NameCheck.RUDE_TEXT if bad else NameCheck.NO_TEXT
		no_label.visible = true
		sfx.no()
		return
	NameCheck.forget()
	player.pname = looked_name
	main.save_profile()
	_open(_find("name"))


func press(id: String) -> void:
	presses += 1
	if looking >= 0.0:
		return
	if no_label and is_instance_valid(no_label):
		no_label.visible = false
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
			looking = clock
			looked_name = nm
			NameCheck.read_ahead()
			wait_plate.visible = true
			_gray(true)
		"OK":
			main.save_profile()
			_open(_find("color"))
		"CONTINUE":
			_open(_find("choice"))
			phase = "lessons"
			lesson = 0
			_lesson_begin()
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
			elif id.begins_with("SKIP_") and phase == "lessons" and LESSONS[lesson]["id"] == id.substr(5):
				_lesson_done(true)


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
	say("Press START!")


# ============================================================== the lessons

## Your head in room coordinates.
func _head_local() -> Vector3:
	return player.head - ROOM


## A lesson starts: Sprout hops to it and says what to do; its ring lights up.
func _lesson_begin() -> void:
	var l: Dictionary = LESSONS[lesson]
	_guide_go(l["guide"])
	say(l["tip"])
	if l["id"] == "swing":
		_hook_rope()


## Is your head in this lesson's goal (and, for the swing, off the rope)?
func _lesson_step() -> void:
	var l: Dictionary = LESSONS[lesson]
	var h := _head_local()
	var lo: Vector3 = l["goal"][0]
	var hi: Vector3 = l["goal"][1]
	if l["id"] == "swing":
		# the rope lets go of its hook once you hold it
		if tut_rope >= 0 and main.ropes.swing_rope == tut_rope:
			main.ropes.hooks.clear()
		# in the goo: back to the ledge
		if h.z < GOO_Z[1] and h.z > GOO_Z[0] and h.y < 1.5 and not player.rope_on:
			goo_resets += 1
			_move_to(ROOM + l["start"])
			_hook_rope()
			say("Oops! Try again!")
			sfx._play2d("boing", 0.5, 0.7)
			return
		if player.rope_on:
			return
	if h.x >= lo.x and h.x <= hi.x and h.y >= lo.y and h.y <= hi.y and h.z >= lo.z and h.z <= hi.z:
		_lesson_done(false)


## Done (or skipped): its wall shakes and sinks, its ring goes green, and on to
## the next one (skipping puts you at the next one's start).
func _lesson_done(skipped: bool) -> void:
	var l: Dictionary = LESSONS[lesson]
	_open(_find(l["id"]))
	if lesson < markers.size():
		(markers[lesson] as Dictionary)["done"] = clock
		(markers[lesson]["rmat"] as StandardMaterial3D).albedo_color = Color("#51cf66")
	if not skipped:
		lessons_done += 1
		sfx._play2d("orb", 0.6, 1.2)
		main.fx.burst(ROOM + (l["ring"] as Vector3) + Vector3(0, 0.4, 0), Color("#ffd166"), 22, 3.2, 0.8)
		say(CHEERS[lesson % CHEERS.size()])
	lesson += 1
	next_tip = -1.0
	if lesson >= LESSONS.size():
		phase = "wardrobe"
		if skipped:
			_move_to(ROOM + CRATE_START)
		else:
			sfx._play2d("fanfare_win", 0.4)
		_guide_go(Vector3(1.5, 0.0, CRATE_Z + 0.4))
		say("Now pick your look!")
		return
	if skipped:
		_move_to(ROOM + LESSONS[lesson]["start"])
		_lesson_begin()
	else:
		# (a moment for the cheer, then the next tip)
		next_tip = clock + 1.1


## (screenshots and the self-test) every lesson done at once, walls gone.
func lessons_now_done() -> void:
	for l in LESSONS:
		remove_now(_find(l["id"]))
	for m in markers:
		(m["node"] as Node3D).visible = false
	lesson = LESSONS.size()
	phase = "wardrobe"
	_guide_go(Vector3(1.5, 0.0, CRATE_Z + 0.4))
	say("Now pick your look!")


## The rings pulse (the one you're on glows); a done one grows and fades away.
func _markers_step(now: float) -> void:
	if next_tip >= 0.0 and now >= next_tip:
		next_tip = -1.0
		if phase == "lessons":
			_lesson_begin()
	for i in range(markers.size()):
		var m: Dictionary = markers[i]
		var node: Node3D = m["node"]
		if not is_instance_valid(node):
			continue
		var d: float = m["done"]
		if d >= 0.0:
			var k := clampf((now - d) / 0.9, 0.0, 1.0)
			node.scale = Vector3.ONE * maxf(0.001, (1.0 + 0.4 * k) * (1.0 - k))
			node.visible = k < 1.0
			continue
		var on := phase == "lessons" and i == lesson
		var p := 1.0 + 0.08 * sin(now * 4.0)
		(m["ring"] as Node3D).scale = Vector3(p, 1.0, p)
		(m["bmat"] as StandardMaterial3D).albedo_color.a = (0.16 + 0.06 * sin(now * 3.0)) if on else 0.04
		(m["rmat"] as StandardMaterial3D).albedo_color = Color("#ffd166") if on else Color("#7d6e52")


# ================================================================== Sprout

## Sprout says something (a bubble over its head, its mouth moving, a wave).
func say(text: String) -> void:
	if guide_bubble == null or not is_instance_valid(guide_bubble):
		return
	guide_bubble.text = text
	guide_talk = clock
	guide_wave = clock


## Sprout hops over to a spot (room coordinates, its feet).
func _guide_go(to: Vector3) -> void:
	if guide == null or not is_instance_valid(guide):
		return
	guide_from = guide.position
	guide_to = to
	guide_hop = clock


func _guide_step(dt: float, now: float) -> void:
	if guide == null or not is_instance_valid(guide):
		return
	# hopping over (an arc), or standing, bobbing
	var pos := guide_to
	var squash := 1.0
	if guide_hop >= 0.0:
		var d := guide_from.distance_to(guide_to)
		var dur := clampf(0.35 + d * 0.06, 0.45, 1.2)
		var k := clampf((now - guide_hop) / dur, 0.0, 1.0)
		pos = guide_from.lerp(guide_to, k) + Vector3(0, sin(k * PI) * (0.5 + d * 0.08), 0)
		squash = 1.0 + 0.12 * sin(k * PI)
		if k >= 1.0:
			guide_hop = -1.0
	guide.position = pos
	var bob := absf(sin(now * 3.2)) * 0.06
	guide_body.position.y = GUIDE_UP + bob
	guide_body.scale = guide_body.scale.lerp(Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash)), 1.0 - exp(-dt * 12.0))
	# turned toward you
	var to_you := player.head - guide.global_position
	guide.rotation.y = lerp_angle(guide.rotation.y, atan2(to_you.x, to_you.z), 1.0 - exp(-dt * 4.0))
	# blinking
	if now > guide_blink:
		guide_blink = now + randf_range(2.0, 4.5)
	var shut := now > guide_blink - 0.12
	guide_eyes.scale = Vector3(1.0, 0.12 if shut else 1.0, 1.0)
	# talking: the mouth opens and shuts for a moment
	if guide_mouth:
		var talking := guide_talk >= 0.0 and now - guide_talk < 1.3
		var open := (0.5 + 0.5 * sin(now * 18.0)) if talking else 0.0
		guide_mouth.scale = Vector3(1.0, 1.0 + open * 1.4, 1.0)
	# paws by its sides; the right one waves for a bit when it says something
	var waving := guide_wave >= 0.0 and now - guide_wave < 1.6
	for i in range(guide_hands.size()):
		var hnd: Node3D = guide_hands[i]
		var sx := -1.0 if i == 0 else 1.0
		var hp := Vector3(sx * 0.44, GUIDE_UP - 0.08 + bob, 0.12)
		var hb := Basis.IDENTITY
		if waving and i == 1:
			hp = Vector3(0.5, GUIDE_UP + 0.42 + bob, 0.05)
			hb = Basis(Vector3.FORWARD, -0.5 + sin(now * 9.0) * 0.45) * Basis(Vector3.RIGHT, -PI * 0.5)
		hnd.transform = Transform3D(hb, hp)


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
	say("Bye! Have fun!")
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
	var sp: Vector3 = main.level.drop_spot()
	var out := Vector3(at.x, at.y, ROOM.z + FRONT_Z - 4.0)
	path = [at, out, Vector3(sp.x, at.y, sp.z + 22.0), Vector3(sp.x, main.ground_y(sp.x, sp.z) + DROP_ABOVE, sp.z)]
	# (build 89: over the mushroom house, then straight down in front of it)
	path.insert(3, Vector3(sp.x, 18.0, sp.z + 1.5))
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
