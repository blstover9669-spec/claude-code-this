class_name TestingMenu
extends Node3D
## Testing, for owners only (you need the OWNER badge): press Y and B together
## to open a black panel on your left hand listing the game's animations and
## effects. Poke one with your right hand to pick it (it turns yellow), then
## pull the right trigger to spawn it where you point. It shares the spot on
## your hand with the Ingame console and the Budget menu.

const ITEMS := [
	["ghost", "GHOST CHAIR"], ["dissolve", "DISSOLVE"], ["poof", "POOF"],
	["boing", "BOING"], ["tag", "TAG HIT"], ["spores", "SPORES"],
	["sword", "SWORD HIT"], ["fanfare", "FANFARE"], ["snow", "SNOW"],
	["hollow", "HOLLOW ONE"], ["ritual", "RITUAL"], ["candy", "CANDY CANE"],
	["notalone", "NOT ALONE"], ["seasonend", "THE ENDING"],
]
## (build 84) only the owner (their own headsets) and (build 91) PICKLES see
## this one: what happens when the Christmas countdown hits 0, to try out
const OWNER_ONLY := ["seasonend"]
const COLORS := {"ghost": "#c59bff", "dissolve": "#74c0fc", "poof": "#f1e8ff", "boing": "#ff7ab8", "tag": "#ff9f43",
	"spores": "#6dff7a", "sword": "#fff176", "fanfare": "#ffd166", "snow": "#e3f2ff", "hollow": "#8a8a96",
	"ritual": "#ff6b6b", "candy": "#ff8fa3", "notalone": "#e8b48f", "seasonend": "#74c0fc"}
const BTN_W := 0.092
const BTN_H := 0.032
const BTN_D := 0.012
const PICKED := Color("#ffd43b")
const REACH := 1.4

var main
var player: VRPlayer
var sfx: Sfx
var fx: FX
var ui: GameUI
## the Ingame console and the Budget menu (they share the spot on your hand)
var others: Array = []
## who may open it (main: the owner and roles allowed the test menus)
var allowed: Callable
var open := false
var panel: Node3D
var title: Label3D
var hint: Label3D
var buttons: Array = []
var picked := "ghost"
var both_was := false
var trig_was := false
var spawned: Array = []
## how many effects have been picked (a computer click stops reaching at one)
var presses := 0
var root: Node3D
var clock := 0.0
## for the self-test: {"0:by_button": Y, "1:by_button": B, "trigger": 0..1}
var fake := {}
var fake_poke = null


