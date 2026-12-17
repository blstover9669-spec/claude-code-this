class_name BudgetMenu
extends Node3D
## Budget menu, for owners only (you need the OWNER badge): press A and Y
## together to open a black panel on your left hand showing how much of the
## headset's budget the game is using: frame rate, time spent running the
## game's code, draw calls, triangles and memory. Each bar is green when it's
## fine, yellow when it's getting close and red when it's over. It shares the
## spot on your hand with the Ingame console, so opening one closes the other.

const FONT_SIZE := 36
const PIX := 0.0003
const ROW_STEP := 0.0245
const BAR_X := 0.035
const BAR_W := 0.108
const BAR_H := 0.011
const REFRESH := 0.5
## rules of thumb for a standalone Quest app, per frame
const DRAW_BUDGET := 300.0
const TRI_BUDGET := 1000000.0
## chosen budgets (the Quest 3S has 8 GB of memory, shared with the system)
const MEM_BUDGET_MB := 2048.0
const VRAM_BUDGET_MB := 1024.0
const GREEN := Color("#5ee07a")
const YELLOW := Color("#ffd43b")
const RED := Color("#ff5a52")
const ROW_NAMES := ["FPS", "Game code", "Draw calls", "Triangles", "Memory", "Video mem", "Objects", "Nodes"]

var player: VRPlayer
var sfx: Sfx
var ui: GameUI
## the Ingame console and the Testing menu (they share the spot on your hand)
var others: Array = []
## who may open it (main: the owner and roles allowed the test menus)
var allowed: Callable
var open := false
var panel: Node3D
var title: Label3D
var labels: Array[Label3D] = []
var bars: Array[MeshInstance3D] = []
var bar_backs: Array[MeshInstance3D] = []
var bar_mats: Array[StandardMaterial3D] = []
## per row: how much of its budget is used (-1: no bar), for the self-test
var fractions: Array = []
var refresh_at := 0.0
var both_was := false
## for the self-test: {"1:ax_button": A held, "0:by_button": Y held}
var fake := {}


func setup(p_player: VRPlayer, p_sfx: Sfx, p_ui: GameUI, fonts: Dictionary, mono: Font) -> void:
	player = p_player
	sfx = p_sfx
	ui = p_ui
	var w := InGameConsole.W
	var h := InGameConsole.H
	panel = Node3D.new()
	panel.transform = InGameConsole.PANEL
	panel.visible = false
	player.hands[0].node.add_child(panel)
	_box(Vector3(w + 0.008, h + 0.008, 0.01), Vector3(0, 0, -0.01), Color("#3a3a40"), 93)
	_box(Vector3(w, h, 0.012), Vector3(0, 0, -0.008), Color.BLACK, 94)
	_box(Vector3(w - 0.02, 0.0015, 0.002), Vector3(0, h / 2.0 - 0.034, 0.0), Color("#3a3a40"), 95)
	title = _label(fonts["bold"], 64, 0.0004, Vector3(0, h / 2.0 - 0.018, 0.002))
	title.text = "Budget"
	for i in range(ROW_NAMES.size()):
		var y := h / 2.0 - 0.052 - i * ROW_STEP
		var l := _label(mono, FONT_SIZE, PIX, Vector3(-w / 2.0 + 0.012, y, 0.002))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.text = ROW_NAMES[i]
		labels.append(l)
		var back := _box(Vector3(BAR_W, BAR_H, 0.002), Vector3(BAR_X + BAR_W / 2.0, y, 0.0), Color("#26262c"), 95)
		bar_backs.append(back)
		var fill := _box(Vector3(1, BAR_H, 0.002), Vector3(BAR_X, y, 0.001), GREEN, 96)
		fill.scale.x = 0.0005
		bars.append(fill)
		bar_mats.append(fill.material_override)
		fractions.append(-1.0)


