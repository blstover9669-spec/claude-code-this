class_name TestPlace
extends Node3D
## TEST, the Testing place: through the vent left of EXIT in the vents (so
## only those who may go in the vents get here). A plain gray room with a
## grid, far up out of everyone's sight, and only there while you're in it:
##   - two ropes hanging from the ceiling, to grab and swing on,
##   - the EXAMPLE BUTTON (an example button object): push it down and it
##     lights up, pops confetti and counts,
##   - the player model (the Monk) standing on a stand, and next to it the one
##     toggle, "Player model": red, you're your fuzz; poke it and it turns
##     green and you're the Monk (all gray, and everyone in your room sees
##     it); poke it again, red, and you're your fuzz again. (You stay the
##     Monk when you leave, until you switch it off or the game closes.)
##   - a big mirror, to see yourself,
##   - (build 108) GUS, the owner's chatbot (ChatBot): only the owner sees him,
##   - (build 95) ShroomCraft BETA, on the right wall: into a world of blocks,
##   - BACK, on the wall behind you as you come in: back to the island's spawn.
## Like the vents, nobody outside sees or hears you in here.

const AT := Vector3(0, 300, 200)
## half its width and length, and its height
const HX := 6.0
const HZ := 5.0
const H := 6.0
## where you come in (your head), facing the mirror
const ARRIVE := Vector3(0, 0.9, 2.6)
const MIRROR_AT := Vector3(0, 1.3, -HZ + 0.05)
const MIRROR_SIZE := Vector2(2.4, 2.1)
const ROPE_LEN := 5.0
const ROPE_AT := [Vector3(-2.3, H, 0.3), Vector3(2.3, H, 0.3)]
## the Monk's stand (and how high it is), the toggle's board, the EXAMPLE BUTTON
const STATUE := Vector3(-3.9, 0, -3.0)
const STAND_H := 0.35
const TOGGLE := Vector3(-2.15, 1.0, -3.0)
const TOGGLE_SIZE := Vector2(1.0, 0.46)
const EXAMPLE := Vector3(3.4, 0, -2.6)
const EX_TOP := 0.85
const EX_R := 0.14
const EX_H := 0.06
const BACK_AT := Vector3(0, 1.1, HZ - 0.02)
## the ShroomCraft BETA button's board
const CRAFT := Vector3(HX - 0.02, 1.25, 0.4)
const GRASS := Color("#7bd05a")
const BTN_D := 0.03
## leaving some other way (the void sent you back to the spawn): this far off
const AWAY := 40.0
const PANEL := Color("#20232b")
const RIM := Color("#d0d4dc")
const DARK := Color("#3a3e48")
const RED := Color("#ff5a5a")
const GREEN := Color("#5ee38a")
const YELLOW := Color("#ffd166")
const INK := Color("#1d2028")
const WALL := Color("#a9acb4")
const LINE := Color("#757984")
## the walls, floor and roof: light gray with a darker line every meter
const GRID_SHADER := """
shader_type spatial;
render_mode specular_disabled;
uniform vec4 base_color : source_color = vec4(0.66, 0.67, 0.71, 1.0);
uniform vec4 line_color : source_color = vec4(0.46, 0.47, 0.52, 1.0);
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = abs((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 uv = wn.y > 0.5 ? wp.xz : (wn.x > 0.5 ? wp.zy : wp.xy);
	vec2 d = abs(fract(uv - 0.5) - 0.5);
	vec2 aa = max(fwidth(uv), vec2(0.0001)) * 1.5;
	vec2 k = vec2(1.0) - smoothstep(vec2(0.012), vec2(0.012) + aa, d);
	ALBEDO = mix(base_color.rgb, line_color.rgb, max(k.x, k.y));
	ROUGHNESS = 0.95;
}
"""

var main
var player: VRPlayer
var sfx: Sfx
var font: Font
var btn_shader: Shader
var grid_mat: ShaderMaterial
## you're in here
var inside := false
var room: Node3D
## the walls and stands (made the first time; moved far away while you're out)
var cols := PackedInt32Array()
var mirror: Mirror
var ropes_added: Array = []
var statue: MonkBody
var buttons := {}
var cool_all := 0.0
## the EXAMPLE BUTTON: its cap, its counter, how many pushes, when last pushed
var ex_cap: MeshInstance3D
var ex_mat: StandardMaterial3D
var ex_label: Label3D
var ex_count := 0
var ex_t := -1.0
var clock := 0.0
var presses := 0
## for the self-test: hands to poke with
var fake_hands: Array = []


