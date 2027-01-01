extends Node3D
## Shroom Scramble for Meta Quest: boots OpenXR, builds the level, player,
## bots, game and UI, and runs the frame loop.
## Test hooks (desktop, XR off): -- --selftest | -- --shot=out.png --view=NAME

var level: Level
var player: VRPlayer
var bots: Array = []
## (build 116) the bots the developer adds on the Admin tab
var crowd: Crowd
var game: Game
var ui: GameUI
var sfx: Sfx
var fx: FX
var origin: XROrigin3D
var camera: XRCamera3D
var controllers: Array = []
var xr_interface: XRInterface
var xr_on := false
var mode := "attract"
var clock := 0.0
var args := PackedStringArray()
var shot_path := ""
var shot_view := ""
var shot_frames := 0
var sim_step: Callable
var fonts := {}
var keep_head := false
var last_head := Vector3.ZERO
var wardrobe: Wardrobe
var profile := ConfigFile.new()
var profile_path := "user://profile.cfg"
## the NonSaver copy (its own app): no PlayFab, and nothing kept between
## launches (every start is like the very first: the rules, then the tutorial)
var nonsaver := false
var has_saved_name := false
var pending_first_room := false
## (build 119) the PC game's closing
var closing := false
## the mirror next to the scoreboard (a matching one hangs in the wardrobe)
const WOOD := Color("#7a4a2c")
var spawn_mirror: Mirror
## ModeratorMenu (mod build only, or --mod on the command line)
var modmenu: ModMenu
## (V2.8.0) the Developer menu (B), for the developer, DEVELOPERs and CO-DEVELOPERs
var devmenu: DevMenu
## the NonSaver's hidden ADVANCED MODS menu (null everywhere else)
var advmenu: HiddenMenu
var console: InGameConsole
var budget: BudgetMenu
var testing: TestingMenu
## online rooms (multiplayer) and the SERVERS board at the spawn
var net: Net
var netgame: NetGame
var server_board: ServerBoard
## your player ID and secret stamp (made the first time the game starts)
var identity := Identity.new()
## the owner, roles and bans
var roles := Roles.new()
## the owner's role giver (X+B five times) and everyone's BAN buttons
var rolegiver: RoleGiver
## the quick black blink when you go online, away or back
var blink_mesh: MeshInstance3D
var blink_mat: StandardMaterial3D
var blink_t := -1.0
var glowshrooms: Glowshrooms
var mining: Mining
var hollow: Hollow
var ropes: Ropes
var mirror_tags: Array = []
var ipd := 0.063
## day/night: 2 min of day, 30 s of dusk, 3 min of night, 30 s of dawn
const DAY_CYCLE := [120.0, 30.0, 180.0, 30.0]
var day_clock := 0.0
var night_lock := -1.0
var ipd_check := 0.0
## Christmas season (December 1 to 24, by the headset's date) and which headset
var xmas := false
var headset := ""
var loaded := false
var loading: Node3D
var loading_spin: Node3D
var loading_fade := -1.0
var loading_mats: Array = []
var loading_note: Label3D
## the web version ("Mode 2: New" on the link): the same game in the browser,
## starting VR through WebXR from a screen with ENTER VR on it
var web := false
var web_ui: CanvasLayer
var web_vr_btn: Button
var web_note: Label
## playing on a computer (PLAY ON COMPUTER on the web): what the keys and mouse say
var desk := {"fwd": 0.0, "strafe": 0.0, "jump": false, "sprint": false, "reach": false, "yaw": 0.0, "pitch": -0.08}
## for the self-test: drive desk by hand instead of the keyboard
var desk_test := false
var desk_room_was := false
## presses counted when this click began (a click stops reaching once it presses something)
var desk_press_mark := 0
## when the mouse got locked (browsers can report one big jump right then)
var desk_capture_t := -10.0
var desk_hud: CanvasLayer
var desk_look_hint: Label
var desk_keys: Label
var desk_view_was := ""
## the computer version (the Windows .exe): a start screen, then keyboard and mouse
var pc := false
## the owner's private .exe: Shift+F1 opens the role giver as a flat window
var owner_exe := false
## the SteamVR copy for computers: VR through SteamVR (OpenXR); with no
## headset it plays like the computer version
var steamvr := false
## (VR) what the headset's session went through (begun, visible, focussed)
var xr_states: Array = []
var flat_giver: FlatRoleGiver
## voice chat in rooms, and the "You're not alone" scare (private rooms)
var voice: VoiceChat
var notalone: NotAlone
## the VENTS (owner, OWNERs, CO-OWNERs, MODERATORs): DEATH, scythes, the JUMPSCARE
var vents: Vents
## TEST, the Testing place (through the vents): ropes, the EXAMPLE BUTTON, the
## player model and its toggle, a mirror, BACK
var test_place: TestPlace
var chatbot: ChatBot
var shroomcraft: ShroomCraft
## the OG BADGE stand behind the spawn (Dec 11th until Dec 14th 2026, 12:00 PM)
var og_stand: OGStand
## (build 84) the 64 controller's games on the vents' TV
var tv_games: TVGames
## (build 84) the Christmas presents in the vents
var gifts: Gifts
## the DEATH dream (1 in 10 glowshrooms), and DEATH for good if it catches you
var death_dream: DeathDream
## V2.3: Under construction until Monday (everyone but the owner)
var under_construction: UnderConstruction
## (V2.8.0, build 72) the update detector: PLEASE UPDATE YOUR GAME
var update_lock: UpdateLock
## V2.5.2: SETTINGS (the left controller's menu button): music and sound
## volume, your ID and PlayFab ID
var settings: Settings
## REAL SCRAMBLE (the SteamVR copy's last setting): the realistic map
var real
## its setting, graphics card check and warning (null in the other copies)
var real_gate
## it was on, but it couldn't get going: it's been turned off
var real_failed := false
## (build 119) it's on, but its files aren't here (RealPack)
var real_missing := false
## (V2.6.0) the UPDATE LOG (the menu's 2nd tab), from the internet
var update_log: UpdateLog
## V2.4: the SHROOM MINE island (ores for Shrooms, PickProfessor)
var mine_island: MineIsland
## V2.5: the HORROR game mode's dark, blind monsters, circles and sounds
var horror: Horror
## PlayFab: signs in with your player ID, your name and role go up there
var playfab: PlayFab
## (P2) your save, on PlayFab
var online: OnlineSave
## (P2) what the loading screen loads besides the game's own files, what's there
## instead of the game if that fails, and the announcement you see once
var services: Services
var fatal: FatalScreen
var announcement: Announcement
## (build 119) the Quest's account on a PC
var pclogin: PcLogin
## the tutorial (the first time the game opens, once)
var tutorial: Tutorial
## everything black for a while (the scare), on top of the quick blink
var dark_t := -1.0
var dark_len := 0.0
const DESK_KEYS := "WASD move · mouse look · Space jump · Shift sprint · hold W on a wall to climb · click poke (hold to keep reaching) · F grab · Enter start · Q/E mode · O settings · M back"
## (build 119: these only show to owners)
const DESK_OWNER := " · owners: 1 console, 2 Budget, 3 Testing (T spawns)"


func _ready() -> void:
	args = Args.all()
	web = OS.has_feature("web")
	# (the SteamVR copy is a computer version too, but with VR on)
	steamvr = OS.has_feature("steamvr") or "--steamvr" in args
	pc = not web and (OS.has_feature("pc") or steamvr or "--pc" in args)
	owner_exe = OS.has_feature("owner_exe") or "--owner-exe" in args
	if OS.has_feature("nonsaver") or "--nonsaver" in args:
		nonsaver_start()
	elif not web and not _is_shot() and not "--selftest" in args:
		# (P2) everyone starts over
		Patch2.start_over()
	# (P2) the language you picked, or the headset's
	Lang.start(get_tree(), _picked_language())
	for a in args:
		# (pictures) as if these texture files weren't there: --gone=metal,vent
		if a.begins_with("--gone=") and _is_shot():
			MissingTexture.pretend = Array(a.substr(7).split(","))
	# (the SteamVR copy) REAL SCRAMBLE needs the stronger graphics engine:
	# the game opens again in it
	if steamvr and not web and not "--selftest" in args and not _is_shot() and load("res://scripts/real/real_gate.gd").at_start(self):
		return
	xr_interface = XRServer.find_interface("WebXR" if web else "OpenXR")
	if not web and xr_interface and xr_interface.is_initialized():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr_on = true
		xr_interface.connect("pose_recentered", _on_recentered)
		# (the SteamVR copy's check: what the headset's session went through)
		for sig in ["session_begun", "session_visible", "session_focussed"]:
			if xr_interface.has_signal(sig):
				xr_interface.connect(sig, func() -> void: xr_states.append(sig))
	# (the SteamVR copy) VR didn't start: this computer's VR runtime may be
	# another one (the Meta Quest Link app makes itself the computer's), so
	# open again with SteamVR's own, once
	if steamvr and not xr_on and not web and _steamvr_retry():
		return
	if steamvr and not xr_on and not _is_shot() and load("res://scripts/real/real_gate.gd").vr_again(self):
		return
	_make_fonts()
	_make_rig()
	# which headset (the web version leaves the Quest checker out)
	headset = "" if web or pc else OS.get_model_name()
	# (the Christmas season ended on December 25th 2026: only tests see it)
	xmas = "--xmas" in args
	var real_mode := steamvr and "--real" in args
	if real_mode and not load("res://scripts/real/real_pack.gd").mount():
		# (without it this time; the normal game gets its files)
		args.remove_at(args.find("--real"))
		real_mode = false
		real_missing = true
	for a in args:
		if a.begins_with("--vrscale="):
			# (tests on a computer with no graphics card)
			get_viewport().scaling_3d_scale = float(a.substr(10))
	if xr_on or "--view=loading" in args or (real_mode and not _is_shot()):
		_show_loading(real_mode)
		for i in range(4):
			await get_tree().process_frame
	await _build()
	await services.run()
	if start_title and not (_is_shot() and "--view=loading" in args):
		await start_title.finish()
	loaded = true
	if pc and not "--selftest" in args and not _is_shot():
		# (build 119) closing the window: what you've got goes up first
		get_tree().auto_accept_quit = false
	if loading:
		loading_fade = 0.0
	if real_mode and real != null and real_gate != null and not _is_shot():
		get_tree().create_timer(3.0).timeout.connect(real_gate.all_good)
	elif real_failed:
		get_tree().create_timer(3.0).timeout.connect(func() -> void: ui.toast("REAL SCRAMBLE couldn't start on this PC, so it's off", Color("#ffd43b"), true, 5.0))
	if "--bake-mine" in args:
		mine_island.bake()
		get_tree().quit()
		return
	if "--selftest" in args:
		var st = load("res://scripts/selftest.gd").new()
		await st.run(self)
		get_tree().quit()
		return
	for a in args:
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--view="):
			shot_view = a.substr(7)
	if not services.failed().is_empty():
		fatal.enter()
	if xr_on:
		mode = "vr"
		player.visible = true
		game.set_human(true)
		# first launch: the rules, then the tutorial (or a name in the dark room)
		pending_first_room = not has_saved_name or tos_needed() or tutorial_needed()
		if not pending_first_room:
			get_tree().create_timer(2.5).timeout.connect(_hello)
		for a in args:
			if a.begins_with("--vrprobe="):
				get_tree().create_timer(float(a.substr(10))).timeout.connect(_vr_probe)
	else:
		mode = "attract"
		player.visible = false
	if web and shot_path == "":
		_web_setup()
	elif pc and not xr_on and shot_path == "":
		_make_web_ui(true)
		if steamvr:
			print("VR didn't start: " + vr_why().replace("\n", " | "))
	if shot_path != "":
		_setup_shot()
	else:
		# the UPDATE LOG, ready for when you open it
		update_log.fetch(clock)


# ===================================================================== web
# "Mode 2: New" on the link: a card over the spinning island with ENTER VR.
# WebXR needs a click to start, and the browser asks before it opens.

func _web_setup() -> void:
	_make_web_ui()
	if xr_interface == null:
		_web_status("VR isn't available here", "Play on your computer, or open this link in the Meta Quest Browser for VR.")
		return
	xr_interface.connect("session_supported", _on_web_supported)
	xr_interface.connect("session_started", _on_web_started)
	xr_interface.connect("session_ended", _on_web_ended)
	xr_interface.connect("session_failed", _on_web_failed)
	xr_interface.call("is_session_supported", "immersive-vr")


## The start card: on the web (ENTER VR, PLAY ON COMPUTER, back to Mode 1),
## or the computer version's (PLAY, QUIT).
func _make_web_ui(pc_card := false) -> void:
	web_ui = CanvasLayer.new()
	add_child(web_ui)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	web_ui.add_child(center)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.06, 0.2, 0.9)
	sb.set_corner_radius_all(24)
	sb.set_content_margin_all(30)
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)
	var title := _web_label("SHROOM SCRAMBLE", 46, Color("#ffd166"))
	box.add_child(title)
	var sub := "On your computer: keyboard and mouse" if pc_card else "Mode 2: New  ·  the Quest app in your browser"
	if pc_card and steamvr:
		# (the SteamVR copy, but VR didn't start)
		sub = "VR didn't start.\n1. Put your headset on and connect it to SteamVR.\n2. In SteamVR: Settings, OpenXR, Set SteamVR as OpenXR runtime.\n3. Open the game again.\nOr press PLAY to play with keyboard and mouse."
	var sub_label := _web_label(sub, 20, Color("#e9d9ff"))
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label.custom_minimum_size = Vector2(560 if pc_card and steamvr else 460, 0)
	box.add_child(sub_label)
	if pc_card and steamvr:
		# why (for a picture to send): this computer's VR runtime and what
		# OpenXR said
		var why := _web_label(vr_why(), 13, Color("#a99bc9"))
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.custom_minimum_size = Vector2(560, 0)
		box.add_child(why)
	if not pc_card:
		web_vr_btn = _web_button("Checking for VR...", Color("#51cf66"))
		web_vr_btn.disabled = true
		web_vr_btn.pressed.connect(_web_enter_vr)
		box.add_child(web_vr_btn)
	var play := _web_button("PLAY" if pc_card else "PLAY ON COMPUTER", Color("#ffd166"))
	play.pressed.connect(_start_desktop)
	box.add_child(play)
	web_note = _web_label("WASD moves, the mouse looks, click to poke. F11: full screen." if pc_card else "", 16, Color("#cbb8f0"))
	web_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	web_note.custom_minimum_size = Vector2(460, 0)
	box.add_child(web_note)
	if pc_card:
		var quit := _web_button("QUIT", Color("#ff8787"))
		quit.pressed.connect(close_game)
		box.add_child(quit)
	else:
		var back := _web_button("Back to Mode 1: Old", Color("#74c0fc"))
		back.pressed.connect(func() -> void: JavaScriptBridge.eval("window.location.href = '../index.html';"))
		box.add_child(back)


func _web_label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", fonts["bold"])
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _web_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(380, 64)
	b.add_theme_font_override("font", fonts["bold"])
	b.add_theme_font_size_override("font_size", 26)
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = color.darkened(0.45) if st == "disabled" else (color.lightened(0.15) if st == "hover" else color)
		s.set_corner_radius_all(16)
		s.border_color = Color(0.16, 0.08, 0.24, 0.5)
		s.set_border_width_all(3)
		b.add_theme_stylebox_override(st, s)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#2a1640"))
	b.add_theme_color_override("font_disabled_color", Color("#cbb8f0"))
	return b


func _web_status(button_text: String, note: String) -> void:
	web_vr_btn.text = button_text
	web_note.text = note


func _on_web_supported(session_mode: String, supported: bool) -> void:
	if session_mode != "immersive-vr":
		return
	web_vr_btn.disabled = not supported
	if supported:
		_web_status("ENTER VR", "Put your headset on, then press ENTER VR. Your save on the web is separate from the APK's.")
	else:
		_web_status("VR isn't available here", "Play on your computer, or open this link in the Meta Quest Browser for VR.")


func _web_enter_vr() -> void:
	xr_interface.set("session_mode", "immersive-vr")
	xr_interface.set("requested_reference_space_types", "local-floor, local")
	xr_interface.set("required_features", "local-floor")
	xr_interface.set("optional_features", "bounded-floor")
	if not xr_interface.initialize():
		web_note.text = "Couldn't start VR."


func _on_web_started() -> void:
	get_viewport().use_xr = true
	xr_on = true
	web_ui.visible = false
	mode = "vr"
	player.visible = true
	player.needs_spawn = true
	game.set_human(true)
	pending_first_room = not has_saved_name or tos_needed() or tutorial_needed()
	if not pending_first_room:
		get_tree().create_timer(2.5).timeout.connect(_hello)


func _on_web_ended() -> void:
	get_viewport().use_xr = false
	xr_on = false
	mode = "attract"
	player.visible = false
	game.set_human(false)
	web_ui.visible = true


func _on_web_failed(message: String) -> void:
	web_note.text = "Couldn't start VR: " + message


# ================================================================ computer

func _start_desktop() -> void:
	mode = "desktop"
	if web_ui:
		web_ui.visible = false
	# the role giver (a BAN from a name tag, or the owner's Shift+F1) shows flat
	rolegiver.flat = true
	_show_desk_hud(true)
	player.visible = true
	desk["yaw"] = 0.0
	desk["pitch"] = -0.08
	player.start_desktop()
	game.set_human(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	desk_capture_t = clock
	if not has_saved_name or tos_needed() or tutorial_needed():
		# first time: the TOS, then the tutorial (or a name in the dark room)
		if _may_begin():
			_first_room()
		else:
			pending_first_room = true
	else:
		get_tree().create_timer(1.2).timeout.connect(func() -> void: ui.toast("Click START on the console!", Color("#ffd166"), true))


func _exit_desktop() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for p in [console, budget, testing, modmenu]:
		if p.open:
			p.set_open(false)
		p.fake = {}
	if devmenu:
		if devmenu.open:
			devmenu.set_open(false)
		devmenu.fake = {}
	mining.fake = {}
	if rolegiver.open:
		rolegiver.set_open(false)
	rolegiver.flat = false
	mode = "attract"
	player.visible = false
	game.set_human(false)
	_show_desk_hud(false)
	web_ui.visible = true


static func _key2(a: Key, b: Key) -> bool:
	return Input.is_key_pressed(a) or Input.is_key_pressed(b)


func _desk_input() -> void:
	if desk_test:
		return
	if (flat_giver and flat_giver.visible) or tutorial.typing() or pclogin.open:
		# the role giver's window (or the tutorial's NAME wall, or the code of
		# the PC login): you stand still, keys type in it
		for k in ["fwd", "strafe"]:
			desk[k] = 0.0
		for k in ["jump", "sprint", "reach"]:
			desk[k] = false
		console.fake = {"0": false, "1": false}
		budget.fake = {"1:ax_button": false, "0:by_button": false}
		testing.fake = {"0:by_button": false, "1:by_button": false, "trigger": 0.0}
		mining.fake = {"0:grip": 0.0, "1:grip": 0.0}
		modmenu.fake = _modmenu_keys(false, false)
		if advmenu:
			advmenu.fake = {"0:by_button": false, "1:ax_button": false, "1:by_button": false, "0:trigger": 0.0, "1:trigger": 0.0}
		if devmenu:
			devmenu.fake = _devmenu_keys(false, false, false)
		desk["down"] = false
		if pclogin.open:
			desk["reach"] = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		elif tutorial.typing():
			# (the NAME wall: the letters type, the arrow keys still walk, a click still pokes)
			desk["fwd"] = (1.0 if Input.is_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_key_pressed(KEY_DOWN) else 0.0)
			desk["strafe"] = (1.0 if Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_LEFT) else 0.0)
			desk["reach"] = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		return
	desk["fwd"] = (1.0 if _key2(KEY_W, KEY_UP) else 0.0) - (1.0 if _key2(KEY_S, KEY_DOWN) else 0.0)
	desk["strafe"] = (1.0 if _key2(KEY_D, KEY_RIGHT) else 0.0) - (1.0 if _key2(KEY_A, KEY_LEFT) else 0.0)
	desk["jump"] = Input.is_key_pressed(KEY_SPACE)
	desk["sprint"] = Input.is_key_pressed(KEY_SHIFT)
	desk["down"] = Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_CTRL)
	var looking := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	desk["reach"] = looking and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if desk_look_hint:
		desk_look_hint.visible = not looking
	# owner panels: 1 console, 2 Budget, 3 Testing (T spawns); F grabs the pickaxe
	# (not while typing a number in the Developer menu)
	var dev_typing := devmenu != null and devmenu.typing()
	var k1 := Input.is_key_pressed(KEY_1) and not dev_typing
	var k2 := Input.is_key_pressed(KEY_2) and not dev_typing
	var k3 := Input.is_key_pressed(KEY_3) and not dev_typing
	console.fake = {"0": k1, "1": k1}
	budget.fake = {"1:ax_button": k2, "0:by_button": k2}
	testing.fake = {"0:by_button": k3, "1:by_button": k3, "trigger": 1.0 if Input.is_key_pressed(KEY_T) else 0.0}
	mining.fake = {"0:grip": 0.0, "1:grip": 1.0 if Input.is_key_pressed(KEY_F) else 0.0}
	# the Modmenu: X opens it (click its toggles), the right mouse button is a platform
	var typing_name := wardrobe.active and wardrobe.view == "name"
	modmenu.fake = _modmenu_keys(Input.is_key_pressed(KEY_X) and not typing_name, looking and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	if advmenu:
		# (NonSaver) F9 is Y: it opens the hidden menu; the right mouse button is the right trigger
		var f9 := Input.is_key_pressed(KEY_F9)
		advmenu.fake = {"0:by_button": f9, "1:ax_button": false, "1:by_button": false, "0:trigger": 0.0,
			"1:trigger": 1.0 if looking and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) else 0.0}
	if devmenu:
		# (V2.8.0) the Developer menu: B opens it, the right mouse button is
		# the right trigger (pointer, teleport), V holds a platform under you
		devmenu.fake = _devmenu_keys(Input.is_key_pressed(KEY_B) and not typing_name and not dev_typing,
			looking and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT), Input.is_key_pressed(KEY_V) and not typing_name)
	# (build 96) ShroomCraft: click breaks, right click places, Y is the inventory
	shroomcraft.build.fake = CraftBuild.keys(bool(desk["reach"]), looking and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT),
		Input.is_key_pressed(KEY_Y) and not typing_name and not dev_typing, Input.is_key_pressed(KEY_F) and not typing_name and not dev_typing)


