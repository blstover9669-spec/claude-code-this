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
##   DEV SETTINGS (V2.8.0: only for the developer, and V2.9.0 DEVELOPERs and
##   CO-DEVELOPERs)
##     DEVELOPER MENU  ON: tap B on the right controller (B on a computer)
##                     and the Developer menu opens (see DevMenu). Saved.
##   PC LOGIN (build 119; on a PC it's LOG IN)
##     a code to play with the same account on a PC (see PcLogin)
##   STEAMVR (only in the SteamVR copy for computers)
##     TEXTURES       ON: every part of the map has its own texture
##     ANTI-ALIASING  OFF, 2X, 4X, 8X: smoother edges (more is slower)
##     SHADOWS        ON: the sun casts shadows (the map, the fuzzes...)
##     TURNING        SNAP (in steps), SMOOTH, or OFF (the right thumbstick)
##     SHOW FPS       ON: how many frames a second, under what you look at
##     MORE REALISTIC SHADERS  ON: bumpy textures, shine, glow (off at
##                    first: for strong graphics cards, GTX 1080 Ti, RTX and up)
##     (2nd page) BRIGHTNESS  a bar: how bright everything is (the middle is
##                    the normal brightness)
##     (2nd page) REAL SCRAMBLE  ON: everything looks real (GTX 1080 Ti and
##                    up only: see RealGate); the game opens again for it
##   (touch one to change it; all saved; the arrows turn the page)
##   (In the SteamVR copy a tap of B opens and closes this menu too: SteamVR
##   keeps the menu button for itself on some controllers. Hold B for the
##   Developer menu there.)
## Touch a bar and slide along it to set it (saved). Press the menu button
## again to close it. It works anywhere, even in the tutorial.

const W := 0.6
const H := 0.53
## (P2: longer at the bottom, for LANGUAGE)
const MID_Y := -0.035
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
## (SteamVR copy) the STEAMVR tab: its settings [name, profile key, y on the
## panel], where their buttons are, and what each one can be
const SVR_TAB := "STEAMVR"
const SVR_ROWS := [["TEXTURES", "textures", 0.125], ["ANTI-ALIASING", "msaa", 0.074], ["SHADOWS", "shadows", 0.023],
	["TURNING", "turn", -0.028], ["SHOW FPS", "fps", -0.079], ["MORE REALISTIC SHADERS", "realistic", -0.13],
	["REAL SCRAMBLE", "real", 0.062]]
## which page each one's on, how many pages, and the arrows under them
const SVR_PAGE_OF := {"textures": 0, "msaa": 0, "shadows": 0, "turn": 0, "fps": 0, "realistic": 0, "real": 1}
const SVR_PAGES := 2
## BRIGHTNESS: a bar over REAL SCRAMBLE (0 to 100, 50 is normal)
const BRIGHT_PAGE := 1
const BRIGHT_Y := 0.122
const BRIGHT_X := 0.1
const BRIGHT_W := 0.25
const SVR_ARROW_X := 0.115
const SVR_ARROW_Y := -0.183
const SVR_ARROW_W := 0.075
const SVR_BTN_X := 0.13
const SVR_BTN_W := 0.17
const SVR_BTN_H := 0.044
const SVR_DEFAULTS := {"textures": 1, "msaa": 2, "shadows": 0, "turn": 0, "fps": 0, "realistic": 0, "real": 0}
const SVR_COUNTS := {"textures": 2, "msaa": 4, "shadows": 2, "turn": 3, "fps": 2, "realistic": 2, "real": 2}
## (SteamVR copy) B: a tap opens the menu; held this long, it's the
## Developer menu's instead
const B_HOLD := 0.5
const MSAA_NAMES := ["OFF", "2X", "4X", "8X"]
const TURN_NAMES := ["SNAP", "SMOOTH", "OFF"]
## (P2) LANGUAGE: four buttons in a row
const LANG_Y := -0.105
const LANG_X := -0.099
const LANG_STEP := 0.109
const LANG_W := 0.102
const TAB_W := 0.27
## three tabs: narrower, smaller words
const TAB_W3 := 0.185
const TAB_H := 0.052
const TAB_Y := 0.186
## the UPDATE LOG: how many lines show, where the first and last are, how
## wide they can be, how big the letters are
const LOG_LINES := 13
const LOG_TOP := 0.13
const LOG_BOTTOM := -0.247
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
## (SteamVR copy) the STEAMVR tab's buttons {key: {"box", "label"}}, what
## each hand is on, and the FPS counter
var svr_buttons := {}
var svr_touch := ["", ""]
var svr_page := 0
## the BRIGHTNESS bar: {"fill", "knob", "pct"}, and which hand's on it
var bright_bar := {}
var bright_touch := [false, false]
var svr_pages: Array = []
var svr_page_label: Label3D
var svr_cool := 0.0
var fps_label: Label3D
## (SteamVR copy) B on the right controller: down, since when, with X, Y or A
var b_was := false
var b_at := 0.0
var b_combo := false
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
var lang_buttons := {}
var lang_touch := ["", ""]
## (self-test) presses, thumbsticks and hand positions instead of the controllers
var fake := {}
var fake_hands: Array = []


