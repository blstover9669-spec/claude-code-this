class_name Settings
extends Node3D
## The menu (V2.5.2): press the menu button on your left controller (the
## three lines, O on a computer) and a panel opens in front of you. Touch a
## tab at its top to switch (V2.6.0):
##   SETTINGS
##     MUSIC   a bar: how loud the music and the background sounds are
##     SOUNDS  a bar: how loud every other sound and button is
##     VOICES  a bar: how loud everyone's voices are (V2.7.0)
##     your ID and your PlayFab ID
##   UPDATE LOG
##     what's new in each update, the newest at the top (it comes from the
##     internet: see UpdateLog). Scroll it with the scroll bar on its right
##     (touch it and slide), either thumbstick, or a mouse wheel.
##   DEV SETTINGS (V2.8.0: only for the DEVELOPER and JUNIOR DEVELOPERs)
##     DEVELOPER MENU  ON: tap B on the right controller (B on a computer)
##                     and the Developer menu opens (see DevMenu). Saved.
## Touch a bar and slide along it to set it (saved). Press the menu button
## again to close it. It works anywhere, even in the tutorial.

const W := 0.6
const H := 0.46
const BAR_W := 0.3
const BAR_H := 0.036
const BAR_X := 0.03
## DEV SETTINGS: the DEVELOPER MENU switch
const DEV_SW_X := 0.16
const DEV_SW_Y := 0.09
const DEV_SW_W := 0.13
const DEV_SW_H := 0.056
## the bars: [name, y on the panel, profile key, bus] (V2.7.0: VOICES, how
## loud everyone's voices are in voice chat)
const BARS := [["MUSIC", 0.11, "music", "Music"], ["SOUNDS", 0.04, "sfx", "Sfx"], ["VOICES", -0.03, "voices", "Voice"]]
## the tabs along the top (V2.8.0: DEV SETTINGS too, for developers)
const TABS := ["SETTINGS", "UPDATE LOG"]
const DEV_TAB := "DEV SETTINGS"
const TAB_W := 0.27
## three tabs: narrower, smaller words
const TAB_W3 := 0.185
const TAB_H := 0.052
const TAB_Y := 0.186
## the UPDATE LOG: how many lines show, where the first and last are, how
## wide they can be, how big the letters are
const LOG_LINES := 11
const LOG_TOP := 0.13
const LOG_BOTTOM := -0.182
const LOG_X := -0.272
const LOG_W := 0.505
const LOG_PX := 0.00038
const LOG_FONT := 64
## its scroll bar (along the right side)
const SCROLL_X := 0.262
const SCROLL_W := 0.016
const SCROLL_TOP := LOG_TOP + 0.016
const SCROLL_BOTTOM := LOG_BOTTOM - 0.016
## lines a second, the thumbstick all the way
const STICK_SPEED := 9.0
const PANEL := Color("#1c1034")
const TRACK := Color("#3a2a5c")
const FILL := Color("#7bdff2")
const TEXT := Color("#fff7ec")
const DIM := Color("#cbb8f0")
const HEAD := Color("#ffd166")
const RULE := Color("#9f8cc9")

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
## 0 SETTINGS, 1 UPDATE LOG, 2 DEV SETTINGS
var tab := 0
## the tabs the panel was built with
var built_tabs: Array = []
## DEV SETTINGS: the DEVELOPER MENU switch {"box", "label"} and the lines under it
var dev_switch: Dictionary = {}
var dev_note: Label3D
var dev_touch := [false, false]
var dev_cool := 0.0
## per tab: its button {"box", "label"}, and what's on it
var tab_buttons: Array = []
var pages: Array = []
## the tab each hand is touching (-1: none)
var tab_touch := [-1, -1]
## the UPDATE LOG: its lines ([text, kind]), the labels showing them, which
## line is at the top, and which copy of the log they're from
var log_lines: Array = []
var log_labels: Array = []
var log_top := 0.0
var log_key := ""
var scroll_thumb: MeshInstance3D
var scrolling := [false, false]
## (self-test) presses, thumbsticks and hand positions instead of the controllers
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