## (V2.9.2, shots) The littlest mushroom ahead of the spawn (to make huge).
func _big_mushroom(ob: DevObjects) -> int:
	ob.know_all_now()
	var best := -1
	for i in range(ob.objs.size()):
		if ob.kind(i) != "mushroom":
			continue
		var b: AABB = ob.boxes[i]
		var c := b.get_center()
		if c.z > level.spawn.z - 2.0 or c.distance_to(level.spawn) > 30.0:
			continue
		if best < 0 or b.size.y < (ob.boxes[best] as AABB).size.y:
			best = i
	return best


## (V2.8.1) The menus open right now, for your hands to show over them:
## [panel, the hand holding it (-1: none), how far from its middle a hand is
## still at it].
func open_menus() -> Array:
	var out := []
	if settings and settings.open and settings.panel:
		out.append([settings.panel, -1, 0.45])
	if pclogin and pclogin.open and pclogin.panel:
		out.append([pclogin.panel, -1, 0.5])
	if devmenu and devmenu.open and devmenu.panel:
		out.append([devmenu.panel, -1, 0.62])
	if rolegiver and rolegiver.open and rolegiver.panel and not rolegiver.flat:
		out.append([rolegiver.panel, -1, 0.55])
	for p in [modmenu, console, budget, testing, advmenu, shroomcraft.build if shroomcraft else null]:
		if p != null and p.open and p.panel != null:
			# (ShroomCraft's is higher: the crafting's on top of it)
			out.append([p.panel, 0, 0.50 if p is CraftBuild else 0.35])
	return out


## The Developer menu's controls on a computer.
static func _devmenu_keys(b: bool, trigger: bool, plat: bool) -> Dictionary:
	return {"1:by_button": b, "0:ax_button": false, "0:by_button": false, "1:ax_button": false,
		"0:trigger": 0.0, "1:trigger": 1.0 if trigger else 0.0, "0:grip": 0.0, "1:grip": 1.0 if plat else 0.0}


## The Modmenu's controls on a computer.
static func _modmenu_keys(x: bool, plat: bool) -> Dictionary:
	return {"0:ax_button": x, "1:ax_button": false, "1:by_button": false, "0:grip": 0.0, "1:grip": 1.0 if plat else 0.0,
		"0:trigger": 0.0, "1:trigger": 0.0}


## (build 77) Back from the headset sleeping (or the game in the background):
## the internet's time is asked again (this game's own clock stopped meanwhile).
func _exit_tree() -> void:
	Lang.stop()
	Lang.tree = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if identity != null and identity.time_known:
			# (build 119: a moment later. Right now nothing can be added to the
			# game, so it never really asked)
			identity.fetch_time.call_deferred(self)
	elif (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED) and online != null:
		online.hurry()
	if (what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN) and online != null:
		online.peek()
	if what == NOTIFICATION_WM_CLOSE_REQUEST and pc and loaded and not closing:
		close_game.call_deferred()


## (build 119) The PC game's being closed: what you've got goes up first, so
## it's on your Quest too (a few seconds at most).
func close_game() -> void:
	closing = true
	await online.last(4.0)
	get_tree().quit()


## (build 119) What your other device did meanwhile (OnlineSave.share): the
## game goes on with it.
func take_shared(all: ConfigFile) -> void:
	var role_was := str(roles.load_key()) if roles and roles.loaded else ""
	profile.clear()
	for s in all.get_sections():
		for k in all.get_section_keys(s):
			profile.set_value(s, k, all.get_value(s, k))
	profile.save(profile_path)
	player.pname = str(profile.get_value("player", "name", player.pname))
	_load_shop()
	player.set_color(int(profile.get_value("player", "color", player.color_idx)))
	if roles and roles.loaded and str(roles.load_key()) != role_was:
		roles.load_saved()
	if net:
		net.profile_changed()
	ui.labels_dirty = true
	ui.dirty = true


func _input(event: InputEvent) -> void:
	var ke := event as InputEventKey
	var key_down := ke != null and ke.pressed and not ke.echo
	if pc and key_down and ke.keycode == KEY_F11:
		# full screen and back
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if ke != null and ke.pressed and pclogin != null and pclogin.open and not ke.ctrl_pressed and not ke.alt_pressed:
		# (build 119) the code of the PC login, in VR too
		pclogin.key(ke)
		return
	if mode != "desktop" or desk_test:
		return
	if key_down and ke.keycode == KEY_F1 and ke.shift_pressed and (owner_exe or Args.is_public()):
		# the owner's private .exe: Shift+F1 opens the role giver (and closes it)
		# (build 119: in the PC game for everyone too; only an owner's account
		# can open it)
		if rolegiver.open:
			rolegiver.set_open(false)
		elif roles.can_give():
			rolegiver.open_giver()
		return
	if flat_giver and flat_giver.visible:
		# the role giver's window has the mouse and the keys
		if key_down:
			flat_giver.key(ke.keycode)
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		if clock - desk_capture_t < 0.25 or mm.relative.length() > 250.0:
			return # the jump some browsers report as the mouse gets locked
		desk["yaw"] = float(desk["yaw"]) - mm.relative.x * 0.0022
		desk["pitch"] = clampf(float(desk["pitch"]) - mm.relative.y * 0.0022, -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		desk_capture_t = clock
	elif event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if wardrobe.active and wardrobe.view == "tos":
			# the Terms of Service: Tab switches GAME / MULTIPLAYER, Enter agrees
			var tid := "AGREE" if kc == KEY_ENTER or kc == KEY_KP_ENTER else ""
			if kc == KEY_TAB:
				tid = "TOS:MULTI" if wardrobe.tos_tab == "GAME" else "TOS:GAME"
			var tk = wardrobe.find_key(tid) if tid != "" else null
			if tk != null:
				wardrobe._press(tk, clock, player.hands[1])
			return
		if tutorial.active and tutorial.key(kc):
			return
		if wardrobe.active and wardrobe.view == "name":
			# type your name on the real keyboard
			var id := ""
			if (kc >= KEY_A and kc <= KEY_Z) or (kc >= KEY_0 and kc <= KEY_9):
				id = char(kc)
			elif kc == KEY_BACKSPACE:
				id = "DEL"
			elif kc == KEY_ENTER or kc == KEY_KP_ENTER:
				id = "ENTER"
			var k = wardrobe.find_key(id) if id != "" else null
			if k != null:
				wardrobe._press(k, clock, player.hands[1])
				return
		match kc:
			KEY_ENTER, KEY_KP_ENTER:
				ui.round_button("start")
			KEY_Q:
				ui.round_button("prev")
			KEY_E:
				ui.round_button("next")
			KEY_M:
				_exit_desktop()
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _show_desk_hud(on: bool) -> void:
	if desk_hud == null:
		desk_hud = CanvasLayer.new()
		add_child(desk_hud)
		var dot := ColorRect.new()
		dot.color = Color(1, 1, 1, 0.85)
		dot.size = Vector2(6, 6)
		dot.set_anchors_preset(Control.PRESET_CENTER)
		dot.position -= Vector2(3, 3)
		desk_hud.add_child(dot)
		var keys := _web_label(_desk_keys_text(), 15, Color(1, 1, 1, 0.9))
		desk_keys = keys
		keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		keys.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		keys.offset_top = -64
		keys.offset_bottom = -12
		keys.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.18, 0.9))
		keys.add_theme_constant_override("outline_size", 6)
		desk_hud.add_child(keys)
		desk_look_hint = _web_label("Click to look around", 24, Color("#ffd166"))
		desk_look_hint.set_anchors_preset(Control.PRESET_CENTER)
		desk_look_hint.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.18, 0.9))
		desk_look_hint.add_theme_constant_override("outline_size", 8)
		desk_hud.add_child(desk_look_hint)
	desk_hud.visible = on


## The keys line at the bottom of a computer's screen, for what's showing.
func _desk_hint(v: String) -> void:
	if desk_keys == null:
		return
	match v:
		"tos":
			desk_keys.text = "Tab switches GAME / MULTIPLAYER · Enter = I AGREE (after 10 seconds) · mouse look"
		"name":
			desk_keys.text = "Type your name on the keyboard · Backspace deletes · Enter saves · mouse look"
		_:
			desk_keys.text = _desk_keys_text()


func _desk_keys_text() -> String:
	return DESK_KEYS + (DESK_OWNER if roles and roles.loaded and roles.can_give() else "") + (" · F11 full screen" if pc else "")


func _hello() -> void:
	if online.restored != "":
		ui.toast("WELCOME BACK, %s! Your save is back." % online.restored, Color("#7bed9f"), true, 6.0)
		return
	ui.toast("Punch START to play!", Color("#ffd166"), true)


## (build 90) The game opens with this loading screen. (REAL SCRAMBLE keeps
## its own.)
var start_title: StartTitle


## How you looked last time (kept in the profile), for the three of you.
func _last_look() -> Dictionary:
	var cf := ConfigFile.new()
	cf.load(profile_path)
	var me = cf.get_value("look", "me", {})
	var out := {"color": int(cf.get_value("player", "color", 0)), "hat": str(cf.get_value("shop", "hat", "")), "badge": str(cf.get_value("shop", "face_badge", "")),
		"black": bool(cf.get_value("shop", "badge", false)) and bool(cf.get_value("shop", "badge_on", false)), "role": "", "rc": "ffffff", "fin": false, "death": false, "mk": false}
	if me is Dictionary:
		for k in ["role", "rc", "fin", "death", "mk"]:
			if (me as Dictionary).has(k):
				out[k] = me[k]
	return out


## (every few seconds) What of it isn't in the profile already.
var look_at := 0.0


func _keep_look(now: float) -> void:
	if now < look_at or net == null or shot_path != "":
		return
	look_at = now + 5.0
	var e := net._me_entry()
	var me := {}
	for k in ["role", "rc", "fin", "death", "mk"]:
		me[k] = e[k]
	if profile.get_value("look", "me", {}) != me:
		profile.set_value("look", "me", me)
		profile.save(profile_path)


## (build 90) A bit of the loading is done: the bar goes on, and what's on the
## loading screen gets to move.
func _so_far(k: float) -> void:
	if net:
		net.pump(clock)
	if start_title:
		start_title.goal = k
		await get_tree().process_frame


## The slow part, in the background while the loading screen moves: the
## sounds, the map's pieces and its list.
func _load_ahead() -> Array:
	var paths := PackedStringArray()
	for n in Sfx.files():
		paths.append("res://data/sfx/%s.ogg" % n)
	paths.append("res://data/sfx/main_music.ogg")
	# (what's gone isn't waited for: it's silence, or MISSING TEXTURE)
	paths = PackedStringArray(Array(paths).filter(func(p: String) -> bool: return ResourceLoader.exists(p) and not MissingSound.none))
	for n in Level.MAP_FILES:
		paths.append(Level.NEW_MAP + n + ".res")
	if ResourceLoader.exists(NewWardrobe.FILE):
		paths.append(NewWardrobe.FILE)
	if ResourceLoader.exists(Level.DETAIL_PIC) and not MissingTexture.none:
		paths.append(Level.DETAIL_PIC)
	for p in paths:
		ResourceLoader.load_threaded_request(p)
	var task := WorkerThreadPool.add_task(level.read_ahead)
	var kept := []
	for i in range(paths.size()):
		while ResourceLoader.load_threaded_get_status(paths[i]) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(paths[i]) == ResourceLoader.THREAD_LOAD_LOADED:
			kept.append(ResourceLoader.load_threaded_get(paths[i]))
		start_title.goal = 0.05 + 0.35 * float(i + 1) / paths.size()
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return kept


## While the level loads: a spinning circle in the dark with LOADING above it.
func _show_loading(for_real := false) -> void:
	# (not when the game closes to open again, like REAL SCRAMBLE's switch)
	if not for_real and not loaded:
		start_title = StartTitle.new()
		add_child(start_title)
		start_title.setup_start(self, _last_look())
		return
	loading = Node3D.new()
	camera.add_child(loading)
	var mk := func(c: Color) -> StandardMaterial3D:
		var m := Level.unshaded(c)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = true
		m.render_priority = 120
		m.disable_fog = true
		loading_mats.append(m)
		return m
	var dark := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 3.0
	sm.height = 6.0
	dark.mesh = sm
	var dm: StandardMaterial3D = mk.call(Color.BLACK)
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	dm.render_priority = 110
	dark.material_override = dm
	loading.add_child(dark)
	loading_spin = Node3D.new()
	loading_spin.position = Vector3(0, -0.05, -1.6)
	loading.add_child(loading_spin)
	for i in range(12):
		var dot := MeshInstance3D.new()
		var ds := SphereMesh.new()
		ds.radius = 0.022
		ds.height = 0.044
		dot.mesh = ds
		var a := TAU * i / 12.0
		dot.position = Vector3(cos(a), sin(a), 0) * 0.16
		dot.material_override = mk.call(Color(1.0, 0.82, 0.4, 0.15 + 0.85 * i / 11.0))
		loading_spin.add_child(dot)
	var lines := [["LOADING", 0.29, 90, Color("#fff7ec")], [headset, -0.33, 44, Color("#cbb8f0")]]
	if for_real:
		lines = [["REAL SCRAMBLE", 0.42, 130, Color("#ffd166")], ["LOADING", 0.26, 70, Color("#fff7ec")], ["", -0.33, 54, Color("#cbb8f0")]]
	loading_note = null
	for line in lines:
		var l := Label3D.new()
		l.text = line[0]
		l.font = fonts["bold"]
		l.font_size = line[2]
		l.pixel_size = 0.0016
		l.modulate = line[3]
		l.no_depth_test = true
		l.render_priority = 127
		l.position = Vector3(0, line[1], -1.6)
		loading.add_child(l)
		if for_real and line[0] == "":
			loading_note = l


func _is_shot() -> bool:
	for a in args:
		if a.begins_with("--shot="):
			return true
	return false


func _loading_tick(dt: float) -> void:
	if loading_spin:
		loading_spin.rotation.z -= dt * 5.0
	if loading_note and real:
		loading_note.text = "%d%%\n%s" % [int(real.progress * 100.0), real.doing]
	if loading_fade >= 0.0:
		# a smooth fade out into the game
		loading_fade += dt
		var a := clampf(1.0 - loading_fade / 0.9, 0.0, 1.0)
		for m in loading_mats:
			var c: Color = m.albedo_color
			m.albedo_color = Color(c.r, c.g, c.b, minf(c.a, a))
		for l in loading.get_children():
			if l is Label3D:
				(l as Label3D).modulate.a = a
		if a <= 0.0:
			loading.queue_free()
			loading = null
			loading_spin = null


func _picked_language() -> String:
	for a in args:
		if a.begins_with("--lang="):
			return a.substr(7)
	if "--selftest" in args or _is_shot():
		return "en"
	var f := ConfigFile.new()
	return str(f.get_value("settings", "language", "")) if f.load(profile_path) == OK else ""


## (P2) LANGUAGE in SETTINGS: everything changes right away.
func set_language(l: String) -> void:
	if l == Lang.now:
		return
	Lang.set_to(l)
	if ui != null:
		ui.dirty = true
		ui.labels_dirty = true
	if settings != null:
		settings.log_key = ""
	NewBoards.new_language()
	if wardrobe != null and wardrobe.active:
		wardrobe._sign(wardrobe.title.text)


func _make_fonts() -> void:
	var base: FontFile = load("res://data/fonts/Fredoka.ttf")
	# symbols Fredoka hasn't got (like the Hollow One's badge) come from FreeSans
	var more: Font = load("res://data/fonts/FreeSans.ttf")
	base.fallbacks = [load("res://data/fonts/ShroomRound-400.ttf"), more] as Array[Font]
	# the variable font defaults to Light; the weight axis only takes its numeric OpenType tag
	var wght := TextServerManager.get_primary_interface().name_to_tag("wght")
	for pair in [["regular", 400], ["semibold", 600], ["bold", 700]]:
		var fv := FontVariation.new()
		fv.base_font = base
		fv.variation_opentype = {wght: pair[1]}
		# (P2) our own font: the Russian and Japanese letters, as thick as these
		fv.fallbacks = [load("res://data/fonts/ShroomRound-%d.ttf" % pair[1]), more] as Array[Font]
		fonts[pair[0]] = fv


func _make_rig() -> void:
	origin = XROrigin3D.new()
	add_child(origin)
	camera = XRCamera3D.new()
	camera.near = 0.04
	camera.far = 900.0
	camera.fov = 70.0
	camera.cull_mask = Mirror.ALL_LAYERS & ~Mirror.BODY_LAYER # your own body: mirrors only
	origin.add_child(camera)
	camera.current = true
	for side in range(2):
		var c := XRController3D.new()
		c.tracker = &"left_hand" if side == 0 else &"right_hand"
		c.pose = &"grip" # Godot renames the grip_pose action to "grip" on the tracker
		origin.add_child(c)
		controllers.append(c)