func _box(size: Vector3, pos: Vector3, color: Color, priority: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := Level.unshaded(color)
	# drawn over your own arms, like a HUD (the same as the console)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority
	mi.material_override = m
	mi.position = pos
	mi.layers = Mirror.EYES_ONLY
	panel.add_child(mi)
	return mi


func _label(font: Font, size: int, pix: float, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = size
	l.pixel_size = pix
	l.outline_size = 0
	l.position = pos
	l.layers = Mirror.EYES_ONLY
	l.no_depth_test = true
	l.render_priority = 97
	panel.add_child(l)
	return l


func _pressed(side: int, action: StringName) -> bool:
	var k := "%d:%s" % [side, action]
	if fake.has(k):
		return fake[k]
	var c: XRController3D = player.hands[side].controller
	return c != null and c.is_button_pressed(action)


func update(_dt: float, now: float) -> void:
	# A (right) and Y (left) together: open / close
	var both := _pressed(1, &"ax_button") and _pressed(0, &"by_button")
	if both and not both_was and _allowed():
		set_open(not open)
	both_was = both
	if open:
		ModMenu.face_you(panel, player)
	if open and now >= refresh_at:
		refresh_at = now + REFRESH
		refresh()


func set_open(v: bool) -> void:
	if v:
		for o in others:
			if o.open:
				o.set_open(false)
	open = v
	panel.visible = v
	ui.hide_watch = v
	if v:
		ModMenu.face_you(panel, player)
	refresh_at = 0.0
	sfx.click(player.head)
	player.haptic(player.hands[0], 0.4, 0.03)


func refresh() -> void:
	var target := _target_fps()
	var fps := Engine.get_frames_per_second()
	var frame_ms := 1000.0 / target
	var code_ms := (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	_row(0, "%d / %d" % [roundi(fps), roundi(target)], fps / target, true)
	_row(1, "%.1f/%.1f ms" % [code_ms, frame_ms], code_ms / frame_ms, false)
	_row(2, "%d / %d" % [roundi(draws), roundi(DRAW_BUDGET)], draws / DRAW_BUDGET, false)
	_row(3, "%s / %s" % [short(tris), short(TRI_BUDGET)], tris / TRI_BUDGET, false)
	_row(4, "%d/%d MB" % [roundi(mem), roundi(MEM_BUDGET_MB)], mem / MEM_BUDGET_MB, false)
	_row(5, "%d/%d MB" % [roundi(vram), roundi(VRAM_BUDGET_MB)], vram / VRAM_BUDGET_MB, false)
	_row(6, "%d" % roundi(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)), -1.0, false)
	_row(7, "%d" % roundi(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), -1.0, false)


## frac: how much of the budget is used (-1: just a number, no bar)
func _row(i: int, value: String, frac: float, higher_is_better: bool) -> void:
	labels[i].text = "%-11s%s" % [ROW_NAMES[i], value]
	fractions[i] = frac
	var has_bar := frac >= 0.0
	bars[i].visible = has_bar
	bar_backs[i].visible = has_bar
	if not has_bar:
		return
	var f := clampf(frac, 0.0, 1.0)
	bars[i].scale.x = maxf(f * BAR_W, 0.0005)
	bars[i].position.x = BAR_X + f * BAR_W / 2.0
	bar_mats[i].albedo_color = color_for(frac, higher_is_better)


## Green when it's fine, yellow when it's getting close, red when it's over
## (for the frame rate, higher is better).
static func color_for(frac: float, higher_is_better: bool) -> Color:
	if higher_is_better:
		return GREEN if frac >= 0.95 else (YELLOW if frac >= 0.8 else RED)
	return GREEN if frac < 0.6 else (YELLOW if frac < 0.9 else RED)


static func short(n: float) -> String:
	if n >= 1000000.0:
		return "%.1fM" % (n / 1000000.0)
	if n >= 1000.0:
		return "%dk" % roundi(n / 1000.0)
	return str(roundi(n))


## The headset's refresh rate (72 Hz until OpenXR or WebXR says otherwise).
func _target_fps() -> float:
	var xr := XRServer.primary_interface
	if xr:
		# OpenXR (the app) and WebXR (the web) both have this; the web has no OpenXR class
		var r = xr.get("display_refresh_rate")
		if r != null and float(r) > 1.0:
			return float(r)
	return 72.0


func _allowed() -> bool:
	return allowed.call() if allowed.is_valid() else player.owned.has("owner_badge")
