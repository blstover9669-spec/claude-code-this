class_name GameUI
extends Node3D
## In-world UI: scoreboard sign + punchable console, wrist display and toasts.

const FACE_Z := 0.07
const BTN_D := 0.07
const INK := Color("#2a1640")
## LEADERBOARDS (and CLOSE), under the console's two rows
const LB_BUTTON := {"id": "board", "x": 0.0, "y": -0.47, "w": 1.0, "h": 0.22, "z": 0.1, "color": "#ff8787"}
const PLANK := Vector3(1.24, 0.36, 0.07)
## (build 89) the new map's console: where its board and its desk are (from the
## spot on the wall behind them), and its buttons
## (a fuzz's eyes are 0.75 m over the floor)
const NEW_BOARD := Transform3D(Basis.IDENTITY, Vector3(0, 1.66, 0.085))
const NEW_PANEL := Vector3(0, 0.42, 0.62)
const NEW_TILT := -0.9
const NEW_BUTTONS := [
	{"id": "prev", "x": -0.86, "y": 0.27, "w": 0.52, "h": 0.28, "z": 0.1, "color": "#ffa94d"},
	{"id": "start", "x": 0.0, "y": 0.27, "w": 1.0, "h": 0.32, "z": 0.1, "color": "#51cf66"},
	{"id": "next", "x": 0.86, "y": 0.27, "w": 0.52, "h": 0.28, "z": 0.1, "color": "#ffa94d"},
	{"id": "bots", "x": -0.86, "y": -0.07, "w": 0.52, "h": 0.24, "z": 0.1, "color": "#74c0fc"},
	{"id": "level", "x": -0.285, "y": -0.07, "w": 0.52, "h": 0.24, "z": 0.1, "color": "#b197fc"},
	{"id": "turn", "x": 0.285, "y": -0.07, "w": 0.52, "h": 0.24, "z": 0.1, "color": "#ffd43b"},
	{"id": "color", "x": 0.86, "y": -0.07, "w": 0.52, "h": 0.24, "z": 0.1, "color": "#f783ac"},
	{"id": "board", "x": 0.0, "y": -0.36, "w": 1.4, "h": 0.2, "z": 0.1, "color": "#ff8787"}]
const CLOSE_AFTER := 1.0
## the leaderboard's places: 1st yellow, 2nd dark gray, 3rd dark yellow, the rest light gray
const RANK_COLORS := [Color("#ffd43b"), Color("#5c5f66"), Color("#b8860b"), Color("#ced4da")]
## The spawn buttons, painted like the web version's: the face is the button's
## color with a shine (lighter at the top, darker at the bottom) and a dark
## edge all the way round; the sides are a darker shade of the color.
const BTN_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform vec4 color : source_color = vec4(1.0);
uniform vec2 size = vec2(0.5, 0.2);
varying vec3 lpos;
varying vec3 lnor;
void vertex() {
	lpos = VERTEX;
	lnor = NORMAL;
}
vec3 to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}
vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}
// V2.0: candy buttons: a rounded face, lighter on top with a glossy band,
// a soft rim, and a bright flash while pressed
uniform float pressed = 0.0;
void fragment() {
	vec3 base = to_srgb(color.rgb);
	vec3 c = base * 0.55;
	if (lnor.z > 0.5) {
		vec2 hs = size * 0.5;
		float edge = size.x * 8.0 / 256.0;
		float r = min(hs.x, hs.y) * 0.5;
		vec2 q = abs(lpos.xy) - (hs - vec2(r + edge * 0.5));
		float sd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
		float fw = max(fwidth(sd), 1e-5);
		float face = 1.0 - smoothstep(-fw, fw, sd);
		float v = clamp(0.5 - lpos.y / size.y, 0.0, 1.0);
		vec3 top = mix(base, vec3(1.0), 0.26);
		vec3 bot = base * 0.8;
		vec3 f = mix(top, bot, smoothstep(0.05, 1.0, v));
		f = mix(f, vec3(1.0), smoothstep(0.42, 0.18, v) * smoothstep(0.03, 0.14, v) * 0.32);
		f = mix(f, base * 0.62, smoothstep(-edge * 1.6, -edge * 0.2, sd) * 0.55);
		c = mix(vec3(40.0, 20.0, 60.0) / 255.0, f, face);
		c = mix(c, mix(c, vec3(1.0), 0.45), pressed * face);
	}
	ALBEDO = to_linear(c);
}
"""
## V2.0's 3D board face: lighter at the top, a soft glowing rim in from the
## edge (its color is the uniform; the SERVERS board turns it red when banned).
const PANEL_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform vec4 color : source_color = vec4(0.11, 0.063, 0.2, 1.0);
uniform vec2 size = vec2(1.7, 1.3);
varying vec3 lpos;
varying vec3 lnor;
void vertex() {
	lpos = VERTEX;
	lnor = NORMAL;
}
vec3 to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}
vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}
uniform vec3 rim = vec3(0.62, 0.48, 1.0);
void fragment() {
	vec3 base = to_srgb(color.rgb);
	vec3 c = base;
	if (lnor.z > 0.5) {
		float v = clamp(0.5 - lpos.y / size.y, 0.0, 1.0);
		c = mix(base * 1.25 + vec3(0.02, 0.012, 0.04), base * 0.85, smoothstep(0.0, 1.0, v));
		vec2 hs = size * 0.5;
		float r = 0.06;
		vec2 q = abs(lpos.xy) - (hs - vec2(r + 0.03));
		float sd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
		float fw = max(fwidth(sd), 1e-5);
		c = mix(c, rim, (1.0 - smoothstep(0.006, 0.006 + fw * 1.5, abs(sd))) * 0.75);
	}
	ALBEDO = to_linear(c);
}
"""
## The watch is strapped to the back of the left wrist and moves with the hand
## like a real watch (it never turns to face you). In grip space the back of
## the left hand faces -X and the wrist is toward +Z. The text runs toward the
## hand (-Z) with its top along -Y, which reads left-to-right when you raise
## the wrist across your view (V1 had it a quarter turn off, reading upward).
const WRIST_LOCAL := Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0)), Vector3(-0.06, 0.0, 0.07))


class Canvas extends Control:
	var painter: Callable

	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)