## Everything else, a step at a time so the loading circle keeps turning.
func _build() -> void:
	# your ID: the stamp it comes from is made in the background the first time
	# (-- --idkey=PATH: another stamp, so two test copies are two players)
	var idkey := ""
	for a in args:
		if a.begins_with("--idkey="):
			idkey = a.substr(8)
	playfab = PlayFab.new()
	add_child(playfab)
	# (P2) your save: asked for right away, taken before the game reads it
	online = OnlineSave.new()
	add_child(online)
	online.setup(self, idkey == "")
	online.begin()
	identity.setup(OS.has_feature("web"), idkey)
	level = Level.new()
	add_child(level)
	level.xmas = xmas
	level.low_end = headset.contains("Quest 2")
	# (the SteamVR copy) every part of the map gets its own texture (the
	# STEAMVR tab turns them off)
	level.textured = steamvr
	var kept := []
	if start_title:
		level.visible = false
		level.load_looks()
		await get_tree().process_frame
		start_title.show_you()
		await get_tree().process_frame
		kept = await _load_ahead()
		var at := 0.40
		for s in level.build_steps():
			(s as Callable).call()
			at += 0.04
			await _so_far(at)
	else:
		level.build()
	await get_tree().process_frame
	sfx = Sfx.new()
	add_child(sfx)
	sfx.setup()
	await _so_far(0.66)
	fx = FX.new()
	add_child(fx)
	fx.setup()
	# V2.0: the main song ("Shroom Hop", made by tools/make_v2_audio.py) in
	# place of the wind; at Christmas its version with sleigh bells
	if xmas:
		sfx.set_music(MissingSound.of("res://data/sfx/xmas_music.ogg"), -19.0)
	else:
		sfx.set_music(MissingSound.of("res://data/sfx/main_music.ogg"), -20.0)
	player = VRPlayer.new()
	add_child(player)
	player.setup(level.phys, sfx, fx, origin, camera, controllers, level.meshes)
	# (the SteamVR copy, in VR) the SteamVR logo above your name
	if steamvr and xr_on:
		player.set_steamvr_logo(true)
	player.spawn_point = level.spawn
	player.on_respawn = _on_player_respawn
	player.set_name_font(fonts["semibold"])
	player.badge_font = fonts["bold"]

	_place_mirror()

	var shared := level.meshes.duplicate()
	shared["vc_mat"] = Level.lambert(Color.WHITE, true)
	shared["star_mat"] = Level.unshaded(Color("#ffe066"))
	shared["font_semibold"] = fonts["semibold"]
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.84, 0.84)
	shared["shadow_mesh"] = pm
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.55))
	g.set_color(1, Color(0, 0, 0, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = gt
	sm.render_priority = 1
	shared["shadow_mat"] = sm
	for i in range(Bot.PROFILES.size()):
		var b := Bot.new()
		level.add_child(b)
		b.setup(Bot.PROFILES[i], level.phys, level.nav, sfx, fx, shared, level)
		b.place_at(level.nav.random_good())
		bots.append(b)
		if xmas:
			b.wear_christmas(level.meshes["hatonly_santa" if i % 2 == 0 else "hatonly_candycane"], level.meshes["mouth"])
		# name tags face your eyes as usual; mirrors get their own copy that
		# faces out of the glass, so names read the right way round in there
		b.tag_label.layers = Mirror.EYES_ONLY
		var ml: Label3D = b.tag_label.duplicate()
		ml.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		ml.double_sided = true
		ml.top_level = true
		ml.layers = Mirror.BODY_LAYER
		b.add_child(ml)
		mirror_tags.append([ml, b])
		await _so_far(0.68 + 0.02 * i)

	await get_tree().process_frame
	game = Game.new()
	add_child(game)
	game.setup(player, bots, level.nav, level, sfx, fx)
	crowd = Crowd.new()
	level.add_child(crowd)
	ui = GameUI.new()
	add_child(ui)
	ui.setup(level.data, game, player, sfx, fonts)
	level.nav.block_colliders(level.phys, ui.console_cols)
	await _so_far(0.83)
	wardrobe = Wardrobe.new()
	add_child(wardrobe)
	wardrobe.setup(player, sfx, ui, fonts, save_profile, level)
	await _so_far(0.85)
	wardrobe.on_exit = _on_room_exit
	wardrobe.on_shop_save = save_shop
	wardrobe.on_tos_agreed = _tos_agreed
	wardrobe.xmas = xmas
	game.on_shrooms = _on_shrooms
	ui.on_wardrobe = _open_wardrobe
	glowshrooms = Glowshrooms.new()
	add_child(glowshrooms)
	glowshrooms.setup(player, level.nav, sfx, fx, level.phys, level.meshes)
	mining = Mining.new()
	add_child(mining)
	mining.setup(player, level.phys, sfx, fx, level)
	ropes = Ropes.new()
	level.add_child(ropes)
	ropes.setup(player, level.phys, sfx)
	await _so_far(0.86)
	hollow = Hollow.new()
	add_child(hollow)
	hollow.setup(self)
	# getting too close to the black fuzz starts the Hollow One's ending
	mining.crash_fn = hollow.begin
	# the Modmenu (X): only for those allowed in the vents (the mod build has
	# its own ModeratorMenu for everyone instead)
	modmenu = ModMenu.new()
	add_child(modmenu)
	if OS.has_feature("mod") or "--mod" in args:
		modmenu.setup(player, level.phys, sfx, ui, fonts)
	else:
		modmenu.setup(player, level.phys, sfx, ui, fonts, self)
	# owners only: X + A opens the Ingame console on the left hand, A + Y the
	# Budget menu (same spot: opening one closes the other)
	var mono: Font = load("res://data/fonts/FreeMonoBold.ttf")
	console = InGameConsole.new()
	add_child(console)
	console.setup(player, sfx, ui, fonts, mono)
	budget = BudgetMenu.new()
	add_child(budget)
	budget.setup(player, sfx, ui, fonts, mono)
	# Y + B: the Testing menu (every animation and effect, spawned with the trigger)
	testing = TestingMenu.new()
	add_child(testing)
	testing.setup(self)
	console.others = [budget, testing, modmenu]
	budget.others = [console, testing, modmenu]
	testing.others = [console, budget, modmenu]
	modmenu.others = [console, budget, testing]
	if nonsaver:
		# the hidden ADVANCED MODS menu (a tap of Y)
		advmenu = HiddenMenu.new()
		add_child(advmenu)
		advmenu.setup(self)
		advmenu.others = [console, budget, testing, modmenu]
		for o in [console, budget, testing, modmenu]:
			o.others.append(advmenu)
	_make_blink()
	net = Net.new()
	add_child(net)
	net.setup(self)
	await _so_far(0.88)
	_make_board()
	_place_rules()
	await _so_far(0.89)
	# rounds, bots and the shared world online
	netgame = NetGame.new()
	netgame.setup(self)
	crowd.setup(self)
	net.netgame = netgame
	roles.setup(self)
	# the owner menus: the owner, and roles allowed the test menus (not while
	# the Developer menu's PLATFORMS has X or A held as a platform)
	for menu in [console, budget, testing]:
		menu.allowed = func() -> bool: return roles.can_test() and (devmenu == null or not devmenu.face_busy())
	rolegiver = RoleGiver.new()
	add_child(rolegiver)
	rolegiver.setup(self)
	flat_giver = FlatRoleGiver.new()
	add_child(flat_giver)
	flat_giver.setup(self, rolegiver)
	voice = VoiceChat.new()
	add_child(voice)
	voice.setup(self)
	notalone = NotAlone.new()
	add_child(notalone)
	notalone.setup(self)
	vents = Vents.new()
	add_child(vents)
	vents.setup(self)
	gifts = Gifts.new()
	add_child(gifts)
	gifts.setup(self)
	test_place = TestPlace.new()
	add_child(test_place)
	test_place.setup(self)
	chatbot = ChatBot.new()
	add_child(chatbot)
	chatbot.setup(self)
	shroomcraft = ShroomCraft.new()
	add_child(shroomcraft)
	shroomcraft.setup(self)
	# (one menu on your left hand at a time: ShroomCraft's inventory too)
	for o in [console, budget, testing, modmenu, advmenu]:
		if o != null:
			o.others.append(shroomcraft.build)
	await online.wait(Services.LIMIT)
	if online.take():
		identity.setup(OS.has_feature("web"), idkey)
	load_profile()
	og_stand = OGStand.new()
	add_child(og_stand)
	og_stand.setup(self)
	tv_games = TVGames.new()
	add_child(tv_games)
	tv_games.setup(self)
	playfab.setup(self)
	tutorial = Tutorial.new()
	add_child(tutorial)
	tutorial.setup(self)
	await _so_far(0.91)
	mine_island = MineIsland.new()
	add_child(mine_island)
	mine_island.setup(self)
	await _so_far(0.94)
	horror = Horror.new()
	add_child(horror)
	horror.setup(self)
	# (the mine's ground gets its look while the loading screen is still up)
	while mine_island.terrain.busy():
		mine_island.terrain.pump(30000)
		if start_title:
			start_title.goal = minf(0.98, start_title.goal + 0.004)
		await get_tree().process_frame
	death_dream = DeathDream.new()
	add_child(death_dream)
	death_dream.setup(self)
	glowshrooms.special_trip = death_dream.maybe_start
	under_construction = UnderConstruction.new()
	add_child(under_construction)
	under_construction.setup(self)
	update_log = UpdateLog.new()
	add_child(update_log)
	update_log.setup()
	update_lock = UpdateLock.new()
	update_lock.name = "UpdateLock"
	add_child(update_lock)
	update_lock.setup(self)
	services = Services.new()
	add_child(services)
	services.setup(self)
	fatal = FatalScreen.new()
	add_child(fatal)
	fatal.setup(self)
	announcement = Announcement.new()
	add_child(announcement)
	announcement.setup(self)
	pclogin = PcLogin.new()
	add_child(pclogin)
	pclogin.setup(self)
	settings = Settings.new()
	add_child(settings)
	settings.setup(self)
	# (test renders) the sun's shadows on, or the textures off
	for a in args:
		if a.begins_with("--bright="):
			settings.set_brightness(int(a.substr(9)), false)
		if a.begins_with("--sunk="):
			level.shadow_sun_k = float(a.substr(7))
	if "--shadows" in args:
		level.set_shadows(true)
	if "--no-textures" in args:
		level.set_textures(false)
	if "--realistic" in args:
		level.set_realistic(true)
	if steamvr:
		real_gate = load("res://scripts/real/real_gate.gd").new()
		real_gate.name = "RealGate"
		add_child(real_gate)
		real_gate.setup(self)
	var only_hear := false # (tests: just its sound, with nothing drawn)
	for a in args:
		only_hear = only_hear or a.begins_with("--hear=")
	if steamvr and "--real" in args and RenderingServer.get_rendering_device() == null and not only_hear:
		# (this computer can't run the stronger engine at all: back to normal)
		profile.set_value("steamvr", "real", 0)
		profile.save(profile_path)
		real_failed = true
	elif steamvr and "--real" in args:
		real = load("res://scripts/real/real_world.gd").new()
		real.name = "RealWorld"
		add_child(real)
		real.setup(self)
		await real.build()
		real.show_real(true)
		await real.warm_up()
	# (test renders: tuning the realistic look) --rx=tonemap,exposure,glow,contrast,saturation
	for a in args:
		if a.begins_with("--rx=") and level.env:
			var v := a.substr(5).split(",")
			level.env.tonemap_mode = int(v[0])
			level.env.tonemap_exposure = float(v[1])
			level.env.glow_enabled = float(v[2]) > 0.0
			level.env.glow_intensity = float(v[2])
			level.env.adjustment_enabled = true
			level.env.adjustment_contrast = float(v[3])
			level.env.adjustment_saturation = float(v[4])
	if modmenu.full:
		devmenu = DevMenu.new()
		devmenu.name = "DevMenu"
		add_child(devmenu)
		devmenu.setup(self)
		level.before_wreck = devmenu.objects.reset_all
	server_board.playfab = playfab
	ui.playfab = playfab
	ui.xmas = xmas
	# the internet's time, for bans (they count down in real time)
	identity.fetch_time(self)
	_christmas_badge()
	print("Shroom Scramble started on %s" % [headset if headset != "" else (("a computer in SteamVR" if xr_on else "a computer") if pc else "the web")])
	print("Profile loaded: %d Shrooms, items owned: %d" % [player.shrooms, player.owned.size()])


## The NonSaver copy: it never signs in to PlayFab, but it keeps its own save
## (in its own file) like the normal game.
func nonsaver_start() -> void:
	nonsaver = true
	profile_path = "user://nonsaver_session.cfg"
	profile = ConfigFile.new()


## Name + color persist between launches.
func load_profile() -> void:
	has_saved_name = false
	if profile.load(profile_path) == OK:
		if profile.has_section_key("player", "name"):
			player.pname = str(profile.get_value("player", "name", "YOU"))
			has_saved_name = player.pname != ""
		_load_shop()
		player.set_color(int(profile.get_value("player", "color", 0)))
		if voice:
			voice.on = bool(profile.get_value("settings", "voice", true))
			voice.mic_on = bool(profile.get_value("settings", "mic", true))
	ui.labels_dirty = true
	ui.dirty = true


func _load_shop() -> void:
	player.shrooms = int(profile.get_value("shop", "shrooms", 0))
	player.owned = PackedStringArray(profile.get_value("shop", "owned", PackedStringArray()))
	player.badge = bool(profile.get_value("shop", "badge", false))
	player.badge_on = player.badge and bool(profile.get_value("shop", "badge_on", false))
	player.tag_progress = int(profile.get_value("shop", "tag_progress", 0))
	player.spore_progress = int(profile.get_value("shop", "spore_progress", 0))
	player.set_hat(str(profile.get_value("shop", "hat", "")))
	player.set_face_badge(str(profile.get_value("shop", "face_badge", "")))
	player.nametag_on = bool(profile.get_value("shop", "nametag_on", false))


## VOICE on the SERVERS board: voice chat on or off, and (V2.5) your
## microphone (both saved).
func set_voice(v: bool, mic := true) -> void:
	voice.on = v
	voice.mic_on = mic
	profile.set_value("settings", "voice", v)
	profile.set_value("settings", "mic", mic)
	profile.save(profile_path)
	if not v:
		ui.toast("Voice chat OFF", Color("#cbb8f0"))
	elif not mic:
		ui.toast("Mic OFF: you hear everyone, nobody hears you", Color("#ffd43b"))
	else:
		ui.toast("Voice chat ON", Color("#7bed9f"))


## Pressing VOICE: VOICE ON -> MIC OFF -> VOICE OFF -> VOICE ON.
func cycle_voice() -> void:
	if voice.on and voice.mic_on:
		set_voice(true, false)
	elif voice.on:
		set_voice(false, true)
	else:
		set_voice(true, true)


## Shrooms, hats and the badge (kept apart from the name, so earning Shrooms
## never marks the name as chosen)
func save_shop() -> void:
	if net:
		net.profile_changed()
	profile.set_value("shop", "shrooms", player.shrooms)
	# (build 100: what the owner's test openings gave isn't kept)
	var tests: Dictionary = gifts.tried if gifts else {}
	profile.set_value("shop", "owned", PackedStringArray(Array(player.owned).filter(func(q: String) -> bool: return not tests.has(q))))
	if not tests.has(player.hat):
		profile.set_value("shop", "hat", player.hat)
	profile.set_value("shop", "badge", player.badge)
	profile.set_value("shop", "badge_on", player.badge_on)
	profile.set_value("shop", "face_badge", player.face_badge)
	profile.set_value("shop", "tag_progress", player.tag_progress)
	profile.set_value("shop", "spore_progress", player.spore_progress)
	profile.set_value("shop", "nametag_on", player.nametag_on)
	profile.save(profile_path)
	ui.dirty = true
	if roles and roles.loaded:
		roles.refresh()
		player.set_tags(roles.role_name(), roles.role_color(), identity.id)


## A reward from a round: add it, save it, and pop it up once the round's own
## news has had its moment.
func _on_shrooms(n: int, why: String) -> void:
	if n > 0:
		player.shrooms += n
		var text := "+%d %s · %s" % [n, "Candy Canes" if xmas else "Shrooms", why]
		get_tree().create_timer(1.4).timeout.connect(func() -> void: ui.toast(text, Color("#ffd43b"), true))
	save_shop()


## Playing during the Christmas season gets you the "Played in christmas
## update" badge, for keeps.
func _christmas_badge() -> void:
	if not xmas or player.owned.has("xmas_badge"):
		return
	player.owned.append("xmas_badge")
	save_shop()
	if xr_on:
		get_tree().create_timer(5.0).timeout.connect(func() -> void:
			ui.toast("You got the Played in christmas update badge!", Color("#ff6b6b"), true, 3.5))


func save_profile() -> void:
	profile.set_value("player", "name", player.pname)
	profile.set_value("player", "color", player.color_idx)
	profile.save(profile_path)
	has_saved_name = true
	if net:
		net.profile_changed()
	ui.labels_dirty = true
	ui.dirty = true


func _open_wardrobe() -> void:
	if not wardrobe.active:
		wardrobe.enter(false)


## The Terms of Service haven't been agreed to yet (or they changed since).
func tos_needed() -> bool:
	return int(profile.get_value("roles", "tos", 0)) < Wardrobe.TOS_VERSION


func _tos_agreed() -> void:
	profile.set_value("roles", "tos", Wardrobe.TOS_VERSION)
	profile.save(profile_path)
	print("Agreed to the Terms of Service")


## The first things at launch: the rules (once), then the tutorial (once);
## an old save without a name and the tutorial done: the name screen.
## (P2) The rules and the tutorial wait for the FATAL_ERR_SCREEN and for OK on
## the announcement.
func _may_begin() -> bool:
	return under_construction.allows_play() and not fatal.inside and not announcement.open and not announcement.waiting() \
		and not pclogin.open and not pclogin.waiting()


## (P2) Out of the FATAL_ERR_SCREEN: like at a normal start.
func after_services() -> void:
	pending_first_room = not has_saved_name or tos_needed() or tutorial_needed()


## (P2) Your save came back after the game had already started (TRY AGAIN on
## the FATAL_ERR_SCREEN): it's read again.
func reload_save() -> void:
	identity.setup(OS.has_feature("web"))
	ui.my_id = ""
	profile = ConfigFile.new()
	load_profile()
	settings.from_save()


func _first_room() -> void:
	if tos_needed():
		wardrobe.enter(false, true)
	elif tutorial_needed():
		tutorial.start()
	elif not has_saved_name:
		wardrobe.enter(true)


## (V2.0.1: a tutorial finished before the lessons came counts as not done,
## so everyone sees it once more; named players start at CONTINUE / SKIP)
func tutorial_needed() -> bool:
	return not bool(profile.get_value("tutorial", "done", false)) \
		or int(profile.get_value("tutorial", "version", 1)) < Tutorial.VERSION


func _on_room_exit(first: bool) -> void:
	if tutorial.active:
		# (the tutorial's WARDROBE: its button turns into START)
		tutorial.wardrobe_closed()
		return
	if tutorial_needed() and shot_path == "":
		# after the rules: the tutorial
		tutorial.start()
		return
	if first:
		get_tree().create_timer(1.2).timeout.connect(_name_reminder)


func _name_reminder() -> void:
	ui.toast("You can always change your name by pressing WARDROBE", Color("#7bdff2"), true, 4.5)


func _on_player_respawn() -> void:
	# during a round the void knocks you out; otherwise you just pop back in
	if not game.on_fell(player):
		ui.toast("Whoops! Back to the mushroom house", Color("#7bdff2"))


## (the SteamVR copy) SteamVR's own VR runtime file (steamxr_win64.json):
## where SteamVR says it is, or Steam's usual folder ("" if not found).
## (--steamvr-json= for testing on other computers.)
func steamvr_runtime_json() -> String:
	var tries := []
	for a in args:
		if a.begins_with("--steamvr-json="):
			tries.append(a.substr(15))
	if tries.is_empty() and OS.get_name() == "Windows":
		var la := OS.get_environment("LOCALAPPDATA")
		if la != "":
			var f := FileAccess.open(la.path_join("openvr").path_join("openvrpaths.vrpath"), FileAccess.READ)
			if f:
				var j = JSON.parse_string(f.get_as_text())
				if typeof(j) == TYPE_DICTIONARY and typeof(j.get("runtime")) == TYPE_ARRAY:
					for r in j["runtime"]:
						tries.append(str(r).path_join("steamxr_win64.json"))
		for pf in [OS.get_environment("ProgramFiles(x86)"), OS.get_environment("ProgramFiles")]:
			if pf != "":
				tries.append(str(pf).path_join("Steam").path_join("steamapps").path_join("common").path_join("SteamVR").path_join("steamxr_win64.json"))
	for t in tries:
		if FileAccess.file_exists(t):
			return t
	return ""


## (the SteamVR copy) Opens the game again with SteamVR's runtime for VR
## (only once: --xr-retry), and this one closes. False if it can't.
func _steamvr_retry() -> bool:
	if "--xr-retry" in args:
		return false
	var json := steamvr_runtime_json()
	if json == "" or OS.get_environment("XR_RUNTIME_JSON") == json:
		return false
	OS.set_environment("XR_RUNTIME_JSON", json)
	var again := PackedStringArray(["--", "--xr-retry"])
	if "--real" in args:
		# (REAL SCRAMBLE's engine stays)
		again = PackedStringArray(["--rendering-method", "forward_plus", "--", "--xr-retry"])
	again.append_array(args)
	var pid := OS.create_process(OS.get_executable_path(), again)
	if pid <= 0:
		return false
	print("VR didn't start: opening again with SteamVR's runtime (%s)" % json)
	get_tree().quit()
	return true


## (the SteamVR copy) Why VR didn't start: this computer's VR runtime, and
## the last things OpenXR said (from the game's log).
func vr_why() -> String:
	var lines := []
	if OS.get_name() == "Windows":
		var out := []
		var rt := "none set"
		if OS.execute("reg", ["query", "HKLM\\SOFTWARE\\Khronos\\OpenXR\\1", "/v", "ActiveRuntime"], out) == 0 and not out.is_empty():
			var t := str(out[0]).to_lower()
			rt = "SteamVR" if t.contains("steamxr") else ("Meta Quest Link" if t.contains("oculus") else ("Virtual Desktop" if t.contains("virtualdesktop") \
				else ("Windows Mixed Reality" if t.contains("mixedreality") else str(out[0]).strip_edges().get_file())))
		lines.append("This PC's VR runtime: " + rt)
	var env_rt := OS.get_environment("XR_RUNTIME_JSON")
	if env_rt != "":
		lines.append("Tried: " + env_rt.get_file())
	var f := FileAccess.open("user://logs/godot.log", FileAccess.READ)
	if f:
		var said := []
		for l in f.get_as_text().split("\n"):
			if l.contains("OpenXR") or l.contains("XR_ERROR"):
				said.append(l.strip_edges().substr(0, 110))
		lines.append_array(said.slice(-3))
	return "\n".join(lines)


## (the SteamVR copy, tested on a computer with a pretend headset) How VR is
## going: the session, the head, the hands and their controllers, the frames.
func _vr_probe() -> void:
	var hands := []
	for h in player.hands:
		var tr := XRServer.get_tracker(VRPlayer.TRACKERS[h.side]) as XRPositionalTracker
		hands.append({"tracked": h.tracked, "pose": str(h.pose_name), "profile": tr.profile if tr else "",
			"at": [snappedf(h.local.x, 0.01), snappedf(h.local.y, 0.01), snappedf(h.local.z, 0.01)]})
	print("VRPROBE ", JSON.stringify({"xr_on": xr_on, "mode": mode, "steamvr": steamvr, "states": xr_states,
		"head_y": snappedf(player.head_local.y, 0.01), "spawned": not player.needs_spawn, "in_world": player.rig_pos.y > -50.0,
		"room_mode": player.room_mode, "hands": hands, "frames": Engine.get_frames_drawn(), "fps": Engine.get_frames_per_second(),
		"refresh": xr_interface.get("display_refresh_rate") if xr_interface else 0.0, "use_xr": get_viewport().use_xr,
		"textured": level.textured and level.textures_on, "logo": player.svr_logo != null and player.svr_logo.visible,
		"tabs": settings.tabs()}))
	get_tree().quit()


func _on_recentered() -> void:
	if not loaded:
		# (still loading: there's no player yet)
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
		return
	# keep the player's head where it was in the world after a recenter
	last_head = player.head
	keep_head = true
	XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)


func _attract(now: float) -> void:
	origin.transform = Transform3D.IDENTITY
	var a := now * 0.045 + 0.6
	var p := Vector3(sin(a) * 31.0, 10.5 + sin(now * 0.13) * 2.5, cos(a) * 31.0)
	camera.transform = Transform3D(Basis.looking_at(Vector3(0, 3.5, -1) - p, Vector3.UP), p)


## The menus on X, A, Y and B. (Build 84: not while you're playing on the
## vents' TV: the buttons are the game's then.)
func _menus_step(dt: float, now: float) -> void:
	if tv_games != null and tv_games.blocks():
		return
	for m in [modmenu, advmenu, devmenu, console, budget, testing]:
		if m != null:
			m.update(dt, now)


## (build 93) Everyone near the pool, for its splashes and rings: your hands and
## you, the bots, the players in your room.
func _swimmers(at: Vector3) -> Dictionary:
	var who := {}
	if not Pool.on or Vector2(at.x, at.z).distance_to(Pool.mid) > 45.0 or level.bare:
		return who
	if (mode == "vr" or mode == "vrsim" or mode == "desktop") and not player.room_mode and player.phys_only.is_empty():
		who["me"] = [player.head - Vector3(0, 0.25, 0), 1.3]
		if mode != "desktop":
			who["h0"] = player.hands[0].pos
			who["h1"] = player.hands[1].pos
	for b in bots:
		# (build 116: GPU bots stay out of the water, and so do all after the
		# first 50 added ones)
		if b is CrowdBot and (b.gpu or b.slot >= Crowd.THINKERS):
			break
		if b.active and b.alive and b.visible:
			who[b] = [b.pos, 1.0]
	for s in net.avatars:
		var a: RemoteAvatar = net.avatars[s]
		if a.visible:
			who[a] = [a.body_pos, 1.2]
	return who


func step(dt: float, now: float) -> void:
	level.pool.give_back()
	var view_pos: Vector3
	var view_basis: Basis
	if ui.my_id == "":
		identity.poll()
		if identity.ready:
			ui.my_id = identity.id
			wardrobe.set_player_id(identity.id)
			ui.dirty = true
			roles.load_saved()
			print("You are " + Net.who(player.pname, player.color_idx, identity.id, roles.is_owner))
	roles.poll()
	if mode == "vr":
		player.read_xr()
		if pending_first_room and (player.head_local.y > 0.3 or clock > 2.5) and _may_begin() \
				and not (update_lock and update_lock.inside):
			pending_first_room = false
			_first_room()
		if keep_head and not player.needs_spawn and not player.room_mode:
			keep_head = false
			player.rig_pos = last_head - player.rig_basis * player.head_local
			player.reset_hands()
		_menus_step(dt, now)
		ropes.update(dt, now)
		if player.room_mode:
			player.update_room(dt, now)
		else:
			player.handle_input(dt)
			player.update_vr(dt, now)
		if not hollow.active:
			glowshrooms.update(dt, now)
			mining.update(dt, now)
		hollow.update(dt, now)
		view_pos = player.head
		view_basis = player.head_basis
	elif mode == "vrsim":
		if sim_step.is_valid():
			sim_step.call(now, dt)
		_menus_step(dt, now)
		ropes.update(dt, now)
		if player.room_mode:
			player.update_room(dt, now)
		else:
			player.update_vr(dt, now)
		if not hollow.active:
			glowshrooms.update(dt, now)
			mining.update(dt, now)
		hollow.update(dt, now)
		camera.transform = Transform3D(player.head_basis_local, player.head_local)
		view_pos = player.head
		view_basis = player.head_basis
	elif mode == "desktop":
		_desk_input()
		_menus_step(dt, now)
		player.desk_panel = console.open or budget.open or testing.open or modmenu.open or (advmenu != null and advmenu.open) or shroomcraft.build.open
		var wview: String = wardrobe.view if player.room_mode and wardrobe.active else ""
		if player.room_mode and wardrobe.active and (not desk_room_was or (desk_view_was == "tos") != (wview == "tos")):
			# the dark room's keys are straight ahead (look a bit lower at the rules)
			desk["yaw"] = 0.0
			desk["pitch"] = -0.17 if wview == "tos" else -0.05
		desk_room_was = player.room_mode
		if wview != desk_view_was:
			desk_view_was = wview
			_desk_hint(wview)
		var pressed_now := ui.presses + wardrobe.presses + testing.presses + server_board.presses + shroomcraft.build.presses
		if not bool(desk["reach"]):
			desk_press_mark = pressed_now
			player.desk_freeze = false
		elif pressed_now != desk_press_mark:
			player.desk_freeze = true
		player.update_desktop(dt, now, desk)
		if not hollow.active:
			glowshrooms.update(dt, now)
			mining.update(dt, now)
		hollow.update(dt, now)
		view_pos = player.head
		view_basis = player.head_basis
	elif mode == "freecam":
		view_pos = camera.global_position
		view_basis = camera.global_transform.basis
	else:
		_attract(now)
		view_pos = camera.global_position
		view_basis = camera.global_transform.basis
	net.update(dt, now)
	playfab.update(now)
	online.update(now)
	if mode == "vr" or mode == "vrsim" or mode == "desktop":
		# (V2.8.1) your hands show over the menus they're at
		player.menus = open_menus()
		player.hands_over_menus()
		server_board.update(dt, now)
		rolegiver.update(dt, now)
		voice.update(dt, now)
		player.talk = voice.talk_open()
		# MUTE (and BAN, for those who can) on other players' scoreboard rows
		ui.set_row_buttons(net.in_room() and (voice.on or roles.can("ban")))
		ui.set_row_icons(net.in_room() and voice.on)
		notalone.update(dt, now)
		vents.update(dt, now)
		gifts.update(dt, now)
		tv_games.update(dt, now)
		test_place.update(dt, now)
		chatbot.update(dt, now)
		shroomcraft.update(dt, now)
		og_stand.update(dt, now)
		if discord_button:
			discord_button.update(dt, now)
		death_dream.update(dt, now)
		under_construction.update(dt, now)
		if update_lock:
			update_lock.update(dt, now)
		fatal.update(dt, now)
		announcement.update(dt, now)
		pclogin.update(dt, now)
		settings.update(dt, now)
		if real_gate:
			real_gate.update(dt, now)
		if not hollow.active:
			mine_island.update(dt, now)
		if pending_first_room and mode == "desktop" and _may_begin():
			pending_first_room = false
			_first_room()
		tutorial.update(dt, now)
	_blink_step(dt)
	Bot.replans_left = 2
	for b in bots:
		if b is CrowdBot:
			break # (the crowd runs those)
		b.update(dt, now)
	Bot.separate(bots)
	crowd.update(dt, now)
	game.update(dt, now)
	if horror:
		horror.update(dt, now)
	ui.update(dt, now, mode == "vr" or mode == "vrsim" or mode == "desktop", view_pos, view_basis)
	wardrobe.update(dt, now)
	level.follow_camera(view_pos)
	shroomcraft.follow(view_pos)
	if real:
		real.update(dt, view_pos)
	day_clock += dt
	var n := night_lock if night_lock >= 0.0 else night_amount(day_clock)
	if not hollow.active and not death_dream.owns_sky() and not (horror and horror.owns_sky()) and not shroomcraft.inside and not wardrobe.own_light() and (absf(n - level.night) > 0.004 or (n != level.night and (n == 0.0 or n == 1.0))):
		level.set_night(n)
	_update_mirrors()
	sfx.update(dt, player.speed() if (mode == "vr" or mode == "desktop") else 0.0, view_pos)
	# (build 93) the water: splashes, and how it looks and sounds from in it
	if not (real and real.shown):
		level.pool.step(dt, _swimmers(view_pos), sfx, fx)
		level.pool.lend(view_pos)
	else:
		level.pool.under = false
	sfx.under_water(level.pool.under)


## How dark it is at a point in the day/night cycle (0 day, 1 night).
static func night_amount(t: float) -> float:
	var total := 0.0
	for p in DAY_CYCLE:
		total += p
	var c := fmod(t, total)
	if c < DAY_CYCLE[0]:
		return 0.0
	c -= DAY_CYCLE[0]
	if c < DAY_CYCLE[1]:
		return smoothstep(0.0, 1.0, c / DAY_CYCLE[1])
	c -= DAY_CYCLE[1]
	if c < DAY_CYCLE[2]:
		return 1.0
	c -= DAY_CYCLE[2]
	return 1.0 - smoothstep(0.0, 1.0, c / DAY_CYCLE[3])


## Online (in a room) or back to playing alone. In a room the host's headset
## runs the rounds and its bots; everyone else's game mirrors them.
func set_online(on: bool) -> void:
	game.online = on
	netgame.set_online(on)
	if devmenu:
		devmenu.objects.set_online(on, net.mode == Net.HOSTING)
	ui.labels_dirty = true
	ui.dirty = true


## The mirror by the spawn: a big arch on the house's wall.
const NEW_MIRROR := Vector2(1.7, 2.3)


func _place_mirror() -> void:
	spawn_mirror = Mirror.new()
	level.add_child(spawn_mirror)
	spawn_mirror.new_look = true
	var low := 0.22
	spawn_mirror.transform = level.place("mirror") * Transform3D(Basis.IDENTITY, Vector3(0, low + NEW_MIRROR.y * 0.5, 0.1))
	spawn_mirror.setup(NEW_MIRROR, WOOD, true)
	var cols := NewBoards.mirror_solid(level.phys, spawn_mirror.global_transform, NEW_MIRROR * 0.5, low)
	spawn_mirror.collider = cols[0]
	level.phys.settle(cols)
	level.nav.block_colliders(level.phys, cols)


## (build 91) The RULES board, in the mushroom house, between the scoreboard
## and the door.
var rules_board: Node3D
## (build 113) ...and at its bottom, the way to the game's Discord server
var discord_button: DiscordButton


func _place_rules() -> void:
	rules_board = Node3D.new()
	rules_board.name = "RulesBoard"
	level.add_child(rules_board)
	# (in front of the wooden rail along the wall)
	rules_board.transform = level.place("rules") * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.17))
	NewBoards.rules(rules_board, fonts)
	discord_button = DiscordButton.new()
	discord_button.position = NewBoards.RULES_BUTTON
	rules_board.add_child(discord_button)
	discord_button.setup(self)
	var cols := NewBoards.rules_solid(level.phys, rules_board.global_transform)
	level.phys.settle(cols)
	level.nav.block_colliders(level.phys, cols)