func setup(p_main) -> void:
	main = p_main
	player = main.player
	for b in BARS:
		bars.append({"value": 1.0, "bus": b[3], "key": b[2]})
	from_save()


## How loud things are, out of your save.
func from_save() -> void:
	for i in range(bars.size()):
		bars[i]["value"] = clampf(float(main.profile.get_value("settings", bars[i]["key"], 1.0)), 0.0, 1.0)
		_apply(i)
	if main.steamvr:
		apply_steamvr()
	# (P2) and the language you picked (it came with your save)
	var l := str(main.profile.get_value("settings", "language", ""))
	if l in Lang.LANGS and not "--selftest" in main.args and main.is_inside_tree() and not main._is_shot():
		main.set_language(l)


# ================================================= STEAMVR (SteamVR copy)

## A STEAMVR setting (saved): TEXTURES 1/0, ANTI-ALIASING 0..3, SHADOWS 1/0,
## TURNING 0 snap 1 smooth 2 off, SHOW FPS 1/0.
func svr_value(key: String) -> int:
	return clampi(int(main.profile.get_value("steamvr", key, SVR_DEFAULTS[key])), 0, SVR_COUNTS[key] - 1)


func svr_text(key: String) -> String:
	var v := svr_value(key)
	match key:
		"msaa":
			return MSAA_NAMES[v]
		"turn":
			return TURN_NAMES[v]
	return "ON" if v == 1 else "OFF"


## BRIGHTNESS, 0 to 100 (50: normal), and how many times brighter that is.
func brightness() -> int:
	return clampi(int(main.profile.get_value("steamvr", "bright", 50)), 0, 100)


static func bright_k(v: int) -> float:
	return pow(2.0, (clampi(v, 0, 100) - 50) / 50.0 * 1.35)


func set_brightness(v: int, save := true) -> void:
	main.profile.set_value("steamvr", "bright", clampi(v, 0, 100))
	if save:
		main.profile.save(main.profile_path)
	apply_brightness()
	_show_bright()


func apply_brightness() -> void:
	var k := bright_k(brightness())
	if main.level != null and main.level.env:
		main.level.env.tonemap_exposure = k
	if main.real != null and main.real.sky != null:
		main.real.sky.bright = k


func _show_bright() -> void:
	if bright_bar.is_empty():
		return
	var v := brightness() / 100.0
	var fill: MeshInstance3D = bright_bar["fill"]
	fill.scale = Vector3(maxf(v, 0.001), 1.0, 1.0)
	fill.position.x = BRIGHT_X - BRIGHT_W * 0.5 + BRIGHT_W * v * 0.5
	(bright_bar["knob"] as Node3D).position.x = BRIGHT_X - BRIGHT_W * 0.5 + BRIGHT_W * v
	(bright_bar["pct"] as Label3D).text = "%d%%" % brightness()


## A hand on the BRIGHTNESS bar slides it (it catches on the middle: normal).
func _bright_slide(hi: int, lp: Vector3, near_it: bool, now: float) -> void:
	var on := svr_page == BRIGHT_PAGE and near_it and absf(lp.y - BRIGHT_Y) < BAR_H * 0.5 + 0.012 and absf(lp.x - BRIGHT_X) < BRIGHT_W * 0.5 + 0.025
	if on:
		var v := roundi(clampf((lp.x - (BRIGHT_X - BRIGHT_W * 0.5)) / BRIGHT_W, 0.0, 1.0) * 100.0)
		if absi(v - 50) <= 3:
			v = 50
		if v != brightness():
			if v / 5 != brightness() / 5 or v == 50:
				player.haptic(player.hands[hi], 0.45 if v == 50 else 0.2, 0.02)
			set_brightness(v, false)
			save_at = now + 0.6
	bright_touch[hi] = on