var game: Game
var player: VRPlayer
var sfx: Sfx
var on_wardrobe: Callable
var font_bold: FontVariation
var font_semi: FontVariation
var font_reg: FontVariation

var board_vp: SubViewport
## the scoreboard sign (BAN and MUTE sit on real players' rows on it)
var board_mesh: MeshInstance3D
## are there buttons on real players' rows right now (their scores move left)?
var row_btns_on := false
var row_icons_on := false
var board_canvas: Canvas
var wrist_vp: SubViewport
var wrist_canvas: Canvas
var wrist_quad: MeshInstance3D
var wrist_mat: StandardMaterial3D
## the mod build's menu covers the watch while it's open
var hide_watch := false
var toast_vp: SubViewport
var toast_canvas: Canvas
var toast_quad: MeshInstance3D
var toast_mat: StandardMaterial3D
var toast_text := ""
var toast_color := Color.WHITE
var toast_big := false
var toast_life := 0.0
var toast_dur := 1.0
var toast_init := false

var panel: Node3D
var buttons: Array = []
## (build 89) the new map's look, its frame, and what of the scoreboard is solid
var new_look := false
var frame: Node3D
var console_cols := PackedInt32Array()
var dirty := true
## the Hollow One's ERROR world: every button is red, says ERROR and does nothing
var error_mode := false
## the big board: the room ("room") or the candy cane leaderboard ("candy"),
## from LEADERBOARDS on a plank of its own under the console (CLOSE shows up
## there a second after you press it)
var board_view := "room"
var close_at := -1.0
var playfab: PlayFab
## Christmas: the money is candy canes (else Shrooms)
var xmas := false
var labels_dirty := true
var board_at := 0.0
var board_tick := 0.0
var wrist_at := 0.0
var clock := 0.0


static func m4(e: Array) -> Transform3D:
	# three.js column-major matrix elements -> Transform3D
	return Transform3D(Basis(Vector3(e[0], e[1], e[2]), Vector3(e[4], e[5], e[6]), Vector3(e[8], e[9], e[10])), Vector3(e[12], e[13], e[14]))


func setup(data: Dictionary, p_game: Game, p_player: VRPlayer, p_sfx: Sfx, fonts: Dictionary) -> void:
	game = p_game
	player = p_player
	sfx = p_sfx
	font_bold = fonts["bold"]
	font_semi = fonts["semibold"]
	font_reg = fonts["regular"]
	game.on_change = _on_game_change
	game.on_toast = toast

	# scoreboard
	board_vp = _viewport(Vector2i(1024, 560), false)
	board_canvas = _canvas(board_vp, _paint_board)
	_console(data)

	# wrist display, strapped to the back of the left wrist (see WRIST_LOCAL).
	# One-sided like a real watch face: looking at your palm hides it.
	wrist_vp = _viewport(Vector2i(256, 160), true)
	wrist_canvas = _canvas(wrist_vp, _paint_wrist)
	wrist_quad = MeshInstance3D.new()
	var wq := QuadMesh.new()
	wq.size = Vector2(0.13, 0.081)
	wrist_quad.mesh = wq
	wrist_mat = Level.unshaded(Color.WHITE)
	wrist_mat.albedo_texture = wrist_vp.get_texture()
	wrist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wrist_mat.cull_mode = BaseMaterial3D.CULL_BACK
	wrist_mat.render_priority = 90
	wrist_quad.material_override = wrist_mat
	wrist_quad.transform = WRIST_LOCAL
	wrist_quad.layers = Mirror.EYES_ONLY
	player.hands[0].node.add_child(wrist_quad)
	# mirrors get a plain copy (always depth-tested) so your reflection is right
	var mirror_watch := MeshInstance3D.new()
	mirror_watch.mesh = wq
	var mm: StandardMaterial3D = wrist_mat.duplicate()
	mm.render_priority = 0
	mirror_watch.material_override = mm
	mirror_watch.transform = WRIST_LOCAL
	mirror_watch.layers = Mirror.BODY_LAYER
	player.hands[0].node.add_child(mirror_watch)

	# toast
	toast_vp = _viewport(Vector2i(1024, 256), true)
	toast_canvas = _canvas(toast_vp, _paint_toast)
	toast_quad = MeshInstance3D.new()
	var tq := QuadMesh.new()
	tq.size = Vector2(1.0, 0.25)
	toast_quad.mesh = tq
	toast_mat = Level.unshaded(Color(1, 1, 1, 0))
	toast_mat.albedo_texture = toast_vp.get_texture()
	toast_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	toast_mat.no_depth_test = true
	toast_mat.render_priority = 100
	toast_quad.material_override = toast_mat
	toast_quad.layers = Mirror.EYES_ONLY # a HUD message, not something in the world
	toast_quad.visible = false
	add_child(toast_quad)
	_draw_labels()


