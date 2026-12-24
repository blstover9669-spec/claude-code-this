class_name CraftBuild
extends Node3D
## (build 96) In ShroomCraft: breaking blocks, placing them, and the inventory.
##  TRIGGER  hold it: the block that hand points at breaks, and it's yours
##  GRIP     squeeze it: the block you picked goes where that hand points
##  Y        the inventory, on your left hand: ten slots with the blocks you
##           have (a kind shows up with your first one, and at 0 its slot is
##           empty again); touch one with your right hand to pick it
## On a computer: click breaks, right click places, Y is the inventory (click
## the one you want).
## What you're about to place shows in your right hand.

## how far a hand reaches (meters; on a computer: from your eyes)
const REACH := 2.7
const REACH_DESK := 3.2
## how long a block takes to break: -, grass, dirt, stone, wood, leaves
const TIME := [1.0, 0.50, 0.45, 0.95, 0.75, 0.22]
const REST := 0.12
const BITS := [Color.WHITE, Color("#6cb950"), Color("#9a6642"), Color("#9a98a4"), Color("#7d5937"), Color("#4da246")]
## the inventory's slots: two rows of five (all of them in reach of a hand)
const SLOTS := 10
const ROW := 5
const SLOT := 0.074
const SLOT_GAP := 0.084
const PANEL_SIZE := Vector2(0.445, 0.265)
const PICKED := Color("#ffe066")
const EDGE := Color("#565b68")