## Changes one (saved) and puts it to work.
func set_svr(key: String, v: int) -> void:
	main.profile.set_value("steamvr", key, clampi(v, 0, SVR_COUNTS[key] - 1))
	main.profile.save(main.profile_path)
	apply_steamvr()
	_show_svr()


## Every STEAMVR setting, put to work (at the start, and when one changes).
func apply_steamvr() -> void:
	apply_brightness()
	if main.level != null:
		main.level.set_textures(svr_value("textures") == 1)
		main.level.set_realistic(svr_value("realistic") == 1)
		main.level.set_shadows(svr_value("shadows") == 1)
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X][svr_value("msaa")]
	var t := svr_value("turn")
	player.snap_turn = t != 2
	player.smooth_turn = t == 1
	if svr_value("fps") == 1 and fps_label == null:
		fps_label = Label3D.new()
		fps_label.font = main.fonts["bold"]
		fps_label.font_size = 48
		fps_label.pixel_size = 0.0005
		fps_label.modulate = Color("#7bed9f")
		fps_label.outline_size = 10
		fps_label.outline_modulate = Color(0.1, 0.06, 0.18, 0.9)
		fps_label.no_depth_test = true
		fps_label.render_priority = 3
		fps_label.layers = _layers()
		fps_label.top_level = true
		add_child(fps_label)
	if fps_label:
		fps_label.visible = svr_value("fps") == 1


## The FPS counter, a little under what you look at.
func _fps_update() -> void:
	if fps_label == null or not fps_label.visible:
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return
	fps_label.global_transform = cam.global_transform * Transform3D(Basis(), Vector3(0, -0.17, -0.6))
	fps_label.text = "%d FPS" % roundi(Engine.get_frames_per_second())


## A hand on a STEAMVR button changes it.
func _svr_touch(hi: int, lp: Vector3, near_it: bool, now: float) -> void:
	var on := ""
	if near_it and absf(lp.x - SVR_BTN_X) < SVR_BTN_W * 0.5 + 0.01:
		for row in SVR_ROWS:
			if SVR_PAGE_OF[row[1]] == svr_page and absf(lp.y - float(row[2])) < SVR_BTN_H * 0.5 + 0.008:
				on = row[1]
	if near_it and absf(lp.y - SVR_ARROW_Y) < 0.022 and absf(absf(lp.x) - SVR_ARROW_X) < SVR_ARROW_W * 0.5 + 0.008:
		on = "next" if lp.x > 0.0 else "prev"
	if on != "" and on != svr_touch[hi] and now >= svr_cool:
		svr_cool = now + 0.35
		press_svr(on)
		player.haptic(player.hands[hi], 0.4, 0.03)
	svr_touch[hi] = on


## The next choice of a STEAMVR setting (what touching its button does).
func press_svr(key: String) -> void:
	if key == "prev" or key == "next":
		show_svr_page(posmod(svr_page + (1 if key == "next" else -1), SVR_PAGES))
		if panel:
			main.sfx.click(panel.global_position)
		return
	if key == "real":
		if panel:
			main.sfx.click(panel.global_position)
		main.real_gate.press()
		_show_svr()
		return
	set_svr(key, (svr_value(key) + 1) % int(SVR_COUNTS[key]))
	if panel:
		main.sfx.click(panel.global_position)
	var names := {"textures": "TEXTURES", "msaa": "ANTI-ALIASING", "shadows": "SHADOWS", "turn": "TURNING", "fps": "SHOW FPS",
		"realistic": "MORE REALISTIC SHADERS"}
	main.ui.toast("%s: %s" % [names[key], svr_text(key)], Color("#7bdff2"))


## Turns the STEAMVR tab's page.
func show_svr_page(i: int) -> void:
	svr_page = clampi(i, 0, SVR_PAGES - 1)
	for k in range(svr_pages.size()):
		(svr_pages[k] as Node3D).visible = k == svr_page
	if svr_page_label:
		svr_page_label.text = "PAGE %d / %d" % [svr_page + 1, SVR_PAGES]