## The scoreboard and its buttons where the map has them (again when the map
## changes): the old map's are on a sign by the spawn, the new one's on the
## wall of the mushroom house (NewBoards has the frame).
func _console(data: Dictionary) -> void:
	for n in [board_mesh, panel, frame]:
		if n != null:
			(n as Node).queue_free()
	for i in console_cols:
		player.phys.park(i)
	console_cols = PackedInt32Array()
	buttons = []
	new_look = data.has("places")
	var wall := Level.spot(data, "board") if new_look else Transform3D.IDENTITY
	frame = null
	if new_look:
		frame = Node3D.new()
		add_child(frame)
		console_cols = NewBoards.scoreboard(frame, player.phys, font_bold, wall, console_cols)
		player.phys.settle(console_cols)
	var board := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = BOARD_SIZE
	board.mesh = bq
	var bm := Level.unshaded(Color.WHITE)
	bm.albedo_texture = board_vp.get_texture()
	board.material_override = bm
	add_child(board)
	board.transform = wall * NEW_BOARD if new_look else m4(data["boardMatrix"])
	board_mesh = board

	# console buttons
	panel = Node3D.new()
	add_child(panel)
	panel.transform = wall * Transform3D(Basis(Vector3.RIGHT, NEW_TILT), NEW_PANEL) if new_look else m4(data["panelMatrix"])
	var btn_shader := Shader.new()
	btn_shader.code = BTN_SHADER
	var specs: Array = NEW_BUTTONS if new_look else (data["buttons"] as Array) + [LB_BUTTON]
	if not new_look:
		# (the console is full: LEADERBOARDS gets a wooden plank of its own below it, solid like it)
		var plank := MeshInstance3D.new()
		var plank_box := BoxMesh.new()
		plank_box.size = PLANK
		plank.mesh = plank_box
		plank.material_override = Level.lambert(Color("#6b3d1f"))
		plank.position = Vector3(0, LB_BUTTON["y"], FACE_Z - PLANK.z * 0.5)
		panel.add_child(plank)
		var pt := panel.transform * Transform3D(Basis.IDENTITY, plank.position)
		console_cols.append(player.phys.add_box(pt.origin, PLANK * 0.5, pt.basis, "wood"))
	for d in specs:
		var b := {"id": d["id"], "x": float(d["x"]), "y": float(d["y"]), "w": float(d["w"]), "h": float(d["h"]), "z": float(d["z"]),
			"color": Color(d["color"]), "cool": 0.0, "down_until": 0.0, "inside": [false, false]}
		var mesh := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(b["w"], b["h"], BTN_D)
		mesh.mesh = bx
		var mat := ShaderMaterial.new()
		mat.shader = btn_shader
		mat.set_shader_parameter("size", Vector2(b["w"], b["h"]))
		mat.set_shader_parameter("color", b["color"])
		mesh.material_override = mat
		b["mat"] = mat
		mesh.position = Vector3(b["x"], b["y"], b["z"])
		panel.add_child(mesh)
		var label := Label3D.new()
		label.font = font_bold
		label.font_size = 64
		label.modulate = INK
		label.outline_size = 0
		label.position = Vector3(0, 0, BTN_D / 2.0 + 0.003)
		mesh.add_child(label)
		b["mesh"] = mesh
		b["mat"] = mat
		b["label"] = label
		if b["id"] == "prev" or b["id"] == "next":
			var arrow := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(0.07, 0.06, 0.012)
			arrow.mesh = pm
			arrow.material_override = Level.unshaded(INK)
			var dir := -1.0 if b["id"] == "prev" else 1.0
			arrow.rotation.z = -dir * PI / 2.0
			arrow.position = Vector3(dir * (b["w"] * 0.5 - 0.075), 0, BTN_D / 2.0 + 0.006)
			mesh.add_child(arrow)
			label.position.x = -dir * 0.035
		if b["id"] == "color":
			var sw := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.045
			cm.bottom_radius = 0.045
			cm.height = 0.012
			cm.radial_segments = 20
			sw.mesh = cm
			sw.rotation.x = PI / 2.0
			sw.position = Vector3(b["w"] * 0.5 - 0.08, 0, BTN_D / 2.0 + 0.006)
			b["swatch_mat"] = Level.unshaded(player.color)
			sw.material_override = b["swatch_mat"]
			mesh.add_child(sw)
			# a dark ring round the swatch, like the web version's
			var ring := MeshInstance3D.new()
			var rm := CylinderMesh.new()
			rm.top_radius = 0.051
			rm.bottom_radius = 0.051
			rm.height = 0.01
			rm.radial_segments = 20
			ring.mesh = rm
			ring.rotation.x = PI / 2.0
			ring.position = Vector3(b["w"] * 0.5 - 0.08, 0, BTN_D / 2.0 + 0.004)
			ring.material_override = Level.unshaded(INK)
			mesh.add_child(ring)
			label.position.x = -0.04
		buttons.append(b)


func _on_game_change() -> void:
	dirty = true
	labels_dirty = true


func _viewport(size: Vector2i, transparent: bool) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = transparent
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	return vp


func _canvas(vp: SubViewport, painter: Callable) -> Canvas:
	var c := Canvas.new()
	c.painter = painter
	c.size = Vector2(vp.size)
	vp.add_child(c)
	return c


func _redraw(vp: SubViewport, c: Canvas) -> void:
	c.queue_redraw()
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## V2.0: a pressed button lights up for a moment (only set when it changes).
static func light(b: Dictionary, on: bool) -> void:
	if bool(b.get("lit", false)) == on:
		return
	b["lit"] = on
	var m = b.get("mat")
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("pressed", 1.0 if on else 0.0)


## V2.0's board panel: a deep purple glow from top to bottom, a soft glowing
## rim, and a faint shine along the top.
static func board_panel(c: Control, rect: Rect2, radius: float, top := Color("#2f1d57"), bottom := Color("#170c2e")) -> void:
	rr(c, rect, radius, bottom)
	# the glow from the top: stacked bands, each a little lighter
	var steps := 10
	for i in range(steps):
		var k := float(i) / steps
		var h := rect.size.y * (1.0 - k)
		rr(c, Rect2(rect.position, Vector2(rect.size.x, h)), radius, Color(top, 0.16))
	rr(c, rect.grow(-3.0), radius - 3.0, Color.TRANSPARENT, 3.0, Color(0.62, 0.48, 1.0, 0.55))
	rr(c, Rect2(rect.position + Vector2(radius, 7), Vector2(rect.size.x - radius * 2.0, 3)), 2, Color(1, 1, 1, 0.12))


static func rr(c: Control, rect: Rect2, radius: float, color: Color, border := 0.0, border_color := Color.TRANSPARENT) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(radius))
	sb.anti_aliasing = true
	if border > 0.0:
		sb.set_border_width_all(int(border))
		sb.border_color = border_color
	c.draw_style_box(sb, rect)


static func tri(c: Control, center: Vector2, s: float, dir: float, color: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([center + Vector2(dir * s, 0), center + Vector2(-dir * s * 0.7, -s), center + Vector2(-dir * s * 0.7, s)]), color)


# --------------------------------------------------------------- toast
func toast(text: String, color := Color("#fff7ec"), big := false, dur := 0.0) -> void:
	toast_text = text
	toast_color = color
	toast_big = big
	toast_life = dur if dur > 0.0 else (2.2 if big else 1.5)
	toast_dur = toast_life
	toast_quad.visible = true
	_redraw(toast_vp, toast_canvas)