func setup(p_main) -> void:
	main = p_main
	player = main.player
	sfx = main.sfx
	font = main.fonts["bold"]
	btn_shader = Shader.new()
	btn_shader.code = GameUI.BTN_SHADER
	var sh := Shader.new()
	sh.code = GRID_SHADER
	grid_mat = ShaderMaterial.new()
	grid_mat.shader = sh
	grid_mat.set_shader_parameter("base_color", WALL)
	grid_mat.set_shader_parameter("line_color", LINE)


## Is that spot (someone's head) in here?
static func holds(p: Vector3) -> bool:
	var d := p - AT
	return absf(d.x) < HX + 1.0 and absf(d.z) < HZ + 1.0 and d.y > -2.0 and d.y < H + 1.0


# ==================================================================== build

func _label(parent: Node3D, text: String, pix: float, pos: Vector3, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0.06, 0.07, 0.09, 0.9)
	l.position = pos
	parent.add_child(l)
	return l


func _board(pos: Vector3, size: Vector2, face: Basis) -> Node3D:
	var b := Node3D.new()
	room.add_child(b)
	b.position = pos
	b.basis = face
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y, 0.03)
	back.mesh = bm
	back.material_override = Level.unshaded(PANEL)
	b.add_child(back)
	var rim := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(size.x + 0.05, size.y + 0.05, 0.02)
	rim.mesh = rm
	rim.material_override = Level.lambert(RIM)
	rim.position = Vector3(0, 0, -0.01)
	b.add_child(rim)
	return b


func _btn(board: Node3D, id: String, text: String, at: Vector2, size: Vector2, color: Color) -> void:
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
	board.add_child(mesh)
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.modulate = INK
	l.outline_size = 0
	l.text = text
	l.position = Vector3(0, 0, BTN_D * 0.5 + 0.002)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	l.pixel_size = minf(size.y * 0.42 / 64.0, size.x * 0.86 / maxf(tw, 1.0))
	l.set_meta("room", size.x * 0.88)
	mesh.add_child(l)
	buttons[id] = {"frame": board, "x": at.x, "y": at.y, "w": size.x, "h": size.y, "mesh": mesh, "mat": mat,
		"label": l, "inside": [false, false], "cool": 0.0, "depth": 0.015 + BTN_D}


