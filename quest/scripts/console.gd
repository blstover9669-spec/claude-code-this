class_name InGameConsole
extends Node3D
## Ingame console, for owners only (you need the OWNER badge): press X and A
## together to open a black panel on your left hand showing the game's
## console. Info is white, warnings are yellow, errors are red. It reads
## Godot's own log file, so engine messages (like a shader that failed to
## load) show up too, not just the game's.

const PANEL := Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0)), Vector3(-0.15, 0.0, 0.02))
const COLS := 50
const ROWS := 14
const PIX := 0.0003
const FONT_SIZE := 32
const ROW_STEP := 0.0135
const W := 0.315
const H := 0.25
const KEEP := 300
const POLL := 0.3
## the first look only reads the end of the log
const MAX_READ := 32768
const INFO := 0
const WARN := 1
const ERR := 2
const COLORS := [Color("#f2f2f2"), Color("#ffd43b"), Color("#ff5a52")]

var player: VRPlayer
var sfx: Sfx
var ui: GameUI
var log_path := "user://logs/godot.log"
var open := false
var panel: Node3D
var title: Label3D
var rows: Array[Label3D] = []
## [text, kind] for the last KEEP lines of the log
var entries: Array = []
var read_pos := -1
var partial := ""
var last_kind := INFO
var poll_at := 0.0
var dirty := true
var both_was := false
## the Budget and Testing menus (they share the spot on your hand)
var others: Array = []
## who may open it (main: the owner and roles allowed the test menus)
var allowed: Callable
## for the self-test: {"0": X held, "1": A held} instead of the controllers
var fake := {}


func setup(p_player: VRPlayer, p_sfx: Sfx, p_ui: GameUI, fonts: Dictionary, mono: Font) -> void:
	player = p_player
	sfx = p_sfx
	ui = p_ui
	panel = Node3D.new()
	panel.transform = PANEL
	panel.visible = false
	player.hands[0].node.add_child(panel)
	_box(Vector3(W + 0.008, H + 0.008, 0.01), Vector3(0, 0, -0.01), Color("#3a3a40"), 93)
	_box(Vector3(W, H, 0.012), Vector3(0, 0, -0.008), Color.BLACK, 94)
	_box(Vector3(W - 0.02, 0.0015, 0.002), Vector3(0, H / 2.0 - 0.034, 0.0), Color("#3a3a40"), 95)
	title = _label(fonts["bold"], 64, 0.0004, Vector3(0, H / 2.0 - 0.018, 0.002))
	title.text = "Ingame console"
	for i in range(ROWS):
		var l := _label(mono, FONT_SIZE, PIX, Vector3(-W / 2.0 + 0.012, H / 2.0 - 0.047 - i * ROW_STEP, 0.002))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		rows.append(l)


func _box(size: Vector3, pos: Vector3, color: Color, priority: int) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := Level.unshaded(color)
	# drawn over your own arms, like a HUD (the same as the ModeratorMenu)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority
	mi.material_override = m
	mi.position = pos
	mi.layers = Mirror.EYES_ONLY
	panel.add_child(mi)


func _label(font: Font, size: int, pix: float, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = size
	l.pixel_size = pix
	l.modulate = COLORS[INFO]
	l.outline_size = 0
	l.position = pos
	l.layers = Mirror.EYES_ONLY
	l.no_depth_test = true
	l.render_priority = 97
	panel.add_child(l)
	return l


func _pressed(side: int) -> bool:
	var k := str(side)
	if fake.has(k):
		return fake[k]
	var c: XRController3D = player.hands[side].controller
	return c != null and c.is_button_pressed(&"ax_button")


func update(_dt: float, now: float) -> void:
	# X (left) and A (right) together: open / close
	var both := _pressed(0) and _pressed(1)
	if both and not both_was and _allowed():
		set_open(not open)
	both_was = both
	if open:
		ModMenu.face_you(panel, player)
	if open and now >= poll_at:
		poll_at = now + POLL
		poll()
	if open and dirty:
		dirty = false
		_show()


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
	poll_at = 0.0
	sfx.click(player.head)
	player.haptic(player.hands[0], 0.4, 0.03)


## Read whatever was added to the log since last time.
func poll() -> void:
	var f := FileAccess.open(log_path, FileAccess.READ)
	if f == null:
		return
	var size := f.get_length()
	if read_pos < 0 or size < read_pos or size - read_pos > MAX_READ:
		# first look, a fresh log file, or a flood: just the end
		read_pos = maxi(0, size - MAX_READ)
		partial = ""
	if size == read_pos:
		return
	f.seek(read_pos)
	var text := partial + f.get_buffer(size - read_pos).get_string_from_utf8()
	read_pos = size
	var parts := text.split("\n")
	partial = parts[parts.size() - 1]
	for i in range(parts.size() - 1):
		add_line(parts[i])


## Godot's own harmless noise when VR starts on the Quest: it asks the headset
## for its "visibility mask" (the bit of the screen you can't see) and gets an
## empty one back. Nothing's wrong, so it isn't shown (it's still in the log).
const HIDDEN := ['Condition "array_len == 0"', "p_surface = 0 is out of bounds (mesh->surface_count = 0)"]
var skip_at := false


func add_line(t: String) -> void:
	t = t.replace("\t", "  ").replace("\r", "").strip_edges(false, true)
	var s := t.strip_edges()
	if s == "":
		return
	if skip_at and t.begins_with(" "):
		skip_at = false
		return
	skip_at = false
	for h in HIDDEN:
		if s.contains(h):
			skip_at = true
			return
	var kind := INFO
	if s.begins_with("WARNING:") or s.begins_with("USER WARNING:"):
		kind = WARN
	elif s.begins_with("ERROR:") or s.begins_with("USER ERROR:") or s.begins_with("SCRIPT ERROR:") \
			or s.begins_with("USER SCRIPT ERROR:") or s.begins_with("SHADER ERROR:"):
		kind = ERR
	elif t.begins_with(" "):
		# "   at: ..." belongs to the message above it
		kind = last_kind
	last_kind = kind
	entries.append([t, kind])
	if entries.size() > KEEP:
		entries = entries.slice(entries.size() - KEEP)
	dirty = true


## Newest lines at the bottom; long ones wrap onto the next row.
func _show() -> void:
	var lines: Array = []
	var i := entries.size() - 1
	while i >= 0 and lines.size() < ROWS:
		var t: String = entries[i][0]
		var chunks: Array = []
		while t.length() > COLS:
			chunks.append(t.substr(0, COLS))
			t = "  " + t.substr(COLS)
		chunks.append(t)
		for k in range(chunks.size() - 1, -1, -1):
			lines.push_front([chunks[k], entries[i][1]])
		i -= 1
	while lines.size() > ROWS:
		lines.pop_front()
	for r in range(ROWS):
		if r < lines.size():
			rows[r].text = lines[r][0]
			rows[r].modulate = COLORS[lines[r][1]]
		else:
			rows[r].text = ""


func _allowed() -> bool:
	return allowed.call() if allowed.is_valid() else player.owned.has("owner_badge")
