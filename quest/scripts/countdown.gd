class_name Countdown
extends Node3D
## (build 84) The big countdown on top of the scoreboard: days, hours, minutes
## and seconds until December 25th 2026 at 1:00 PM in New York. (Build 99) It's
## one moment for the whole world, on the internet's time: where it's an hour
## later, it ends at 2:00 PM there. (Till build 98 it was 1:00 PM on everyone's
## own clock.) In a room it's the host's countdown.
##
## When it hits 0 the Christmas season ends, live and just once (XmasEnd): only
## whoever is in the game at that second sees it. A game started after that
## has no snow and no countdown.

## (internet time, UTC: five hours ahead of New York)
const END := {"year": 2026, "month": 12, "day": 25, "hour": 18, "minute": 0, "second": 0}
## the sign (meters and pixels), how high it stands over the board's roof, and
## where that roof is from the middle of the board
const SIZE := Vector2(2.5, 0.83)
const PX := Vector2(1024, 340)
const LEGS := 0.09
const ROOF := Vector3(0, 0.86, -0.02)
const THICK := 0.07
## this many beeps to go, and red digits
const LAST := 10
const LATE := 60.0
## the host says when it's over this often (seconds), and a guest's own clock
## starts it only this long after the host should have
const TELL_EVERY := 15.0
const HOST_LATE := 4.0
## found out this much later (the headset was asleep, say): you weren't there
const GRACE := 90.0
const GREEN := Color("#0d3b26")
const GREEN_LIT := Color("#14603a")
const RED := Color("#e03131")
const CREAM := Color("#fff7ec")
const GOLD := Color("#ffd43b")
const BULBS := [Color("#ff4d4d"), Color("#ffd43b"), Color("#51cf66"), Color("#4dabf7")]
const BULB_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled;
varying float lit;
void vertex() {
	// (every bulb fades up and down slowly, its neighbours the other way)
	lit = 0.62 + 0.38 * sin(TIME * 2.6 + float(INSTANCE_ID) * 3.14159);
}
void fragment() {
	ALBEDO = COLOR.rgb * lit + vec3(0.22) * smoothstep(0.75, 1.0, lit);
}
"""

var main
var player: VRPlayer
var shown := false
var root: Node3D
var vp: SubViewport
var canvas: Control
var col := -1
var check_at := 0.0
var tell_at := 0.0
## how long it had left the last time we looked (it hits 0 when that goes from
## above 0 to 0: a game started later never sees that), and the last whole second
var was_left := INF
var painted := -1
var over := false
## in someone's room whose countdown ends later than yours: yours hit 0 with
## you in the game, so you get to see it as soon as you leave them
var owed := false
var own_was := INF
## in someone else's room: when the host's countdown ends (0: they never said)
var host_end := 0.0
## (self-test, pictures and the owner's test) pretend this is left (seconds)
var fake_left := INF
## (self-test) pretend yours ends at this moment
var fake_end := 0.0
var beeps := 0
## called at 0 (main: XmasEnd), with true if you weren't there for it
var on_zero: Callable


func setup(p_main) -> void:
	main = p_main
	player = main.player
	if OS.has_feature("editor"):
		# (tests here, never in the game you download: it ends in this many
		# seconds)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--endin="):
				fake_end = main.identity.now_unix() + float(a.substr(8))
	was_left = left()
	own_was = was_left
	over = was_left <= 0.0
	_check()


# ===================================================================== time

## That moment, the same for everyone (seconds, UTC).
static func end_here() -> float:
	return float(Time.get_unix_time_from_datetime_dict(END))


func own_end() -> float:
	return fake_end if fake_end > 0.0 else end_here()


## When it ends: the host's in someone else's room, else yours.
func end_at() -> float:
	return host_end if host_end > 0.0 and _guest() else own_end()


func _guest() -> bool:
	return main != null and main.net != null and main.net.mode == Net.JOINED


func left() -> float:
	if fake_left != INF:
		return fake_left
	return end_at() - main.identity.now_unix()


## [days, hours, minutes, seconds]
static func parts(seconds: float) -> Array:
	var s := maxi(0, ceili(seconds))
	return [s / 86400, (s / 3600) % 24, (s / 60) % 60, s % 60]


## "DECEMBER 25TH, 1:00 PM": when it hits 0 on your own clock.
func when_text(offset := INF) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(end_at() + (OGStand.local_offset() if offset == INF else offset)))
	var h: int = d["hour"]
	return "DECEMBER %d%s, %d:%02d %s" % [d["day"], "TH" if int(d["day"]) >= 4 else "", (h + 11) % 12 + 1, d["minute"], "PM" if h >= 12 else "AM"]


# ==================================================================== rooms

## Hosting: when it ends, for someone who came in (and now and then for all).
func net_event() -> Dictionary:
	return {"t": "cd", "e": own_end()}


## The host's countdown: when it ends, or that it just did.
func on_host(ev: Dictionary) -> void:
	if not _guest():
		return
	var e := float(ev.get("e", 0.0))
	# (yours is over already: it's one time only)
	if not main.xmas:
		return
	# (nothing silly: within two days of ours, wherever they live)
	if absf(e - own_end()) < 2.0 * 86400.0:
		host_end = e
		over = left() <= 0.0 and not bool(ev.get("go", false))
	if bool(ev.get("go", false)) and was_left > 0.0 and was_left < 60.0:
		_zero()


# ==================================================================== build

## Is it there? Until it hits 0; not in the broken, dream or ERROR worlds.
func _check() -> void:
	var dd = main.death_dream
	var want: bool = not over and left() > 0.0 and main.xmas and not main.hollow.active and not (dd != null and dd.blocks_world())
	if want and not shown:
		_build()
	elif not want and shown:
		hide_sign()


func _build() -> void:
	shown = true
	var bt: Transform3D = main.ui.board_mesh.global_transform.orthonormalized()
	root = Node3D.new()
	root.name = "Countdown"
	root.top_level = true
	add_child(root)
	root.global_transform = Transform3D(bt.basis, bt * (ROOF + Vector3(0, LEGS + SIZE.y * 0.5, 0)))
	vp = main.ui._viewport(Vector2i(PX), false)
	canvas = main.ui._canvas(vp, _paint)
	var pic := Level.unshaded(Color.WHITE)
	pic.albedo_texture = vp.get_texture()
	pic.disable_fog = true
	# the same on both sides
	for side in range(2):
		var q := QuadMesh.new()
		q.size = SIZE
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = pic
		mi.position.z = (THICK * 0.5 + 0.002) * (1.0 if side == 0 else -1.0)
		mi.rotation.y = 0.0 if side == 0 else PI
		root.add_child(mi)
	_frame()
	_bulbs()
	var ph: Phys = main.level.phys
	var half := Vector3(SIZE.x * 0.5 + 0.05, SIZE.y * 0.5 + 0.05, THICK * 0.5 + 0.02)
	if col < 0:
		col = ph.add_box(root.global_position, half, bt.basis, "wood")
		main.level.nav.block_colliders(ph, PackedInt32Array([col]))
	else:
		ph.set_box(col, root.global_position, half, bt.basis)
	painted = -1
	_repaint()


## A red wooden frame, two legs on the roof, and snow along the top.
func _frame() -> void:
	var red := Level.lambert(Color("#a61e1e"))
	var wood := Level.lambert(Color("#5e3a22"))
	var snow := Level.lambert(Color("#f4f8ff"))
	var w := SIZE.x
	var h := SIZE.y
	var parts_ := [[Vector3(w, h, THICK), Vector3.ZERO, wood],
		[Vector3(w + 0.1, 0.05, THICK + 0.04), Vector3(0, h * 0.5 + 0.025, 0), red], [Vector3(w + 0.1, 0.05, THICK + 0.04), Vector3(0, -h * 0.5 - 0.025, 0), red],
		[Vector3(0.05, h, THICK + 0.04), Vector3(-w * 0.5 - 0.025, 0, 0), red], [Vector3(0.05, h, THICK + 0.04), Vector3(w * 0.5 + 0.025, 0, 0), red],
		[Vector3(0.08, LEGS, 0.08), Vector3(-w * 0.36, -h * 0.5 - 0.05 - LEGS * 0.5 + 0.03, 0), wood], [Vector3(0.08, LEGS, 0.08), Vector3(w * 0.36, -h * 0.5 - 0.05 - LEGS * 0.5 + 0.03, 0), wood]]
	for p in parts_:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		mi.mesh = bm
		mi.material_override = p[2]
		mi.position = p[1]
		root.add_child(mi)
	# the snow: soft lumps in one mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 10
	ball.rings = 5
	var rng := RandomNumberGenerator.new()
	rng.seed = 1225
	for i in range(15):
		var x := lerpf(-w * 0.5, w * 0.5, (i + 0.5) / 15.0)
		var s := Vector3(rng.randf_range(0.12, 0.17), rng.randf_range(0.03, 0.065), THICK * 0.5 + rng.randf_range(0.03, 0.05))
		st.append_from(ball, 0, Transform3D(Basis.from_scale(s), Vector3(x, h * 0.5 + 0.05, 0)))
	var cap := MeshInstance3D.new()
	cap.mesh = st.commit()
	cap.material_override = snow
	root.add_child(cap)


## Christmas lights all the way round, on both sides (one draw).
func _bulbs() -> void:
	var at := []
	var w := SIZE.x * 0.5 + 0.025
	var h := SIZE.y * 0.5 + 0.025
	for i in range(18):
		var x := lerpf(-w, w, i / 17.0)
		at.append(Vector2(x, h))
		at.append(Vector2(x, -h))
	for i in range(1, 6):
		var y := lerpf(-h, h, i / 6.0)
		at.append(Vector2(-w, y))
		at.append(Vector2(w, y))
	var ball := SphereMesh.new()
	ball.radius = 0.019
	ball.height = 0.044
	ball.radial_segments = 8
	ball.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = ball
	mm.instance_count = at.size() * 2
	for i in range(mm.instance_count):
		var p: Vector2 = at[i % at.size()]
		var z := (THICK * 0.5 + 0.03) * (1.0 if i < at.size() else -1.0)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, p.y, z)))
		mm.set_instance_color(i, BULBS[(i / 2) % BULBS.size()])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BULB_SHADER
	m.shader = sh
	mi.material_override = m
	root.add_child(mi)


## Gone: the sign, its picture, and its solid part.
func hide_sign() -> void:
	shown = false
	if root:
		root.queue_free()
		root = null
	if vp:
		vp.queue_free()
		vp = null
		canvas = null
	if col >= 0:
		main.level.phys.park(col)
		player.let_go_of(col)


# ==================================================================== paint

func _repaint() -> void:
	if vp == null:
		return
	main.ui._redraw(vp, canvas)


func _paint(c: Control) -> void:
	var W := PX.x
	var H := PX.y
	var bold: Font = main.fonts["bold"]
	c.draw_rect(Rect2(0, 0, W, H), GREEN)
	# a candy cane edge
	var step := 34.0
	for side in range(2):
		var y := 0.0 if side == 0 else H - 16.0
		c.draw_rect(Rect2(0, y, W, 16), CREAM)
		var x := -step
		while x < W + step:
			c.draw_colored_polygon(PackedVector2Array([Vector2(x, y + 16), Vector2(x + 14, y), Vector2(x + 14 + step * 0.5, y), Vector2(x + step * 0.5, y + 16)]), RED)
			x += step
	var s := left()
	var late := s <= LATE
	c.draw_string(bold, Vector2(0, 62), when_text(), HORIZONTAL_ALIGNMENT_CENTER, W, 40, GOLD)
	var p := parts(s)
	var names := ["DAYS", "HOURS", "MIN", "SEC"]
	var bw := 210.0
	var gap := 26.0
	var x0 := (W - bw * 4.0 - gap * 3.0) * 0.5
	for i in range(4):
		var r := Rect2(x0 + i * (bw + gap), 80, bw, 156)
		GameUI.rr(c, r, 20, Color("#06170f"))
		GameUI.rr(c, Rect2(r.position + Vector2(5, 5), Vector2(bw - 10, 70)), 16, Color("#0e2a1d"))
		c.draw_rect(Rect2(r.position.x + 5, r.position.y + 76, bw - 10, 4), Color("#06170f"))
		var t := "%d" % p[i] if i == 0 else "%02d" % p[i]
		c.draw_string(bold, Vector2(r.position.x, 218), t, HORIZONTAL_ALIGNMENT_CENTER, bw, 150, Color("#ff6b6b") if late else CREAM)
		c.draw_string(bold, Vector2(r.position.x, 268), names[i], HORIZONTAL_ALIGNMENT_CENTER, bw, 30, Color("#b9e6cb"))
		if i < 3:
			for dy in [130.0, 186.0]:
				c.draw_circle(Vector2(r.position.x + bw + gap * 0.5, dy), 7.0, CREAM)
	c.draw_string(bold, Vector2(0, 312), "BE HERE WHEN IT HITS 0!", HORIZONTAL_ALIGNMENT_CENTER, W, 34, CREAM)


# =========================================================== every frame

func update(_dt: float, now: float) -> void:
	if now >= check_at:
		check_at = now + 1.0
		_check()
	var hosting: bool = main.net != null and main.net.mode == Net.HOSTING
	if hosting and not over and now >= tell_at:
		tell_at = now + TELL_EVERY
		main.net.send_event_all(net_event())
	if not _guest():
		host_end = 0.0
	if over:
		return
	var own: float = own_end() - main.identity.now_unix() if fake_left == INF else fake_left
	if _guest() and own <= 0.0 and own_was > 0.0 and own > -GRACE:
		owed = true
	own_was = own
	var s := left()
	if s <= 0.0:
		# (in someone's room the host starts it for everyone at once; if they
		# don't, a game from before this one say, it starts by itself)
		if was_left > 0.0 and (not _guest() or host_end <= 0.0 or s < -HOST_LATE):
			_zero(s < -GRACE and not owed)
		elif was_left <= 0.0:
			over = true
		return
	was_left = s
	var sec := ceili(s)
	if sec != painted:
		painted = sec
		if shown:
			_repaint()
			if sec <= LAST:
				beeps += 1
				main.sfx.beep(false)


## 0! (missed: it was a while ago, you weren't there)
func _zero(missed := false) -> void:
	if over:
		return
	over = true
	owed = false
	was_left = 0.0
	var hosting: bool = main.net != null and main.net.mode == Net.HOSTING
	if hosting:
		var ev := net_event()
		ev["go"] = true
		main.net.send_event_all(ev)
	if on_zero.is_valid():
		on_zero.call(missed)
	else:
		hide_sign()