## Up and down on either thumbstick (the one pushed further).
func _stick_y() -> float:
	if fake.has("stick"):
		return float(fake["stick"])
	var y := 0.0
	for h in player.hands:
		var c: XRController3D = h.controller
		if c != null:
			var v := c.get_vector2(&"primary").y
			if absf(v) > absf(y):
				y = v
	return y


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
		var near_it := lp.z < 0.06 and lp.z > -0.04
		# the tabs
		var on_tab := -1
		if near_it:
			for i in range(built_tabs.size()):
				if absf(lp.x - _tab_x(i)) < _tab_w() * 0.5 + 0.01 and absf(lp.y - TAB_Y) < TAB_H * 0.5 + 0.012:
					on_tab = i
		if on_tab >= 0 and on_tab != tab_touch[hi] and on_tab != tab:
			select_tab(on_tab)
			player.haptic(player.hands[hi], 0.35, 0.03)
		tab_touch[hi] = on_tab
		if tab == 0:
			_bars_touch(hi, lp, near_it, now)
		elif tab == 1:
			_scroll_touch(hi, lp, near_it)
		else:
			_dev_touch(hi, lp, near_it, now)
	if tab == 1:
		_log_update(dt)


## A hand on a bar slides it.
func _bars_touch(hi: int, lp: Vector3, near_it: bool, now: float) -> void:
	var on_bar := -1
	if near_it:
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


## A hand on the scroll bar drags the log along.
func _scroll_touch(hi: int, lp: Vector3, near_it: bool) -> void:
	var on := near_it and absf(lp.x - SCROLL_X) < 0.04 and lp.y < SCROLL_TOP + 0.025 and lp.y > SCROLL_BOTTOM - 0.025
	scrolling[hi] = on
	if not on:
		return
	var most := _max_top()
	if most <= 0.0:
		return
	var th := _thumb_h()
	var t := clampf((SCROLL_TOP - th * 0.5 - lp.y) / maxf(0.001, SCROLL_TOP - SCROLL_BOTTOM - th), 0.0, 1.0)
	var to := roundf(t * most)
	if to != roundf(log_top):
		player.haptic(player.hands[hi], 0.15, 0.015)
	log_top = to
	_show_log()


func _log_update(dt: float) -> void:
	var ul: UpdateLog = main.update_log
	# (the log came, or changed, or couldn't come)
	var key := "%d/%s" % [ul.version, "" if not ul.entries.is_empty() else ul.state]
	if key != log_key:
		log_key = key
		log_lines = ul.lines(_log_font(), LOG_FONT, LOG_PX, LOG_W)
		log_top = clampf(log_top, 0.0, _max_top())
		_show_log()
	var sy := _stick_y()
	if absf(sy) > 0.2 and not (scrolling[0] or scrolling[1]):
		var to := clampf(log_top - sy * STICK_SPEED * dt, 0.0, _max_top())
		if to != log_top:
			log_top = to
			_show_log()


## A mouse wheel scrolls the log too.
func _unhandled_input(event: InputEvent) -> void:
	if not open or tab != 1 or not (event is InputEventMouseButton) or not (event as InputEventMouseButton).pressed:
		return
	var bi := (event as InputEventMouseButton).button_index
	if bi == MOUSE_BUTTON_WHEEL_UP or bi == MOUSE_BUTTON_WHEEL_DOWN:
		scroll_by(-2.0 if bi == MOUSE_BUTTON_WHEEL_UP else 2.0)


func scroll_by(n: float) -> void:
	log_top = clampf(roundf(log_top) + n, 0.0, _max_top())
	_show_log()


func _max_top() -> float:
	return maxf(0.0, float(log_lines.size() - LOG_LINES))


func _thumb_h() -> float:
	var all := maxf(1.0, float(log_lines.size()))
	return clampf((SCROLL_TOP - SCROLL_BOTTOM) * float(LOG_LINES) / all, 0.03, SCROLL_TOP - SCROLL_BOTTOM)


func select_tab(i: int) -> void:
	if i == tab or i < 0 or i >= built_tabs.size():
		return
	tab = i
	if panel:
		_show_tab()
		main.sfx.click(panel.global_position)
	if tab == 1:
		main.update_log.refresh(clock)


func toggle() -> void:
	open = not open
	if open:
		# (a developer now, or not any more: the tabs change)
		if panel and built_tabs != tabs():
			panel.queue_free()
			panel = null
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
		_show_dev()
		_show_tab()
		if tab == 1:
			main.update_log.refresh(clock)
		main.sfx.click(at)
	panel.visible = open


## Your ID and your PlayFab ID (as soon as they're there).
func _ids() -> void:
	var my_id: String = main.identity.id
	id_label.text = my_id if my_id != "" else ("(" + main.identity.problem + ": restart the game)" if main.identity.problem != "" else "(getting it...)")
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


