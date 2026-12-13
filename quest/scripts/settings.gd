class_name Settings
extends Node3D
## SETTINGS (V2.5.2): press the menu button on your left controller (the
## three lines, O on a computer) and a panel opens in front of you:
##   MUSIC   a bar: how loud the music and the background sounds are
##   SOUNDS  a bar: how loud every other sound and button is
##   your ID and your PlayFab ID
## Touch a bar and slide along it to set it (saved). Press the menu button
## again to close it. It works anywhere, even in the tutorial.

const W := 0.6
const H := 0.46
const BAR_W := 0.3
const BAR_H := 0.036
const BAR_X := 0.03
## the two bars: [name, y on the panel, profile key, bus]
const BARS := [["MUSIC", 0.085, "music", "Music"], ["SOUNDS", -0.005, "sfx", "Sfx"]]
const PANEL := Color("#1c1034")
const TRACK := Color("#3a2a5c")
const FILL := Color("#7bdff2")
const TEXT := Color("#fff7ec")
const DIM := Color("#cbb8f0")

var main
var player: VRPlayer
var open := false
var panel: Node3D
## per bar: {"value", "fill", "knob", "pct", "bus"}
var bars: Array = []
var id_label: Label3D
var pf_label: Label3D
var was_down := false
var touching := [false, false]
var save_at := -1.0
var clock := 0.0
## (self-test) presses and hand positions instead of the controllers
var fake := {}
var fake_hands: Array = []


func setup(p_main) -> void:
	main = p_main
	player = main.player
	for b in BARS:
		var v := clampf(float(main.profile.get_value("settings", b[2], 1.0)), 0.0, 1.0)
		bars.append({"value": v, "bus": b[3], "key": b[2]})
		_apply(bars.size() - 1)


## How loud a bar's sounds are (its bus).
func _apply(i: int) -> void:
	var bi := AudioServer.get_bus_index(bars[i]["bus"])
	if bi < 0:
		return
	var v: float = bars[i]["value"]
	AudioServer.set_bus_volume_db(bi, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(bi, v <= 0.001)


func value(key: String) -> float:
	for b in bars:
		if b["key"] == key:
			return b["value"]
	return 1.0


func _pressed() -> bool:
	if fake.has("menu"):
		return bool(fake["menu"])
	var c: XRController3D = player.hands[0].controller
	if c != null and c.is_button_pressed(&"menu_button"):
		return true
	return main.mode == "desktop" and Input.is_key_pressed(KEY_O)


func _hand(i: int) -> Vector3:
	return fake_hands[i] if fake_hands.size() == 2 else player.hands[i].pos


func update(dt: float, now: float) -> void:
	clock = now
	var down := _pressed()
	if down and not was_down:
		toggle()
	was_down = down
	if save_at > 0.0 and now >= save_at:
		save_at = -1.0
		main.profile.save(main.profile_path)
	if not open:
		return
	_ids()
	# too far away from it (you moved on): it closes
	if panel.global_position.distance_to(player.head) > 2.5:
		toggle()
		return
	var inv := panel.global_transform.affine_inverse()
	for hi in range(2):
		var lp: Vector3 = inv * _hand(hi)
		var on_bar := -1
		if lp.z < 0.06 and lp.z > -0.04:
			for i in range(BARS.size()):
				var y: float = BARS[i][1]
				if absf(lp.y - y) < BAR_H * 0.5 + 0.025 and lp.x > BAR_X - BAR_W * 0.5 - 0.03 and lp.x < BAR_X + BAR_W * 0.5 + 0.03:
					on_bar = i
		if on_bar >= 0:
			var v := clampf((lp.x - (BAR_X - BAR_W * 0.5)) / BAR_W, 0.0, 1.0)
			var b: Dictionary = bars[on_bar]
			if absf(v - float(b["value"])) > 0.004:
				if int(v * 20.0) != int(float(b["value"]) * 20.0):
					player.haptic(player.hands[hi], 0.25, 0.02)
				b["value"] = v
				_apply(on_bar)
				_show_bar(on_bar)
				main.profile.set_value("settings", b["key"], snappedf(v, 0.01))
				save_at = now + 0.6
		touching[hi] = on_bar >= 0


func toggle() -> void:
	open = not open
	if open:
		_build()
		# in front of you, a little below your eyes, facing you
		var f := player.head_basis * Vector3(0, 0, -1)
		f.y = 0.0
		f = f.normalized() if f.length() > 0.01 else Vector3(0, 0, -1)
		var at := player.head + f * 0.5 + Vector3(0, -0.14, 0)
		panel.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), at)
		for i in range(bars.size()):
			_show_bar(i)
		_ids()
		main.sfx.click(at)
	panel.visible = open


