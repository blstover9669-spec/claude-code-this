class_name FlatRoleGiver
extends CanvasLayer
## The role giver as a flat window, for playing on a computer: the owner's
## private .exe opens it with Shift+F1 (and closes it with Shift+F1 or Esc).
## It shows exactly what the floating role giver shows, the same screens and
## buttons, drawn flat to click with the mouse:
##   [color] [MORE] ID NAME -> PLAYER COSMETICS or GIVE ROLE -> Roles
## The keyboard types a custom role's name and a ban's time (like 7d or
## 2h 30m), Enter is SUBMIT, Backspace deletes. A BAN from a name tag shows
## here too.

var main
var rg: RoleGiver
var dim: ColorRect
var box: Panel
## the role giver's screen this window last drew (it counts every change)
var seen := -1
## pixels per meter of the floating panel
var px := 1000.0
var clicks := 0


func setup(p_main, p_rg: RoleGiver) -> void:
	main = p_main
	rg = p_rg
	layer = 20
	visible = false
	dim = ColorRect.new()
	dim.color = Color(0.05, 0.02, 0.1, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	box = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1c1034")
	sb.border_color = Color("#ffd43b")
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(14)
	box.add_theme_stylebox_override("panel", sb)
	add_child(box)


func _process(_dt: float) -> void:
	var want := rg.flat and rg.open
	if want != visible:
		visible = want
		seen = -1
		if want:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif main.mode == "desktop":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			main.desk_capture_t = main.clock
	if visible and rg.version != seen:
		redraw()


## A key while the window is open.
func key(kc: Key) -> void:
	if kc == KEY_ESCAPE:
		rg.set_open(false)
		return
	var enter := kc == KEY_ENTER or kc == KEY_KP_ENTER
	match rg.screen:
		"cname":
			if (kc >= KEY_A and kc <= KEY_Z) or (kc >= KEY_0 and kc <= KEY_9):
				rg.press("K:" + char(kc))
			elif kc == KEY_BACKSPACE:
				rg.press("DEL")
			elif enter:
				rg.press("SUBMIT")
		"ban":
			if kc >= KEY_0 and kc <= KEY_9:
				rg.press("B:" + char(kc))
			elif kc in [KEY_Y, KEY_D, KEY_H, KEY_M, KEY_S]:
				rg.press("B:" + char(kc).to_lower())
			elif kc == KEY_O and rg.typed.ends_with("m "):
				# m, then o: months
				rg.typed = rg.typed.left(-2) + "mo "
				rg._show("ban")
			elif kc == KEY_BACKSPACE:
				rg.press("DEL")
			elif enter:
				rg.press("SUBMIT")
		_:
			if kc == KEY_BACKSPACE and rg.screen != "list":
				rg.press("BACK")


## Draw the role giver's screen flat: its title, note, texts, color swatches
## and buttons, where they sit on the floating panel.
func redraw() -> void:
	seen = rg.version
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var vp := get_viewport().get_visible_rect().size
	px = minf(vp.x * 0.9 / RoleGiver.W, vp.y * 0.9 / RoleGiver.H)
	var sz := Vector2(RoleGiver.W, RoleGiver.H) * px
	box.position = (vp - sz) * 0.5
	box.size = sz
	_label(rg.title)
	if rg.info.text != "":
		_label(rg.info)
	for c in rg.holder.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Label3D:
			_label(c)
		elif c is MeshInstance3D:
			_swatch(c)
	for b in rg.buttons:
		_button(b)


## A spot on the floating panel (meters, y up) -> pixels in the window (y down).
func _at(x: float, y: float) -> Vector2:
	return Vector2((x + RoleGiver.W / 2.0) * px, (RoleGiver.H / 2.0 - y) * px)


func _font_px(l: Label3D) -> int:
	return maxi(8, int(round(l.font_size * l.pixel_size * px)))


func _label(l: Label3D) -> void:
	var t := Label.new()
	t.text = l.text
	t.add_theme_font_override("font", rg.font)
	var fs := _font_px(l)
	t.add_theme_font_size_override("font_size", fs)
	t.add_theme_color_override("font_color", l.modulate)
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var at := _at(l.position.x, l.position.y)
	var h := fs * 1.6
	if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
		# a note: wrapped, centered on its spot
		var w := l.width * l.pixel_size * px
		h = box.size.y * 0.5
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.position = Vector2(at.x - w / 2.0, at.y - h / 2.0)
		t.size = Vector2(w, h)
	elif l.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT:
		# never wider than on the floating panel (small flat text can come out wider)
		var want := rg.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * l.pixel_size * px
		var got := rg.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if got > want and got > 0.0:
			fs = maxi(8, int(floor(fs * want / got)))
			t.add_theme_font_size_override("font_size", fs)
		t.position = Vector2(at.x, at.y - h / 2.0)
		t.size = Vector2(maxf(box.size.x - at.x, 10.0), h)
	else:
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.position = Vector2(at.x - box.size.x / 2.0, at.y - h / 2.0)
		t.size = Vector2(box.size.x, h)
	box.add_child(t)


func _swatch(mi: MeshInstance3D) -> void:
	var bm := mi.mesh as BoxMesh
	if bm == null:
		return
	var r := ColorRect.new()
	var mat := mi.material_override as StandardMaterial3D
	r.color = mat.albedo_color if mat else Color.WHITE
	var sz := Vector2(bm.size.x, bm.size.y) * px
	r.position = _at(mi.position.x, mi.position.y) - sz / 2.0
	r.size = sz
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(r)


func _button(b: Dictionary) -> void:
	var bt := Button.new()
	var l: Label3D = b["label"]
	bt.text = l.text
	bt.clip_text = true
	bt.focus_mode = Control.FOCUS_NONE
	var col: Color = (b["mat"] as ShaderMaterial).get_shader_parameter("color")
	var sz := Vector2(float(b["w"]), float(b["h"])) * px
	bt.position = _at(float(b["x"]), float(b["y"])) - sz / 2.0
	bt.size = sz
	bt.add_theme_font_override("font", rg.font)
	bt.add_theme_font_size_override("font_size", _font_px(l))
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = col.lightened(0.18) if st == "hover" else (col.darkened(0.18) if st == "pressed" else col)
		s.set_corner_radius_all(int(sz.y * 0.25))
		s.border_color = Color(0.16, 0.08, 0.24, 0.6)
		s.set_border_width_all(2)
		bt.add_theme_stylebox_override(st, s)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		bt.add_theme_color_override(c, RoleGiver.INK)
	var id: String = b["id"]
	bt.pressed.connect(func() -> void: click(id))
	box.add_child(bt)


## A button clicked (the self-test calls this too).
func click(id: String) -> void:
	clicks += 1
	rg.press(id)
