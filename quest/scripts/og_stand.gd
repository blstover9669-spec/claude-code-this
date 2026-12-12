class_name OGStand
extends Node3D
## The OG BADGE stand, behind where you spawn on the island (for everyone):
## the OG badge turning on top, text over it that keeps facing you ("Leaves in
## 3 days (14th)"), and FREE at the bottom: poke it and the OG BADGE is yours,
## in the wardrobe (COSMETICS, BADGES). It's there just this once: from
## December 11th 2026 (any time that day) until December 14th 2026 at 12:00 PM
## (your own time). Then it leaves and never comes back, not next month or
## ever (whoever got the badge keeps it).

## when it comes and when it leaves (your own clock's date and time)
const COMES := {"year": 2026, "month": 12, "day": 11, "hour": 0, "minute": 0, "second": 0}
const LEAVES := {"year": 2026, "month": 12, "day": 14, "hour": 12, "minute": 0, "second": 0}
## saved once it has left for good by the internet's time. (V2.1.0 saved
## "gone" from your clock alone, so a clock set ahead hid it for good: that
## one isn't read any more.)
const GONE_KEY := "gone_for_good"
## how far behind the spawn
const BEHIND := 2.4
const BTN_D := 0.03
## the FREE button, on the column's front near the bottom
const BTN_Y := 0.36
const BTN_SIZE := Vector2(0.44, 0.17)
## the column's front (FREE is on it), and how high the badge floats
const FRONT := 0.225
const BADGE_Y := 1.42
const SPIN := 0.7
const BASE := Color("#24163f")
const COLUMN := Color("#3b2470")
const GOLD := Color("#ffd166")
const ORANGE := Color("#ff9f43")
const GREEN := Color("#7bed9f")
const INK := Color("#2a1640")

var main
var player: VRPlayer
var font: Font
## the stand has left for good (saved, so it stays gone even if a clock is
## set back), and whether it's standing there now
var gone := false
var shown := false
var root: Node3D
var badge: Node3D
var label: Label3D
## FREE: its frame (the column's front), mesh, look and words
var face: Node3D
var btn_mesh: MeshInstance3D
var btn_mat: ShaderMaterial
var btn_label: Label3D
var btn_in := [false, false]
var cols := PackedInt32Array()
var check_at := 0.0
var cool := 0.0
var claims := 0
## (for the self-test) your clock's date and time as seconds, instead of now;
## hands to poke with
var fake_now := -1.0
var fake_hands: Array = []


func setup(p_main) -> void:
	main = p_main
	player = main.player
	font = main.fonts["bold"]
	gone = bool(main.profile.get_value("og", GONE_KEY, false))
	_check()


# ===================================================================== time

## How far your clock is from UTC (seconds).
static func local_offset() -> float:
	var here := Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system(false))
	var utc := Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system(true))
	return roundf(float(here - utc) / 60.0) * 60.0


## Your clock's date and time now, as seconds (on the internet's time when the
## game knows it, so setting the clock back doesn't bring the stand back).
func wall_now() -> float:
	if fake_now >= 0.0:
		return fake_now
	return main.identity.now_unix() + local_offset()


static func come_at() -> float:
	return float(Time.get_unix_time_from_datetime_dict(COMES))


static func leave_at() -> float:
	return float(Time.get_unix_time_from_datetime_dict(LEAVES))


func seconds_left() -> float:
	return leave_at() - wall_now()


## There from the 11th until the 14th at 12:00 PM: built when it's time, taken
## away when it isn't. Gone for good (saved) only once the internet's time
## says it's over, so a clock set wrong can't take it away for good.
func _check() -> void:
	var now := wall_now()
	if not gone and now >= leave_at() and main.identity.time_known:
		gone = true
		main.profile.set_value("og", GONE_KEY, true)
		main.profile.save(main.profile_path)
	var dd = main.death_dream
	var want: bool = not gone and now >= come_at() and now < leave_at() and not (dd != null and dd.blocks_world())
	if want and not shown:
		_build()
	elif not want and shown:
		_hide()


static func _midnight(d: Dictionary) -> int:
	return Time.get_unix_time_from_datetime_dict({"year": d["year"], "month": d["month"], "day": d["day"],
		"hour": 0, "minute": 0, "second": 0})