## Your ID and your PlayFab ID (as soon as they're there).
func _ids() -> void:
	var my_id: String = main.identity.id
	id_label.text = my_id if my_id != "" else "(getting it...)"
	var pf = main.playfab
	var pid := ""
	if pf != null:
		pid = str(pf.playfab_id)
		if pid == "":
			pid = "(not in this copy)" if pf.state == "disabled" else ("(signing in...)" if pf.state in ["off", "signing_in"] else "(can't reach PlayFab)")
	else:
		pid = "(none)"
	pf_label.text = pid


func _show_bar(i: int) -> void:
	var b: Dictionary = bars[i]
	var v: float = b["value"]
	var fill: MeshInstance3D = b["fill"]
	fill.scale = Vector3(maxf(v, 0.001), 1.0, 1.0)
	fill.position.x = BAR_X - BAR_W * 0.5 + BAR_W * v * 0.5
	(b["knob"] as Node3D).position.x = BAR_X - BAR_W * 0.5 + BAR_W * v
	(b["pct"] as Label3D).text = "%d%%" % roundi(v * 100.0)


func _layers() -> int:
	return Mirror.EYES_ONLY | Horror.VISION


func _box(size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Level.unshaded(col)
	mi.position = pos
	mi.layers = _layers()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.add_child(mi)
	return mi


func _label(text: String, size: float, pos: Vector3, col: Color) -> Label3D:
	var l := Label3D.new()
	l.font = main.fonts["bold"]
	l.font_size = 64
	l.pixel_size = size
	l.text = text
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.layers = _layers()
	panel.add_child(l)
	return l


func _build() -> void:
	if panel:
		return
	panel = Node3D.new()
	panel.name = "Settings"
	panel.top_level = true
	add_child(panel)
	_box(Vector3(W, H, 0.012), Vector3(0, 0, -0.008), PANEL)
	_box(Vector3(W + 0.016, H + 0.016, 0.008), Vector3(0, 0, -0.014), Color("#7bdff2"))
	_label("SETTINGS", 0.0011, Vector3(0, 0.185, 0.002), Color("#ffd166"))
	for i in range(BARS.size()):
		var y: float = BARS[i][1]
		_label(BARS[i][0], 0.00062, Vector3(-0.205, y, 0.002), TEXT)
		_box(Vector3(BAR_W, BAR_H, 0.008), Vector3(BAR_X, y, 0.0), TRACK)
		var fill := _box(Vector3(BAR_W, BAR_H * 0.8, 0.01), Vector3(BAR_X, y, 0.002), FILL)
		var knob := _box(Vector3(0.016, BAR_H * 1.5, 0.02), Vector3(BAR_X, y, 0.006), Color.WHITE)
		var pct := _label("100%", 0.00058, Vector3(BAR_X + BAR_W * 0.5 + 0.055, y, 0.002), DIM)
		bars[i]["fill"] = fill
		bars[i]["knob"] = knob
		bars[i]["pct"] = pct
	_label("Your ID", 0.00052, Vector3(0, -0.085, 0.002), DIM)
	id_label = _label("", 0.00056, Vector3(0, -0.115, 0.002), TEXT)
	_label("PlayFab ID", 0.00052, Vector3(0, -0.15, 0.002), DIM)
	pf_label = _label("", 0.00056, Vector3(0, -0.18, 0.002), TEXT)
	_label("Press the menu button again to close", 0.0004, Vector3(0, -0.212, 0.002), Color("#9f8cc9"))
