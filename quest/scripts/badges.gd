class_name Badges
extends RefCounted
## Face badges: a little sign worn on your fuzz's forehead, seen in mirrors.
##   xmas_badge  - "Played in christmas update", letters red, white, red...
##                 (given for playing during the Christmas season)
##   owner_badge - "OWNER" in gold
##   og_badge    - "OG" in gold and orange (free from the stand behind the
##                 spawn, until Dec 13 12:00 PM)
## Built mirror-written when worn, so the text reads right in a mirror.

const INFO := {
	"xmas_badge": {"text": "Played in\nchristmas update", "bg": Color("#0f5132"), "rim": Color("#f8f9fa"), "ink": [Color("#ff3b3b"), Color("#ffffff")]},
	"owner_badge": {"text": "OWNER", "bg": Color("#0b0b0f"), "rim": Color("#ffd43b"), "ink": [Color("#ffd43b"), Color("#ffd43b")]},
	"og_badge": {"text": "OG", "bg": Color("#1a1033"), "rim": Color("#ff9f43"), "ink": [Color("#ffd166"), Color("#ff9f43")]},
}
const LETTER_H := 0.042
## your role's badge ("role_badge"): its name in the role's color
## ({"text", "color"}, set when your role is loaded)
static var role_badge := {}
## (build 91) the new map's cap (the roles' caps are made of it there)
static var new_cap: Mesh


## A role's badge: its name in its color, on black (like the OWNER badge).
static func role_info(text: String, color: Color) -> Dictionary:
	return {"text": text, "bg": Color("#0b0b0f"), "rim": color, "ink": [color, color]}


static func has(id: String) -> bool:
	return INFO.has(id) or (id == "role_badge" and not role_badge.is_empty())


static func make(id: String, font: Font, mirrored: bool, layers := 1) -> Node3D:
	if id == "role_badge":
		return make_info(role_info(str(role_badge.get("text", "ROLE")), role_badge.get("color", Color.WHITE)), font, mirrored, layers)
	return make_info(INFO[id], font, mirrored, layers)


## A cap in a role's color with its badge words on the front (a Content
## Creator's: CC), sitting on a fuzz's head (in its body's space). Mirrored:
## written backwards, so it reads right in a mirror.
static func role_cap(text: String, color: Color, font: Font, mirrored: bool, layers := 1) -> Node3D:
	if new_cap != null:
		return _new_role_cap(text, color, font, mirrored, layers)
	var root := Node3D.new()
	root.name = "RoleCap"
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	dome.mesh = sm
	dome.scale = Vector3(1.0, 0.62, 1.0)
	dome.position = Vector3(0, 0.33, 0)
	dome.material_override = Level.lambert(color)
	dome.layers = layers
	root.add_child(dome)
	var brim := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.14
	cm.bottom_radius = 0.14
	cm.height = 0.016
	brim.mesh = cm
	brim.scale = Vector3(1.0, 1.0, 0.9)
	brim.position = Vector3(0, 0.335, 0.2)
	brim.rotation.x = 0.12
	brim.material_override = Level.lambert(color.darkened(0.25))
	brim.layers = layers
	root.add_child(brim)
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 64
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x if font else 64.0
	l.pixel_size = minf(0.0011, 0.2 / maxf(tw, 1.0))
	l.modulate = Color.WHITE
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.6)
	l.position = Vector3(0, 0.39, 0.187)
	l.rotation.x = -0.35
	if mirrored:
		l.scale.x = -1.0
	l.layers = layers
	root.add_child(l)
	return root


## (build 91) The new map's: a real baseball cap (tools/hats), with the words
## going round its front.
const CAP_Y := 0.325
const CAP_R := 0.342
const CAP_LEAN := 0.4


static func _new_role_cap(text: String, color: Color, font: Font, mirrored: bool, layers: int) -> Node3D:
	var root := Node3D.new()
	root.name = "RoleCap"
	var m := MeshInstance3D.new()
	m.mesh = new_cap
	m.material_override = Level.hat_mat(color)
	m.layers = layers
	root.add_child(m)
	if font == null or text == "":
		return root
	var words := Node3D.new()
	words.name = "Words"
	if mirrored:
		words.scale.x = -1.0
	root.add_child(words)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	var px := minf(0.0015, 0.37 / maxf(tw, 1.0))
	var x := -tw * px * 0.5
	for ch in text:
		var adv := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * px
		if ch != " ":
			var a := (x + adv * 0.5) / CAP_R
			var l := Label3D.new()
			l.text = ch
			l.font = font
			l.font_size = 64
			l.pixel_size = px
			l.modulate = Color.WHITE
			l.outline_size = 12
			l.outline_modulate = Color(0.08, 0.05, 0.16, 0.85)
			l.layers = layers
			l.transform = Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -CAP_LEAN), Vector3(sin(a) * CAP_R, CAP_Y, cos(a) * CAP_R))
			words.add_child(l)
		x += adv
	return root


static func make_info(info: Dictionary, font: Font, mirrored: bool, layers := 1) -> Node3D:
	var lines: PackedStringArray = String(info["text"]).split("\n")
	var root := Node3D.new()
	var px := LETTER_H / 64.0
	var width := 0.0
	for line in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * px)
	var w := width + 0.028
	var line_h := LETTER_H * 1.15
	var h := lines.size() * line_h + LETTER_H * 0.5
	for part in [[Vector3(w + 0.008, h + 0.008, 0.004), -0.003, info["rim"]], [Vector3(w, h, 0.004), 0.0, info["bg"]]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		mi.mesh = bm
		mi.position.z = part[1]
		mi.material_override = Level.unshaded(part[2])
		mi.layers = layers
		root.add_child(mi)
	var letters := Node3D.new()
	letters.position.z = 0.0025
	if mirrored:
		letters.scale.x = -1.0
	root.add_child(letters)
	var k := 0
	for li in range(lines.size()):
		var line: String = lines[li]
		var x := -font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * px * 0.5
		var y := ((lines.size() - 1) * 0.5 - li) * line_h
		for i in range(line.length()):
			var ch := line[i]
			var adv := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * px
			if ch != " ":
				var l := Label3D.new()
				l.text = ch
				l.font = font
				l.font_size = 64
				l.pixel_size = px
				l.modulate = info["ink"][k % 2]
				l.outline_size = 0
				l.position = Vector3(x + adv * 0.5, y, 0)
				l.layers = layers
				l.double_sided = true
				letters.add_child(l)
				k += 1
			x += adv
	return root