## "Leaves in 3 days (14th)" (calendar days: on the 11th it's 3), and on the
## 14th itself the hours and minutes left ("" once it's gone).
static func leaves_text(now_wall: float) -> String:
	var left := float(Time.get_unix_time_from_datetime_dict(LEAVES)) - now_wall
	if left <= 0.0:
		return ""
	var days := int(round(float(_midnight(LEAVES) - _midnight(Time.get_date_dict_from_unix_time(int(now_wall)))) / 86400.0))
	var on := "(%dth)" % int(LEAVES["day"])
	if days >= 2:
		return "Leaves in %d days %s" % [days, on]
	if days == 1:
		return "Leaves in 1 day %s" % on
	var mins := maxi(1, int(ceil(left / 60.0)))
	if mins >= 60:
		return "Leaves in %dh %dm (12:00 PM)" % [mins / 60, mins % 60]
	return "Leaves in %dm (12:00 PM)" % mins


# ==================================================================== build

## The ground's top under (x, z), from a bit above it.
func _ground(x: float, z: float, from_y: float) -> float:
	var ph: Phys = main.level.phys
	var lst := ph.gather(x, from_y - 1.0, z, 3.0)
	var y := from_y
	while y > from_y - 6.0 and ph.sdf(x, y, z, lst) > 0.02:
		y -= 0.02
	return y