## The room (made when you come in): grid walls, floor and roof, the mirror,
## the ropes, the Monk and its toggle, the EXAMPLE BUTTON and BACK.
func _build() -> void:
	if room != null:
		return
	room = Node3D.new()
	room.name = "Test"
	room.top_level = true
	add_child(room)
	room.global_position = AT
	var dark := Level.lambert(DARK)
	var w := HX * 2.0 + 0.4
	var l := HZ * 2.0 + 0.4
	var mh := MIRROR_SIZE + Vector2(0.17, 0.17)
	# [middle, size, look (none: only solid), what it sounds like]
	var parts := [
		[Vector3(0, -0.1, 0), Vector3(w, 0.2, l), grid_mat, "stone"],
		[Vector3(0, H + 0.1, 0), Vector3(w, 0.2, l), grid_mat, "stone"],
		[Vector3(0, H * 0.5, -HZ - 0.1), Vector3(w, H, 0.2), grid_mat, "stone"],
		[Vector3(0, H * 0.5, HZ + 0.1), Vector3(w, H, 0.2), grid_mat, "stone"],
		[Vector3(-HX - 0.1, H * 0.5, 0), Vector3(0.2, H, l), grid_mat, "stone"],
		[Vector3(HX + 0.1, H * 0.5, 0), Vector3(0.2, H, l), grid_mat, "stone"],
		# the Monk's stand, the EXAMPLE BUTTON's
		[STATUE + Vector3(0, STAND_H * 0.5, 0), Vector3(1.2, STAND_H, 0.8), dark, "stone"],
		[EXAMPLE + Vector3(0, EX_TOP * 0.5, 0), Vector3(0.5, EX_TOP, 0.5), dark, "stone"],
		# the toggle's board (solid) on two legs
		[TOGGLE, Vector3(TOGGLE_SIZE.x + 0.04, TOGGLE_SIZE.y + 0.04, 0.04), null, "wood"],
		[Vector3(TOGGLE.x - 0.35, (TOGGLE.y - 0.25) * 0.5, TOGGLE.z - 0.03), Vector3(0.05, TOGGLE.y - 0.25, 0.05), dark, "wood"],
		[Vector3(TOGGLE.x + 0.35, (TOGGLE.y - 0.25) * 0.5, TOGGLE.z - 0.03), Vector3(0.05, TOGGLE.y - 0.25, 0.05), dark, "wood"],
		# the mirror's front, a hair in front of the glass (a hand on it meets its reflection)
		[MIRROR_AT + Vector3(0, 0, -0.04), Vector3(mh.x, mh.y, 0.1), null, "wood"],
	]
	var ph: Phys = main.level.phys
	var first := cols.is_empty()
	for i in range(parts.size()):
		var pt: Array = parts[i]
		if pt[2] != null:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = pt[1]
			mi.mesh = bm
			mi.material_override = pt[2]
			mi.position = pt[0]
			room.add_child(mi)
		if first:
			cols.append(ph.add_box(AT + (pt[0] as Vector3), (pt[1] as Vector3) * 0.5, Basis.IDENTITY, pt[3]))
		else:
			ph.set_box(cols[i], AT + (pt[0] as Vector3), (pt[1] as Vector3) * 0.5, Basis.IDENTITY)
	# lights along the roof
	var lamp := Level.unshaded(Color("#f4f7ff"))
	for x in [-3.0, 0.0, 3.0]:
		for z in [-2.5, 2.5]:
			var lm := MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(1.2, 0.03, 0.3)
			lm.mesh = lb
			lm.material_override = lamp
			lm.position = Vector3(x, H - 0.015, z)
			room.add_child(lm)
	# TEST, over the mirror
	_label(room, "TEST", 0.009, Vector3(0, MIRROR_AT.y + MIRROR_SIZE.y * 0.5 + 0.55, -HZ + 0.02), Color("#f4f6fa"))
	# the mirror
	mirror = Mirror.new()
	room.add_child(mirror)
	mirror.position = MIRROR_AT
	mirror.setup(MIRROR_SIZE, Color("#8a8f99"), true)
	# the ropes
	ropes_added.clear()
	for a in ROPE_AT:
		ropes_added.append(main.ropes.add_rope(AT + (a as Vector3), ROPE_LEN))
	# the player model, standing on its stand (arms out, as it was made)
	statue = MonkBody.new(1)
	room.add_child(statue)
	statue.position = STATUE + Vector3(0, STAND_H - statue.rest_box().position.y, 0)
	# its toggle
	var tb := _board(TOGGLE, TOGGLE_SIZE, Basis.IDENTITY)
	_btn(tb, "monk", "Player model", Vector2(0, 0), Vector2(0.8, 0.22), RED)
	# the EXAMPLE BUTTON: a big round button on top of its stand
	var rim := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = EX_R + 0.035
	rc.bottom_radius = EX_R + 0.035
	rc.height = 0.02
	rim.mesh = rc
	rim.material_override = Level.lambert(Color("#1d2028"))
	rim.position = EXAMPLE + Vector3(0, EX_TOP + 0.01, 0)
	room.add_child(rim)
	ex_cap = MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = EX_R
	cc.bottom_radius = EX_R
	cc.height = EX_H
	cc.radial_segments = 24
	ex_cap.mesh = cc
	ex_mat = Level.lambert(RED)
	ex_cap.material_override = ex_mat
	ex_cap.position = EXAMPLE + Vector3(0, EX_TOP + EX_H * 0.5, 0)
	room.add_child(ex_cap)
	var top := Node3D.new()
	room.add_child(top)
	top.position = EXAMPLE + Vector3(0, EX_TOP, 0)
	# (pushed from above: this frame's +Z is up)
	top.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	buttons["example"] = {"frame": top, "x": 0.0, "y": 0.0, "w": EX_R * 2.0, "h": EX_R * 2.0, "mesh": null, "mat": null,
		"label": null, "inside": [false, false], "cool": 0.0, "depth": EX_H}
	var title := _label(room, "EXAMPLE BUTTON", 0.0017, EXAMPLE + Vector3(0, 1.5, 0), Color("#f4f6fa"))
	title.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	ex_label = _label(room, "", 0.0012, EXAMPLE + Vector3(0, 1.3, 0), YELLOW)
	ex_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_count_text()
	# BACK, on the wall behind where you come in
	var bb := _board(BACK_AT, Vector2(1.1, 0.5), Basis(Vector3.UP, PI))
	_btn(bb, "back", "BACK", Vector2(0, 0), Vector2(0.84, 0.26), Color("#ff8a5b"))
	# ShroomCraft BETA, on the right wall (its world starts to make itself)
	var cb := _board(CRAFT, Vector2(2.9, 0.95), Basis(Vector3.UP, -PI * 0.5))
	_btn(cb, "craft", "ShroomCraft BETA " + ShroomCraft.VERSION, Vector2(0, 0), Vector2(2.6, 0.62), GRASS)
	if main.shroomcraft:
		main.shroomcraft.prepare()
	if main.chatbot:
		main.chatbot.enter(room)
	_paint()