## How high the ground is there.
func ground_y(x: float, z: float) -> float:
	var lst := level.phys.gather(x, 1.0, z, 4.0)
	var y := 3.0
	while y > -3.0 and level.phys.sdf(x, y, z, lst) > 0.02:
		y -= 0.02
	return y


## The SERVERS board. It's solid: you can't walk or reach through it (and the
## bots path around it). The buttons stick out in front, so pokes still land.
func _make_board() -> void:
	server_board = ServerBoard.new()
	level.add_child(server_board)
	server_board.transform = level.place("servers") * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.12))
	server_board.setup(net, player, sfx, fonts)
	server_board.playfab = playfab
	var bt := server_board.global_transform
	var cols := NewBoards.servers_solid(level.phys, Transform3D(bt.basis.orthonormalized(), bt.origin))
	level.phys.settle(cols)
	level.nav.block_colliders(level.phys, cols)


func _make_blink() -> void:
	blink_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	blink_mesh.mesh = sm
	blink_mat = Level.unshaded(Color(0, 0, 0, 0))
	blink_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blink_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	blink_mat.no_depth_test = true
	blink_mat.render_priority = 118
	blink_mesh.material_override = blink_mat
	blink_mesh.visible = false
	camera.add_child(blink_mesh)


## A split second of black, fading out and back in (easy on the eyes).
func blink() -> void:
	blink_t = 0.0


## Everything goes black for this long, then fades back (the scare).
func dark(seconds: float) -> void:
	dark_t = 0.0
	dark_len = seconds


func _blink_step(dt: float) -> void:
	if blink_t < 0.0 and dark_t < 0.0:
		return
	var a := 0.0
	if blink_t >= 0.0:
		blink_t += dt
		if blink_t < 0.08:
			a = blink_t / 0.08
		elif blink_t < 0.14:
			a = 1.0
		elif blink_t < 0.32:
			a = 1.0 - (blink_t - 0.14) / 0.18
		else:
			blink_t = -1.0
	if dark_t >= 0.0:
		dark_t += dt
		if dark_t < dark_len:
			a = 1.0
		elif dark_t < dark_len + 0.4:
			a = maxf(a, 1.0 - (dark_t - dark_len) / 0.4)
		else:
			dark_t = -1.0
	blink_mat.albedo_color.a = a
	blink_mesh.visible = a > 0.0


## Eye positions for the mirror cameras: both eyes in VR, the camera otherwise.
func _eye_positions() -> Array:
	var ct := camera.global_transform
	if mode != "vr":
		return [ct.origin]
	if clock > ipd_check and xr_interface:
		ipd_check = clock + 2.0
		if xr_interface.get_view_count() == 2:
			var a := xr_interface.get_transform_for_view(0, Transform3D.IDENTITY).origin
			var b := xr_interface.get_transform_for_view(1, Transform3D.IDENTITY).origin
			var d := a.distance_to(b)
			if d > 0.045 and d < 0.085:
				ipd = d
	var off := ct.basis.x.normalized() * (ipd * 0.5)
	return [ct.origin - off, ct.origin + off]


func _update_mirrors() -> void:
	var eyes := _eye_positions()
	var fwd := -camera.global_transform.basis.z.normalized()
	var mirrors := [spawn_mirror, wardrobe.mirror]
	if test_place and test_place.mirror and is_instance_valid(test_place.mirror):
		mirrors.append(test_place.mirror)
	for m in mirrors:
		if m.update(eyes, fwd):
			player.tag_basis = m.global_transform.basis.orthonormalized()
	if spawn_mirror.live:
		var mb := spawn_mirror.global_transform.basis.orthonormalized()
		for pair in mirror_tags:
			var b: Bot = pair[1]
			pair[0].global_transform = Transform3D(mb, b.global_position + Vector3(0, 0.82, 0))


func _process(delta: float) -> void:
	if "--selftest" in args:
		return
	var dt := clampf(delta, 1.0 / 240.0, 1.0 / 20.0)
	if loading:
		_loading_tick(dt)
	if start_title:
		if is_instance_valid(start_title) and not start_title.is_queued_for_deletion():
			start_title.start_step(dt)
		else:
			start_title = null
	if not loaded:
		return
	clock += dt
	step(dt, clock)
	_keep_look(clock)
	if shot_path != "":
		_shot_tick()


# ------------------------------------------------------- screenshot hooks
func _fast_forward(seconds: float) -> void:
	var dt := 1.0 / 60.0
	for i in range(int(seconds * 60.0)):
		clock += dt
		Bot.replans_left = 2
		for b in bots:
			b.update(dt, clock)
		Bot.separate(bots)
		crowd.update(dt, clock)
		game.update(dt, clock)


## (pictures) A little house of blocks, its door toward you.
func _shot_house(at: Vector3i) -> void:
	var w := shroomcraft.world
	var y0 := w.top_at(at.x, at.z) + 1
	for x in range(-3, 4):
		for z in range(-6, 0):
			for y in range(0, 7):
				var c := Vector3i(at.x + x, y0 + y, at.z + z)
				var edge := absi(x) == 3 or z == -6 or z == -1
				var id := BlockWorld.AIR
				if y < 4 and edge:
					id = BlockWorld.STONE
					if (x == 0 and z == -1 and y < 3) or (y in [1, 2] and ((absi(x) == 3 and z in [-3, -4]) or (absi(x) == 2 and z == -1 and y == 2))):
						id = BlockWorld.AIR
				elif y >= 4 and y - 4 <= 3 - absi(x):
					id = BlockWorld.DIRT if y - 4 == 3 - absi(x) or z == -6 or z == -1 else BlockWorld.AIR
				shroomcraft.change(c, id)
	for i in range(200):
		shroomcraft._grow(4)
		OS.delay_msec(2)
		if shroomcraft.jobs.is_empty():
			break


func _look(from: Vector3, at: Vector3) -> void:
	origin.transform = Transform3D.IDENTITY
	camera.transform = Transform3D(Basis.looking_at(at - from, Vector3.UP), from)


## For screenshots: a room with two other players (one a MODERATOR wearing
## the nametag), standing in front of the spawn.
func _fake_room() -> void:
	net.mode = Net.HOSTING
	net.my_slot = 0
	net.players = {0: net._me_entry()}
	var t := 100.0
	var specs := [[1, "PIP", 3, "cap", Vector3(-0.6, 0.0, 12.6), "K7M2X9QP4RT8ZB3WN6HD", "MODERATOR", true],
		[2, "MOSS", 2, "leaf", Vector3(1.2, 0.0, 12.4), "Q5HW2N8YD3RJ6KP4TZ9C", "", false]]
	for sp in specs:
		net.players[sp[0]] = {"name": sp[1], "color": sp[2], "hat": sp[3], "badge": "", "black": false, "last_rx": 1e9,
			"afk": false, "away": false, "wardrobe": false, "pose": {}, "pid": sp[5], "owner": false, "role": sp[6],
			"rc": Roles.ROLE_INFO["MODERATOR"]["color"].to_html(false) if sp[6] != "" else "ffffff", "tag": sp[7],
			"owned": ["cap", "horns", "xmas_badge"], "peer": 0}
		var av := RemoteAvatar.new()
		net.avatars_root.add_child(av)
		av.setup(level.meshes, fonts, level.phys, null)
		av.slot = sp[0]
		net.avatars[sp[0]] = av
		var p: Dictionary = net.players[sp[0]]
		av.set_role(sp[5], false, sp[6], Color(p["rc"]), sp[7])
		av.set_profile(sp[1], sp[2], sp[3], "", false)
		var base: Vector3 = sp[4]
		var head := Vector3(base.x, ground_y(base.x, base.z) + 0.85, base.z)
		var look := Quaternion(Vector3.UP, PI)
		for k in range(6):
			av.push_pose(t + k * 0.066, {"h": head, "hq": look, "l": head + Basis(look) * Vector3(-0.3, -0.45, -0.25), "lq": look,
				"r": head + Basis(look) * Vector3(0.32, -0.3, -0.3), "rq": look})
		av.update(0.016, t + 0.6)


## (P2; pictures) --typed=NAME on a keyboard, --looked=wait: ENTER pressed, it's
## being looked at; --looked=no: it was gibberish; --looked=rude: a bad word
## (only its sign, for a picture).
func _shot_typed(k) -> void:
	for a in args:
		if a.begins_with("--typed="):
			k.typed = a.substr(8)
	for a in args:
		if a.begins_with("--looked="):
			if k is Wardrobe:
				k._look_at_name(k.typed, 0.0)
			else:
				k.press("ENTER")
			k.looking = 1e12
			if a.ends_with("no") or a.ends_with("rude"):
				k.is_gibberish = true
				NameCheck.ready()
				k._looked()
				if a.ends_with("rude"):
					(k.no_label if k is Tutorial else k.no_plate.get_child(0)).text = NameCheck.RUDE_TEXT


## (build 82, shots) You're FIN: his ID (a stand-in: this game's own), his
## name and the OWNER badge, so an owner with the developer's things; his
## SHARK FIN, and a hat he can't wear (it stays off).
func _shot_fin() -> void:
	identity.finish()
	ui.my_id = identity.id
	Roles.test_fin_id = identity.id
	player.pname = "FIN"
	player.owned = PackedStringArray(["owner_badge", "horns"])
	roles.load_saved()
	roles.keep_fin_things()
	player.nametag_on = true
	# (no ID line: it's the stand-in's, not his)
	player.set_tags(roles.role_name(), roles.role_color(), "")