func _show_svr() -> void:
	show_svr_page(svr_page)
	_show_bright()
	for key in svr_buttons:
		var b: Dictionary = svr_buttons[key]
		var v := svr_value(key)
		var on := v != 0 if key != "turn" else v != 2
		((b["box"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color("#2ecc40") if on else Color("#ff4136")
		(b["label"] as Label3D).text = svr_text(key)


## How loud a bar's sounds are (its bus).
func _apply(i: int) -> void:
	var bi := AudioServer.get_bus_index(bars[i]["bus"])
	if bi < 0:
		return
	var v: float = bars[i]["value"]
	AudioServer.set_bus_volume_db(bi, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(bi, v <= 0.001 or MissingSound.quiet(bars[i]["bus"]))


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


## (SteamVR copy, in VR) A quick tap of B on the right controller opens or
## closes the menu (SteamVR keeps the left menu button for itself on some
## controllers). B with X, Y or A is something else; held, it's the
## Developer menu's.
func _b_tap(now: float) -> void:
	if not main.steamvr or main.mode != "vr":
		return
	if main.tv_games != null and main.tv_games.blocks():
		# (build 84: B is the TV game's while you're playing one)
		b_was = false
		b_combo = true
		return
	var b := _button(1, &"by_button", "b")
	if b and not b_was:
		b_at = now
		b_combo = false
	if b and (_button(0, &"ax_button", "x") or _button(0, &"by_button", "y") or _button(1, &"ax_button", "a")):
		b_combo = true
	if not b and b_was and not b_combo and now - b_at < B_HOLD:
		toggle()
	b_was = b


func _button(side: int, action: StringName, fake_key: String) -> bool:
	if fake.has(fake_key):
		return bool(fake[fake_key])
	var c: XRController3D = player.hands[side].controller
	return c != null and c.is_button_pressed(action)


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
	_fps_update()
	var down := _pressed()
	if down and not was_down:
		toggle()
	was_down = down
	_b_tap(now)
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
		match tab_name():
			"SETTINGS":
				_bars_touch(hi, lp, near_it, now)
				_lang_touch(hi, lp, near_it)
			"UPDATE LOG":
				_scroll_touch(hi, lp, near_it)
			SVR_TAB:
				_svr_touch(hi, lp, near_it, now)
				_bright_slide(hi, lp, near_it, now)
			DEV_TAB:
				_dev_touch(hi, lp, near_it, now)
			PcLogin.TAB_QUEST, PcLogin.TAB_PC:
				main.pclogin.page_touch(hi, lp, near_it, now)
	if tab_name() == "UPDATE LOG":
		_log_update(dt)


## The tab that's open (its name).
func tab_name() -> String:
	return str(built_tabs[tab]) if tab >= 0 and tab < built_tabs.size() else "SETTINGS"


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


## (P2) A hand on one of the languages: everything's in it right away, saved.
func _lang_touch(hi: int, lp: Vector3, near_it: bool) -> void:
	var on := ""
	if near_it and absf(lp.y - LANG_Y) < 0.034:
		for l in lang_buttons:
			if absf(lp.x - float(lang_buttons[l]["x"])) < LANG_W * 0.5 + 0.004:
				on = l
	if on != "" and on != lang_touch[hi] and on != Lang.now:
		main.set_language(on)
		main.profile.set_value("settings", "language", on)
		main.profile.save(main.profile_path)
		_show_lang()
		main.sfx.click(panel.global_position)
		player.haptic(player.hands[hi], 0.35, 0.03)
	lang_touch[hi] = on


func _show_lang() -> void:
	for l in lang_buttons:
		var on: bool = l == Lang.now
		((lang_buttons[l]["box"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = FILL if on else TRACK
		(lang_buttons[l]["label"] as Label3D).modulate = PANEL if on else DIM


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
	if not open or tab_name() != "UPDATE LOG" or not (event is InputEventMouseButton) or not (event as InputEventMouseButton).pressed:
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
	if tab_name() == "UPDATE LOG":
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
		_show_svr()
		if main.pclogin:
			main.pclogin.show_page()
		_show_tab()
		if tab_name() == "UPDATE LOG":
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
	if tab_name() == "UPDATE LOG":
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
	var n := built_tabs.size()
	if n > 3:
		return (float(i) - (n - 1) * 0.5) * (_tab_w() + 0.012)
	if n > 2:
		return (float(i) - 1.0) * (TAB_W3 + 0.015)
	return (float(i) - 0.5) * (TAB_W + 0.02)


func _tab_w() -> float:
	var n := built_tabs.size()
	if n > 3:
		return (W - 0.03 - 0.012 * (n - 1)) / n
	return TAB_W3 if n > 2 else TAB_W


## The tabs you get: STEAMVR only in the SteamVR copy; DEV SETTINGS only for
## the developer, DEVELOPERs and CO-DEVELOPERs.
func tabs() -> Array:
	var t: Array = TABS.duplicate()
	if main.pclogin != null and main.pclogin.tab() != "":
		t.append(main.pclogin.tab())
	if main.steamvr:
		t.append(SVR_TAB)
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
	var key := "press B" if main.mode == "desktop" else ("hold B" if main.steamvr else "tap B")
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
	var who: String = main.roles.role_name()
	var key := "press B" if main.mode == "desktop" else ("hold B on your right controller" if main.steamvr else "tap B on your right controller")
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
	_box(panel, Vector3(W, H, 0.012), Vector3(0, MID_Y, -0.008), PANEL)
	_box(panel, Vector3(W + 0.016, H + 0.016, 0.008), Vector3(0, MID_Y, -0.014), Color("#7bdff2"))
	# the tabs
	for i in range(built_tabs.size()):
		var x := _tab_x(i)
		var box := _box(panel, Vector3(_tab_w(), TAB_H, 0.01), Vector3(x, TAB_Y, 0.0), TRACK)
		var tpx := 0.00036 if built_tabs.size() > 2 else 0.00062
		if built_tabs.size() > 3:
			# (four tabs: the words shrink to fit)
			var tw := (main.fonts["bold"] as Font).get_string_size(str(built_tabs[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
			tpx = minf(0.00036, _tab_w() * 0.86 / maxf(tw, 1.0))
		var tl := _label(panel, built_tabs[i], tpx, Vector3(x, TAB_Y, 0.007), DIM)
		tab_buttons.append({"box": box, "label": tl})
		var page := Node3D.new()
		page.name = str(built_tabs[i]).replace(" ", "_")
		panel.add_child(page)
		pages.append(page)
	# SETTINGS
	var sp: Node3D = pages[built_tabs.find("SETTINGS")]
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
	# (P2) LANGUAGE: a button each, in their own words
	_label(sp, "LANGUAGE", 0.0004, Vector3(-0.22, LANG_Y, 0.002), TEXT)
	lang_buttons = {}
	for i in range(Lang.LANGS.size()):
		var x := LANG_X + i * LANG_STEP
		var bb := _box(sp, Vector3(LANG_W, 0.046, 0.01), Vector3(x, LANG_Y, 0.0), TRACK)
		var bl := _label(sp, Lang.NAMES[Lang.LANGS[i]], 0.00034, Vector3(x, LANG_Y, 0.007), DIM)
		bl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		lang_buttons[Lang.LANGS[i]] = {"box": bb, "label": bl, "x": x}
	_show_lang()
	# your IDs, a row each: the name, then the ID
	var id_names := [["Your ID", -0.175], ["PlayFab ID", -0.22]]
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
	var lg: Node3D = pages[built_tabs.find("UPDATE LOG")]
	var step := (LOG_TOP - LOG_BOTTOM) / float(LOG_LINES - 1)
	for i in range(LOG_LINES):
		var l := _label(lg, "", LOG_PX, Vector3(LOG_X, LOG_TOP - step * i, 0.002), TEXT, _log_font())
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		log_labels.append(l)
	_box(lg, Vector3(SCROLL_W, SCROLL_TOP - SCROLL_BOTTOM, 0.006), Vector3(SCROLL_X, (SCROLL_TOP + SCROLL_BOTTOM) * 0.5, 0.0), TRACK)
	scroll_thumb = _box(lg, Vector3(SCROLL_W + 0.008, 1.0, 0.012), Vector3(SCROLL_X, SCROLL_TOP, 0.004), FILL)
	# PC LOGIN
	for t in [PcLogin.TAB_QUEST, PcLogin.TAB_PC]:
		if built_tabs.has(t):
			main.pclogin.build_page(pages[built_tabs.find(t)])
	# DEV SETTINGS: the DEVELOPER MENU switch, and what it does
	# STEAMVR (the SteamVR copy): a button for each setting
	svr_buttons = {}
	bright_bar = {}
	svr_pages = []
	svr_page_label = null
	if built_tabs.has(SVR_TAB):
		var vp: Node3D = pages[built_tabs.find(SVR_TAB)]
		for k in range(SVR_PAGES):
			var pg := Node3D.new()
			vp.add_child(pg)
			svr_pages.append(pg)
		for row in SVR_ROWS:
			var y: float = row[2]
			var pg: Node3D = svr_pages[SVR_PAGE_OF[row[1]]]
			# (a long name shrinks to fit the panel)
			var rw := (main.fonts["bold"] as Font).get_string_size(str(row[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
			var rpx := minf(0.00048, 0.3 / maxf(rw, 1.0))
			var rl := _label(pg, row[0], rpx, Vector3(SVR_BTN_X - SVR_BTN_W * 0.5 - 0.03, y, 0.002), HEAD if row[1] == "real" else TEXT)
			rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			var bb := _box(pg, Vector3(SVR_BTN_W, SVR_BTN_H, 0.01), Vector3(SVR_BTN_X, y, 0.0), Color("#ff4136"))
			var bl := _label(pg, "", 0.00048, Vector3(SVR_BTN_X, y, 0.007), Color.WHITE)
			svr_buttons[row[1]] = {"box": bb, "label": bl}
		var gpu := _label(svr_pages[0], "for GTX 1080 Ti, RTX and up", 0.00032, Vector3(SVR_BTN_X - SVR_BTN_W * 0.5 - 0.03, -0.155, 0.002), DIM)
		gpu.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var about := ["Real trees, real grass, real water with fish,", "and a sun that moves with real shadows.", "", "Only for a GTX 1080 Ti and up.", "The game closes and opens again by itself."]
		for k in range(about.size()):
			_label(svr_pages[1], about[k], 0.00042, Vector3(0, 0.008 - 0.032 * k, 0.002), TEXT if k < 2 else DIM)
		# BRIGHTNESS
		var bp: Node3D = svr_pages[BRIGHT_PAGE]
		var bn := _label(bp, "BRIGHTNESS", 0.00048, Vector3(BRIGHT_X - BRIGHT_W * 0.5 - 0.022, BRIGHT_Y, 0.002), TEXT)
		bn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_box(bp, Vector3(BRIGHT_W, BAR_H, 0.008), Vector3(BRIGHT_X, BRIGHT_Y, 0.0), TRACK)
		_box(bp, Vector3(0.003, BAR_H * 1.25, 0.009), Vector3(BRIGHT_X, BRIGHT_Y, 0.0), DIM)
		bright_bar = {"fill": _box(bp, Vector3(BRIGHT_W, BAR_H * 0.8, 0.01), Vector3(BRIGHT_X, BRIGHT_Y, 0.002), HEAD),
			"knob": _box(bp, Vector3(0.016, BAR_H * 1.5, 0.02), Vector3(BRIGHT_X, BRIGHT_Y, 0.006), Color.WHITE),
			"pct": _label(bp, "50%", 0.00042, Vector3(BRIGHT_X + BRIGHT_W * 0.5 + 0.038, BRIGHT_Y, 0.002), DIM)}
		# the arrows
		for sd in [-1.0, 1.0]:
			_box(vp, Vector3(SVR_ARROW_W, 0.034, 0.01), Vector3(sd * SVR_ARROW_X, SVR_ARROW_Y, 0.0), TRACK)
			_label(vp, "<" if sd < 0.0 else ">", 0.0005, Vector3(sd * SVR_ARROW_X, SVR_ARROW_Y, 0.007), FILL)
		svr_page_label = _label(vp, "", 0.00036, Vector3(0, SVR_ARROW_Y, 0.002), DIM)
		_show_svr()
	dev_switch = {}
	dev_note = null
	if built_tabs.has(DEV_TAB):
		var dp: Node3D = pages[built_tabs.find(DEV_TAB)]
		var nl := _label(dp, "DEVELOPER MENU", 0.00056, Vector3(DEV_SW_X - DEV_SW_W * 0.5 - 0.03, DEV_SW_Y, 0.002), TEXT)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var sb := _box(dp, Vector3(DEV_SW_W, DEV_SW_H, 0.01), Vector3(DEV_SW_X, DEV_SW_Y, 0.0), Color("#ff4136"))
		var sl := _label(dp, "OFF", 0.00056, Vector3(DEV_SW_X, DEV_SW_Y, 0.007), Color.WHITE)
		dev_switch = {"box": sb, "label": sl}
		dev_note = _label(dp, "", 0.00042, Vector3(0, -0.04, 0.002), DIM)
		_show_dev()
	_label(panel, "Tap B or the menu button again to close" if main.steamvr and main.mode == "vr" else "Press the menu button again to close", 0.0004,
		Vector3(0, -0.28, 0.002), Color("#9f8cc9"))