func setup(p_main) -> void:
	main = p_main
	player = main.player
	sfx = main.sfx
	fx = main.fx
	ui = main.ui
	root = Node3D.new()
	root.name = "TestingSpawns"
	main.level.add_child(root)
	var w := InGameConsole.W
	var h := InGameConsole.H
	panel = Node3D.new()
	panel.transform = InGameConsole.PANEL
	panel.visible = false
	player.hands[0].node.add_child(panel)
	_box(Vector3(w + 0.008, h + 0.008, 0.01), Vector3(0, 0, -0.01), Color("#3a3a40"), 93)
	_box(Vector3(w, h, 0.012), Vector3(0, 0, -0.008), Color.BLACK, 94)
	_box(Vector3(w - 0.02, 0.0015, 0.002), Vector3(0, h / 2.0 - 0.034, 0.0), Color("#3a3a40"), 95)
	title = _label(main.fonts["bold"], 64, 0.0004, Vector3(0, h / 2.0 - 0.018, 0.002), Color.WHITE)
	title.text = "Testing"
	hint = _label(main.fonts["bold"], 64, 0.00022, Vector3(0, -h / 2.0 + 0.017, 0.002), Color("#cbb8f0"))
	var sh := Shader.new()
	# the spawn buttons' look, drawn over your arms like the rest of the panel
	sh.code = GameUI.BTN_SHADER.replace("render_mode unshaded;", "render_mode unshaded, depth_test_disabled;").replace("\tALBEDO = to_linear(c);", "\tALBEDO = to_linear(c);\n\tALPHA = 1.0;")
	for i in range(ITEMS.size()):
		var col := i % 3
		var row := i / 3
		var pos := Vector3((col - 1) * 0.1, 0.068 - row * 0.036, 0.0)
		var mesh := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(BTN_W, BTN_H, BTN_D)
		mesh.mesh = bx
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.render_priority = 96
		mat.set_shader_parameter("size", Vector2(BTN_W, BTN_H))
		mesh.material_override = mat
		mesh.position = pos + Vector3(0, 0, BTN_D * 0.5)
		mesh.layers = Mirror.EYES_ONLY
		panel.add_child(mesh)
		var l := _label(main.fonts["bold"], 64, 0.0002, Vector3(0, 0, BTN_D * 0.5 + 0.002), Color("#2a1640"))
		l.reparent(mesh, false)
		l.position = Vector3(0, 0, BTN_D * 0.5 + 0.002)
		l.text = ITEMS[i][1]
		var tw: float = main.fonts["bold"].get_string_size(ITEMS[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		l.pixel_size = minf(BTN_H * 0.42 / 64.0, BTN_W * 0.86 / maxf(tw, 1.0))
		buttons.append({"id": ITEMS[i][0], "x": pos.x, "y": pos.y, "mesh": mesh, "mat": mat, "inside": false, "cool": 0.0})
	_paint()


func _box(size: Vector3, pos: Vector3, color: Color, priority: int) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := Level.unshaded(color)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority
	mi.material_override = m
	mi.position = pos
	mi.layers = Mirror.EYES_ONLY
	panel.add_child(mi)


func _label(font: Font, size: int, pix: float, pos: Vector3, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = size
	l.pixel_size = pix
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	l.layers = Mirror.EYES_ONLY
	l.no_depth_test = true
	l.render_priority = 97
	panel.add_child(l)
	return l


## The picked effect glows yellow; the hint says what the trigger will do.
func _paint() -> void:
	for b in buttons:
		b["mat"].set_shader_parameter("color", PICKED if b["id"] == picked else Color(COLORS[b["id"]]))
	for it in ITEMS:
		if it[0] == picked:
			hint.text = "Pull the trigger to spawn: " + it[1]


func _pressed(side: int, action: StringName) -> bool:
	var k := "%d:%s" % [side, action]
	if fake.has(k):
		return fake[k]
	var c: XRController3D = player.hands[side].controller
	return c != null and c.is_button_pressed(action)


func _trigger() -> float:
	if fake.has("trigger"):
		return fake["trigger"]
	var c: XRController3D = player.hands[1].controller
	return c.get_float(&"trigger") if c != null else 0.0


func update(dt: float, now: float) -> void:
	clock = now
	# Y (left) and B (right) together: open / close
	var both := _pressed(0, &"by_button") and _pressed(1, &"by_button")
	if both and not both_was and _allowed():
		set_open(not open)
	both_was = both
	if open:
		ModMenu.face_you(panel, player)
		_poke(now)
		var t := _trigger()
		if t > 0.6 and not trig_was:
			spawn(picked, aim_point())
		trig_was = t > 0.6 if not trig_was else t > 0.4
	_step_spawned(dt, now)


func set_open(v: bool) -> void:
	if v:
		for o in others:
			if o.open:
				o.set_open(false)
	open = v
	panel.visible = v
	ui.hide_watch = v
	for b in buttons:
		if b["id"] in OWNER_ONLY:
			(b["mesh"] as Node3D).visible = ending_ok()
	if picked in OWNER_ONLY and not ending_ok():
		picked = "ghost"
		_paint()
	if v:
		ModMenu.face_you(panel, player)
	sfx.click(player.head)
	player.haptic(player.hands[0], 0.4, 0.03)


## THE ENDING: the owner's own headsets, and (build 91) Pickles' own game.
func ending_ok() -> bool:
	return main.roles.main_owner() or (main.vents != null and main.vents.is_pickles())


func _poke(now: float) -> void:
	var hp: Vector3 = fake_poke if fake_poke != null else player.hands[1].pos
	var lp: Vector3 = panel.global_transform.affine_inverse() * hp
	for b in buttons:
		if not (b["mesh"] as Node3D).visible:
			continue
		var inside: bool = absf(lp.x - b["x"]) < BTN_W * 0.5 + 0.005 and absf(lp.y - b["y"]) < BTN_H * 0.5 + 0.005 \
			and lp.z < BTN_D + VRPlayer.HAND_R + 0.01 and lp.z > -0.06
		if inside and not b["inside"] and now > b["cool"]:
			b["cool"] = now + 0.3
			picked = b["id"]
			presses += 1
			_paint()
			sfx.click(b["mesh"].global_position)
			player.haptic(player.hands[1], 0.5, 0.04)
		b["inside"] = inside


## Where the right hand points, a little way out (stopping at anything in the way).
func aim_point() -> Vector3:
	var h = player.hands[1]
	var dir: Vector3 = (h.world_basis.orthonormalized() * Vector3(0, 0, -1)).normalized()
	var to: Vector3 = h.pos + dir * REACH
	var ph: Phys = main.level.phys
	var lst := ph.gather(h.pos.x, h.pos.y, h.pos.z, REACH + 1.0)
	var p: Vector3 = h.pos
	for i in range(28):
		var q: Vector3 = h.pos.lerp(to, float(i + 1) / 28.0)
		if ph.sdf(q.x, q.y, q.z, lst) < 0.05:
			break
		p = q
	return p


func _ground_below(p: Vector3) -> Vector3:
	var ph: Phys = main.level.phys
	var lst := ph.gather(p.x, p.y - 2.0, p.z, 4.0)
	var y := p.y + 0.3
	while y > p.y - 8.0:
		if ph.sdf(p.x, y, p.z, lst) < 0.02:
			return Vector3(p.x, y, p.z)
		y -= 0.03
	return p


# ================================================================== effects

func spawn(id: String, at: Vector3) -> void:
	var now := clock
	match id:
		"seasonend":
			if ending_ok():
				set_open(false)
				# (it ends on the new map, till you close the game: your friends
				# in the room would still be on this one)
				if main.level.map == "new":
					ui.toast("You're on the new map already", Color("#7bdff2"))
				elif main.net.in_room():
					ui.toast("Leave the room first", Color("#ff8787"))
				elif not main.xmas_end.begin(true):
					ui.toast("Not right now", Color("#ff8787"))
		"ghost", "dissolve":
			var av := _fuzz_at(_ground_below(at))
			av.set_away(true, now)
			spawned.append({"kind": id, "node": av, "t0": now})
		"poof":
			fx.burst(at, Color("#fff7ec"), 18, 2.5, 0.5)
			sfx._play3d("whoosh", at, 0.5, 1.3)
		"boing":
			fx.burst(at, Color("#ff7ab8"), 14, 3.5, 0.6)
			sfx.boing(at)
		"tag":
			fx.burst(at, Color("#ff7a2f"), 22, 4.0, 0.7)
			sfx.tag("other", at)
		"spores":
			fx.burst(at, Color("#6dff7a"), 22, 3.5, 0.8)
			sfx.tag("other", at)
		"sword":
			fx.burst(at, Color("#ffd43b"), 18, 3.0, 0.5)
			sfx._play3d("clink", at, 0.9, 1.35)
		"fanfare":
			for c in ["#ff6b6b", "#ffd166", "#6dff7a", "#74c0fc", "#c59bff"]:
				fx.burst(at + Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.4), randf_range(-0.3, 0.3)), Color(c), 12, 3.2, 0.9)
			sfx.fanfare(true)
		"snow":
			fx.burst(at + Vector3(0, 0.6, 0), Color("#ffffff"), 40, 1.1, 1.8)
			fx.burst(at + Vector3(0, 0.9, 0), Color("#e3f2ff"), 30, 0.8, 2.2)
		"hollow":
			spawned.append({"kind": "hollow", "node": _hollow_fuzz(_ground_below(at) + Vector3(0, 0.36, 0)), "t0": now, "hop": 0.0})
		"ritual":
			spawned.append({"kind": "ritual", "node": _ritual(_ground_below(at)), "t0": now})
		"candy":
			spawned.append({"kind": "candy", "node": _peppermint(at), "t0": now, "base": at})
		"notalone":
			# the "You're not alone" scare, right now (no 5 minutes alone needed)
			if main.notalone.phase == "":
				main.notalone.done = false
				main.notalone.start(now, true)


## A test fuzz standing at a spot, facing you.
func _fuzz_at(ground: Vector3) -> RemoteAvatar:
	var av := RemoteAvatar.new()
	root.add_child(av)
	av.setup(main.level.meshes, main.fonts, main.level.phys, fx)
	var hats := ["", "cap", "leaf", "horns", "bow", "tuft", "antenna"]
	av.set_profile("TEST", randi() % VRPlayer.COLORS.size(), hats[randi() % hats.size()], "", false)
	var head := ground + Vector3(0, 0.85, 0)
	var to := player.head - head
	var look := Quaternion(Vector3.UP, atan2(-to.x, -to.z))
	var b := Basis(look)
	var pose := {"h": head, "hq": look, "l": head + b * Vector3(-0.3, -0.45, -0.25), "lq": look,
		"r": head + b * Vector3(0.3, -0.45, -0.25), "rq": look}
	av.push_pose(clock - 0.2, pose)
	av.push_pose(clock, pose)
	av.update(0.0, clock + 0.1)
	return av


func _hollow_fuzz(at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = main.level.meshes["bot_body"]
	mi.material_override = Level.unshaded(Color.BLACK)
	root.add_child(mi)
	mi.global_position = at
	return mi


func _ritual(at: Vector3) -> Node3D:
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = at
	var disc := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(Hollow.RITUAL_R * 2.0, Hollow.RITUAL_R * 2.0)
	disc.mesh = pm
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = Hollow.RITUAL_SHADER
	m.shader = sh
	disc.material_override = m
	disc.position = Vector3(0, 0.04, 0)
	n.add_child(disc)
	var glow := ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = Level.RED_GLOW_SHADER
	glow.shader = gs
	for i in range(6):
		var a := TAU * i / 6.0 + 0.3
		var c := MeshInstance3D.new()
		var pr := PrismMesh.new()
		var hgt := 1.1 + 0.5 * float(i % 3)
		pr.size = Vector3(0.36, hgt, 0.36)
		c.mesh = pr
		c.material_override = glow
		var out := Vector3(cos(a), 0, sin(a))
		c.position = out * (Hollow.RITUAL_R + 0.5) + Vector3(0, hgt * 0.45, 0)
		c.rotation = Vector3(out.z * 0.35, a, -out.x * 0.35)
		n.add_child(c)
	return n


func _peppermint(at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.12
	cm.bottom_radius = 0.12
	cm.height = 0.03
	cm.radial_segments = 32
	mi.mesh = cm
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = Wardrobe.PEPPERMINT_SHADER
	m.shader = sh
	mi.material_override = m
	root.add_child(mi)
	mi.global_position = at
	return mi


func _step_spawned(dt: float, now: float) -> void:
	for s in spawned.duplicate():
		var age: float = now - float(s["t0"])
		var node: Node3D = s["node"]
		if not is_instance_valid(node):
			spawned.erase(s)
			continue
		match str(s["kind"]):
			"ghost":
				(node as RemoteAvatar).update(dt, now)
				if age > 7.0:
					(node as RemoteAvatar).poof(true)
					spawned.erase(s)
			"dissolve":
				var av := node as RemoteAvatar
				if age > 3.2 and av.dissolving < 0.0:
					av.dissolve(now, true)
				av.update(dt, now)
				if age > 6.0:
					spawned.erase(s)
			"hollow":
				# hops toward you, faster and faster, and poofs when it gets close (harmless)
				s["hop"] = float(s["hop"]) + dt * (2.2 + age)
				var to := player.body_pos - node.global_position
				to.y = 0.0
				var d := to.length()
				if d > 0.01:
					node.global_position += to / d * minf((1.4 + age * 0.6) * dt, d)
				node.position.y = _ground_below(node.global_position + Vector3(0, 0.6, 0)).y + 0.36 + absf(sin(float(s["hop"]) * PI)) * 0.4
				node.global_transform.basis = Basis(Vector3.UP, atan2(to.x, to.z))
				if d < 0.8 or age > 8.0:
					fx.burst(node.global_position, Color("#111114"), 20, 2.5, 0.6)
					node.queue_free()
					spawned.erase(s)
			"ritual":
				if age > 8.0:
					node.queue_free()
					spawned.erase(s)
			"candy":
				node.rotation.y += dt * 3.0
				node.global_position = (s["base"] as Vector3) + Vector3(0, sin(age * 3.0) * 0.06, 0)
				node.rotation.x = 0.4
				if age > 5.0:
					fx.burst(node.global_position, Color("#ff4d5e"), 14, 2.0, 0.5)
					node.queue_free()
					spawned.erase(s)


func _allowed() -> bool:
	return allowed.call() if allowed.is_valid() else player.owned.has("owner_badge")