func _setup_shot() -> void:
	sfx.enabled = false
	profile_path = "user://shot_profile.cfg" # never touch the real profile from test renders
	match shot_view:
		"spawn":
			mode = "freecam"
			_look(Vector3(1.5, 2.2, 19.0), Vector3(-1.0, 3.0, 4.0))
		"cam":
			# from anywhere: --cam=x,y,z --at=x,y,z
			mode = "freecam"
			var cf := Vector3(0, 40, 40)
			var ca := Vector3.ZERO
			for a in args:
				var nums := (a.substr(a.find("=") + 1)).split(",")
				if nums.size() == 3 and (a.begins_with("--cam=") or a.begins_with("--at=")):
					var v := Vector3(float(nums[0]), float(nums[1]), float(nums[2]))
					if a.begins_with("--cam="):
						cf = v
					else:
						ca = v
			_look(cf, ca)
			if "--night" in args:
				night_lock = 1.0
				level.set_night(1.0)
		"dream":
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.from_euler(Vector3(-0.05, 0.5, 0))
			player.needs_spawn = false
			glowshrooms.tripping = true
			glowshrooms.red = 1.0
			glowshrooms.tint = 1.0
			glowshrooms.here = Glowshrooms.VOID if "--void" in args else 0
			glowshrooms._go_away(glowshrooms.here)
			glowshrooms._set_phase("stay", 999.0)
			var look5 := Basis.from_euler(Vector3(-0.05, 0.5, 0))
			sim_step = func(_t: float, _dt: float) -> void:
				player.head_basis_local = look5
				player.hands[0].local = Vector3(-0.25, 1.25, -0.4)
				player.hands[1].local = Vector3(0.25, 1.2, -0.45)
				player.hands[0].basis_local = look5
				player.hands[1].basis_local = look5
		"pick":
			mode = "freecam"
			_look(Vector3(1.7, 0.8, 16.5), Vector3(0.75, 0.0, 15.1))
		"hole", "cave":
			mode = "freecam"
			var ph := level.phys
			var c := Vector3(0.8, -3.6, 22.9) if "--side" in args else Vector3(0, -11.26, 18)
			var n := Vector3.UP
			for i in range(3):
				n = ph.normal_at(Mining.ISLAND_ROCK, c.x, c.y, c.z)
				c -= n * ph.sdf_one(Mining.ISLAND_ROCK, c.x, c.y, c.z)
			for i in range(3 if shot_view == "hole" else 5):
				mining.cool = 0.0
				mining._swing(c + n * 0.8, c - n * 0.8, 1.0 / 90.0)
			if shot_view == "hole":
				_look(mining.spot + n * 2.0 + Vector3(0.7, -0.3, 0.0), mining.spot)
			else:
				var rb := mining.room_basis
				var rc := mining.room_c
				mining.fuzz.global_position = rc + rb * Vector3(0.3, -Mining.ROOM_HALF.y + mining.fuzz_lift + 0.5, -1.2)
				_look(rc + rb * Vector3(0.5, -0.2, 1.8), rc + rb * Vector3(0.2, -0.9, -1.6))
		"sword":
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			game.mode_idx = Game.mode_index("sword")
			player.spawn_point = Vector3(2.0, 1.5, 9.0)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			game.start_countdown()
			game._begin_play(clock)
			var spots := [Vector3(0.9, 0.36, 6.7), Vector3(3.3, 0.36, 6.4), Vector3(2.1, 0.36, 5.2)]
			for i in range(3):
				bots[i].pos = spots[i]
			bots[1].health = 87.0
			game._show_hp(bots[1])
			var look6 := Basis.from_euler(Vector3(-0.28, 0.0, 0))
			sim_step = func(t: float, _dt: float) -> void:
				player.head_basis_local = look6
				player.hands[0].local = Vector3(-0.25, 0.95, -0.25)
				player.hands[1].local = Vector3(0.22, 1.2, -0.38)
				player.hands[1].basis_local = Basis.from_euler(Vector3(0.35, 0.25, 0.0))
				for i in range(3):
					bots[i].pos = spots[i]
		"error", "caught":
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = false
			hollow.crash_fn = func() -> void: pass
			hollow.begin()
			hollow._enter_error_world()
			hollow.switched = true
			hollow.phase = "chase"
			hollow.phase_t = 2.0
			if shot_view == "caught":
				hollow._caught()
			# look out over the broken meadow toward the ritual circle
			var to_it: Vector3 = hollow.fuzz_pos - level.spawn
			var look7 := Basis.from_euler(Vector3(-0.08, atan2(-to_it.x, -to_it.z) + 0.25, 0))
			sim_step = func(_t: float, _dt: float) -> void:
				player.head_basis_local = look7
				player.hands[0].local = Vector3(-0.25, 0.95, -0.25)
				player.hands[1].local = Vector3(0.25, 0.95, -0.25)
		"swim":
			# (build 93) in the pool: your eyes just over the water, or --under it,
			# your hands pulling, and a bot in there with you
			mode = "vrsim"
			player.visible = true
			player.needs_spawn = false
			var dive := "--under" in args
			var eye := Vector3(Pool.mid.x + 1.7, Pool.top + 0.16, Pool.mid.y + 1.0) if not dive else Vector3(Pool.mid.x + 1.9, -1.35, Pool.mid.y + 0.6)
			var there := Vector3(Pool.mid.x - 0.5, Pool.top - 0.02, Pool.mid.y - 0.6) if not dive else Vector3(Pool.mid.x - 0.3, -0.95, Pool.mid.y - 0.5)
			if "--river" in args and Pool.stream:
				# (build 94) in the stream, on the way to the bridge
				var r0 := Pool.line[6]
				var r1 := Pool.line[11]
				eye = Vector3(r0.x, eye.y if not dive else -0.42, r0.y)
				there = Vector3(r1.x, Pool.top - 0.02 if not dive else -0.40, r1.y)
			var look9 := Basis.looking_at((there + Vector3(0, 0.25 if not dive else 0.10, 0)) - eye, Vector3.UP)
			player.head_local = Vector3(0, 1.6, 0)
			bots[0].set_active(true)
			sim_step = func(t: float, _dt: float) -> void:
				player.rig_basis = Basis.IDENTITY
				player.rig_pos = eye - player.head_local
				player.vel = Vector3.ZERO
				player.head_basis_local = look9
				var k := 0.5 + 0.5 * sin(t * 3.0)
				for h in player.hands:
					var side := -1.0 if h.side == 0 else 1.0
					h.local = player.head_local + look9 * Vector3(side * lerpf(0.20, 0.34, k), -0.20, -0.56 + 0.05 * k)
					h.basis_local = look9 * Basis.from_euler(Vector3(-0.15, side * 0.25, 0))
				bots[0].puppet = true
				bots[0].net_snaps = [[t, there, atan2(eye.x - there.x, eye.z - there.z), Vector3.ZERO, 0]]
		"wreck":
			mode = "freecam"
			hollow.crash_fn = func() -> void: pass
			hollow.begin()
			hollow._enter_error_world()
			hollow.black.visible = false
			hollow.ambience.stop()
			level.env.fog_depth_end = 160.0
			level.env.ambient_light_energy = 1.2
			_look(Vector3(-2.0, 14.0, 24.0), Vector3(0.0, 0.0, -4.0))
		"loading":
			# keep the loading screen up (no fade) for the picture
			loading_fade = -1.0
			for a in args:
				if a.begins_with("--at=") and start_title:
					# (build 90: the new one, this far)
					start_title.goal = float(a.substr(5))
			mode = "freecam"
			_look(Vector3(0, 1.6, 30), Vector3(0, 1.6, 20))
			if loading_spin:
				loading_spin.rotation.z = 0.6
		"ropes":
			mode = "freecam"
			_look(Vector3(-4.5, 3.4, -4.0), Vector3(-10.0, 4.0, -9.4))
		"stairs":
			game.difficulty = Game.HARD
			level.set_hard(true)
			mode = "freecam"
			_look(Vector3(14.0, 21.0, 9.0), Vector3(35.5, 24.0, 31.5))
		"night":
			night_lock = 1.0
			level.set_night(1.0)
			mode = "freecam"
			_look(Vector3(1.5, 2.2, 19.0), Vector3(-1.0, 3.0, 4.0))
		"map":
			mode = "freecam"
			_look(Vector3(-20.0, 55.0, 80.0), Vector3(-2.0, 0.0, 0.0))
		"thumbnail":
			# the picture for videos and pages (quest/tools isn't in the game)
			mode = "freecam"
			level.set_night(0.0)
			var th: Node3D = load("res://tools/thumbnail_scene.gd").new()
			add_child(th)
			th.build(self)
		"groundmap":
			# (build 116) the ground GPU bots look at, made from the map again
			# (tools/ground_map.sh; quest/tools isn't in the game)
			load("res://tools/ground_map.gd").run(self, shot_path)
			load("res://tools/crowd_model.gd").run(self)
			get_tree().quit()
		"emojis":
			# all the Discord emojis (also only for pictures)
			mode = "freecam"
			level.visible = false
			var em: Node3D = load("res://tools/emoji_scene.gd").new()
			add_child(em)
			em.build(self)
		"hats":
			# (build 91) every hat on a fuzz's head: --hat=a,b,c picks some,
			# --turn=degrees turns them, --near=meters how far away
			mode = "freecam"
			level.set_night(0.0)
			var hl := PackedStringArray(["horns", "tuft", "leaf", "bow", "cap", "antenna", "santa", "candycane"])
			var turn := 0.0
			var near := 2.3
			var hy := 0.35
			for a in args:
				if a.begins_with("--hat="):
					hl = a.substr(6).split(",")
				if a.begins_with("--turn="):
					turn = deg_to_rad(float(a.substr(7)))
				if a.begins_with("--near="):
					near = float(a.substr(7))
				if a.begins_with("--high="):
					hy = float(a.substr(7))
			var cols := ceili(hl.size() / (2.0 if hl.size() > 4 else 1.0))
			for k in range(hl.size()):
				var hav := RemoteAvatar.new()
				add_child(hav)
				hav.setup(level.meshes, fonts, level.phys, fx)
				if hl[k] == "role_hat":
					hav.set_role("DEVELOPER", false, "DEVELOPER", Roles.DEV_COLOR, true, true)
				hav.set_profile("", [0, 3, 2, 4, 1, 5, 6, 7][k % 8], hl[k], "", false)
				var hh := Vector3(((k % cols) - (cols - 1) * 0.5) * 1.12, 40.0 - (k / cols) * 1.5, 0.0)
				var hq := Quaternion(Vector3.UP, PI + turn)
				var hb := Basis(hq)
				for t in range(6):
					hav.push_pose(100.0 + t * 0.066, {"h": hh, "hq": hq, "l": hh + hb * Vector3(-0.36, -0.42, -0.1), "lq": hq, "r": hh + hb * Vector3(0.36, -0.42, -0.1), "rq": hq})
				hav.blink_at = 1e9
				hav.update(0.016, 100.6)
				hav.name_tag.visible = false
				hav.id_tag.visible = false
			var mid := Vector3(0, 40.0 + 0.16 - (0.75 if hl.size() > 4 else 0.0), 0)
			_look(mid + Vector3(0, hy, near), mid)
		"bot_hand":
			# (build 90) a shrmonk's paw next to yours: three fingers each
			mode = "freecam"
			level.set_night(0.0)
			var hm := Level.lambert(Color("#4dabf7"))
			for q in [["bot_hand", Vector3(-0.16, 30.0, 0), Basis(Vector3.RIGHT, 0.35)], ["player_mitt_r", Vector3(0.14, 30.0, 0), Basis(Vector3.UP, 0.9)]]:
				var mi := MeshInstance3D.new()
				mi.mesh = level.meshes[q[0]]
				mi.material_override = hm
				add_child(mi)
				mi.global_transform = Transform3D(q[2], q[1])
			_look(Vector3(0.0, 30.16, 0.52), Vector3(0, 29.98, 0))
		"bots", "bots_close":
			mode = "freecam"
			game.mode_idx = 0
			game.start_countdown()
			_fast_forward(8.0)
			var it_bot = bots[0]
			for b in bots:
				if b.it:
					it_bot = b
			if shot_view == "bots_close":
				_look(it_bot.pos + Vector3(1.0, 0.35, 1.25), it_bot.pos + Vector3(0, 0.05, 0))
			else:
				_look(it_bot.pos + Vector3(3.2, 1.1, 3.2), it_bot.pos + Vector3(0, 0.2, 0))
		"crowd":
			# (build 116) the developer's added bots: --n=50 --gpu, --round=tag
			# (a round's going), --secs=8 (after that long), --close, --night
			mode = "freecam"
			level.set_night(1.0 if "--night" in OS.get_cmdline_user_args() else 0.0)
			var cn := 50
			var csecs := 6.0
			var cmode := ""
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--n="):
					cn = int(a.substr(4))
				elif a.begins_with("--secs="):
					csecs = float(a.substr(7))
				elif a.begins_with("--round="):
					cmode = a.substr(8)
			if "--gpu" in OS.get_cmdline_user_args():
				crowd.set_gpu(true)
			crowd.add(cn)
			while crowd.list.size() < crowd.want:
				_fast_forward(0.05)
			_fast_forward(1.0)
			if cmode != "":
				game.mode_idx = Game.mode_index(cmode)
				game.start_countdown()
			_fast_forward(csecs)
			var cb: CrowdBot = crowd.list[0]
			for b in crowd.list:
				b.refresh(clock)
				# (up close: one on the ground, out in the open; or who's IT)
				if b.pos.y < 0.9 and b.pos.z > 2.0 and b.pos.x < 0.0 and not (cb.it or cb.infected):
					cb = b
				if b.it or b.infected:
					cb = b
			if "--close" in OS.get_cmdline_user_args():
				var ahead := Vector3(sin(cb.facing + 0.5), 0.1, cos(cb.facing + 0.5))
				var far := 2.1
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--near="):
						far = float(a.substr(7))
				_look(cb.where(clock) + ahead * far + Vector3(0, far * 0.25, 0), cb.where(clock) + Vector3(0, 0.1, 0))
			else:
				if "--hats" in OS.get_cmdline_user_args():
					# the six hats next to each other (the first six bots)
					for b in crowd.list:
						b.facing = 0.0
						b.active = b.slot < 6
						b.appear(Vector3(-13.6 + b.slot * 0.95, Bot.BOT_R + 45.0, 6.0), clock, 0)
						# (--far=0..2: with that model)
						for a in OS.get_cmdline_user_args():
							if a.begins_with("--far="):
								crowd.look.put(b, int(a.substr(6)))
					crowd.want = 0
					var keep := crowd
					crowd = Crowd.new()
					crowd.main = self
					keep.look.tick(clock)
					bots.resize(Bot.PROFILES.size())
					game.stop_round(true)
					_look(Vector3(-11.2, 45.75, 8.7), Vector3(-11.2, 45.55, 6.0))
					return
				if "--check" in OS.get_cmdline_user_args():
					# only the bots, from right above, standing still in time: and
					# where the game thinks each of them is, in the same picture
					# (is that where the graphics chip puts them?)
					camera.cull_mask = 1 << 18
					camera.projection = Camera3D.PROJECTION_ORTHOGONAL
					camera.size = 50.0
					camera.far = 200.0
					for mi in crowd.look.get_children():
						(mi as VisualInstance3D).layers = 1 << 18
					camera.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 60, 0))
					crowd.look.tick(clock)
					crowd.process_mode = Node.PROCESS_MODE_DISABLED
					var held := clock
					var said := []
					# (--far=0..2: all of them with that model)
					var far := -1
					for a in OS.get_cmdline_user_args():
						if a.begins_with("--far="):
							far = int(a.substr(6))
					for b in crowd.list:
						if far >= 0:
							crowd.look.put(b, far)
						var q := camera.unproject_position(b.where(held))
						said.append([b.pname, snappedf(q.x, 0.1), snappedf(q.y, 0.1), b.color.to_html(false), b.active and b.alive,
							"%d way %d lift %.2f on it %.2f of %.2f s, from %s to %s" % [b.slot, b.way, b.lift, held - b.t0, b.t1 - b.t0, b.from_p, b.to_p]])
					print("WHERE " + JSON.stringify(said))
					var still := crowd
					crowd = Crowd.new()
					crowd.main = self
					crowd.look = still.look
					bots.resize(Bot.PROFILES.size())
					game.stop_round(true)
					return
				var eye := Vector3(-9.0, 4.2, 9.5)
				var mid := Vector3(-2.0, 0.0, 0.5)
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--eye="):
						var q := a.substr(6).split_floats(",")
						eye = Vector3(q[0], q[1], q[2])
						mid = Vector3(q[3], q[4], q[5])
				_look(eye, mid)
		"lava":
			mode = "freecam"
			game.mode_idx = 3
			game.start_countdown()
			_fast_forward(50.0)
			_look(Vector3(18.0, 9.0, 22.0), Vector3(0.0, 2.0, -2.0))
		"vr":
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			player.spawn_point = Vector3(-1.0, 1.5, 15.6)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			var look := Basis.from_euler(Vector3(-0.32, 0.38, 0))
			sim_step = func(t: float, _dt: float) -> void:
				if t > 0.6:
					player.head_basis_local = look
				player.hands[0].local = Vector3(-0.25, 0.85, -0.3)
				player.hands[1].local = Vector3(0.12, 1.15, -0.55)
				player.hands[0].basis_local = look
				player.hands[1].basis_local = look
		"room", "wardrobe", "colors", "cosmetics", "tos", "tos_multi", "badges_tab", "nametags_tab", "tut_guide", "tut_guide2":
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = false
			# (the tutorial's arrows)
			wardrobe.guide = shot_view.begins_with("tut_guide")
			wardrobe.enter(shot_view == "room" or shot_view.begins_with("tos"), shot_view.begins_with("tos"))
			if shot_view == "tut_guide2":
				player.shrooms = 42
				wardrobe._show_view("cosmetics")
			if shot_view == "room":
				wardrobe.typed = "SHRMONK"
				_shot_typed(wardrobe)
			elif shot_view == "colors":
				wardrobe._show_view("color")
			elif shot_view == "tos_multi":
				wardrobe._press(wardrobe.find_key("TOS:MULTI"), 0.0, null)
			elif shot_view == "cosmetics" or shot_view.ends_with("_tab"):
				player.shrooms = 9
				player.owned = PackedStringArray(["horns"])
				player.set_hat("horns")
				if shot_view.ends_with("_tab"):
					# a MODERATOR: their badge and nametag
					player.owned = PackedStringArray(["horns", "xmas_badge", "role_badge", "nametag"])
					if "--og" in args:
						player.owned.append("og_badge")
					Badges.role_badge = {"text": "MODERATOR", "color": Roles.ROLE_INFO["MODERATOR"]["color"]}
					player.nametag_on = true
					player.set_face_badge("role_badge")
					identity.finish()
					player.set_tags("MODERATOR", Roles.ROLE_INFO["MODERATOR"]["color"], identity.id)
					ui.my_id = identity.id # (so the start-up check doesn't reset the shot)
					wardrobe.tab = "BADGES" if shot_view == "badges_tab" else "NAMETAGS"
					if "--friend" in args:
						# (build 111) what the two friends get back: three badges here
						player.pname = "PICKLE"
						player.owned = PackedStringArray(Roles.FRIENDS_HAD)
						player.badge = true
						player.set_hat("candycane")
						player.set_face_badge("og_badge")
						player.nametag_on = false
						player.set_tags("", Color.WHITE, identity.id)
				if "--fin" in args:
					# (build 82) FIN's wardrobe: only his own things
					_shot_fin()
					if "--giftbox" in args:
						player.owned.append(GiftLooks.GIFT_BOX)
					player.set_hat(GiftLooks.GIFT_BOX if "--giftbox" in args else Vents.SHARK_FIN)
				wardrobe._show_view("cosmetics")
			if "--all" in args:
				# (pictures: two shelves full)
				player.owned = PackedStringArray(["horns", "santa", "candycane", "cap"])
				wardrobe._show_view("cosmetics")
			var look2 := Basis.from_euler(Vector3(-0.42 if not (shot_view == "cosmetics" or shot_view.ends_with("_tab") or shot_view.begins_with("tos") or shot_view == "tut_guide2") else (-0.12 if shot_view.begins_with("tos") or shot_view == "tut_guide2" else -0.3), 0, 0))
			for a in args:
				if a.begins_with("--look="):
					var ya := a.substr(7).split(",")
					look2 = Basis.from_euler(Vector3(deg_to_rad(float(ya[1])), -deg_to_rad(float(ya[0])), 0))
			var away := shot_view != "room" # hands off the cards (touching one tries it on)
			sim_step = func(_t: float, _dt: float) -> void:
				player.head_basis_local = look2
				player.hands[0].local = Vector3(-0.42, 1.0, -0.15) if away else Vector3(-0.2, 1.22, -0.42)
				player.hands[1].local = Vector3(0.42, 1.0, -0.15) if away else Vector3(0.17, 1.27, -0.4)
				player.hands[0].basis_local = look2
				player.hands[1].basis_local = look2
		"mirror":
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			player.pname = "SHRMONK"
			if "--badge" in args:
				player.owned = PackedStringArray(["santa", "xmas_badge"])
				player.set_hat("santa")
				player.set_face_badge("xmas_badge")
			if "--og" in args:
				player.owned = PackedStringArray(["og_badge"])
				player.set_face_badge("og_badge")
			if "--cc" in args:
				# a Content Creator: the CC cap, the CC badge, the nametag
				identity.finish()
				ui.my_id = identity.id
				var cr := "CONTENT CREATOR+" if "--red" in args else "CONTENT CREATOR"
				var cc: Dictionary = Roles.ROLE_INFO[cr]
				roles.role = {"role": cr, "perms": cc["perms"]}
				player.owned = PackedStringArray(["role_badge", "nametag", "role_hat"])
				Badges.role_badge = {"text": "CC", "name": "Content Creator", "color": cc["color"]}
				player.set_hat("role_hat")
				player.set_face_badge("role_badge")
				player.nametag_on = true
				player.set_tags("Content Creator", cc["color"], identity.id)
			if "--fin" in args:
				# (build 82) FIN: his SHARK FIN (or --cap: the DEVELOPER cap) and
				# the OWNER nametag
				_shot_fin()
				player.set_hat("role_hat" if "--cap" in args else Vents.SHARK_FIN)
			if "--svrlogo" in args:
				# (build 83) in VR through SteamVR: its logo over your name
				player.set_steamvr_logo(true)
			for a in args:
				if a.begins_with("--role="):
					# (V2.9.0) a role's cap, badge and nametag: DEVELOPER, CO-OWNER...
					identity.finish()
					ui.my_id = identity.id
					var rn := a.substr(7)
					var ri: Dictionary = Roles.ROLE_INFO[rn]
					roles.role = {"role": rn, "perms": ri["perms"]}
					player.owned = PackedStringArray(["role_badge", "nametag", "role_hat"])
					Badges.role_badge = {"text": Roles.badge_of(Roles.display(roles.role)), "name": Roles.display(roles.role), "color": ri["color"]}
					player.set_hat("role_hat")
					player.set_face_badge("role_badge")
					player.nametag_on = true
					player.set_tags(Roles.display(roles.role), ri["color"], identity.id)
			var turn := spawn_mirror.global_basis.orthonormalized()
			var stand := spawn_mirror.global_position + turn.z * 1.9
			player.spawn_point = Vector3(stand.x, 1.0, stand.z)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			var look4 := turn * Basis(Vector3.RIGHT, -0.1)
			sim_step = func(t: float, _dt: float) -> void:
				if t > 0.4:
					player.head_basis_local = look4
				player.hands[0].local = turn * Vector3(-0.28, 0.85, -0.22)
				player.hands[1].local = turn * Vector3(0.34 + sin(t * 7.0) * 0.08, 1.8, -0.28)
				player.hands[0].basis_local = turn
				player.hands[1].basis_local = turn
		"modmenu":
			# the Modmenu on your left hand (a MODERATOR's), FLY and GHOSTFUZZ on
			shot_view = "wrist"
			_setup_shot()
			var wrist_step := sim_step
			sim_step = func(t: float, dt: float) -> void:
				# (a MODERATOR the whole time, even once the profile loads)
				roles.role = {"role": "MODERATOR"}
				vents.modmenu_on = true
				vents.ghost_on = true
				modmenu.open = true
				modmenu.panel.visible = true
				modmenu.fly = true
				modmenu._refresh()
				wrist_step.call(t, dt)
			return
		"console":
			# one line of each kind, so the shot shows all three colors
			# (--real: only what the game really logged)
			if not "--real" in OS.get_cmdline_user_args():
				print("console shot: an info line")
				push_warning("console shot: a warning line")
				push_error("console shot: an error line")
			player.owned.append("owner_badge")
			console.set_open(true)
			shot_view = "wrist"
			_setup_shot()
			return
		"rules":
			# (build 91) the RULES board, from the spawn or (--near) close up
			mode = "freecam"
			if "--near" in args:
				var rt := level.place("rules")
				_look(rt * Vector3(0.0, 1.35, 2.2), rt * Vector3(0, 1.2, 0))
			else:
				_look(Vector3(0.3, 1.7, 17.6), Vector3(-1.2, 1.5, 10.5))
		"servers":
			# the SERVERS board with a few rooms open
			net.brokers.clear()
			net.fake_online = true
			net.stun_then = ""
			net.nat = "ok"
			net.rooms = {"a1": {"name": "PIP's room", "mode": "TAG", "n": 3, "max": 8, "v": Net.my_version(), "at": 1e9, "private": false},
				"b2": {"name": "MOSS's room", "mode": "LAVA RISE", "n": 5, "max": 8, "v": Net.my_version(), "at": 1e9, "private": false},
				"c3": {"name": "ZUZU's room", "mode": "SWORD FIGHT", "n": 8, "max": 8, "v": Net.my_version(), "at": 1e9, "private": false}}
			server_board.refresh()
			# the PlayFab line at the bottom (here: PlayFab said no)
			playfab.state = "failed"
			playfab.problem = "Player creations have been disabled for this API."
			server_board.show_playfab()
			mode = "freecam"
			var fc := server_board.face.global_position
			_look(fc + server_board.global_transform.basis.z * 2.3 + Vector3(0, 0.05, 0), fc)
		"banned":
			# the SERVERS board while you're banned (build 81: 2 days and 5
			# minutes for swearing, like build 81's bans)
			net.brokers.clear()
			# (saved, as a real ban is: the start-up load picks it up)
			profile.set_value("roles", "ban", JSON.stringify({"until": int(identity.now_unix()) + Roles.UPDATE_BAN_SECS,
				"at": int(identity.now_unix()), "why": Roles.UPDATE_BAN_WHY, "owner": true}))
			identity.finish()
			roles.load_saved()
			server_board.refresh()
			mode = "freecam"
			var fb := server_board.face.global_position
			_look(fb + server_board.global_transform.basis.z * 2.3 + Vector3(0, 0.05, 0), fb)
		"pc_card":
			# the computer version's start screen, over the spinning island
			pc = true
			mode = "attract"
			_make_web_ui(true)
		"flat_giver", "flat_roles", "flat_ban":
			# the owner's .exe: the role giver as a flat window (Shift+F1)
			net.brokers.clear()
			_fake_room()
			roles.is_owner = true
			pc = true
			owner_exe = true
			desk_test = true
			mode = "desktop"
			player.visible = true
			player.start_desktop()
			game.set_human(true)
			_show_desk_hud(true)
			rolegiver.flat = true
			if shot_view == "flat_ban":
				rolegiver.open_ban(1)
				rolegiver.typed = "7d "
				rolegiver._show("ban")
			else:
				rolegiver.open_giver()
				if shot_view == "flat_roles":
					rolegiver.target = 1
					rolegiver._show("roles")
		"rolegiver", "roles_screen", "ban_screen", "giver_more":
			# the owner's role giver with two players in the room
			net.brokers.clear()
			_fake_room()
			roles.is_owner = true
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			player.spawn_point = Vector3(0, 1.5, 9.0)
			sim_step = func(t: float, _dt: float) -> void:
				player.hands[0].local = Vector3(-0.35, 1.0, -0.1)
				player.hands[1].local = Vector3(0.35, 1.0, -0.1)
				if not rolegiver.open and not player.needs_spawn and t > 1.5:
					roles.is_owner = true
					if shot_view == "ban_screen":
						# (looking down at it a little: all of it in the picture)
						player.head_basis_local = Basis.from_euler(Vector3(-0.3, 0.0, 0.0))
						rolegiver.open_ban(1)
						rolegiver.typed = "2d 5m "
						# (build 81) a reason picked: BAN is red
						rolegiver.ban_reason = Roles.BAN_REASONS[0]
						rolegiver._show("ban")
					else:
						rolegiver.open_giver()
						if shot_view == "roles_screen":
							rolegiver.target = 1
							rolegiver._show("roles")
						elif shot_view == "giver_more":
							# (build 110: the developer's, with SEE GUS)
							roles.is_developer = true
							rolegiver.target = 1
							roles.set_sees_gus(str(net.players[1].get("pid", "")), true)
							rolegiver._show("more")
		"banbuttons":
			# the scoreboard: MUTE and the red BAN button on other players' rows
			# (owner's view)
			net.brokers.clear()
			_fake_room()
			roles.is_owner = true
			for s in net.avatars:
				net.avatars[s].update(0.016, 100.6)
			game.remotes = net.avatars.values()
			game._rebuild_ents()
			mode = "freecam"
			ui.set_row_buttons(true)
			var bt := ui.board_mesh.global_transform
			var eye := bt * Vector3(0.25, -0.1, 1.5)
			_look(eye, bt * Vector3(0.25, -0.12, 0.0))
			player.head = eye
			rolegiver._ban_buttons(0.0)
			voice._mute_buttons(0.0)
		"tut_name", "tut_color", "tut_choice", "tut_crate", "tut_ride", "tut_move", "tut_jump", "tut_climb", "tut_bounce", "tut_swing", "tut_course":
			# the tutorial: its walls one by one, each lesson, the crate, and the
			# elevator ride (TUTK=0.3: that far into the ride)
			mode = "freecam"
			has_saved_name = false
			tutorial.start()
			var lesson_ids := ["move", "jump", "climb", "bounce", "swing"]
			var gone: int = {"tut_name": 0, "tut_color": 1, "tut_choice": 2, "tut_crate": 99, "tut_ride": 99, "tut_course": 99}.get(shot_view, 3 + lesson_ids.find(shot_view.substr(4)))
			for i in range(gone):
				if tutorial.walls.is_empty():
					break
				tutorial.remove_now(tutorial.walls[0])
			var tr := Tutorial.ROOM
			if shot_view.substr(4) in lesson_ids:
				# that lesson on: Sprout by its sign, its ring glowing
				var li := lesson_ids.find(shot_view.substr(4))
				for k in range(li):
					(tutorial.markers[k]["node"] as Node3D).visible = false
				tutorial.phase = "lessons"
				tutorial.lesson = li
				tutorial._lesson_begin()
				tutorial.guide.position = Tutorial.LESSONS[li]["guide"]
				tutorial.guide_hop = -1.0
				if shot_view == "tut_swing":
					tutorial.hook_now()
				var cams := {"move": [Vector3(-1.4, 1.6, 12.2), Vector3(0.8, 1.1, 6.0)], "jump": [Vector3(-1.2, 1.5, 5.6), Vector3(0.3, 1.2, 0.0)],
					"climb": [Vector3(-1.4, 1.7, 0.4), Vector3(0.3, 2.2, -7.0)], "bounce": [Vector3(-1.6, 1.9, -6.4), Vector3(0.3, 2.7, -14.0)],
					"swing": [Vector3(-3.2, 5.5, -11.4), Vector3(0.4, 1.0, -17.2)]}
				var cm: Array = cams[shot_view.substr(4)]
				_look(tr + (cm[0] as Vector3), tr + (cm[1] as Vector3))
			elif shot_view == "tut_course":
				tutorial.lessons_now_done()
				_look(tr + Vector3(4.6, 5.4, 15.5), tr + Vector3(0, 0.8, -12.0))
			match shot_view:
				"tut_name", "tut_color", "tut_choice":
					var wz: float = Tutorial.WALL_Z[shot_view.substr(4)]
					_look(tr + Vector3(0.35, 1.45, wz + 2.6), tr + Vector3(0, 1.25, wz))
					_shot_typed(tutorial)
				"tut_crate":
					tutorial.lessons_now_done()
					tutorial.guide.position = Vector3(1.5, 0.0, Tutorial.CRATE_Z + 0.4)
					tutorial.guide_hop = -1.0
					_look(tr + Vector3(0.5, 1.5, Tutorial.CRATE_Z + 3.2), tr + Vector3(0, 1.0, Tutorial.CRATE_Z))
				"tut_ride":
					player.head = tr + Vector3(0, 0.9, Tutorial.CRATE_Z + 1.2)
					tutorial.lessons_now_done()
					tutorial.wardrobe_closed()
					tutorial._start_car()
					var rdt := 1.0 / 60.0
					var until := 3.0 + tutorial.ride_time * float(OS.get_environment("TUTK") if OS.has_environment("TUTK") else "0.62")
					var tt := 0.0
					while tt < until:
						tutorial.update(rdt, tutorial.clock + rdt)
						tt += rdt
					var cp := tutorial.car_pos
					_look(cp + Vector3(0.3, 1.25, 0.7), cp + Vector3(0, 0.2, -8.0))
		"leaderboard":
			# LEADERBOARDS pressed: the candy cane leaderboard on the big board, CLOSE below
			mode = "freecam"
			player.shrooms = 42
			playfab.state = "in"
			playfab.lb_state = "ok"
			playfab.leaderboard = []
			var sample := [["SPOREKING", 512], ["MOSS", 377], ["PIP", 260], ["ZUZU", 199], ["FIZZ", 150],
				["NIB", 98], ["TUMBLE", 64], ["BISCUIT", 42], ["YOU-K7M2", 20], ["YOU-Q5HW", 7]]
			for i in range(sample.size()):
				playfab.leaderboard.append({"name": PlayFab.shown_name(sample[i][0]), "value": sample[i][1], "me": i == 7})
			ui.board_view = "candy"
			ui._lb_button().visible = true
			ui.labels_dirty = true
			ui.dirty = true
			var lbt := ui.board_mesh.global_transform
			_look(lbt * Vector3(0.0, -0.55, 2.9), lbt * Vector3(0.0, -0.62, 0.0))
		"vents_door":
			# the VENTS button on the climbing cube (what a MODERATOR sees)
			mode = "freecam"
			vents.door.visible = true
			var dp := vents.door.global_position
			_look(dp + vents.door_normal * 2.6 + Vector3(0.6, 0.35, 0.0), dp)
		"vents_hall", "vents_hall2", "vents_tv":
			# inside: the MOD BOARD, the TV and couches, EXIT at the end (2: the
			# other way, to the UNDERGROUND vent; tv: from the couch)
			mode = "freecam"
			roles.role = {"role": "MODERATOR"}
			vents._load_hall()
			if shot_view == "vents_hall":
				vents.set_death(true)
				vents.set_item("scythe_m")
				_look(Vents.HALL + Vector3(-2.4, 1.65, 1.7), Vents.HALL + Vector3(1.5, 1.15, -2.2))
			elif shot_view == "vents_hall2":
				_look(Vents.HALL + Vector3(5.2, 1.7, 1.7), Vents.HALL + Vector3(-6.0, 0.8, -0.6))
			else:
				_look(Vents.HALL + Vector3(Vents.TV_X, 1.2, 1.3), Vents.HALL + Vector3(Vents.TV_X, 1.4, -2.2))
		"vents_gifts", "vents_gifts_open":
			# (build 84) the presents in the vents, as you come in (open:
			# Pickles' just opened)
			mode = "freecam"
			Roles.test_owner_id = identity.id
			player.pname = "BOSSY"
			player.owned = PackedStringArray(["owner_badge"])
			roles.refresh()
			gifts.pretend = true
			vents._load_hall()
			vents.inside = true
			if shot_view == "vents_gifts_open":
				gifts.smack(gifts.boxes[1])
				for t in range(26):
					gifts.update(1.0 / 60.0, clock + t / 60.0)
				gifts.set_process(false)
			_look(Vents.HALL + Vector3(-1.0, 1.35, 0.75), Vents.HALL + Vector3(-1.75, 0.72, -2.0))
		"tv_games", "tv_games_up", "tv_games_side":
			# (build 84) playing on the vents' TV: --game=0 or 1, --screen=menu,
			# count, play or over, --at=seconds into it, --two (up: just the TV;
			# side: how it looks to someone else in there)
			mode = "vrsim"
			identity.finish()
			Roles.test_owner_id = identity.id
			player.pname = "BOSSY"
			player.owned = PackedStringArray(["owner_badge"])
			roles.refresh()
			player.visible = true
			player.needs_spawn = false
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.from_euler(Vector3(-0.16, 0, 0))
			player.hands[0].local = player.head_local + Vector3(-0.115, -0.30, -0.36)
			player.hands[1].local = player.head_local + Vector3(0.115, -0.30, -0.36)
			for h in player.hands:
				h.basis_local = Basis.from_euler(Vector3(0.45, 0, 0))
			vents.enter()
			player.yaw = 0.0
			player.rig_basis = Basis.IDENTITY
			player.rig_pos = Vents.HALL + Vector3(Vents.TV_X + 0.02, 1.25, 0.55) - player.head_local
			player._update_head()
			gifts.tried[Pad64.ITEM] = true
			vents.set_item(Pad64.ITEM)
			if "--holder" in args:
				# (in its holder; how it looks from the couch)
				vents.set_item("")
				vents.holder.step(clock)
				mode = "freecam"
				_look(Vents.HALL + PadHolder.AT + Vector3(0.16, 0.42, 0.62), Vents.HALL + PadHolder.AT + Vector3(0, 0.12, 0))
				return
			var tg_at := 12.0
			var tg_game := 0
			var tg_screen := "play"
			for a in args:
				if a.begins_with("--at="):
					tg_at = float(a.substr(5))
				elif a.begins_with("--game="):
					tg_game = int(a.substr(7))
				elif a.begins_with("--screen="):
					tg_screen = a.substr(9)
			seed(7)
			var tg_two := "--two" in args
			var tg_frame := func(st: Vector2, pa: bool) -> void:
				clock += 1.0 / 60.0
				tv_games.fake = {"stick": st, "a": pa, "b": false}
				player.update_room(1.0 / 60.0, clock)
				vents.update(1.0 / 60.0, clock)
				tv_games.update(1.0 / 60.0, clock)
				tv_games.heard[1] = clock
			tg_frame.call(Vector2.ZERO, false)
			tg_frame.call(Vector2.ZERO, true)
			tv_games.game = tg_game
			if tg_two:
				tv_games.slots[1] = 1
			for t in range(50):
				tg_frame.call(Vector2.ZERO, false)
			if tg_screen != "menu":
				tg_frame.call(Vector2.ZERO, true)
				var lazy := {"n": 0}
				while tv_games.on and ((tg_screen == "count" and tv_games.gt < -1.4) or (tg_screen == "play" and tv_games.gt < tg_at and tv_games.screen != TVGames.OVER) or (tg_screen == "over" and tv_games.screen != TVGames.OVER)):
					var rb := TVWorlds.robot(tv_games.world, tv_games.ps[0], tv_games.gt)
					if tg_two and tv_games.gt >= 0.0:
						var r2 := TVWorlds.robot(tv_games.world, tv_games.ps[1], tv_games.gt)
						tv_games.world.sim(1, r2[0], r2[1], 1.0 / 60.0, tv_games.gt, tv_games.ps[1])
						lazy["n"] = [tv_games.ps[1]["x"], tv_games.ps[1]["y"]]
					if tg_screen == "over" and tv_games.gt > tg_at:
						rb = [Vector2.ZERO, false]
					tg_frame.call(rb[0], rb[1] or tg_game == 1)
					if lazy["n"] is Array:
						tv_games.ps[1]["x"] = lazy["n"][0]
						tv_games.ps[1]["y"] = lazy["n"][1]
				for t in range(50 if tg_screen == "over" else 1):
					tg_frame.call(Vector2.ZERO if tg_screen == "over" else tv_games.fake["stick"], false)
			tv_games.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			mode = "freecam"
			tv_games.set_process(false)
			if shot_view == "tv_games_up":
				_look(Vents.HALL + Vector3(Vents.TV_X, Vents.TV_Y, -0.96), Vents.HALL + Vector3(Vents.TV_X, Vents.TV_Y, -2.2))
			elif shot_view == "tv_games_side":
				_look(Vents.HALL + Vector3(Vents.TV_X - 2.6, 1.65, 1.5), Vents.HALL + Vector3(Vents.TV_X + 0.1, 1.15, -1.1))
			else:
				origin.transform = Transform3D.IDENTITY
				camera.transform = Transform3D(player.head_basis_local, player.head)
		"test_vent":
			# the end of the vents: EXIT, and the Testing place vent left of it
			mode = "freecam"
			roles.role = {"role": "MODERATOR"}
			vents._load_hall()
			_look(Vents.HALL + Vector3(3.9, 1.35, 0.5), Vents.HALL + Vector3(6.0, 1.05, -0.65))
		"test_room", "test_room2":
			# TEST: the ropes, the player model and its toggle, the EXAMPLE
			# BUTTON, the mirror (2: the other way, to BACK)
			mode = "freecam"
			roles.role = {"role": "MODERATOR"}
			test_place._build()
			test_place.inside = true
			if shot_view == "test_room":
				_look(TestPlace.AT + Vector3(0.8, 2.3, 3.9), TestPlace.AT + Vector3(-0.4, 1.0, -3.0))
			else:
				_look(TestPlace.AT + Vector3(0.5, 1.6, -1.5), TestPlace.AT + Vector3(0.0, 1.1, TestPlace.HZ))
		"gus", "gus_error":
			# (build 108) TEST: GUS, the owner's chatbot, talking to you; or the
			# sign that's there when he can't be reached
			mode = "freecam"
			identity.finish()
			ui.my_id = identity.id
			Roles.test_owner_id = identity.id
			roles.load_saved()
			playfab.state = "in"
			playfab.worker = "https://worker"
			chatbot.fake = func(path: String, _b: PackedByteArray, _w: Dictionary) -> Dictionary:
				if shot_view == "gus_error":
					return {"code": 503, "json": {"error": "THE PC IS OFF"}}
				return {"code": 200, "json": {"heard": "Hi, how are you?", "say": "I'm spore-tacular, boss! How are you?"} if path == "/talk" else {}}
			test_place._build()
			test_place.inside = true
			player.pname = "SHRMONK"
			var gc := TestPlace.AT + Vector3(-1.5, 1.35, 2.5)
			player.head = gc
			_look(gc, TestPlace.AT + ChatBot.SPOT + Vector3(0, 1.12, 0))
			if shot_view == "gus":
				chatbot._tell_him(PackedByteArray())
				chatbot.sound_len = 3.0
			for i in range(40):
				chatbot.update(0.05, clock + i * 0.05)
		"craft_button":
			# (build 95) TEST's right wall: the ShroomCraft BETA button
			mode = "freecam"
			test_place._build()
			test_place.inside = true
			_look(TestPlace.AT + Vector3(1.6, 1.5, 2.4), TestPlace.AT + TestPlace.CRAFT + Vector3(0, -0.05, 0))
		"craft":
			# (build 95) in ShroomCraft: --day=0..1 (the time), --seed=, --turn=
			# (which way you look, degrees), --tip= (up or down), --up= (blocks
			# over the ground), --go=x,z (blocks from the start); (build 96)
			# --bag=grass,dirt,stone,wood,leaves (how many you have), --held=1..5,
			# --inv (the inventory's open), --dig=0..1 (a block that far broken),
			# --house; (V1.3) --pick (a pickaxe in your hand), --recipe=0 or 1
			# (that one's touched), --planks (a wall of them), --desk (on a PC; --clean: without the keys)
			# (V1.4) --light (your flashlight's on), --friend (someone with a
			# flashlight digs with the pickaxe), --cave (you're in one)
			mode = "vrsim"
			roles.role = {"role": "MODERATOR"}
			player.visible = true
			player.needs_spawn = false
			player.head_local = Vector3(0, 1.6, 0)
			var opt := {"day": "0.2", "seed": "4711", "turn": "0", "tip": "-6", "up": "1.6", "go": "0,0", "bag": "0,0,0", "held": "0", "dig": "-1", "recipe": "-1"}
			for a in args:
				for k in opt:
					if a.begins_with("--%s=" % k):
						opt[k] = a.substr(k.length() + 3)
			shroomcraft.stores["solo"] = CraftBuild.fresh(int(opt["seed"]))
			shroomcraft._new_world("solo")
			var go: PackedStringArray = String(opt["go"]).split(",")
			shroomcraft.start += Vector3i(int(go[0]), 0, int(go[1]))
			shroomcraft.enter()
			shroomcraft.hold = float(opt["day"])
			profile.set_value("p2", Announcement.KEY, true)
			var st0: Vector3i = shroomcraft.start
			while shroomcraft.shown.size() < shroomcraft.order.size():
				shroomcraft._grow(20)
				OS.delay_msec(1)
			if "--house" in args:
				_shot_house(st0 + Vector3i(0, 0, -9))
			if "--odd" in args:
				# (build 97) blocks of a kind this game has no picture for
				for q in [Vector3i(-1, 0, -4), Vector3i(-1, 1, -4), Vector3i(1, 0, -4)]:
					var y1 := shroomcraft.world.top_at(st0.x + q.x, st0.z + q.z) + 1
					shroomcraft.change(Vector3i(st0.x + q.x, y1, st0.z + q.z), 9)
			var bag0: PackedStringArray = String(opt["bag"]).split(",")
			for i in range(bag0.size()):
				if int(bag0[i]) > 0:
					CraftBuild.give(shroomcraft.here, i + 1, int(bag0[i]))
			shroomcraft.here["held"] = int(opt["held"])
			if "--pick" in args:
				CraftBuild.give(shroomcraft.here, BlockWorld.PICKAXE)
				shroomcraft.here["held"] = BlockWorld.PICKAXE
			if "--planks" in args:
				for q in range(15):
					var wx := st0.x + q % 5 - 2
					shroomcraft.change(Vector3i(wx, shroomcraft.world.top_at(st0.x, st0.z) + 1 + q / 5, st0.z - 5), BlockWorld.PLANKS)
			var inv0 := "--inv" in args
			var dig0 := float(opt["dig"])
			var eye0 := ShroomCraft.AT + Vector3(st0.x + 0.5, shroomcraft.world.top_at(st0.x, st0.z) + 1.0 + float(opt["up"]), st0.z + 0.5) * BlockWorld.B
			var look10 := Basis.from_euler(Vector3(deg_to_rad(float(opt["tip"])), deg_to_rad(float(opt["turn"])), 0))
			sim_step = func(_t: float, _dt: float) -> void:
				roles.role = {"role": "MODERATOR"}
				player.rig_basis = Basis.IDENTITY
				player.rig_pos = eye0 - player.head_local
				if "--desk" in args and _t > 0.1:
					# (on from here with a mouse and keys)
					get_tree().process_frame.connect(func() -> void: roles.role = {"role": "MODERATOR"})
					player.start_desktop()
					player.desk_body = shroomcraft._on_top(st0) - Vector3(0, VRPlayer.DESK_EYE, 0)
					player.head_basis = look10
					desk["pitch"] = deg_to_rad(float(opt["tip"]))
					desk_test = true
					mode = "desktop"
					if not "--clean" in args:
						_show_desk_hud(true)
					shroomcraft.build.fake = CraftBuild.keys(false, false, false)
					if inv0:
						shroomcraft.build.set_open(true)
						shroomcraft.build.table._recipe(int(opt["recipe"]))
						shroomcraft.build._paint()
					return
				player.vel = Vector3.ZERO
				player.head_basis_local = look10
				for h in player.hands:
					var side := -1.0 if h.side == 0 else 1.0
					h.local = player.head_local + look10 * Vector3(side * 0.24, -0.27, -0.46)
					h.basis_local = look10
				if "--light" in args:
					shroomcraft.light.on = true
				if "--friend" in args:
					var fr: RemoteAvatar = net.avatars.get(1)
					if fr == null:
						fr = RemoteAvatar.new()
						add_child(fr)
						fr.setup(level.meshes, fonts, level.phys, fx)
						fr.set_profile("FRIEND", 3, "bow", "", false)
						net.avatars[1] = fr
					fr.visible = true
					var fat := eye0 + Vector3(0.62, -0.16, -1.55)
					var fq := Quaternion(Vector3.UP, 1.05)
					fr._show_pose({"h": fat, "hq": fq, "l": fat + Basis(fq) * Vector3(-0.28, -0.22, -0.34), "lq": fq, "r": fat + Basis(fq) * Vector3(0.30, -0.14, -0.36), "rq": fq}, clock)
					var fc := Vector3i(st0.x + 1, shroomcraft.world.top_at(st0.x, st0.z) + 2, st0.z - 5)
					var fw := Basis(fq).inverse() * Vector3(-0.72, -0.02, -1.0).normalized()
					shroomcraft.share.heard(1, {"k": BlockWorld.PICKAXE, "d": [fc.x, fc.y, fc.z], "h": 1, "f": [fw.x, fw.y, fw.z]}, shroomcraft.clock)
				var bd: CraftBuild = shroomcraft.build
				bd.fake = CraftBuild.keys(dig0 >= 0.0, false, false)
				bd.fake["1:trigger"] = 1.0 if dig0 >= 0.0 and _t > 0.3 else 0.0
				bd.test_aim[1] = look10 * Vector3(-0.12, -0.05, -1.0)
				if dig0 >= 0.0:
					bd.dig_t[1] = minf(float(bd.dig_t[1]), dig0 * 0.45)
				if "--hint" in args and ui.toast_life < 1.0:
					bd.hint_at = 0.0
				if inv0:
					player.hands[0].local = player.head_local + look10 * Vector3(-0.02, -0.13, -0.52)
					player.hands[1].local = player.head_local + look10 * Vector3(0.20, -0.20, -0.42)
					if not bd.open:
						bd.set_open(true)
						if int(opt["recipe"]) >= 0:
							bd.table._recipe(int(opt["recipe"]))
							bd._paint()
		"test_mirror", "test_fuzz":
			# you in TEST's mirror as the player model (fuzz: the toggle off)
			mode = "vrsim"
			roles.role = {"role": "MODERATOR"}
			player.visible = true
			game.set_human(true)
			player.pname = "SHRMONK"
			test_place._build()
			test_place.inside = true
			player.set_monk(shot_view == "test_mirror")
			test_place._paint()
			player.spawn_point = TestPlace.AT + Vector3(0.0, 1.0, -2.7)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			sim_step = func(t: float, _dt: float) -> void:
				# (the role comes back from the save after a moment: keep it)
				roles.role = {"role": "MODERATOR"}
				player.head_basis_local = Basis(Vector3.RIGHT, -0.12)
				player.hands[0].local = Vector3(-0.38, 0.95, -0.3)
				player.hands[1].local = Vector3(0.42 + sin(t * 7.0) * 0.08, 1.75, -0.32)
				player.hands[0].basis_local = Basis.IDENTITY
				player.hands[1].basis_local = Basis.IDENTITY
		"mine", "mine_top", "mine_dig", "mine_under", "mine_prof":
			# the SHROOM MINE: the island over its bridge, its top with the five
			# pickaxes, a hole and a tunnel dug into it (an ore in the wall),
			# its underside, PickProfessor tunnelling in
			mode = "freecam"
			var mc := MineIsland.AT
			var mi: MineIsland = mine_island
			var side := Vector3(1, 0, -0.35).normalized()
			if shot_view == "mine":
				_look(mc + Vector3(-15.5, 3.0, 15.5), mc + Vector3(0.0, -2.2, 0.0))
			elif shot_view == "mine_top":
				_look(mc + Vector3(-2.0, 1.7, 2.7), mc + Vector3(0.2, 0.0, 0.0))
			elif shot_view == "mine_dig":
				for k in range(5):
					mi.dig(mc + Vector3(-2.6, -0.15 - k * 0.42, 3.2), MineIsland.DIG_R, true, -2)
				mi.add_pocket(mc + side * (MineIsland.R - 2.2) + Vector3(0.0, -1.6 + 0.62, 0.0), "gold")
				mi.add_pocket(mc + side * (MineIsland.R - 3.4) + Vector3(0.45, -1.6 - 0.2, -0.45), "diamond")
				mi._place_nuggets()
				for k in range(16):
					mi.dig(mc + side * (MineIsland.R + 0.4 - k * 0.32) + Vector3(0, -1.6, 0), 0.62, true, -2)
				_look(mc + side * (MineIsland.R + 2.4) + Vector3(0.6, -1.1, 1.4), mc + side * (MineIsland.R - 3.0) + Vector3(0, -1.7, 0))
			elif shot_view == "mine_under":
				_look(mc + Vector3(-13.0, -12.0, 13.0), mc + Vector3(0.0, -4.0, 0.0))
			else:
				var pile := mc + Vector3(-1.6, 0.04, 1.4)
				for k in range(mi.picks.size()):
					(mi.picks[k]["node"] as Node3D).global_transform = Transform3D(Basis(Vector3.UP, k * 0.9) * Basis(Vector3.BACK, PI / 2.0), pile + Vector3(0, 0.05 * (k + 1), 0))
				mining._lay_down(pile, 0.4)
				mi.summon()
				mi._prof_step(0.75)
				_look(mc + Vector3(-3.4, 2.2, 4.4), pile + Vector3(0, -0.4, 0))
			mi.terrain.build_all()
		"horror_dark", "horror_blind", "horror_day", "horror_face", "horror_detect":
			# HORROR: a survivor in the dark with the monster close, the
			# monster's blind view (fuzzes and tap circles), or the monster's
			# look in daylight
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			game.mode_idx = Game.mode_index("horror")
			player.spawn_point = Vector3(2.0, 1.5, 9.0)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			game.start_countdown()
			game._begin_play(clock)
			for e in game.ents:
				e.infected = false
				e.set_status_look("")
			var detect_view := shot_view == "horror_detect"
			var blind_view := shot_view == "horror_blind" or detect_view
			var mon = player if blind_view else bots[0]
			mon.infected = true
			mon.set_status_look("monster")
			var hspots := [Vector3(1.3, 0.36, 6.6), Vector3(3.5, 0.36, 5.4), Vector3(0.1, 0.36, 3.9)]
			if shot_view == "horror_day" or shot_view == "horror_face":
				game.mode_idx = 0
			if shot_view == "horror_face":
				# (the monster up close, facing you)
				hspots[0] = Vector3(2.0, 0.42, 7.7)
			elif detect_view:
				# (V2.6) one by your fuzz detector (it shows it), one standing
				# still far off (hidden), one near you (it shows)
				hspots = [Vector3(3.4, 0.36, 3.6), Vector3(-3.2, 0.36, 3.2), Vector3(0.5, 0.36, 7.4)]
			elif not blind_view:
				horror.dark = 1.0
			var look_h := Basis.from_euler(Vector3(-0.2, 0.0, 0))
			sim_step = func(t: float, dt2: float) -> void:
				player.head_basis_local = look_h
				player.hands[0].local = Vector3(-0.25, 0.95, -0.25)
				player.hands[1].local = Vector3(0.25, 0.95, -0.25)
				for i in range(3):
					bots[i].pos = hspots[i]
					bots[i].target = null
				if shot_view == "horror_face":
					bots[0].facing = 0.0
					bots[0].vel = Vector3.ZERO
				# (one far off: the dark hides it, name and all)
				bots[3].pos = Vector3(2.5, 0.36, -5.5)
				bots[3].target = null
				if detect_view:
					if horror.detectors.is_empty() and t > 0.15:
						horror.place_detector(Vector3(2.5, 1.0, 6.0))
				elif blind_view and fmod(t, 0.2) < dt2:
					# (they tap the ground: circles where they do)
					var at: Vector3 = hspots[randi() % 3]
					sfx.tap("grass", 0.6, Vector3(at.x + randf_range(-0.7, 0.7), 0.05, at.z + randf_range(-0.7, 0.7)))
		"settings", "settings_log", "settings_svr":
			# SETTINGS open in front of you (the left menu button), or its
			# UPDATE LOG tab (V2.6.0), or the SteamVR copy's STEAMVR tab
			mode = "vrsim"
			player.visible = true
			player.spawn_point = Vector3(2.0, 1.5, 9.0)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			var frames := [0]
			sim_step = func(_t: float, _dt: float) -> void:
				player.head_basis_local = Basis.from_euler(Vector3(-0.22, 0.0, 0))
				player.hands[0].local = Vector3(-0.25, 1.15, -0.3)
				# (on the STEAMVR tab the hand stays off the buttons)
				player.hands[1].local = Vector3(0.36, 1.0, -0.25) if shot_view == "settings_svr" else Vector3(0.06, 1.32, -0.46)
				frames[0] += 1
				settings.fake = {"menu": frames[0] > 10}
				if shot_view == "settings_log" and frames[0] == 12:
					var f := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../updates.json"), FileAccess.READ)
					if f:
						var got = UpdateLog.parse(f.get_as_text())
						if got != null:
							update_log.entries = got
							update_log.version += 1
							# (this copy, not the one on the internet)
							update_log.state = "ok"
							update_log.fetched_at = clock
					settings.select_tab(1)
				if shot_view == "settings_svr" and frames[0] == 12:
					settings.select_tab(settings.built_tabs.find(Settings.SVR_TAB))
		"big_object", "big_object_near":
			# (V2.9.2) a little mushroom made 100 times bigger (the menu closed),
			# seen from far enough to see it all (or from the spawn, looking up
			# at it). (Build 75: the most is 999.9, but at that size it's past
			# the fog, and the spawn ends up inside it.)
			mode = "freecam"
			roles.is_owner = true
			roles.is_developer = true
			var ob: DevObjects = devmenu.objects
			var bi := _big_mushroom(ob)
			if bi >= 0:
				var st: Dictionary = ob.state(bi).duplicate()
				var most := 100.0
				st["s"] = Vector3(most, most, most)
				ob.change(bi, st, "Resized")
				ob._rebuild()
				var b: AABB = ob.boxes[bi]
				var foot: Vector3 = ob.pivots[bi]
				var tall: float = b.size.y * most
				var away := Vector3(foot.x - level.spawn.x, 0.0, foot.z - level.spawn.z).normalized()
				if shot_view == "big_object_near":
					_look(level.spawn + Vector3(0, 0.3, 0), foot + Vector3(0, tall * 0.55, 0))
				else:
					_look(foot - away * tall * 1.15 + Vector3(0, tall * 0.35, 0), foot + Vector3(0, tall * 0.42, 0))
		"turned_object":
			# (build 76) a little mushroom made 3 times bigger and turned 35
			# degrees on Z and 30 on Y, seen from beside it
			mode = "freecam"
			roles.is_owner = true
			roles.is_developer = true
			var ob: DevObjects = devmenu.objects
			var bi := _big_mushroom(ob)
			if bi >= 0:
				var st: Dictionary = ob.state(bi).duplicate()
				st["s"] = Vector3(3, 3, 3)
				st["r"] = Vector3(0, 30, 35)
				ob.change(bi, st, "Turned")
				ob._rebuild()
				var b: AABB = ob.boxes[bi]
				var foot: Vector3 = ob.pivots[bi]
				var mid: Vector3 = foot + DevObjects.basis_of(st["r"]) * ((b.get_center() - foot) * 3.0)
				_look(mid + Vector3(2.5, 2.0, 12.0), mid + Vector3(0, -0.5, 0))
		"devmenu", "devmenu_objects", "devmenu_info", "settings_dev", "devmenu_hand", "devmenu_poke", "devmenu_big", "devmenu_bans", "devmenu_admin", "devmenu_admin_typing":
			# (V2.8.0) the Developer menu open in front of you (its Mods, Objects
			# or Ingame information tab), the DEV SETTINGS tab, or the Modmenu
			# on your hand facing you with the hand turned palm-in
			mode = "vrsim"
			player.visible = true
			player.spawn_point = Vector3(2.0, 1.5, 9.0)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			var frames := [0]
			sim_step = func(_t: float, _dt: float) -> void:
				roles.is_owner = true
				roles.is_developer = true
				profile.set_value("dev", "menu", true)
				player.head_basis_local = Basis.from_euler(Vector3(-0.2, 0.0, 0))
				player.hands[0].local = Vector3(-0.25, 1.15, -0.3)
				player.hands[1].local = Vector3(0.12, 0.95, -0.2)
				frames[0] += 1
				if shot_view == "settings_dev":
					settings.fake = {"menu": frames[0] > 10}
					if frames[0] == 12:
						settings.select_tab(2)
					return
				if shot_view == "devmenu_hand":
					player.head_basis_local = Basis.from_euler(Vector3(-0.5, 0.25, 0))
					player.hands[0].local = Vector3(-0.12, 1.25, -0.38)
					player.hands[0].basis_local = Basis.from_euler(Vector3(0.0, -0.6, PI * 0.5))
					vents.modmenu_on = true
					roles.role = {"role": "MODERATOR"}
					if frames[0] == 10:
						modmenu.set_open(true)
						modmenu.fly = true
						modmenu._refresh()
					return
				devmenu.fake = {"1:by_button": frames[0] == 10}
				if shot_view == "devmenu_poke" and frames[0] > 14:
					# (V2.8.1) your right paw pushed into the Long arms switch: still seen
					var c: Dictionary = devmenu.by_id["arms"]
					var at: Vector3 = devmenu.panel.global_transform * Vector3(c["x"], c["y"] - 0.03, -0.01)
					player.hands[1].local = player.rig_basis.inverse() * (at - player.rig_pos)
				if shot_view == "devmenu_poke" or shot_view == "devmenu_big":
					# (held still where you stand: nothing moves you while you poke,
					# nor a mushroom grown huge around you)
					player.room_mode = true
					player.pinned = true
					player.pin_at = Vector3(2.0, 1.4, 9.0)
				if frames[0] == 14:
					if shot_view == "devmenu_bans":
						# (build 77) the Bans tab, with two made-up banned players
						var t := Time.get_unix_time_from_system()
						net.banned_list = {"AB12CD34EF56GH78JK9L": {"n": "TROLLY", "u": int(t) + 6 * 86400 + 5 * 3600, "at": int(t)},
							"MN23PQ45RS67TU89VW2X": {"n": "BUGGY", "u": int(t) + 2 * 3600 + 30 * 60, "at": int(t)}}
						devmenu.press("tab3")
					if shot_view.begins_with("devmenu_admin"):
						# (build 116) the Admin tab: 50 typed, and added
						Roles.test_owner_id = identity.id
						devmenu.press("tab4")
						# (--type=1000: another number)
						var t := "50"
						for a in OS.get_cmdline_user_args():
							if a.begins_with("--type="):
								t = a.substr(7)
						devmenu.press("bots")
						for c in t:
							devmenu.press("a_k" + c)
						if shot_view == "devmenu_admin":
							devmenu.press("gpu")
							devmenu.press("a_add")
					elif shot_view == "devmenu_info":
						devmenu.press("tab2")
					elif shot_view == "devmenu_objects":
						devmenu.press("tab1")
						devmenu.press("pointer")
						devmenu.objects.know_all_now()
						# the nearest mushroom ahead, picked, and its X being typed
						var best := -1
						for i in range(devmenu.objects.objs.size()):
							if devmenu.objects.kind(i) != "mushroom":
								continue
							var c: Vector3 = (devmenu.objects.boxes[i] as AABB).get_center()
							if c.z < 6.0 and (best < 0 or c.distance_to(level.spawn) < (devmenu.objects.boxes[best] as AABB).get_center().distance_to(level.spawn)):
								best = i
						if best >= 0:
							devmenu.objects.select(best)
							devmenu.test_aim[1] = ((devmenu.objects.boxes[best] as AABB).get_center() - player.hands[1].pos).normalized()
							devmenu.press("px")
							devmenu.press("k_4")
							devmenu.press("k_.")
							devmenu.press("k_5")
					elif shot_view == "devmenu":
						devmenu.press("fly")
						devmenu.press("arms")
					elif shot_view == "devmenu_big":
						# (V2.9.2) a little mushroom, sized 999.9 each way (the most,
						# build 75) on the Scale boxes
						devmenu.press("tab1")
						devmenu.press("pointer")
						devmenu.objects.know_all_now()
						var bi := _big_mushroom(devmenu.objects)
						if bi >= 0:
							devmenu.objects.select(bi)
							for ax in ["sy", "sx", "sz"]:
								devmenu.press(ax)
								for k in ["9", "9", "9", ".", "9"]:
									devmenu.press("k_" + k)
								devmenu.press("k_OK")
		"update_room":
			# (V2.8.0, build 72) the update detector's room: an older copy's
			# PLEASE UPDATE YOUR GAME and its UPDATE button
			mode = "freecam"
			update_lock.force = 1
			update_log.build_known = true
			update_log.newest_build = UpdateLock.BUILD + 1
			update_lock.enter()
			_look(UpdateLock.ROOM + Vector3(0, 1.4, 1.6), UpdateLock.ROOM + Vector3(0, 1.35, -0.6))
			if "--pressed" in args:
				update_lock.opener = func(_u: String) -> void: pass
				update_lock.press()
		"uc_room":
			# Under construction: the room and its red box (as it is for players)
			mode = "freecam"
			under_construction.force = 1
			under_construction.fake_now = float(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 12, "day": 13, "hour": 12, "minute": 0, "second": 0}))
			under_construction.enter()
			_look(UnderConstruction.ROOM + Vector3(0, 1.4, 1.6), UnderConstruction.ROOM + Vector3(0, 1.45, -0.6))
		"dd_radar":
			# the radar on your hand in the Backrooms (the thing two halls away)
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			var rl: Array = death_dream.debug_view("dd_radar")
			player.spawn_point = rl[0]
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			var hb := Basis(Vector3.BACK, PI) * Basis(Vector3.UP, PI * 0.5)
			sim_step = func(_t: float, _dt: float) -> void:
				player.head_basis_local = Basis(Vector3.RIGHT, -0.3)
				player.hands[0].local = Vector3(-0.02, 1.4, -0.3)
				player.hands[0].basis_local = hb
				player.hands[1].local = Vector3(0.32, 1.0, -0.2)
				player.hands[1].basis_local = Basis.IDENTITY
		"dd_broken", "dd_xmas", "dd_back", "dd_caught", "dd_cursed":
			# the DEATH dream: the broken world, Christmas reversed, the
			# Backrooms and the thing, caught, and DEATH for good
			mode = "freecam"
			var dl: Array = death_dream.debug_view(shot_view)
			_look(dl[0], dl[1])
		"fatal":
			# (P2) the FATAL_ERR_SCREEN (--fail=pf,lb: these broke)
			mode = "freecam"
			var broke := ["pf"]
			for a in args:
				if a.begins_with("--fail="):
					broke = Array(a.substr(7).split(","))
			for k in Services.ORDER:
				services.state[k] = "fail" if k in broke else "ok"
				services.why[k] = (tr("it needs PlayFab") if k == "lb" and "pf" in broke else tr("no answer after %d seconds") % int(Services.LIMIT)) if k in broke else ""
			fatal.enter()
			player.visible = false
			_look(FatalScreen.ROOM + FatalScreen.STAND, FatalScreen.ROOM + Vector3(0, 1.33, -0.55))
		"announce":
			# (P2) the announcement in the mushroom house
			mode = "freecam"
			player.visible = false
			player.head = level.spawn + Vector3(0, 0.25, 0)
			player.head_basis = Basis.IDENTITY
			announcement.force = true
			announcement._open()
			_look(player.head, announcement.board.global_position + Vector3(0, 0.03, 0))
		"realload":
			# (build 119; --steamvr) REAL SCRAMBLE's files coming in (--n=42 percent, --say=offline)
			mode = "freecam"
			player.visible = false
			player.head = level.spawn + Vector3(0, 0.25, 0)
			player.head_basis = Basis.IDENTITY
			var rp: Node = load("res://scripts/real/real_pack.gd").new()
			real_gate.add_child(rp)
			real_gate.pack = rp
			rp.state = "load"
			for a in args:
				if a.begins_with("--n="):
					rp.got = int(int(a.substr(4)) * 0.01 * rp.SIZE)
				elif a.begins_with("--say="):
					rp.state = a.substr(6)
			real_gate.show_panel("load")
			real_gate._show_load()
			_look(player.head, real_gate.panel.global_position)
		"pclogin", "pclogin_code", "pclogin_in":
			# (build 119) the Quest's account on a PC: the PC's panel (--typed=K7MP
			# --say=wrong), the Quest's page with a code, the PC's page logged in
			mode = "freecam"
			player.visible = false
			player.head = level.spawn + Vector3(0, 0.25, 0)
			player.head_basis = Basis.IDENTITY
			pclogin.as_pc = 0 if shot_view == "pclogin_code" else 1
			for a in args:
				if a.begins_with("--say="):
					pclogin.state = a.substr(6)
			if shot_view == "pclogin":
				var st := pclogin.state
				pclogin.open_panel()
				for a in args:
					if a.begins_with("--typed="):
						pclogin.typed = a.substr(8)
				pclogin._say(st)
				_look(player.head, pclogin.panel.global_position)
			else:
				if shot_view == "pclogin_code":
					pclogin.code = "K7MP3XQH"
					pclogin.over_at = Time.get_ticks_msec() + 1740000
				else:
					online.guest = true
					player.pname = "BOBBY"
				settings.toggle()
				settings.select_tab(settings.built_tabs.find(pclogin.tab()))
				_look(player.head, settings.panel.global_position)
		"icon", "splash":
			# (P2) the game's icon, and the headset's splash screen (quest/tools)
			mode = "freecam"
			var ic: Node3D = load("res://tools/icon_scene.gd").new()
			add_child(ic)
			ic.build(self, shot_view == "splash")
		"og_stand":
			# the OG BADGE stand behind the spawn (as it reads on Dec 11th)
			mode = "freecam"
			og_stand.fake_now = float(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 12, "day": 11, "hour": 15, "minute": 0, "second": 0}))
			og_stand._check()
			og_stand._text()
			var sp := level.spawn
			_look(sp + Vector3(0.75, 0.05, -0.15), Vector3(sp.x, sp.y - 0.3, sp.z + OGStand.BEHIND))
		"signed_in":
			# the owner's SIGNED IN board (made-up players)
			mode = "freecam"
			roles.is_owner = true
			var st = load("res://scripts/selftest.gd").new()
			playfab.fake = st._si_worker({"AB12CD34EF56A001": 24})
			playfab.state = "in"
			playfab.worker = "https://w.example.workers.dev"
			vents._load_hall()
			vents.update(0.016, 1.0)
			_look(Vents.HALL + Vector3(0, 1.45, Vents.HALL_W * 0.5 - 1.55), Vents.HALL + Vector3(0, 1.38, Vents.HALL_W * 0.5))
		"servers_owner":
			# (V2.7.0) the owner's SERVERS board in the mod room (made-up rooms)
			mode = "freecam"
			roles.is_owner = true
			var t_now: float = net._now() + 9999.0
			net.rooms = {"a1": {"name": "PIP's room", "mode": "TAG", "st": "playing", "n": 3, "max": 8, "v": Net.my_version(), "at": t_now, "private": false},
				"b2": {"name": "MOSS's room", "mode": "HORROR", "st": "", "n": 2, "max": 8, "v": Net.my_version(), "at": t_now, "private": true},
				"c3": {"name": "NIB's room", "mode": "LAVA RISE", "st": "", "n": 1, "max": 8, "v": "1.8.0", "at": t_now, "private": false}}
			vents._load_hall()
			vents.update(0.016, 1.0)
			_look(Vents.HALL + Vector3(Vents.SV_X, 1.45, Vents.HALL_W * 0.5 - 1.25), Vents.HALL + Vector3(Vents.SV_X, 1.38, Vents.HALL_W * 0.5))
		"pickles_board", "pickles_owner":
			# the PICKLES BOARD: as Pickles (no mod rank: only it), or as the owner (next to the MOD BOARD)
			mode = "freecam"
			if shot_view == "pickles_owner":
				roles.is_owner = true
			else:
				roles.role = {}
				vents.pickles_pf = "shot".sha256_text()
				playfab.playfab_id = "shot"
			vents._load_hall()
			vents.set_item(Vents.PICKLES)
			if shot_view == "pickles_owner":
				_look(Vents.HALL + Vector3(-1.75, 1.5, 1.6), Vents.HALL + Vector3(-1.75, 1.3, -Vents.HALL_W * 0.5))
			else:
				_look(Vents.HALL + Vector3(0, 1.45, -Vents.HALL_W * 0.5 + 1.2), Vents.HALL + Vector3(0, 1.36, -Vents.HALL_W * 0.5))
		"pickles_jar", "pickles_hand":
			# the JAR OF PICKLES in someone's hand (hand: up close)
			mode = "freecam"
			var jav := RemoteAvatar.new()
			add_child(jav)
			jav.setup(level.meshes, fonts, level.phys, fx)
			jav.set_profile("PICKLES", 2, "", "", false)
			jav.set_vent_look(false, Vents.PICKLES)
			var jh := Vector3(0.5, ground_y(0.5, 15.2) + 0.95, 15.2)
			var jq := Quaternion(Vector3.UP, PI)
			var jb := Basis(jq)
			# (the hand as you'd hold a cup: little finger down, thumb up)
			var jrq := jq * Quaternion(Vector3.RIGHT, PI * 0.5)
			for k in range(6):
				jav.push_pose(100.0 + k * 0.066, {"h": jh, "hq": jq, "l": jh + jb * Vector3(-0.45, -0.3, -0.25), "lq": jq,
					"r": jh + jb * Vector3(0.38, -0.2, -0.35), "rq": jrq})
			jav.update(0.016, 100.6)
			jav.name_tag.visible = false
			jav.id_tag.visible = false
			var rh := jh + jb * Vector3(0.38, -0.2, -0.35)
			if shot_view == "pickles_hand":
				_look(rh + jb * Vector3(0.25, 0.08, -0.45), rh)
			else:
				_look(jh + jb * Vector3(1.3, 0.35, -2.0), jh + jb * Vector3(0.25, -0.05, -0.3))
		"board_front", "board_horror":
			# the main board and its buttons, straight on (or with HORROR picked)
			mode = "freecam"
			if shot_view == "board_horror":
				game.mode_idx = Game.mode_index("horror")
				ui.dirty = true
			var bp: Transform3D = ui.panel.global_transform
			_look(bp.origin + bp.basis.z * 2.5 + Vector3(0, 0.55, 0), bp.origin + Vector3(0, 0.42, 0))
		"fuzz", "fuzz_close":
			# V2.0's fuzz up close: four players in a row (one talking), waving,
			# reaching and resting (close: just the first two, nearer)
			mode = "freecam"
			var looks := [[0, "cap", 1.0], [3, "bow", 0.0], [2, "horns", 0.0], [4, "santa", 0.0]]
			var fq := Quaternion(Vector3.UP, PI)
			var fb := Basis(fq)
			var base := Vector3(-1.35, ground_y(0.0, 15.2) + 0.9, 15.2)
			for k in range(looks.size()):
				var fav := RemoteAvatar.new()
				add_child(fav)
				fav.setup(level.meshes, fonts, level.phys, fx)
				fav.set_profile(["SKY", "ROSE", "MINT", "PLUM"][k], looks[k][0], looks[k][1], "", false)
				var fh := base + Vector3(k * 0.9, 0.0, 0.0)
				var pl: Vector3
				var pr: Vector3
				match k:
					0:
						pl = fh + fb * Vector3(-0.42, 0.25, -0.12)
						pr = fh + fb * Vector3(0.45, 0.32, -0.1)
					1:
						pl = fh + fb * Vector3(-0.25, -0.15, -0.55)
						pr = fh + fb * Vector3(0.25, -0.12, -0.55)
					2:
						pl = fh + fb * Vector3(-0.38, -0.62, -0.15)
						pr = fh + fb * Vector3(0.35, 0.35, -0.3)
					_:
						pl = fh + fb * Vector3(-0.5, -0.45, 0.0)
						pr = fh + fb * Vector3(0.5, -0.45, 0.0)
				for t in range(6):
					fav.push_pose(100.0 + t * 0.066, {"h": fh, "hq": fq, "l": pl, "lq": fq, "r": pr, "rq": fq})
				if looks[k][2] > 0.0:
					fav.set_talk(1.0, 100.5)
				fav.blink_at = 1e9
				fav.update(0.016, 100.6)
				fav.id_tag.visible = false
			if shot_view == "fuzz_close":
				_look(base + Vector3(0.45, 0.12, 1.45), base + Vector3(0.45, -0.08, 0.0))
			else:
				_look(base + Vector3(1.35, 0.25, 2.7), base + Vector3(1.35, -0.12, 0.0))
		"spirit_board", "spirit_owner":
			# the SPIRITB BOARD: as spiritB (no mod rank: only it), or as the owner (right of the MOD BOARD)
			mode = "freecam"
			if shot_view == "spirit_owner":
				roles.is_owner = true
			else:
				roles.role = {}
				vents.spirit_pf = "shot".sha256_text()
				playfab.playfab_id = "shot"
			vents._load_hall()
			vents.set_item("banana_smile")
			if shot_view == "spirit_owner":
				_look(Vents.HALL + Vector3(1.0, 1.5, 1.6), Vents.HALL + Vector3(1.0, 1.3, -Vents.HALL_W * 0.5))
			else:
				_look(Vents.HALL + Vector3(0, 1.45, -Vents.HALL_W * 0.5 + 1.2), Vents.HALL + Vector3(0, 1.36, -Vents.HALL_W * 0.5))
		"special_owner", "special_fin":
			# (build 82) the SPECIAL BOARD: as the owner (everyone's special
			# things), or as FIN (only his SHARK FIN), left of the MOD BOARD
			mode = "freecam"
			if shot_view == "special_fin":
				_shot_fin()
			else:
				identity.finish()
				ui.my_id = identity.id
				Roles.test_owner_id = identity.id
				player.pname = "OWNERSHOT"
				player.owned = PackedStringArray(["owner_badge"])
				roles.load_saved()
				roles.keep_fin_things()
			vents._load_hall()
			vents.set_item(Vents.PICKLES if shot_view == "special_owner" else "")
			if shot_view == "special_fin":
				player.set_hat(Vents.SHARK_FIN)
				vents._paint_buttons()
			var sbz := -Vents.HALL_W * 0.5
			_look(Vents.HALL + Vector3(-3.5, 1.45, sbz + 1.45), Vents.HALL + Vector3(-3.5, 1.4, sbz))
		"svr_avatars":
			# (build 83) two players in VR through SteamVR: the SteamVR logo over
			# their names (over the OWNER nametag on the one wearing it)
			mode = "freecam"
			var fq2 := Quaternion(Vector3.UP, PI)
			var fb2 := Basis(fq2)
			var base2 := Vector3(-0.5, ground_y(0.0, 15.2) + 0.95, 15.2)
			for k in range(2):
				var sav := RemoteAvatar.new()
				add_child(sav)
				sav.setup(level.meshes, fonts, level.phys, fx)
				sav.set_role("", k == 0, "OWNER" if k == 0 else "", Roles.ROLE_INFO["OWNER"]["color"], k == 0)
				sav.set_profile(["BOBBY", "MOSS"][k], [0, 2][k], ["cap", "leaf"][k], "", false)
				sav.set_steamvr(true)
				var sh2 := base2 + Vector3(k * 1.1, 0.0, 0.0)
				for t in range(6):
					sav.push_pose(100.0 + t * 0.066, {"h": sh2, "hq": fq2, "l": sh2 + fb2 * Vector3(-0.42, -0.4, -0.1), "lq": fq2,
						"r": sh2 + fb2 * Vector3(0.42, -0.4, -0.1), "rq": fq2})
				sav.blink_at = 1e9
				sav.update(0.016, 100.6)
			_look(base2 + Vector3(0.55, 0.45, 2.6), base2 + Vector3(0.55, 0.25, 0.0))
		"pad64", "pad64_back", "pad64_side":
			# (build 84) Pickles' 64 CONTROLLER up close
			mode = "freecam"
			var pd := Pad64.new()
			add_child(pd)
			var pc := Vector3(0.5, ground_y(0.5, 15.2) + 1.2, 15.2)
			pd.global_transform = Transform3D(Basis(Vector3.RIGHT, -0.35), pc)
			if "--push" in args:
				pd.push = Vector2(0.8, 0.5)
				pd.a_down = true
			pd.show_input()
			match shot_view:
				"pad64":
					_look(pc + Vector3(0.0, 0.14, 0.34), pc + Vector3(0, -0.012, 0))
				"pad64_side":
					_look(pc + Vector3(-0.22, 0.10, 0.27), pc)
				_:
					_look(pc + Vector3(0.12, 0.05, -0.36), pc)
		"gift_box", "gift_box_go":
			# (build 84) FIN in his GIFT BOX (go: smacked, --at=seconds in)
			mode = "freecam"
			var g_at := 0.5
			for a in args:
				if a.begins_with("--at="):
					g_at = float(a.substr(5))
			var gh := Vector3(0.5, ground_y(0.5, 15.2) + 0.95, 15.2)
			var gq := Quaternion(Vector3.UP, PI * 0.88)
			var gb := Basis(gq)
			var gav := RemoteAvatar.new()
			add_child(gav)
			gav.setup(level.meshes, fonts, level.phys, fx)
			gav.set_role("", true, "OWNER", Roles.ROLE_INFO["OWNER"]["color"], true, true)
			gav.set_profile("FIN", 0, GiftLooks.GIFT_BOX, "", false)
			for t in range(6):
				gav.push_pose(100.0 + t * 0.066, {"h": gh, "hq": gq, "l": gh + gb * Vector3(-0.42, -0.4, -0.1), "lq": gq,
					"r": gh + gb * Vector3(0.42, -0.4, -0.1), "rq": gq})
			gav.blink_at = 1e9
			gav.update(0.016, 100.6)
			var gn: GiftLooks.Hat = gav.cap_node
			if shot_view == "gift_box_go":
				gn.smack(sfx)
			for t in range(int(g_at * 60.0)):
				gn.step(1.0 / 60.0, 5.0 + t / 60.0)
			_look(gh + Vector3(0.25, 0.45, 2.0), gh + Vector3(0, 0.22, 0))
		"fin_avatar", "fin_avatar_cap":
			# (build 82) FIN as everyone else sees him: the SHARK FIN (or his
			# DEVELOPER cap) and the OWNER nametag
			mode = "freecam"
			var fav := RemoteAvatar.new()
			add_child(fav)
			fav.setup(level.meshes, fonts, level.phys, fx)
			fav.set_role("", true, "OWNER", Roles.ROLE_INFO["OWNER"]["color"], true, true)
			fav.set_profile("FIN", 0, "role_hat" if shot_view == "fin_avatar_cap" else Vents.SHARK_FIN, "", false)
			var fh := Vector3(0.5, ground_y(0.5, 15.2) + 0.95, 15.2)
			var fq := Quaternion(Vector3.UP, PI * 0.8)
			var fb := Basis(fq)
			for k in range(6):
				fav.push_pose(100.0 + k * 0.066, {"h": fh, "hq": fq, "l": fh + fb * Vector3(-0.42, -0.4, -0.1), "lq": fq,
					"r": fh + fb * Vector3(0.42, -0.4, -0.1), "rq": fq})
			fav.blink_at = 1e9
			fav.update(0.016, 100.6)
			_look(fh + fb * Vector3(0.9, 0.3, -1.5), fh + Vector3(0, 0.08, 0))
		"banana_held", "banana_hand", "banana_hand2":
			# a banana in someone's hand (hand: up close; hand2: the plain one, from the other side)
			mode = "freecam"
			var bav := RemoteAvatar.new()
			add_child(bav)
			bav.setup(level.meshes, fonts, level.phys, fx)
			bav.set_profile("SPIRITB", 4, "", "", false)
			bav.set_vent_look(false, "banana" if shot_view == "banana_hand2" else "banana_smile")
			var bh := Vector3(0.5, ground_y(0.5, 15.2) + 0.95, 15.2)
			var bq := Quaternion(Vector3.UP, PI)
			var bb := Basis(bq)
			# (the hand as you'd hold a cup: little finger down, thumb up)
			var brq := bq * Quaternion(Vector3.RIGHT, PI * 0.5)
			for k in range(6):
				bav.push_pose(100.0 + k * 0.066, {"h": bh, "hq": bq, "l": bh + bb * Vector3(-0.45, -0.3, -0.25), "lq": bq,
					"r": bh + bb * Vector3(0.38, -0.2, -0.35), "rq": brq})
			bav.update(0.016, 100.6)
			bav.name_tag.visible = false
			bav.id_tag.visible = false
			var brh := bh + bb * Vector3(0.38, -0.2, -0.35)
			if shot_view == "banana_hand":
				_look(brh + bb * Vector3(0.25, 0.08, -0.45), brh)
			elif shot_view == "banana_hand2":
				_look(brh + bb * Vector3(-0.3, 0.1, -0.5), brh)
			else:
				_look(bh + bb * Vector3(1.3, 0.35, -2.0), bh + bb * Vector3(0.25, -0.05, -0.3))
		"vents_board":
			# the MOD BOARD up close, as the OWNER rank: KICKABLE on it, and the FLING HAMMER
			mode = "freecam"
			roles.role = {"role": "OWNER"}
			vents._load_hall()
			vents.set_kickable(true)
			vents.set_item("hammer")
			_look(Vents.HALL + Vector3(0, 1.42, -Vents.HALL_W * 0.5 + 1.3), Vents.HALL + Vector3(0, 1.36, -Vents.HALL_W * 0.5))
		"hammer":
			# the FLING HAMMER in someone's hand
			mode = "freecam"
			var hav := RemoteAvatar.new()
			add_child(hav)
			hav.setup(level.meshes, fonts, level.phys, fx)
			hav.set_profile("MOD", 4, "", "", false)
			hav.set_vent_look(false, "hammer")
			var hh := Vector3(0.5, ground_y(0.5, 15.2) + 0.95, 15.2)
			var hq := Quaternion(Vector3.UP, PI)
			var hbb := Basis(hq)
			var rq := hq * Quaternion(Vector3.RIGHT, 0.7)
			for k in range(6):
				hav.push_pose(100.0 + k * 0.066, {"h": hh, "hq": hq, "l": hh + hbb * Vector3(-0.45, -0.3, -0.25), "lq": hq,
					"r": hh + hbb * Vector3(0.42, -0.05, -0.3), "rq": rq})
			hav.update(0.016, 100.6)
			hav.name_tag.visible = false
			hav.id_tag.visible = false
			_look(hh + hbb * Vector3(1.6, 0.5, -2.2), hh + hbb * Vector3(0.3, 0.1, -0.4))
		"tv_cam":
			# what the vents TV shows, big (the camera at the spawn)
			mode = "freecam"
			var tsp: Vector3 = level.spawn
			var tf := OS.get_environment("TVCAM").split_floats(",") if OS.get_environment("TVCAM") != "" else PackedFloat64Array()
			if tf.size() == 6:
				_look(tsp + Vector3(tf[0], tf[1], tf[2]), tsp + Vector3(tf[3], tf[4], tf[5]))
			else:
				_look(tsp + Vents.TV_CAM_FROM, tsp + Vents.TV_CAM_AT)
		"death", "death_face", "death_scythe":
			# DEATH: ribs, huge tentacles, orange sparks (and a scythe)
			mode = "freecam"
			var dav := RemoteAvatar.new()
			add_child(dav)
			dav.setup(level.meshes, fonts, level.phys, fx)
			dav.set_profile("DEATH", 2, "", "", false)
			dav.set_vent_look(true, "scythe_m" if shot_view == "death_scythe" else "")
			var base := Vents.HALL + Vector3(-3.0, 0.0, 0.0) if shot_view == "death_face" else Vector3(0.5, ground_y(0.5, 15.2), 15.2)
			if shot_view == "death_face":
				vents._load_hall()
			var dh := base + Vector3(0, 0.95, 0)
			var dlook := Quaternion(Vector3.UP, PI * 0.5) if shot_view == "death_face" else Quaternion(Vector3.UP, PI)
			var dbb := Basis(dlook)
			for k in range(6):
				var hy := 0.15 if shot_view == "death_face" else -0.3
				dav.push_pose(100.0 + k * 0.066, {"h": dh, "hq": dlook, "l": dh + dbb * Vector3(-0.45, hy, -0.25), "lq": dlook,
					"r": dh + dbb * Vector3(0.45, hy + 0.1, -0.3), "rq": dlook})
			dav.update(0.016, 100.6)
			dav.name_tag.visible = false
			dav.id_tag.visible = false
			if shot_view == "death_face":
				_look(dh + dbb * Vector3(0, 0.05, -0.72), dh + Vector3(0, -0.02, 0))
			else:
				_look(dh + dbb * Vector3(1.4, 0.9, -2.6), dh + Vector3(0, 0.3, 0))
		"scare":
			# what you see when someone JUMPSCAREs you (the moment it pops up)
			mode = "freecam"
			_look(Vector3(1.5, 2.2, 19.0), Vector3(-1.0, 3.0, 4.0))
			vents.scare()
			vents.boom.stop()
		"notalone", "notalone_side":
			# the scare: the skin-colored fuzz on its hands, arms stretched as far as they go
			mode = "freecam"
			var eye2 := Vector3(0.5, ground_y(0.5, 15.4) + 1.6, 15.4)
			player.head = eye2
			player.head_basis = Basis.IDENTITY
			notalone._appear(0.0)
			if shot_view == "notalone":
				_look(eye2, notalone.spot + Vector3(0, 0.75, 0))
			else:
				_look(eye2 + Vector3(2.2, -0.3, -0.7), notalone.spot + Vector3(0, 0.8, 0))
		"players":
			# other players: one live, one sitting on its chair as a ghost, one dissolving
			net.brokers.clear()
			var t := 100.0
			var specs := [["PIP", 3, "cap", Vector3(-0.9, 0.0, 12.6)], ["MOSS", 2, "leaf", Vector3(0.5, 0.0, 12.2)], ["ZUZU", 4, "horns", Vector3(1.9, 0.0, 12.8)]]
			for i in range(specs.size()):
				var sp: Array = specs[i]
				var av := RemoteAvatar.new()
				net.avatars_root.add_child(av)
				av.setup(level.meshes, fonts, level.phys, null)
				av.set_profile(sp[0], sp[1], sp[2], "", false)
				var base: Vector3 = sp[3]
				var head := Vector3(base.x, ground_y(base.x, base.z) + 0.85, base.z)
				var look := Quaternion(Vector3.UP, PI + (0.35 if i == 0 else -0.2))
				for k in range(6):
					av.push_pose(t + k * 0.066, {"h": head, "hq": look, "l": head + Basis(look) * Vector3(-0.3, -0.45, -0.25), "lq": look,
						"r": head + Basis(look) * Vector3(0.32, -0.2 + 0.25 * float(i == 0), -0.35), "rq": look})
				av.update(0.016, t + 0.6)
				if i == 1:
					av.set_away(true, t + 1.0)
					av.update(0.016, t + 4.0)
				if i == 2:
					av.set_away(true, t + 1.0)
					av.update(0.016, t + 4.0)
					av.dissolve(t + 5.0)
					av.update(0.016, t + 5.7)
			mode = "freecam"
			_look(Vector3(0.5, ground_y(0.5, 15.4) + 1.35, 15.4), Vector3(0.5, ground_y(0.5, 12.5) + 0.65, 12.5))
		"online":
			# an online TAG round: PIP is IT, MOSS is in the wardrobe, ZUZU ate a
			# glowshroom and holds the pickaxe, and everyone is on the scoreboard
			net.brokers.clear()
			game.set_human(true)
			game.online = true
			game.humans = 4
			game.bot_count_idx = 1
			game.apply_bot_count()
			var t := 100.0
			var specs := [["PIP", 3, "cap", Vector3(-1.2, 0.0, 14.2)], ["MOSS", 2, "leaf", Vector3(0.3, 0.0, 13.6)], ["ZUZU", 4, "horns", Vector3(1.6, 0.0, 14.4)]]
			var avs := []
			for i in range(specs.size()):
				var sp: Array = specs[i]
				var av := RemoteAvatar.new()
				net.avatars_root.add_child(av)
				av.setup(level.meshes, fonts, level.phys, null)
				av.slot = i + 1
				av.set_profile(sp[0], sp[1], sp[2], "", false)
				var base: Vector3 = sp[3]
				var head := Vector3(base.x, ground_y(base.x, base.z) + 0.85, base.z)
				var look := Quaternion(Vector3.UP, 0.25 - 0.2 * i)
				for k in range(6):
					av.push_pose(t + k * 0.066, {"h": head, "hq": look, "l": head + Basis(look) * Vector3(-0.3, -0.45, -0.25), "lq": look,
						"r": head + Basis(look) * Vector3(0.32, -0.05, -0.35), "rq": look})
				av.update(0.016, t + 0.6)
				avs.append(av)
			game.remotes = avs
			game.mode_idx = 0
			game.start_countdown()
			game._apply_begin(t, avs[0], null)
			avs[1].set_away(true, t + 1.0, true)
			avs[1].update(0.016, t + 4.0)
			avs[2].tint = 1.0
			avs[2]._apply_colors()
			mining.net_grabbed(avs[2], 1)
			mining.update(0.016, t)
			ui.dirty = true
			mode = "freecam"
			_look(Vector3(0.6, 2.0, 18.6), Vector3(-0.4, 1.6, 10.0))
		"testing":
			player.owned.append("owner_badge")
			testing.set_open(true)
			testing.picked = "ritual"
			testing._paint()
			shot_view = "wrist"
			_setup_shot()
			return
		"testing_fx":
			# a few effects spawned around the spawn: ritual circle, ghost on its chair, Hollow One, peppermint
			net.brokers.clear()
			testing.clock = 100.0
			testing.spawn("ritual", Vector3(-0.5, 1.0, 9.5))
			testing.spawn("ghost", Vector3(1.6, 1.0, 12.0))
			testing.spawn("candy", Vector3(-0.2, 1.3, 12.6))
			testing.spawn("hollow", Vector3(-0.5, 1.0, 9.5))
			for s in testing.spawned:
				if s["kind"] == "ghost":
					(s["node"] as RemoteAvatar).update(0.016, 103.5)
			testing.spawned = testing.spawned.filter(func(s) -> bool: return s["kind"] != "ghost")
			mode = "freecam"
			_look(Vector3(0.4, ground_y(0.4, 15.6) + 1.7, 15.6), Vector3(0.0, ground_y(0.0, 10.5) + 0.5, 10.5))
		"budget":
			player.owned.append("owner_badge")
			budget.set_open(true)
			shot_view = "wrist"
			_setup_shot()
			return
		"wrist":
			mode = "vrsim"
			player.visible = true
			game.set_human(true)
			player.spawn_point = Vector3(2.0, 1.5, 9.0)
			player.head_local = Vector3(0, 1.6, 0)
			player.head_basis_local = Basis.IDENTITY
			player.needs_spawn = true
			var look3 := Basis.from_euler(Vector3(-0.8, 0.25, 0))
			# left wrist raised across the view like checking a watch, held the way it
			# was in the player's V1 screenshot: back of the hand (-X) toward the eyes,
			# grip -Z pointing right (toward the hand), grip +Y pointing down
			var watch := Basis(-look3.z, -look3.y, -look3.x)
			sim_step = func(t: float, _dt: float) -> void:
				if t > 0.5:
					player.head_basis_local = look3
				player.hands[0].local = Vector3(-0.05, 1.22, -0.36)
				player.hands[0].basis_local = watch
				player.hands[1].local = Vector3(0.3, 0.95, -0.3)
		_:
			mode = "attract"


func _shot_tick() -> void:
	shot_frames += 1
	var last := 45
	for a in args:
		if a.begins_with("--frames="):
			last = int(a.substr(9))
			print("frame %d at %.1f s" % [shot_frames, Time.get_ticks_msec() / 1000.0])
	if shot_frames == last:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(shot_path)
		print("saved ", shot_path)
		if Lang.now != "en" and not Lang.missing.is_empty():
			# (tools/test/langs.sh: texts there's no translation for)
			print("LANG_MISSING ", "\t".join(Lang.missing.keys().map(func(q: String) -> String: return q.c_escape())))
		if "--real" in args:
			OS.kill(OS.get_process_id()) # (tidying up takes ages without a graphics card)
		get_tree().quit()