func _box(size: Vector3, pos: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	root.add_child(mi)


func _label(text: String, pix: float, pos: Vector3, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = color
	l.outline_size = 12
	l.outline_modulate = Color(0.1, 0.05, 0.16, 0.92)
	l.position = pos
	root.add_child(l)
	return l


## Behind the spawn, its front facing it: a purple column on a base, the OG
## badge turning over it, the words on top, FREE at the bottom.
func _build() -> void:
	var sp: Vector3 = main.level.spawn
	var at := Vector3(sp.x, 0, sp.z + BEHIND)
	at.y = _ground(at.x, at.z, sp.y + 1.0)
	root = Node3D.new()
	root.name = "OGStand"
	root.top_level = true
	add_child(root)
	root.global_transform = Transform3D(Basis(Vector3.UP, PI), at)
	var base := Level.lambert(BASE)
	var column := Level.lambert(COLUMN)
	var trim := Level.lambert(ORANGE)
	_box(Vector3(0.9, 0.1, 0.7), Vector3(0, 0.05, 0), base)
	_box(Vector3(0.6, 1.0, FRONT * 2.0), Vector3(0, 0.6, 0), column)
	_box(Vector3(0.66, 0.04, FRONT * 2.0 + 0.06), Vector3(0, 0.12, 0), trim)
	_box(Vector3(0.72, 0.06, 0.56), Vector3(0, 1.13, 0), trim)
	_box(Vector3(0.04, 0.16, 0.04), Vector3(0, 1.24, 0), Level.lambert(GOLD))
	# the badge: two back to back (it reads right from both sides as it turns)
	badge = Node3D.new()
	root.add_child(badge)
	badge.position = Vector3(0, BADGE_Y, 0)
	for side in range(2):
		var b := Badges.make("og_badge", font, false, 1)
		b.scale = Vector3.ONE * 4.0
		b.position.z = 0.03 if side == 0 else -0.03
		b.rotation.y = 0.0 if side == 0 else PI
		badge.add_child(b)
	# over it, the words (they keep turning to face you)
	label = _label("", 0.0014, Vector3(0, 1.95, 0), GOLD)
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_label("OG BADGE", 0.0012, Vector3(0, 0.86, FRONT + 0.003), Color("#fff7ec"))
	# FREE, at the bottom
	face = Node3D.new()
	root.add_child(face)
	face.position = Vector3(0, 0, FRONT)
	btn_mesh = MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(BTN_SIZE.x, BTN_SIZE.y, BTN_D)
	btn_mesh.mesh = bx
	var sh := Shader.new()
	sh.code = GameUI.BTN_SHADER
	btn_mat = ShaderMaterial.new()
	btn_mat.shader = sh
	btn_mat.set_shader_parameter("size", BTN_SIZE)
	btn_mesh.material_override = btn_mat
	btn_mesh.position = Vector3(0, BTN_Y, BTN_D * 0.5)
	face.add_child(btn_mesh)
	btn_label = Label3D.new()
	btn_label.font = font
	btn_label.font_size = 64
	btn_label.modulate = INK
	btn_label.outline_size = 0
	btn_label.position = Vector3(0, 0, BTN_D * 0.5 + 0.002)
	btn_mesh.add_child(btn_label)
	# solid: the base, and the column with its top (FREE sticks out of it a bit,
	# so a hand on the column presses it). Made the first time, put back after.
	var ph: Phys = main.level.phys
	var xf := root.global_transform
	var solids := [[Vector3(0, 0.05, 0), Vector3(0.45, 0.05, 0.35)], [Vector3(0, 0.63, 0), Vector3(0.3, 0.53, FRONT)]]
	var first := cols.is_empty()
	for i in range(solids.size()):
		var c: Vector3 = xf * (solids[i][0] as Vector3)
		if first:
			cols.append(ph.add_box(c, solids[i][1], xf.basis, "wood"))
		else:
			ph.set_box(cols[i], c, solids[i][1], xf.basis)
	if first:
		main.level.nav.block_colliders(ph, cols)
	shown = true
	_paint()
	_text()


func _text() -> void:
	if label:
		label.text = leaves_text(wall_now())


## FREE (gold), or CLAIMED (green) once you have it.
func _paint() -> void:
	if btn_mat == null:
		return
	var have: bool = player.owned.has("og_badge")
	var text := "CLAIMED" if have else "FREE"
	btn_mat.set_shader_parameter("color", GREEN if have else GOLD)
	btn_label.text = text
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	btn_label.pixel_size = minf(BTN_SIZE.y * 0.5 / 64.0, BTN_SIZE.x * 0.8 / maxf(tw, 1.0))


# ============================================================ the badge

## FREE: the OG BADGE is yours (in the wardrobe: COSMETICS, BADGES).
func claim() -> void:
	if not shown:
		return
	claims += 1
	if player.owned.has("og_badge"):
		main.ui.toast("You have it: WARDROBE, COSMETICS, BADGES", GOLD)
		return
	player.owned.append("og_badge")
	main.save_shop()
	var at := badge.global_position
	main.sfx.orb(at, true)
	main.fx.burst(at, GOLD, 34, 3.2, 0.9)
	main.ui.toast("You got the OG BADGE! It's in your wardrobe (BADGES)", GOLD, true)
	_paint()


## Not its time (any more): the stand and its solid parts go.
func _hide() -> void:
	shown = false
	if root:
		root.queue_free()
		root = null
		badge = null
		label = null
		face = null
		btn_mesh = null
		btn_mat = null
		btn_label = null
	var ph: Phys = main.level.phys
	for i in cols:
		ph.park(i)


# =========================================================== every frame

func update(dt: float, now: float) -> void:
	if now >= check_at:
		check_at = now + 1.0
		_check()
		if shown:
			_text()
			# (the badge may have come some other way: an old save, the self-test)
			_paint()
	if not shown:
		return
	badge.rotation.y = fmod(badge.rotation.y + SPIN * dt, TAU)
	badge.position.y = BADGE_Y + sin(now * 1.6) * 0.03
	_poke(now)


func _hand(i: int) -> Vector3:
	return fake_hands[i] if fake_hands.size() == 2 else player.hands[i].pos


func _poke(now: float) -> void:
	var inv := face.global_transform.affine_inverse()
	for hi in range(2):
		var lp: Vector3 = inv * _hand(hi)
		var in_now: bool = absf(lp.x) < BTN_SIZE.x * 0.5 + 0.01 and absf(lp.y - BTN_Y) < BTN_SIZE.y * 0.5 + 0.01 \
			and lp.z < BTN_D + VRPlayer.HAND_R + 0.01 and lp.z > -0.1
		if in_now and not btn_in[hi] and now > cool:
			cool = now + 0.5
			btn_in[hi] = true
			main.sfx.click(btn_mesh.global_position)
			claim()
			return
		btn_in[hi] = in_now