## The chosen tab lit up, and what's on it.
func _show_tab() -> void:
	for i in range(built_tabs.size()):
		var on := i == tab
		(pages[i] as Node3D).visible = on
		var tb: Dictionary = tab_buttons[i]
		((tb["box"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = FILL if on else TRACK
		(tb["label"] as Label3D).modulate = PANEL if on else DIM
	if tab == 1:
		log_key = ""
		_log_update(0.0)


## The log lines from the top one down, and the scroll bar's thumb.
func _show_log() -> void:
	if log_labels.is_empty():
		return
	var top := int(roundf(log_top))
	for i in range(LOG_LINES):
		var l: Label3D = log_labels[i]
		var n := top + i
		if n < log_lines.size():
			l.text = log_lines[n][0]
			var kind: String = log_lines[n][1]
			l.modulate = HEAD if kind == "head" else (RULE if kind == "rule" else (DIM if kind == "note" else TEXT))
		else:
			l.text = ""
	var th := _thumb_h()
	var most := _max_top()
	var t := (log_top / most) if most > 0.0 else 0.0
	scroll_thumb.scale = Vector3(1.0, th, 1.0)
	scroll_thumb.position.y = SCROLL_TOP - th * 0.5 - t * (SCROLL_TOP - SCROLL_BOTTOM - th)


func _tab_x(i: int) -> float:
	if built_tabs.size() > 2:
		return (float(i) - 1.0) * (TAB_W3 + 0.015)
	return (float(i) - 0.5) * (TAB_W + 0.02)


func _tab_w() -> float:
	return TAB_W3 if built_tabs.size() > 2 else TAB_W


## The tabs you get: DEV SETTINGS only for the DEVELOPER and JUNIOR DEVELOPERs.
func tabs() -> Array:
	var t: Array = TABS.duplicate()
	if main.roles != null and main.roles.can_dev():
		t.append(DEV_TAB)
	return t


## Is the DEVELOPER MENU switch on? (saved)
func dev_menu_on() -> bool:
	return bool(main.profile.get_value("dev", "menu", false))


func set_dev_menu(on: bool) -> void:
	main.profile.set_value("dev", "menu", on)
	main.profile.save(main.profile_path)
	_show_dev()
	var key := "press B" if main.mode == "desktop" else "tap B"
	main.ui.toast(("Developer menu on: %s to open it" % key) if on else "Developer menu off", Roles.DEV_COLOR, true)


## A hand on the DEVELOPER MENU switch flips it.
func _dev_touch(hi: int, lp: Vector3, near_it: bool, now: float) -> void:
	var on_it := near_it and absf(lp.x - DEV_SW_X) < DEV_SW_W * 0.5 + 0.01 and absf(lp.y - DEV_SW_Y) < DEV_SW_H * 0.5 + 0.012
	if on_it and not dev_touch[hi] and now >= dev_cool and main.roles.can_dev():
		dev_cool = now + 0.4
		set_dev_menu(not dev_menu_on())
		main.sfx.click(panel.global_position)
		player.haptic(player.hands[hi], 0.4, 0.03)
	dev_touch[hi] = on_it


func _show_dev() -> void:
	if dev_switch.is_empty():
		return
	var on := dev_menu_on()
	((dev_switch["box"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color("#2ecc40") if on else Color("#ff4136")
	(dev_switch["label"] as Label3D).text = "ON" if on else "OFF"
	var who: String = "DEVELOPER" if main.roles.is_developer else "JUNIOR DEVELOPER"
	var key := "press B" if main.mode == "desktop" else "tap B on your right controller"
	dev_note.text = "You are: %s\nTurn it on, then %s\nto open the Developer menu." % [who, key]


func _log_font() -> Font:
	return main.fonts.get("semibold", main.fonts["bold"])


func _layers() -> int:
	return Mirror.EYES_ONLY | Horror.VISION


func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Level.unshaded(col)
	mi.position = pos
	mi.layers = _layers()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _label(parent: Node3D, text: String, size: float, pos: Vector3, col: Color, font: Font = null) -> Label3D:
	var l := Label3D.new()
	l.font = font if font else main.fonts["bold"]
	l.font_size = 64
	l.pixel_size = size
	l.text = text
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.layers = _layers()
	parent.add_child(l)
	return l


func _build() -> void:
	if panel:
		return
	panel = Node3D.new()
	panel.name = "Settings"
	panel.top_level = true
	add_child(panel)
	built_tabs = tabs()
	if tab >= built_tabs.size():
		tab = 0
	tab_buttons.clear()
	pages.clear()
	log_labels.clear()
	_box(panel, Vector3(W, H, 0.012), Vector3(0, 0, -0.008), PANEL)
	_box(panel, Vector3(W + 0.016, H + 0.016, 0.008), Vector3(0, 0, -0.014), Color("#7bdff2"))
	# the tabs
	for i in range(built_tabs.size()):
		var x := _tab_x(i)
		var box := _box(panel, Vector3(_tab_w(), TAB_H, 0.01), Vector3(x, TAB_Y, 0.0), TRACK)
		var tl := _label(panel, built_tabs[i], 0.00036 if built_tabs.size() > 2 else 0.00062, Vector3(x, TAB_Y, 0.007), DIM)
		tab_buttons.append({"box": box, "label": tl})
		var page := Node3D.new()
		page.name = str(built_tabs[i]).replace(" ", "_")
		panel.add_child(page)
		pages.append(page)
	# SETTINGS
	var sp: Node3D = pages[0]
	for i in range(BARS.size()):
		var y: float = BARS[i][1]
		_label(sp, BARS[i][0], 0.00062, Vector3(-0.205, y, 0.002), TEXT)
		_box(sp, Vector3(BAR_W, BAR_H, 0.008), Vector3(BAR_X, y, 0.0), TRACK)
		var fill := _box(sp, Vector3(BAR_W, BAR_H * 0.8, 0.01), Vector3(BAR_X, y, 0.002), FILL)
		var knob := _box(sp, Vector3(0.016, BAR_H * 1.5, 0.02), Vector3(BAR_X, y, 0.006), Color.WHITE)
		var pct := _label(sp, "100%", 0.00058, Vector3(BAR_X + BAR_W * 0.5 + 0.055, y, 0.002), DIM)
		bars[i]["fill"] = fill
		bars[i]["knob"] = knob
		bars[i]["pct"] = pct
	# your IDs, a row each: the name, then the ID
	var id_names := [["Your ID", -0.1], ["PlayFab ID", -0.15]]
	var id_values: Array = []
	for row in id_names:
		var nl := _label(sp, row[0], 0.00042, Vector3(-0.125, row[1], 0.002), DIM)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var vl := _label(sp, "", 0.00042, Vector3(-0.105, row[1], 0.002), TEXT)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		id_values.append(vl)
	id_label = id_values[0]
	pf_label = id_values[1]
	# UPDATE LOG: the lines, and the scroll bar on the right
	var lg: Node3D = pages[1]
	var step := (LOG_TOP - LOG_BOTTOM) / float(LOG_LINES - 1)
	for i in range(LOG_LINES):
		var l := _label(lg, "", LOG_PX, Vector3(LOG_X, LOG_TOP - step * i, 0.002), TEXT, _log_font())
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		log_labels.append(l)
	_box(lg, Vector3(SCROLL_W, SCROLL_TOP - SCROLL_BOTTOM, 0.006), Vector3(SCROLL_X, (SCROLL_TOP + SCROLL_BOTTOM) * 0.5, 0.0), TRACK)
	scroll_thumb = _box(lg, Vector3(SCROLL_W + 0.008, 1.0, 0.012), Vector3(SCROLL_X, SCROLL_TOP, 0.004), FILL)
	# DEV SETTINGS: the DEVELOPER MENU switch, and what it does
	dev_switch = {}
	dev_note = null
	if built_tabs.size() > 2:
		var dp: Node3D = pages[2]
		var nl := _label(dp, "DEVELOPER MENU", 0.00056, Vector3(DEV_SW_X - DEV_SW_W * 0.5 - 0.03, DEV_SW_Y, 0.002), TEXT)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var sb := _box(dp, Vector3(DEV_SW_W, DEV_SW_H, 0.01), Vector3(DEV_SW_X, DEV_SW_Y, 0.0), Color("#ff4136"))
		var sl := _label(dp, "OFF", 0.00056, Vector3(DEV_SW_X, DEV_SW_Y, 0.007), Color.WHITE)
		dev_switch = {"box": sb, "label": sl}
		dev_note = _label(dp, "", 0.00042, Vector3(0, -0.04, 0.002), DIM)
		_show_dev()
	_label(panel, "Press the menu button again to close", 0.0004, Vector3(0, -0.212, 0.002), Color("#9f8cc9"))