## Gone again when you leave: the room, its ropes and mirror, and its walls
## moved far away.
func _unbuild() -> void:
	inside = false
	if room == null:
		return
	if main.chatbot:
		main.chatbot.leave()
	# (the ropes go: let go of them first, the last added first)
	for i in range(ropes_added.size() - 1, -1, -1):
		main.ropes.remove_rope(int(ropes_added[i]))
	ropes_added.clear()
	room.queue_free()
	room = null
	mirror = null
	statue = null
	ex_cap = null
	ex_mat = null
	ex_label = null
	ex_t = -1.0
	buttons.clear()
	var ph: Phys = main.level.phys
	for i in cols:
		ph.set_box(i, Vector3(0, -5000, 0), Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)


func _count_text() -> void:
	if ex_label:
		ex_label.text = "Pressed %d time%s" % [ex_count, "" if ex_count == 1 else "s"]


## The toggle: green while you're the Monk, red while you're your fuzz.
func _paint() -> void:
	if buttons.has("monk"):
		(buttons["monk"]["mat"] as ShaderMaterial).set_shader_parameter("color", GREEN if player.monk_on else RED)


# ============================================================ in and out

## In through the vent left of EXIT: the room loads and you're in it, facing
## the mirror.
func enter() -> void:
	if inside or not main.vents.may_enter():
		return
	inside = true
	_build()
	main.blink()
	sfx._play2d("whoosh", 0.6, 0.9)
	main.vents._move_to(AT + ARRIVE, Vector3(0, 0, -1))
	main.ui.toast("TEST (BACK is behind you)", Color("#dfe3ea"))


## BACK: to the island's spawn (the room goes away).
func leave() -> void:
	if not inside:
		return
	_unbuild()
	main.blink()
	sfx._play2d("whoosh", 0.6, 1.1)
	main.vents._move_to(main.level.spawn, Vector3(0, 0, -1))


## PLAYER MODEL: green, you're the Monk (everyone in your room sees it); red,
## you're your fuzz again.
func set_monk(on: bool) -> void:
	if on == player.monk_on:
		return
	player.set_monk(on)
	_paint()
	main.ui.toast("You're the player model" if on else "You're your fuzz again", GREEN if on else RED, true)
	main.net.profile_changed()


func press(id: String) -> void:
	presses += 1
	match id:
		"back":
			leave()
		"craft":
			if main.vents.may_enter():
				_unbuild()
				main.shroomcraft.enter()
		"monk":
			set_monk(not player.monk_on)
		"example":
			ex_count += 1
			ex_t = clock
			_count_text()
			main.fx.burst(AT + EXAMPLE + Vector3(0, EX_TOP + 0.25, 0), YELLOW, 26, 3.0, 0.8)
			sfx.boing(AT + EXAMPLE + Vector3(0, EX_TOP, 0), 0.7)


# =========================================================== every frame

func update(_dt: float, now: float) -> void:
	clock = now
	if not inside:
		return
	# not allowed in the vents any more: back to the spawn
	if not main.vents.may_enter():
		leave()
		return
	# gone some other way (the void sent you back to the spawn): it unloads.
	# (Where your head is put this frame: player.head catches up next frame.)
	var head: Vector3 = player.rig_pos + player.rig_basis * player.head_local
	if not main.wardrobe.active and not player.room_mode and head.distance_to(AT) > AWAY:
		_unbuild()
		return
	_poke(now)
	_example_step(now)


## The EXAMPLE BUTTON goes down when pushed and comes back up, flashing yellow.
func _example_step(now: float) -> void:
	if ex_cap == null:
		return
	var k := 1.0 if ex_t < 0.0 else clampf((now - ex_t) / 0.3, 0.0, 1.0)
	ex_cap.position.y = EX_TOP + EX_H * 0.5 - 0.035 * (1.0 - k)
	ex_mat.albedo_color = YELLOW.lerp(RED, k)
	if k >= 1.0:
		ex_t = -1.0


func _hand(i: int) -> Vector3:
	return fake_hands[i] if fake_hands.size() == 2 else player.hands[i].pos


func _poke(now: float) -> void:
	for id in buttons:
		var b: Dictionary = buttons[id]
		var frame: Node3D = b["frame"]
		var inv := frame.global_transform.affine_inverse()
		for hi in range(2):
			var lp: Vector3 = inv * _hand(hi)
			var inside_now: bool = absf(lp.x - b["x"]) < b["w"] * 0.5 + 0.01 and absf(lp.y - b["y"]) < b["h"] * 0.5 + 0.01 \
				and lp.z < float(b["depth"]) + VRPlayer.HAND_R + 0.01 and lp.z > -0.1
			if inside_now and not b["inside"][hi] and now > float(b["cool"]) and now > cool_all:
				b["cool"] = now + 0.4
				cool_all = now + 0.4
				b["inside"][hi] = true
				sfx.click(frame.global_position)
				press(id)
				return
			b["inside"][hi] = inside_now