func _paint_toast(c: Control) -> void:
	var size := 118 if toast_big else 80
	var w := font_bold.get_string_size(toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if w > 900.0:
		size = int(size * 900.0 / w)
		w = font_bold.get_string_size(toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var bw := w + 90.0
	var bh := size * 1.45
	var rect := Rect2((1024.0 - bw) / 2.0, (256.0 - bh) / 2.0, bw, bh)
	var edge := toast_color
	edge.a = 0.6
	# V2.0: a soft glow around it in its color, a lighter top, a shine
	rr(c, rect.grow(8.0), bh / 2.0 + 8.0, Color(toast_color, 0.16))
	rr(c, rect, bh / 2.0, Color(0.11, 0.063, 0.2, 0.86), 6, edge)
	rr(c, Rect2(rect.position + Vector2(6, 6), Vector2(rect.size.x - 12, rect.size.y * 0.45)), bh / 2.0 - 6.0, Color(1, 1, 1, 0.07))
	var base := 128.0 + size * 0.36
	c.draw_string_outline(font_bold, Vector2(0, base), toast_text, HORIZONTAL_ALIGNMENT_CENTER, 1024, size, 10, Color(0.08, 0.04, 0.16, 0.9))
	c.draw_string(font_bold, Vector2(0, base), toast_text, HORIZONTAL_ALIGNMENT_CENTER, 1024, size, toast_color)


func _update_toast(dt: float, view_pos: Vector3, view_basis: Basis) -> void:
	if toast_life <= 0.0:
		toast_quad.visible = false
		return
	toast_life -= dt
	var t := toast_dur - toast_life
	toast_mat.albedo_color.a = minf(1.0, t / 0.12) * minf(1.0, toast_life / 0.3)
	var target := view_pos + view_basis * Vector3(0, -0.09, -1.45)
	if not toast_init:
		toast_quad.global_position = target
		toast_init = true
	else:
		toast_quad.global_position = toast_quad.global_position.lerp(target, 1.0 - exp(-7.0 * dt))
	var q := Quaternion(toast_quad.global_transform.basis.orthonormalized()).slerp(Quaternion(view_basis.orthonormalized()), 1.0 - exp(-10.0 * dt))
	var s := 1.0 + 0.18 * maxf(0.0, 1.0 - t / 0.16)
	toast_quad.global_transform = Transform3D(Basis(q).scaled(Vector3(s, s, s)), toast_quad.global_position)


# --------------------------------------------------------------- wrist
func _status() -> Array:
	if error_mode:
		return ["ERROR", Color("#ff2a2a")]
	var m: String = game.mode()["id"]
	if game.state != "play":
		var txt := "ROUND OVER" if game.state == "results" else ("GET READY" if game.state == "countdown" else "FREE PLAY")
		return [txt, Color("#7bdff2")]
	if m == "sword":
		if not player.alive:
			return ["POOFED" if player.out_how == "poofed" else "OUT", Color("#ff7a45")]
		return ["HP %d" % ceili(player.health), Color("#ff5a5a").lerp(Color("#7bed9f"), clampf(player.health / Game.MAX_HEALTH, 0.0, 1.0))]
	if not player.alive and (m == "tag" or m == "infection" or m == "orbs" or m == "horror"):
		return ["YOU FELL" if player.out_how == "fell" else "OUT", Color("#ff7a45")]
	if m == "tag":
		return ["YOU'RE IT!", Color("#ff7a45")] if player.it else ["SAFE", Color("#7bed9f")]
	if m == "infection":
		return ["SPORED", Color("#6dff7a")] if player.infected else ["CLEAN", Color("#7bdff2")]
	if m == "horror":
		return ["MONSTER", Color("#d9ffe0")] if player.infected else ["SURVIVOR", Color("#7bdff2")]
	if m == "orbs":
		return ["ORBS %d" % player.score, Color("#ffd166")]
	if m == "combined":
		if not player.alive:
			return ["FELL" if player.out_how == "fell" else "MELTED", Color("#ff7a45")]
		if player.infected:
			return ["SPORED · %d" % player.score, Color("#6dff7a")]
		return ["ORBS %d" % player.score, Color("#ffd166")]
	if not player.alive:
		return ["FELL" if player.out_how == "fell" else "MELTED", Color("#ff7a45")]
	return ["ALIVE", Color("#ffd166")]


func _paint_wrist(c: Control) -> void:
	var st := _status()
	rr(c, Rect2(6, 6, 244, 148), 26, Color(0.11, 0.063, 0.2, 0.9), 6, st[1])
	c.draw_string(font_semi, Vector2(0, 40), game.mode()["name"], HORIZONTAL_ALIGNMENT_CENTER, 256, 24, Color("#e9d9ff"))
	var t := "--:--"
	if game.state == "play":
		t = Game.fmt_time(game.timer)
	elif game.state == "countdown":
		t = str(maxi(1, ceili(game.timer)))
	elif game.state == "results":
		t = Game.fmt_time(game.result_timer)
	c.draw_string(font_bold, Vector2(0, 98), t, HORIZONTAL_ALIGNMENT_CENTER, 256, 52, Color("#fff7ec"))
	c.draw_string(font_bold, Vector2(0, 138), st[0], HORIZONTAL_ALIGNMENT_CENTER, 256, 28, st[1])


# --------------------------------------------------------------- board
func _label(id: String) -> String:
	match id:
		"prev", "next":
			return "MODE"
		"start":
			return "START" if game.state == "free" else "STOP"
		"bots":
			return "BOTS %d" % game.bot_count()
		"level":
			return Game.DIFFICULTY[game.difficulty]["name"]
		"color":
			return "WARDROBE"
		"turn":
			return ("SMOOTH TURN" if player.smooth_turn else "SNAP TURN") if player.snap_turn else "NO TURN"
		"board":
			return "CLOSE" if board_view == "candy" else "LEADERBOARDS"
	return id


func _draw_labels() -> void:
	for b in buttons:
		var label: Label3D = b["label"]
		var text := "ERROR" if error_mode else _label(b["id"])
		label.text = text
		var room: float = b["w"] * (0.55 if b["id"] in ["prev", "next", "color"] else 0.84)
		var tw := font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		label.pixel_size = minf(b["h"] * 0.42 / 64.0, room / maxf(tw, 1.0))
		if error_mode:
			b["mat"].set_shader_parameter("color", Color("#d61f1f"))
			label.modulate = Color("#1a0000")
		else:
			# (V2.6.2) back to its own color after the ERROR world (only START
			# used to come back: the rest stayed red)
			label.modulate = INK
			if b["id"] == "start":
				b["mat"].set_shader_parameter("color", Color("#51cf66") if game.state == "free" else Color("#ff6b6b"))
			else:
				b["mat"].set_shader_parameter("color", b["color"])
		if b.has("swatch_mat"):
			b["swatch_mat"].albedo_color = Color.BLACK if error_mode else player.color


func _row_stat(e) -> String:
	if game.state != "play":
		return ""
	var m: String = game.mode()["id"]
	if not e.alive and m != "combined" and m != "lava":
		return "out"
	if m == "tag":
		return "%ds" % int(e.it_time)
	if m == "infection":
		return "spored" if e.infected else "clean"
	if m == "horror":
		return "monster" if e.infected else "alive"
	if m == "orbs":
		return str(e.score)
	if m == "combined":
		return str(e.score) if e.alive else "out"
	if m == "sword":
		return "%d HP" % ceili(e.health)
	return "alive" if e.alive else (e.out_how if e.out_how != "" else "melted")


const BOARD_SIZE := Vector2(2.6, 1.42)
const BOARD_PX := Vector2(1024, 560)
## a button on a scoreboard row (meters), and room for two of them (pixels)
const ROW_BTN := Vector2(0.14, 0.085)
const ROW_BTNS_PX := 128.0
## (V2.5) the speaker icon on a row (meters), and room for it (pixels)
const ROW_ICON := 0.07
const ROW_ICON_PX := 34.0


## Buttons on real players' rows on or off (their scores move out of the way).
func set_row_buttons(on: bool) -> void:
	if on != row_btns_on:
		row_btns_on = on
		dirty = true


## (V2.5) Speaker icons on the rows of everyone in the room (yours too).
func set_row_icons(on: bool) -> void:
	if on != row_icons_on:
		row_icons_on = on
		dirty = true


## Is this player on a row of the scoreboard (the first 10, not while it
## shows a round's results or the leaderboard)?
func on_board(e: Node) -> bool:
	if board_mesh == null or (game.state == "results" and game.results.size() > 0):
		return false
	# (V2.6.1) not while the board shows the leaderboard (its BAN and MUTE
	# buttons stayed up over it)
	if board_view != "room":
		return false
	var i := game.ents.find(e)
	return i >= 0 and i < 10


## Where a button sits on a player's scoreboard row, facing out of the board:
## k = 0 the rightmost (BAN), 1 left of it (MUTE).
func row_button(e: Node, k: int) -> Transform3D:
	var i := maxi(game.ents.find(e), 0)
	var col_w := (BOARD_PX.x - 100.0) / 2.0
	var cx := 40.0 + floorf(i / 5.0) * (col_w + 20.0)
	var cy := 236.0 + (i % 5) * 46.0
	var bw := ROW_BTN.x / BOARD_SIZE.x * BOARD_PX.x
	var px := Vector2(cx - 8.0 + col_w - 10.0 - bw * 0.5 - k * (bw + 6.0), cy + 20.0)
	var local := Vector3((px.x / BOARD_PX.x - 0.5) * BOARD_SIZE.x, (0.5 - px.y / BOARD_PX.y) * BOARD_SIZE.y, 0.013)
	var gt := board_mesh.global_transform
	return Transform3D(gt.basis.orthonormalized(), gt * local)


## Where a row's speaker icon sits: left of MUTE on other players' rows, at
## the end of yours.
func row_icon(e: Node) -> Transform3D:
	var i := maxi(game.ents.find(e), 0)
	var col_w := (BOARD_PX.x - 100.0) / 2.0
	var cx := 40.0 + floorf(i / 5.0) * (col_w + 20.0)
	var cy := 236.0 + (i % 5) * 46.0
	var bw := ROW_BTN.x / BOARD_SIZE.x * BOARD_PX.x
	var iw := ROW_ICON / BOARD_SIZE.x * BOARD_PX.x
	var right := cx - 8.0 + col_w - 10.0
	var x := right - iw * 0.5 - 2.0
	if e is RemoteAvatar and row_btns_on:
		x = right - 2.0 * bw - 10.0 - iw * 0.5
	var local := Vector3((x / BOARD_PX.x - 0.5) * BOARD_SIZE.x, (0.5 - (cy + 20.0) / BOARD_PX.y) * BOARD_SIZE.y, 0.014)
	var gt := board_mesh.global_transform
	return Transform3D(gt.basis.orthonormalized(), gt * local)


func _paint_board(c: Control) -> void:
	var W := 1024.0
	var H := 560.0
	if error_mode:
		c.draw_rect(Rect2(0, 0, W, H), Color("#120000"))
		for i in range(14):
			c.draw_rect(Rect2(0, randf() * H, W, 2.0 + randf() * 6.0), Color(1, 0.1, 0.1, 0.15 + randf() * 0.2))
		c.draw_string_outline(font_bold, Vector2(0, H * 0.5 + 60), "ERROR", HORIZONTAL_ALIGNMENT_CENTER, W, 190, 14, Color.BLACK)
		c.draw_string(font_bold, Vector2(0, H * 0.5 + 60), "ERROR", HORIZONTAL_ALIGNMENT_CENTER, W, 190, Color("#ff2a2a"))
		return
	if new_look:
		_paint_new(c, W, H)
		if board_view == "candy":
			_paint_leaderboard(c, W)
			return
	else:
		c.draw_rect(Rect2(0, 0, W, H), Color("#5e3a22"))
		board_panel(c, Rect2(12, 12, W - 24, H - 24), 26)
	if board_view == "candy":
		_paint_leaderboard(c, W)
		return
	if not new_look:
		c.draw_string(font_bold, Vector2(40, 80), "SHROOM", HORIZONTAL_ALIGNMENT_LEFT, -1, 50, Color("#ffb347"))
		var tw := font_bold.get_string_size("SHROOM ", HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x
		c.draw_string(font_bold, Vector2(40 + tw, 80), "SCRAMBLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 50, Color("#7bdff2"))
		var mt: String = game.mode()["name"]
		var mw := font_bold.get_string_size(mt, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x + 96.0
		rr(c, Rect2(W - 40 - mw, 34, mw, 58), 29, Color("#ffd166"))
		tri(c, Vector2(W - 40 - mw + 26, 63), 11, -1.0, INK)
		tri(c, Vector2(W - 66, 63), 11, 1.0, INK)
		c.draw_string(font_bold, Vector2(W - 40 - mw, 75), mt, HORIZONTAL_ALIGNMENT_CENTER, mw, 34, INK)

	var line := ""
	var sub := ""
	var col := Color("#7bdff2")
	var ents: Array = game.ents
	if game.state == "free":
		line = "FREE PLAY"
		sub = "Punch START on the console to begin a round"
	elif game.state == "countdown":
		line = "GET READY… %d" % maxi(1, ceili(game.timer))
		col = Color("#ffd166")
	elif game.state == "play":
		line = Game.fmt_time(game.timer)
		col = Color("#fff7ec")
		var m: String = game.mode()["id"]
		if m == "tag":
			for e in ents:
				if e.it:
					sub = "YOU are IT" if e == player else ("%s is IT" % e.pname)
		elif m == "infection":
			var clean := 0
			for e in ents:
				if not e.infected:
					clean += 1
			sub = "%d of %d still clean" % [clean, ents.size()]
		elif m == "orbs":
			sub = ("You have %d orbs" % player.score) if game.human_active else "Grab the orbs!"
		elif m == "combined":
			var standing := 0
			var clean_n := 0
			for e in ents:
				if e.alive:
					standing += 1
					if not e.infected:
						clean_n += 1
			sub = "%d standing · %d clean · lava %.1fm" % [standing, clean_n, maxf(0.0, game.lava_y)]
		else:
			var alive_n := 0
			for e in ents:
				if e.alive:
					alive_n += 1
			sub = "%d still standing · lava %.1fm" % [alive_n, maxf(0.0, game.lava_y)]
	else:
		line = "ROUND OVER"
		sub = "Next round in %d…" % maxi(0, ceili(game.result_timer))
		col = Color("#ffd166")
	if new_look:
		_paint_new_top(c, W, line, sub, col)
	else:
		c.draw_string(font_bold, Vector2(40, 160), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, col)
		var lw := font_bold.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
		c.draw_string(font_semi, Vector2(40 + lw + 26, 156), sub, HORIZONTAL_ALIGNMENT_LEFT, W - 80 - lw - 26, 30, Color("#e9d9ff"))
		c.draw_string(font_reg, Vector2(40, 202), game.mode()["desc"], HORIZONTAL_ALIGNMENT_LEFT, W - 80, 25, Color("#cbb8f0"))

	var showing_results := game.state == "results" and game.results.size() > 0
	var rows := []
	if showing_results:
		rows = game.results
	else:
		for e in ents:
			var badge := ""
			if e.it:
				badge = "IT"
			elif e.infected:
				badge = "MONSTER" if game.mode()["id"] == "horror" else "SPORED"
			elif not e.alive and game.state == "play":
				badge = "OUT"
			# real players' IDs (the owner's stays hidden from everyone else)
			var rid: String = my_id if e == player else (e.pid if e is RemoteAvatar else "")
			# (room on the right for MUTE and BAN, and the speaker icon)
			var room := (ROW_BTNS_PX if row_btns_on and e is RemoteAvatar else 0.0) + (ROW_ICON_PX if row_icons_on and (e is RemoteAvatar or e == player) else 0.0)
			rows.append({"name": e.pname, "color": e.color, "stat": _row_stat(e), "me": e == player, "badge": badge, "pid": rid,
				"btns": row_btns_on and e is RemoteAvatar, "room": room})
	var col_w := (W - 100.0) / 2.0
	var row_h := 46.0
	for i in range(mini(rows.size(), 10)):
		var r: Dictionary = rows[i]
		var cx := 40.0 + floorf(i / 5.0) * (col_w + 20.0)
		var cy := 236.0 + (i % 5) * row_h
		if new_look:
			# (every player on a card of their own, with a mushroom in their color)
			rr(c, Rect2(cx - 8, cy, col_w, row_h - 6), 14, Color(1.0, 0.82, 0.4, 0.22) if r["me"] else Color(1, 1, 1, 0.07), 2.0 if r["me"] else 0.0, Color("#ffd166"))
		elif r["me"]:
			rr(c, Rect2(cx - 8, cy, col_w, row_h - 6), 12, Color(1.0, 0.82, 0.4, 0.14))
		var x := cx + 6.0
		if showing_results:
			c.draw_string(font_bold, Vector2(x, cy + 30), "%d." % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("#ffd166") if i == 0 else Color("#9f8cc9"))
			x += 38.0
		if new_look:
			_little_shroom(c, Vector2(x + 13, cy + 21), 15.0, r["color"])
		else:
			c.draw_circle(Vector2(x + 12, cy + 20), 12, r["color"])
		var name_col := Color("#ffd166") if r["me"] else Color("#fff7ec")
		var row_id: String = r.get("pid", "")
		if row_id != "":
			# a real player's ID, small under their name
			c.draw_string(font_semi, Vector2(x + 34, cy + 22), r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, name_col)
			c.draw_string(font_semi, Vector2(x + 34, cy + 39), "Id: " + row_id, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#cbb8f0"))
		else:
			c.draw_string(font_semi, Vector2(x + 34, cy + 30), r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, name_col)
		var badge: String = r.get("badge", "")
		if badge != "":
			var nw := font_semi.get_string_size(r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
			var bw := font_bold.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 18.0
			var bcol := Color("#ff7a45") if badge == "IT" else (Color("#4cd964") if badge == "SPORED" else (Color("#d9ffe0") if badge == "MONSTER" else Color("#8a7aa8")))
			rr(c, Rect2(x + 44 + nw, cy + 8, bw, 26), 13, bcol)
			c.draw_string(font_bold, Vector2(x + 53 + nw, cy + 28), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#1d1233"))
		var stat: String = r["stat"]
		if stat != "":
			# (left of the BAN and MUTE buttons, when they're on this row)
			var room: float = r.get("room", ROW_BTNS_PX if r.get("btns", false) else 0.0)
			c.draw_string(font_semi, Vector2(cx, cy + 29), stat, HORIZONTAL_ALIGNMENT_RIGHT, col_w - 20.0 - room, 24, Color("#cbb8f0"))
	for i in range(mini(game.feed.size(), 2)):
		c.draw_string(font_reg, Vector2(40, 498 + i * 28), "• " + game.feed[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#9f8cc9") if i > 0 else Color("#cbb8f0"))
	if game.human_active:
		c.draw_string(font_reg, Vector2(0, 526), "Push off with your hands · let go to fling!", HORIZONTAL_ALIGNMENT_RIGHT, W - 40, 22, Color("#9f8cc9"))


## (build 89) The new map's scoreboard: a night sky over a mushroom field.
const MODE_COLORS := {"tag": "#ff8a4c", "infection": "#69db7c", "orbs": "#ffd43b", "lava": "#ff6b6b", "combined": "#e599f7", "sword": "#74c0fc", "horror": "#b2f2bb"}


func _paint_new(c: Control, W: float, H: float) -> void:
	var top := Color("#1b3a5c")
	var low := Color("#0d1a33")
	for i in range(28):
		var k := i / 27.0
		c.draw_rect(Rect2(0, H * i / 28.0, W, H / 28.0 + 1.0), top.lerp(low, k))
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 11
	for i in range(70):
		var p := Vector2(rnd.randf() * W, rnd.randf() * H * 0.8)
		c.draw_circle(p, rnd.randf_range(0.7, 2.1), Color(1, 1, 1, rnd.randf_range(0.10, 0.5)))
	# hills and mushrooms along the bottom
	var hill := PackedVector2Array([Vector2(0, H)])
	for i in range(33):
		var x := W * i / 32.0
		hill.append(Vector2(x, H - 26.0 - 13.0 * sin(x * 0.011 + 0.6) - 7.0 * sin(x * 0.027)))
	hill.append(Vector2(W, H))
	c.draw_colored_polygon(hill, Color("#122b3a"))
	for q in [[38, 34, "#23506a"], [84, 22, "#1d4560"], [952, 40, "#23506a"], [1000, 24, "#1d4560"], [905, 20, "#1d4560"]]:
		_little_shroom(c, Vector2(q[0], H - 44.0 - float(q[1]) * 0.1), float(q[1]), Color(q[2]), Color(q[2]).darkened(0.12))


static func _little_shroom(c: Control, p: Vector2, r: float, color: Color, stem := Color("#fff1dc")) -> void:
	c.draw_rect(Rect2(p.x - r * 0.22, p.y, r * 0.44, r * 0.85), stem)
	var cap := PackedVector2Array()
	for i in range(13):
		var a := PI + PI * i / 12.0
		cap.append(p + Vector2(cos(a) * r, sin(a) * r * 0.95 + r * 0.12))
	c.draw_colored_polygon(cap, color)
	if r < 18.0:
		c.draw_circle(p + Vector2(-r * 0.32, -r * 0.35), r * 0.17, Color(1, 1, 1, 0.85))
		c.draw_circle(p + Vector2(r * 0.30, -r * 0.22), r * 0.13, Color(1, 1, 1, 0.85))


## Its top: the mode on a big ribbon in its own color, the time (or what's
## going on) large, and under them what it's about.
func _paint_new_top(c: Control, W: float, line: String, sub: String, col: Color) -> void:
	var mode: Dictionary = game.mode()
	var mc := Color(MODE_COLORS.get(mode["id"], "#ffd166"))
	var mw := maxf(300.0, font_bold.get_string_size(mode["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x + 130.0)
	rr(c, Rect2(28, 28, mw, 76), 38, mc.darkened(0.35))
	rr(c, Rect2(28, 24, mw, 74), 37, mc)
	rr(c, Rect2(44, 30, mw - 32, 22), 11, Color(1, 1, 1, 0.22))
	tri(c, Vector2(62, 62), 13, -1.0, INK)
	tri(c, Vector2(28 + mw - 34, 62), 13, 1.0, INK)
	c.draw_string(font_bold, Vector2(28, 77), mode["name"], HORIZONTAL_ALIGNMENT_CENTER, mw, 46, INK)
	var room := W - 28.0 - mw - 60.0
	var size := 66
	var lw := font_bold.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if lw > room:
		size = int(size * room / lw)
	c.draw_string(font_bold, Vector2(W - 32.0 - room, 86), line, HORIZONTAL_ALIGNMENT_RIGHT, room, size, col)
	c.draw_string(font_semi, Vector2(36, 146), sub, HORIZONTAL_ALIGNMENT_LEFT, W - 72, 32, Color("#fff7ec"))
	c.draw_string(font_reg, Vector2(36, 186), mode["desc"], HORIZONTAL_ALIGNMENT_LEFT, W - 72, 25, Color("#a9cfe8"))
	c.draw_line(Vector2(36, 210), Vector2(W - 36, 210), Color(1, 1, 1, 0.14), 2.0)


## The candy cane leaderboard: the top 10 of everyone (from PlayFab, every
## 30 minutes), 1st yellow, 2nd dark gray, 3rd dark yellow, the rest light gray.
func _paint_leaderboard(c: Control, W: float) -> void:
	var money := "CANDY CANES" if xmas else "SHROOMS"
	c.draw_string(font_bold, Vector2(40, 80), ("CANDY CANE" if xmas else "SHROOM") + " LEADERBOARD", HORIZONTAL_ALIGNMENT_LEFT, -1, 50,
		Color("#ff8787") if xmas else Color("#ffb347"))
	c.draw_string(font_semi, Vector2(40, 132), "Top 10 of everyone  ·  updates every 30 minutes", HORIZONTAL_ALIGNMENT_LEFT, -1, 30,
		Color("#e9d9ff"))
	var rows: Array = playfab.leaderboard if playfab else []
	if rows.is_empty():
		var note := "No one yet!"
		if playfab and playfab.state == "disabled":
			note = "No leaderboard in this copy"
		elif playfab == null or playfab.state != "in":
			note = "Signing in to PlayFab..." if playfab and playfab.state in ["off", "signing_in"] else "Can't reach PlayFab right now"
		elif playfab.lb_state == "":
			note = "Loading..."
		elif playfab.lb_state == "failed":
			note = "Couldn't get the leaderboard"
		c.draw_string(font_bold, Vector2(0, 330), note, HORIZONTAL_ALIGNMENT_CENTER, W, 44, Color("#cbb8f0"))
	var col_w := (W - 100.0) / 2.0
	var row_h := 46.0
	for i in range(mini(rows.size(), 10)):
		var r: Dictionary = rows[i]
		var cx := 40.0 + floorf(i / 5.0) * (col_w + 20.0)
		var cy := 180.0 + (i % 5) * row_h
		var bg := rank_color(i)
		var ink := Color.WHITE if bg.get_luminance() < 0.45 else INK
		rr(c, Rect2(cx - 8, cy, col_w, row_h - 6), 12, bg, 3.0 if r.get("me", false) else 0.0, Color.WHITE)
		c.draw_string(font_bold, Vector2(cx + 6, cy + 29), ordinal(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, ink)
		c.draw_string(font_semi, Vector2(cx + 66, cy + 29), str(r.get("name", "?")), HORIZONTAL_ALIGNMENT_LEFT, col_w - 190.0, 26, ink)
		c.draw_string(font_bold, Vector2(cx, cy + 29), str(r.get("value", 0)), HORIZONTAL_ALIGNMENT_RIGHT, col_w - 24.0, 26, ink)
	c.draw_string(font_semi, Vector2(40, 452), "You: %d %s" % [player.shrooms, money.to_lower()], HORIZONTAL_ALIGNMENT_LEFT, -1, 28,
		Color("#ffd166"))
	if playfab and playfab.lb_problem != "":
		c.draw_string(font_reg, Vector2(40, 494), playfab.lb_problem, HORIZONTAL_ALIGNMENT_LEFT, W - 80, 22, Color("#ff8787"))
	c.draw_string(font_reg, Vector2(0, 526), "Press CLOSE to go back", HORIZONTAL_ALIGNMENT_RIGHT, W - 40, 22, Color("#9f8cc9"))


static func rank_color(i: int) -> Color:
	return RANK_COLORS[mini(i, RANK_COLORS.size() - 1)]


static func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]


## The LEADERBOARDS / CLOSE button.
func _lb_button() -> Node3D:
	for b in buttons:
		if b["id"] == "board":
			return b["mesh"]
	return null


# --------------------------------------------------------------- input
## how many buttons have been pressed (a computer click stops reaching at one)
var presses := 0
var last_press := ""
## your player ID (shown under your name on the scoreboard)
var my_id := ""


func press(b: Dictionary, t: float, hand) -> void:
	presses += 1
	last_press = str(b["id"])
	if t < b["cool"]:
		return
	if error_mode:
		b["cool"] = t + 0.35
		b["down_until"] = t + 0.15
		return
	b["cool"] = t + 0.35
	b["down_until"] = t + 0.15
	sfx.click(b["mesh"].global_position)
	if hand != null:
		player.haptic(hand, 0.55, 0.035)
	match b["id"]:
		"prev", "next", "start", "bots", "level":
			round_button(str(b["id"]))
		"color":
			if on_wardrobe.is_valid():
				on_wardrobe.call()
		"turn":
			player.snap_turn = not player.snap_turn
			toast("SNAP TURN ON" if player.snap_turn else "SNAP TURN OFF", Color("#ffd43b"))
		"board":
			if board_view == "room":
				# the leaderboard; CLOSE comes up in its place a second later
				board_view = "candy"
				close_at = t + CLOSE_AFTER
				(b["mesh"] as Node3D).visible = false
			else:
				board_view = "room"
	labels_dirty = true
	dirty = true


## MODE, START, BOTS and the difficulty (also the computer's Q/E/Enter keys).
## Online only the host changes the round, and a round needs enough real
## players for its mode.
func round_button(id: String) -> void:
	if game.remote:
		toast("Only the host can change the round", Color("#7bdff2"), true)
		return
	match id:
		"prev":
			game.next_mode(-1)
		"next":
			game.next_mode(1)
		"start":
			var need := game.missing_players()
			if game.state == "free" and need > 0:
				toast("NEED %d MORE PLAYER%s" % [need, "S" if need > 1 else ""], Color("#ffd166"), true)
			else:
				game.toggle_round()
		"bots":
			game.cycle_bots()
			toast("%d BOTS" % game.bot_count(), Color("#74c0fc"))
		"level":
			game.cycle_difficulty()
			toast(Game.DIFFICULTY[game.difficulty]["name"], Color("#b197fc"))
	labels_dirty = true
	dirty = true


func update(dt: float, t: float, vr_active: bool, view_pos: Vector3, view_basis: Basis) -> void:
	clock = t
	var inv := panel.global_transform.affine_inverse()
	for hi in range(2):
		var h = player.hands[hi]
		var lp: Vector3 = inv * h.pos
		for b in buttons:
			var inside: bool = vr_active and (b["mesh"] as Node3D).visible and absf(lp.x - b["x"]) < b["w"] / 2.0 + 0.02 and absf(lp.y - b["y"]) < b["h"] / 2.0 + 0.02 \
				and lp.z < FACE_Z + BTN_D + VRPlayer.HAND_R + 0.015 and lp.z > -0.1
			if inside and not b["inside"][hi]:
				press(b, t, h)
			b["inside"][hi] = inside
	for b in buttons:
		var mesh: MeshInstance3D = b["mesh"]
		GameUI.light(b, t < b["down_until"])
		var target: float = b["z"] - 0.03 if t < b["down_until"] else b["z"]
		mesh.position.z += (target - mesh.position.z) * (1.0 - exp(-30.0 * dt))
	# CLOSE shows up a second after LEADERBOARDS
	if close_at > 0.0 and t >= close_at:
		close_at = -1.0
		_lb_button().visible = true
		labels_dirty = true
	if labels_dirty:
		labels_dirty = false
		_draw_labels()
	var live := game.state != "free"
	if t > board_at and (dirty or (live and t > board_tick)):
		dirty = false
		board_at = t + 0.3
		board_tick = t + 1.0
		_redraw(board_vp, board_canvas)
	wrist_quad.visible = vr_active and not hide_watch
	if vr_active:
		# your own forearm can cross in front of the watch when you raise it, so
		# it's drawn over your arms, but only while nothing solid is between your
		# eyes and the watch (so it never shows through a wall or mushroom)
		var on_top := player.phys.segment_clear(player.near, view_pos, wrist_quad.global_position, 0.005, 0.05)
		if on_top != wrist_mat.no_depth_test:
			wrist_mat.no_depth_test = on_top
	if vr_active and t > wrist_at:
		wrist_at = t + 0.5
		_redraw(wrist_vp, wrist_canvas)
	_update_toast(dt, view_pos, view_basis)