const OVER_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
// when each pixel cracks (0 to 1), how broken it is, and the line round it
uniform sampler2D cracks : filter_nearest;
uniform float broken = 0.0;
uniform vec4 rim = vec4(0.0, 0.0, 0.0, 0.8);
varying vec3 p;
varying vec3 n;
void vertex() {
	p = VERTEX / 0.6 + 0.5;
	n = abs(NORMAL);
}
void fragment() {
	vec2 uv = n.y > 0.5 ? p.xz : (n.x > 0.5 ? vec2(p.z, 1.0 - p.y) : vec2(p.x, 1.0 - p.y));
	vec2 e = min(uv, 1.0 - uv);
	float edge = min(e.x, e.y);
	float line = 1.0 - smoothstep(0.022, 0.022 + max(fwidth(edge), 1e-4) * 1.5, edge);
	float crack = step(texture(cracks, clamp(uv, 0.0, 0.999)).r + 0.002, broken);
	ALBEDO = mix(vec3(0.0), rim.rgb, step(crack * 0.62, line * rim.a));
	ALPHA = max(line * rim.a, crack * 0.62);
}
"""

var main
var craft: ShroomCraft
var player: VRPlayer
var sfx: Sfx
## the line round the block each hand points at, and its cracks
var over: Array[MeshInstance3D] = []
var over_mat: Array[ShaderMaterial] = []
var over_a := [0.0, 0.0]
## what each hand points at: {c, n, d}
var hit := [{}, {}]
var trig_was := [false, false]
var grip_was := [false, false]
## this squeeze of the trigger (the grip) breaks (places) blocks: a FLY or
## PLATFORMS that's on leaves it alone
var breaks := [false, false]
var puts := [false, false]
## what's being broken, for how long already, and when it last made a sound
var dig := [Vector3i(0, -1, 0), Vector3i(0, -1, 0)]
var dig_t := [0.0, 0.0]
var dig_said := [0.0, 0.0]
var rest := [0.0, 0.0]
var was_local := [Vector3.ZERO, Vector3.ZERO]
var calm := [0.0, 0.0]
## the inventory
var open := false
var panel: Node3D
var slots: Array = []
var y_was := false
var y_combo := false
var presses := 0
var pic_mat: ShaderMaterial
var held_words: Label3D
var in_hand: MeshInstance3D
var in_hand_kind := 0
var hint_at := -1.0
var said_at := -99.0
var broken_n := 0
var placed_n := 0
## (self-test, and a computer's keys) controls from here instead: "0:by_button", "1:trigger", ...
var fake := {}
var test_aim := [Vector3.ZERO, Vector3.ZERO]
var fake_hands: Array = []


## A world nobody has been in yet: nothing changed, ten empty slots.
static func fresh(p_seed: int) -> Dictionary:
	var bag := []
	bag.resize(BlockWorld.MOST_KINDS)
	bag.fill(0)
	var bar := []
	bar.resize(SLOTS)
	bar.fill(0)
	return {"seed": p_seed & 0xffff, "edits": {}, "bag": bag, "bar": bar, "held": 0}


## Blocks for you: a kind you didn't have goes into the first empty slot.
static func give(st: Dictionary, id: int, n := 1) -> void:
	st["bag"][id] = int(st["bag"][id]) + n
	if id not in st["bar"]:
		st["bar"][(st["bar"] as Array).find(0)] = id


## One less; at 0 its slot is empty.
static func take(st: Dictionary, id: int) -> void:
	st["bag"][id] = maxi(0, int(st["bag"][id]) - 1)
	if int(st["bag"][id]) == 0 and id in st["bar"]:
		st["bar"][(st["bar"] as Array).find(id)] = 0


func setup(p_craft: ShroomCraft) -> void:
	craft = p_craft
	main = craft.main
	player = craft.player
	sfx = craft.sfx


# ================================================================ the controls

func _pressed(side: int, action: StringName) -> bool:
	var k := "%d:%s" % [side, action]
	if fake.has(k):
		return bool(fake[k])
	var c: XRController3D = player.hands[side].controller
	return c != null and c.is_button_pressed(action)


func _amount(side: int, action: StringName) -> float:
	var k := "%d:%s" % [side, action]
	if fake.has(k):
		return float(fake[k])
	var c: XRController3D = player.hands[side].controller
	return c.get_float(action) if c != null else 0.0


## A computer's: click, right click, the Y key.
static func keys(left: bool, right: bool, y: bool) -> Dictionary:
	return {"0:by_button": y, "0:ax_button": false, "1:ax_button": false, "1:by_button": false,
		"0:trigger": 0.0, "0:grip": 0.0, "1:trigger": 1.0 if left else 0.0, "1:grip": 1.0 if right else 0.0}


func _desktop() -> bool:
	return main.mode == "desktop"


func _hand(side: int) -> Vector3:
	return fake_hands[side] if fake_hands.size() == 2 else player.hands[side].pos


func _from(side: int) -> Vector3:
	return player.head if _desktop() else _hand(side)


func _aim(side: int) -> Vector3:
	if test_aim[side] != Vector3.ZERO:
		return (test_aim[side] as Vector3).normalized()
	if _desktop():
		return (player.head_basis * Vector3(0, 0, -1)).normalized()
	var tracker := XRServer.get_tracker(VRPlayer.TRACKERS[side]) as XRPositionalTracker
	if tracker:
		var pose := tracker.get_pose(&"aim")
		if pose != null and pose.has_tracking_data:
			return (player.rig_basis * pose.get_adjusted_transform().basis * Vector3(0, 0, -1)).normalized()
	return (player.hands[side].world_basis * Vector3(0, 0, -1)).normalized()


## Is this hand's trigger (grip) breaking (placing) blocks right now? (The
## menus' FLY and PLATFORMS ask: they're for when you point at nothing.)
func using(side: int, what: String) -> bool:
	return bool(breaks[side]) if what == "trigger" else bool(puts[side])


# =============================================================== in and out

func start() -> void:
	if over.is_empty():
		_make_over()
	for side in range(2):
		trig_was[side] = true
		grip_was[side] = true
		breaks[side] = false
		puts[side] = false
		dig_t[side] = 0.0
		over_a[side] = 0.0
	y_was = true
	y_combo = true
	hint_at = craft.clock + 2.6


func stop() -> void:
	if open:
		set_open(false)
	for side in range(2):
		breaks[side] = false
		puts[side] = false
		hit[side] = {}
	for o in over:
		o.visible = false
	if in_hand:
		in_hand.visible = false


func _make_over() -> void:
	var sh := Shader.new()
	sh.code = OVER_SHADER
	var tex := cracks()
	for side in range(2):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * BlockWorld.B
		mi.mesh = bm
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("cracks", tex)
		m.render_priority = 5
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3.ONE * 1.006
		mi.visible = false
		add_child(mi)
		over.append(mi)
		over_mat.append(m)


## When each pixel of a block cracks: lines that wander out from its middle.
static func cracks() -> ImageTexture:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 96
	var im := Image.create(16, 16, false, Image.FORMAT_L8)
	im.fill(Color.WHITE)
	for k in range(9):
		var p := Vector2(7.5, 7.5)
		var an := TAU * k / 9.0 + rnd.randf_range(-0.25, 0.25)
		for i in range(10):
			var x := int(p.x)
			var y := int(p.y)
			if x < 0 or y < 0 or x > 15 or y > 15:
				break
			var v := 0.04 + 0.92 * minf(1.0, (i + rnd.randf()) / 10.0)
			if v < im.get_pixel(x, y).r:
				im.set_pixel(x, y, Color(v, v, v))
			an += rnd.randf_range(-0.7, 0.7)
			p += Vector2(cos(an), sin(an))
	return ImageTexture.create_from_image(im)


# ============================================================== every frame

func update(dt: float, now: float) -> void:
	_y_step(now)
	if open:
		if not _desktop():
			ModMenu.face_you(panel, player)
		_poke(now)
	for side in range(2):
		_hand_step(side, dt, now)
	_show_in_hand()
	if hint_at >= 0.0 and now >= hint_at:
		hint_at = -1.0
		main.ui.toast("Click: break    Right click: place    Y: inventory" if _desktop() else "Trigger: break    Grip: place    Y: inventory", Color("#dfe3ea"), false, 5.0)


func _hand_step(side: int, dt: float, now: float) -> void:
	var trig := _amount(side, &"trigger") > 0.5
	var grip := _amount(side, &"grip") > 0.6
	var down: bool = trig and not trig_was[side]
	var squeeze: bool = grip and not grip_was[side]
	trig_was[side] = trig
	grip_was[side] = grip
	var h = player.hands[side]
	# (a computer has one pair of eyes: the right hand's)
	var got := {}
	if not (_desktop() and side == 0) and not _at_a_menu(side):
		var from := _from(side)
		var way := _aim(side)
		got = craft.world.ray(from, way, REACH_DESK if _desktop() else REACH)
		if not got.is_empty() and craft.sign_in_the_way(from, way, got["d"]):
			got = {}
	hit[side] = got
	if down:
		breaks[side] = not got.is_empty()
	elif not trig:
		breaks[side] = false
	if squeeze:
		puts[side] = not got.is_empty()
		if puts[side]:
			_place(side, now)
	elif not grip:
		puts[side] = false
	_break_step(side, dt, now)
	# the line round it: always on a computer; in a headset while you use that
	# hand, or while your right hand points quietly at something
	var moved: float = (h.local - (was_local[side] as Vector3)).length() / maxf(dt, 1e-4)
	was_local[side] = h.local
	calm[side] = clampf(float(calm[side]) + (dt if moved < 0.9 and not h.contact else -dt * 4.0), 0.0, 0.35)
	var want: bool = not got.is_empty() and (_desktop() or breaks[side] or puts[side] or (side == 1 and float(calm[side]) > 0.2))
	over_a[side] = move_toward(float(over_a[side]), 1.0 if want else 0.0, dt * (12.0 if want else 8.0))
	var o := over[side]
	o.visible = float(over_a[side]) > 0.01 and (want or o.visible)
	if not got.is_empty():
		o.global_position = craft.world.middle(got["c"])
	if o.visible:
		var id := craft.world.at(dig[side].x, dig[side].y, dig[side].z)
		var on_it: bool = breaks[side] and not got.is_empty() and got["c"] == dig[side]
		over_mat[side].set_shader_parameter("broken", clampf(float(dig_t[side]) / time_of(id), 0.0, 1.0) if on_it else 0.0)
		var c := Color.BLACK.lerp(Color("#cfd8ff"), craft.night)
		over_mat[side].set_shader_parameter("rim", Vector4(c.r, c.g, c.b, 0.8 * float(over_a[side])))


## A hand at the inventory (or any open menu) isn't pointing at blocks.
func _at_a_menu(side: int) -> bool:
	if open and _desktop():
		return true
	for e in main.open_menus():
		var p: Node3D = e[0]
		if int(e[1]) == side or p.global_position.distance_to(_hand(side)) < float(e[2]) + 0.05:
			return true
	return false


# =================================================================== breaking

func _break_step(side: int, dt: float, now: float) -> void:
	var got: Dictionary = hit[side]
	if not breaks[side] or got.is_empty() or now < float(rest[side]):
		dig_t[side] = 0.0
		return
	var c: Vector3i = got["c"]
	if c != dig[side]:
		dig[side] = c
		dig_t[side] = 0.0
		dig_said[side] = -9.0
	var id := craft.world.at(c.x, c.y, c.z)
	if now - float(dig_said[side]) > 0.17:
		dig_said[side] = now
		sfx.tap(BlockWorld.sound_of(id), 0.30, craft.world.middle(c))
		player.haptic(player.hands[side], 0.22, 0.02)
	if c.y <= BlockWorld.BOTTOM:
		# (the bottom of the world stays: you'd fall out)
		return
	dig_t[side] = float(dig_t[side]) + dt
	if float(dig_t[side]) >= time_of(id):
		dig_t[side] = 0.0
		rest[side] = now + REST
		_break(c, side)


func _break(c: Vector3i, side: int) -> void:
	var id := craft.world.at(c.x, c.y, c.z)
	if not craft.change(c, BlockWorld.AIR):
		return
	broken_n += 1
	var bag: Array = craft.here["bag"]
	# (nothing in your hand: this is)
	if int(craft.here["held"]) == 0 or int(bag[int(craft.here["held"])]) <= 0:
		craft.here["held"] = id
	give(craft.here, id)
	player.haptic(player.hands[side], 0.7, 0.05)
	bits(c, id, true)
	craft.tell(c, BlockWorld.AIR, id)
	_paint()


static func time_of(id: int) -> float:
	return TIME[id] if id < BlockWorld.KINDS else 0.5


## A block came or went: its sound, and (broken) bits of it flying.
func bits(c: Vector3i, id: int, broken: bool) -> void:
	var at := craft.world.middle(c)
	sfx.tap(BlockWorld.sound_of(id), 1.0 if broken else 0.8, at)
	if broken:
		main.fx.burst(at, BITS[id] if id < BlockWorld.KINDS else Color.WHITE, 16, 2.0, 0.5)
		if id == BlockWorld.GRASS:
			main.fx.burst(at - Vector3(0, 0.12, 0), BITS[BlockWorld.DIRT], 10, 1.7, 0.5)


# ==================================================================== placing

func _place(side: int, now: float) -> void:
	var bag: Array = craft.here["bag"]
	var id := int(craft.here["held"])
	var got: Dictionary = hit[side]
	if id == 0 or int(bag[id]) <= 0:
		if now - said_at > 2.5:
			said_at = now
			main.ui.toast("Break a block first" if bag.max() == 0 else ("No %s left. Y: pick another block" % BlockWorld.name_of(id).to_lower() if id > 0 else "Y: pick a block"), Color("#ffb3a0"), false, 2.5)
		return
	var c: Vector3i = (got["c"] as Vector3i) + (got["n"] as Vector3i)
	if got["n"] == Vector3i.ZERO or craft.world.at(c.x, c.y, c.z) != BlockWorld.AIR or somebody_in(c) or craft.sign_at(c) or not craft.change(c, id):
		player.haptic(player.hands[side], 0.15, 0.02)
		return
	placed_n += 1
	take(craft.here, id)
	player.haptic(player.hands[side], 0.5, 0.04)
	bits(c, id, false)
	craft.tell(c, id, 0)
	_paint()


## Is someone's head where that block would go? (Yours, or anyone's.)
func somebody_in(c: Vector3i) -> bool:
	var mid := craft.world.middle(c)
	var who := [[player.head, VRPlayer.HEAD_R]]
	if _desktop():
		who.append([player.desk_body, VRPlayer.DESK_R])
	for s in main.net.avatars:
		var a: RemoteAvatar = main.net.avatars[s]
		if a.visible:
			who.append([a.sph_pos[0], VRPlayer.HEAD_R])
	for w in who:
		var d := ((w[0] as Vector3) - mid).abs() - Vector3.ONE * BlockWorld.B * 0.5
		if d.max(Vector3.ZERO).length() < float(w[1]) + 0.02:
			return true
	return false


## What you're about to place, small, in your right hand.
func _show_in_hand() -> void:
	var id := int(craft.here["held"])
	var some: bool = id > 0 and int(craft.here["bag"][id]) > 0
	if in_hand == null:
		if not some:
			return
		in_hand = MeshInstance3D.new()
		in_hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		in_hand.material_override = craft.mat
		player.hands[1].node.add_child(in_hand)
		var b := Basis.from_euler(Vector3(0.35, 0.6, 0.0)).scaled(Vector3.ONE * (0.085 / BlockWorld.B))
		in_hand.transform = Transform3D(b, Vector3(0.0, 0.045, -0.115) - b * (Vector3.ONE * BlockWorld.B * 0.5))
	if some and id != in_hand_kind:
		in_hand_kind = id
		in_hand.mesh = cube(id)
	in_hand.visible = some


## One block by itself.
static func cube(id: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for f in range(6):
		var pic := BlockWorld.pic_of(id, f)
		var k := v.size()
		for q in BlockWorld.CORNER[f]:
			v.append(Vector3(q) * BlockWorld.B)
			c.append(Color(1.0, f / 8.0, pic / 8.0))
		idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# =============================================================== the inventory

## A tap of Y opens or closes it (not Y with A, B or X: those are other menus).
func _y_step(_now: float) -> void:
	var y := _pressed(0, &"by_button")
	if y and (_pressed(1, &"ax_button") or _pressed(1, &"by_button") or _pressed(0, &"ax_button")):
		y_combo = true
	if not y and y_was:
		if not y_combo:
			set_open(not open)
		y_combo = false
	y_was = y


func set_open(v: bool) -> void:
	if v:
		for o in [main.console, main.budget, main.testing, main.modmenu, main.advmenu]:
			if o != null and o.open:
				o.set_open(false)
		if panel == null:
			_make_panel()
	open = v
	if panel == null:
		return
	panel.visible = v
	main.ui.hide_watch = v
	if v:
		ModMenu.face_you(panel, player)
		_paint()
		# (it doesn't press what your hand's already at)
		for s in slots:
			s["inside"] = true
	sfx.click(player.head)
	player.haptic(player.hands[0], 0.4, 0.03)


func _box(size: Vector3, at: Vector3, color: Color, priority: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _on_top(color, priority)
	mi.position = at
	mi.layers = Mirror.EYES_ONLY
	panel.add_child(mi)
	return mi


## (like the other menus: drawn over your arms)
static func _on_top(color: Color, priority: int) -> StandardMaterial3D:
	var m := Level.unshaded(color)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority
	return m


func _words(text: String, pix: float, at: Vector3, color: Color, priority := 99) -> Label3D:
	var l := Label3D.new()
	l.font = main.fonts["bold"]
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = color
	l.outline_size = 14
	l.outline_modulate = Color(0.05, 0.05, 0.08)
	l.position = at
	l.layers = Mirror.EYES_ONLY
	l.no_depth_test = true
	l.render_priority = priority
	l.outline_render_priority = priority - 1
	panel.add_child(l)
	return l


func _make_panel() -> void:
	panel = Node3D.new()
	panel.transform = ModMenu.PANEL
	panel.visible = false
	player.hands[0].node.add_child(panel)
	_box(Vector3(PANEL_SIZE.x + 0.012, PANEL_SIZE.y + 0.012, 0.010), Vector3(0, 0, -0.010), Color("#d0d4dc"), 92)
	_box(Vector3(PANEL_SIZE.x, PANEL_SIZE.y, 0.012), Vector3(0, 0, -0.008), Color("#23262e"), 93)
	_words("INVENTORY", 0.00046, Vector3(0, 0.106, 0.002), Color("#f4f6fa"))
	var sh := Shader.new()
	var code := ShroomCraft.BLOCK_SHADER.replace("fog_disabled;", "fog_disabled, depth_test_disabled, depth_draw_never;").strip_edges()
	sh.code = code.substr(0, code.length() - 1) + "\tALPHA = 1.0;\n}\n"
	pic_mat = ShaderMaterial.new()
	pic_mat.shader = sh
	pic_mat.set_shader_parameter("tiles", craft.mat.get_shader_parameter("tiles"))
	pic_mat.set_shader_parameter("missing", MissingTexture.tile())
	pic_mat.set_shader_parameter("none", MissingTexture.none)
	pic_mat.render_priority = 96
	for i in range(SLOTS):
		var at := Vector3((i % ROW - (ROW - 1) * 0.5) * SLOT_GAP, 0.042 - (i / ROW) * SLOT_GAP, 0.0)
		var edge := _box(Vector3(SLOT + 0.009, SLOT + 0.009, 0.010), at, EDGE, 94)
		_box(Vector3(SLOT, SLOT, 0.012), at + Vector3(0, 0, 0.001), Color("#3b3f4a"), 95)
		var pic := MeshInstance3D.new()
		pic.material_override = pic_mat
		pic.layers = Mirror.EYES_ONLY
		pic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b := (Basis(Vector3.RIGHT, deg_to_rad(30.0)) * Basis(Vector3.UP, deg_to_rad(45.0))).scaled(Vector3.ONE * (0.038 / BlockWorld.B))
		pic.transform = Transform3D(b, at + Vector3(0, 0.004, 0.002) - b * (Vector3.ONE * BlockWorld.B * 0.5))
		pic.visible = false
		panel.add_child(pic)
		var count := _words("", 0.00032, at + Vector3(0, -SLOT * 0.5 + 0.011, 0.008), Color.WHITE)
		slots.append({"i": i, "at": at, "edge": edge, "pic": pic, "kind": 0, "count": count, "inside": false, "cool": 0.0})
	# what's in your hand, in words
	held_words = _words("", 0.00034, Vector3(0, -0.111, 0.002), Color("#cfd4de"))


func _paint() -> void:
	if panel == null:
		return
	var held := int(craft.here["held"])
	for s in slots:
		var id := int(craft.here["bar"][s["i"]])
		var pic: MeshInstance3D = s["pic"]
		if id != int(s["kind"]):
			s["kind"] = id
			if id != 0:
				pic.mesh = cube(id)
		pic.visible = id != 0
		var l: Label3D = s["count"]
		l.text = str(int(craft.here["bag"][id])) if id != 0 else ""
		# (the number ends at the slot's corner, however long)
		l.position.x = (s["at"] as Vector3).x + SLOT * 0.5 - 0.005 - l.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * l.pixel_size * 0.5
		((s["edge"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = PICKED if id != 0 and id == held else EDGE
	held_words.text = "In your hand: " + BlockWorld.name_of(held) if held != 0 and int(craft.here["bag"][held]) > 0 else "Break blocks to fill it" if (craft.here["bag"] as Array).max() == 0 else ""


func pick(id: int) -> void:
	presses += 1
	craft.here["held"] = id
	_paint()


func _poke(now: float) -> void:
	var lp: Vector3 = panel.global_transform.affine_inverse() * _hand(1)
	for s in slots:
		var at: Vector3 = s["at"]
		var on: bool = absf(lp.x - at.x) < SLOT * 0.5 + 0.002 and absf(lp.y - at.y) < SLOT * 0.5 + 0.002 and lp.z < 0.03 + VRPlayer.HAND_R and lp.z > -0.08
		var id := int(craft.here["bar"][s["i"]])
		if on and not s["inside"] and now > float(s["cool"]) and id != 0:
			s["cool"] = now + 0.3
			pick(id)
			sfx.click(panel.global_position)
			player.haptic(player.hands[1], 0.5, 0.04)
		s["inside"] = on
