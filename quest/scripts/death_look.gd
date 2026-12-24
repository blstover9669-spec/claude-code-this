class_name DeathLook
extends RefCounted
## How the vents' things look: DEATH (Entity 1: a dark fuzz with white ribs,
## huge tentacles waving on its back and orange sparks coming off it), the
## scythes (small and medium) and the JUMPSCARE picture you hold.

const BODY := Color("#2a2326")
const BONE := Color("#efe6d2")
const TENTACLE := Color("#3b1d22")
const EMBER := Color("#ff8a1f")
const TENTACLES := 6
const SEGS := 9
## each tentacle (meters): HUGE next to a fuzz
const LEN := 2.2
## body radius (the fuzz's ball)
const R := 0.36
## scythe sizes: handle length, blade length
const SCYTHES := {"scythe_s": [0.75, 0.42], "scythe_m": [1.15, 0.7]}
const SCARE_PIC := "res://data/jumpscare.png"


## Ribs, tentacles and sparks onto a fuzz body (its +Z is the front).
static func build(parent: Node3D, layers := 1) -> Node3D:
	var root := Node3D.new()
	root.name = "Death"
	parent.add_child(root)
	var bone := Level.lambert(BONE)
	bone.emission_enabled = true
	bone.emission = BONE * 0.25
	# the ribs: rings around the body under its mouth, and a breastbone
	for i in range(4):
		var y := -0.15 - i * 0.05
		var r := sqrt(maxf(0.0, R * R - y * y)) + 0.022
		var t := TorusMesh.new()
		t.inner_radius = r - 0.013
		t.outer_radius = r + 0.013
		t.rings = 28
		t.ring_segments = 5
		root.add_child(_mi(t, bone, Vector3(0, y, 0), layers))
	var sb := BoxMesh.new()
	sb.size = Vector3(0.04, 0.2, 0.03)
	root.add_child(_mi(sb, bone, Vector3(0, -0.22, sqrt(R * R - 0.22 * 0.22) + 0.02), layers))
	# the tentacles: chains of pieces, thick at the back, thin at the tips
	var tmat := Level.lambert(TENTACLE)
	tmat.emission_enabled = true
	tmat.emission = EMBER * 0.08
	var tents := []
	for k in range(TENTACLES):
		var segs := []
		for j in range(SEGS):
			var c := CapsuleMesh.new()
			var rad := lerpf(0.075, 0.018, float(j) / (SEGS - 1))
			c.radius = rad
			c.height = LEN / SEGS + rad * 2.0
			c.radial_segments = 6
			c.rings = 2
			var mi := _mi(c, tmat, Vector3.ZERO, layers)
			root.add_child(mi)
			segs.append(mi)
		tents.append(segs)
	root.set_meta("tents", tents)
	# orange sparks all around it
	var p := CPUParticles3D.new()
	p.amount = 26
	p.lifetime = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.45
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.6
	p.gravity = Vector3(0, 0.35, 0)
	var pm := SphereMesh.new()
	pm.radius = 0.014
	pm.height = 0.028
	pm.radial_segments = 4
	pm.rings = 2
	pm.material = Level.unshaded(EMBER)
	p.mesh = pm
	p.layers = layers
	root.add_child(p)
	animate(root, 0.0)
	return root


static func _mi(mesh: Mesh, mat: Material, pos: Vector3, layers: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.layers = layers
	return mi


## Wave the tentacles (t: seconds). They grow from the back, fan out and up.
static func animate(root: Node3D, t: float) -> void:
	var tents: Array = root.get_meta("tents", [])
	var seg_len := LEN / SEGS
	for k in range(tents.size()):
		var segs: Array = tents[k]
		var ang := (float(k) / (tents.size() - 1) - 0.5) * 2.6
		var p := Vector3(sin(ang) * 0.17, 0.06 + cos(ang * 1.4) * 0.07, -R + 0.04)
		var dir := Vector3(sin(ang) * 0.85, 0.5, -0.65).normalized()
		for j in range(segs.size()):
			var f := float(j) / segs.size()
			var w := sin(t * 2.1 + k * 1.3 + j * 0.55) * 0.55 * f
			var w2 := cos(t * 1.6 + k * 0.9 + j * 0.45) * 0.4 * f
			var d := (dir + Vector3(cos(ang) * w, w2 + 0.09 * j, sin(ang) * w * 0.5)).normalized()
			(segs[j] as MeshInstance3D).transform = Transform3D(Basis(Quaternion(Vector3.UP, d)), p + d * seg_len * 0.5)
			p += d * seg_len
			dir = d


## DEATH's hands: white bone claws curling out of the (dark) hand, four per
## hand; the fingers point along the hand's -Z.
static func claws(hand: Node3D, layers := 1) -> Node3D:
	var root := Node3D.new()
	root.name = "Claws"
	hand.add_child(root)
	var bone := Level.lambert(BONE)
	bone.emission_enabled = true
	bone.emission = BONE * 0.25
	for i in range(4):
		var x := -0.033 + i * 0.022
		var b1 := BoxMesh.new()
		b1.size = Vector3(0.013, 0.013, 0.075)
		var m1 := _mi(b1, bone, Vector3(x, -0.012, -0.09), layers)
		m1.basis = Basis(Vector3.RIGHT, -0.25)
		root.add_child(m1)
		var b2 := BoxMesh.new()
		b2.size = Vector3(0.009, 0.009, 0.055)
		var m2 := _mi(b2, bone, Vector3(x, -0.04, -0.14), layers)
		m2.basis = Basis(Vector3.RIGHT, -0.75)
		root.add_child(m2)
	return root


## A scythe for the right hand (held like the sword: along the hand's -Z):
## a wooden handle and a curved blade with a glowing orange edge.
static func scythe(id: String) -> Node3D:
	var sz: Array = SCYTHES.get(id, SCYTHES["scythe_s"])
	var hl: float = sz[0]
	var bl: float = sz[1]
	var root := Node3D.new()
	root.name = "Scythe"
	var wood := Level.lambert(Color("#5b3a22"))
	var steel := Level.lambert(Color("#c9ced6"))
	steel.emission_enabled = true
	steel.emission = Color("#c9ced6") * 0.2
	var edge := Level.unshaded(EMBER)
	var hb := BoxMesh.new()
	hb.size = Vector3(0.035, 0.035, hl)
	root.add_child(_mi(hb, wood, Vector3(0, 0, 0.12 - hl * 0.5), 1))
	# the blade: a curve of pieces off the far end of the handle
	var tip := Vector3(0, 0, 0.12 - hl)
	var pieces := 5
	var at := tip
	var blades := []
	for i in range(pieces):
		var a := -0.25 + i * 0.32
		var d := Vector3(cos(a), 0, -sin(a) * 0.6).normalized()
		var piece_len := bl / pieces
		var b := BoxMesh.new()
		b.size = Vector3(piece_len + 0.01, 0.012, 0.07 - i * 0.008)
		var mi := _mi(b, steel, at + d * piece_len * 0.5, 1)
		mi.basis = Basis(Vector3.UP, atan2(-d.z, d.x))
		root.add_child(mi)
		var e := BoxMesh.new()
		e.size = Vector3(piece_len + 0.01, 0.014, 0.012)
		var em := _mi(e, edge, at + d * piece_len * 0.5 + Vector3(0, 0, 0.035 - i * 0.004), 1)
		em.basis = mi.basis
		root.add_child(em)
		blades.append(at + d * piece_len * 0.5)
		at += d * piece_len
	root.set_meta("blade", blades)
	return root


## The FLING HAMMER for the right hand (held like the sword: along the hand's
## -Z): a wooden handle and a big steel head with purple bands. Its head's
## middle is kept (meta "head") for hitting things.
static func hammer() -> Node3D:
	var root := Node3D.new()
	root.name = "Hammer"
	var wood := Level.lambert(Color("#5b3a22"))
	var steel := Level.lambert(Color("#8d939b"))
	var band := Level.unshaded(Color("#c59bff"))
	var hl := 0.62
	var hb := BoxMesh.new()
	hb.size = Vector3(0.04, 0.04, hl)
	root.add_child(_mi(hb, wood, Vector3(0, 0, 0.1 - hl * 0.5), 1))
	var head := Vector3(0, 0, 0.1 - hl)
	var hm := BoxMesh.new()
	hm.size = Vector3(0.28, 0.14, 0.14)
	root.add_child(_mi(hm, steel, head, 1))
	for sx in [-1.0, 1.0]:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.03, 0.15, 0.15)
		root.add_child(_mi(bm, band, head + Vector3(sx * 0.075, 0, 0), 1))
	root.set_meta("head", head)
	return root


## Pickles' jar of pickles (made from the model, without its pictures): the
## glass, four pickles, the lid with its writing, and the bottom.
const PICKLE_JAR := "res://data/pickles_jar.res"
const PICKLE_PARTS := {"Glass": "glass", "top": "lid", "under": "bottom"}
## the model's two pictures: the pickles' bumpy skin, and frosted glass
const PICKLE_SKIN := "res://data/pickle_skin.jpg"
const PICKLE_GLASS := "res://data/pickle_glass.jpg"


## Held in the right hand like a cup: standing along the hand's -Z (from the
## little finger to the thumb), against the palm (the hand's -X), so your hand
## is on its side; 20 cm tall.
const JAR_GRIP := 0.085
static func pickle_jar() -> Node3D:
	var root := Node3D.new()
	root.name = "PickleJar"
	var mi := MeshInstance3D.new()
	var mesh: ArrayMesh = load(PICKLE_JAR)
	mi.mesh = mesh
	var glass := Level.lambert(Color(1, 1, 1, 0.42))
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_texture = MissingTexture.of(PICKLE_GLASS)
	# (a little greener than the picture, which the frosted glass washes out)
	var pickle := Level.lambert(Color(0.72, 0.95, 0.5))
	pickle.albedo_texture = MissingTexture.of(PICKLE_SKIN)
	var mats := {"glass": glass, "lid": Level.lambert(Color("#a7adb5")), "bottom": Level.lambert(Color("#7a7529")),
		"pickle": pickle, "ink": Level.lambert(Color("#2a8c12"))}
	for i in range(mesh.get_surface_count()):
		var part := mesh.surface_get_name(i)
		var kind: String = PICKLE_PARTS.get(part, "pickle" if part.begins_with("Sphere") else ("ink" if part.begins_with("Text") else "lid"))
		mi.set_surface_override_material(i, mats[kind])
	# (the jar's up is the hand's -Z)
	mi.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	mi.position = Vector3(-JAR_GRIP, 0, 0)
	root.add_child(mi)
	return root


## spiritB's bananas (from the two Prisma3D models: boxes, one surface per
## color). THE BANANA, and the SMILING BANANA (with a zigzag mouth).
const BANANA_MODELS := {"banana": "res://data/banana.res", "banana_smile": "res://data/banana_smile.res"}
const BANANA_COLORS := {"dark": Color(0.21, 0.21, 0.21), "yellow": Color(0.945, 0.769, 0.055),
	"red": Color(0.906, 0.298, 0.235), "white": Color(0.925, 0.941, 0.945), "stem": Color(0.6, 0.253, 0.0)}
## Held in the right hand like the jar: standing along the hand's -Z, against
## the palm, looking the way you face; 22 cm tall.
const BANANA_GRIP := 0.06
static func banana(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Banana"
	var mi := MeshInstance3D.new()
	var mesh: ArrayMesh = load(BANANA_MODELS.get(id, BANANA_MODELS["banana"]))
	mi.mesh = mesh
	for i in range(mesh.get_surface_count()):
		mi.set_surface_override_material(i, Level.lambert(BANANA_COLORS.get(mesh.surface_get_name(i), Color.WHITE)))
	# (its up is the hand's -Z, like the jar)
	mi.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	mi.position = Vector3(-BANANA_GRIP, 0, 0)
	root.add_child(mi)
	return root


## The JUMPSCARE picture, flat on the back of your hand.
static func scare_card() -> Node3D:
	var root := Node3D.new()
	root.name = "ScareCard"
	var q := QuadMesh.new()
	q.size = Vector2(0.15, 0.2)
	var m := Level.unshaded(Color.WHITE)
	m.albedo_texture = MissingTexture.of(SCARE_PIC)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := _mi(q, m, Vector3(0, 0.06, 0.02), 1)
	# flat over the back of the hand, the picture's top toward the fingers
	mi.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	root.add_child(mi)
	return root


## Where a held thing hits (world): the scythe's blade pieces, or the hand.
static func hit_points(item: Node3D, hand_pos: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if item == null or not item.visible:
		return out
	if item.has_meta("blade"):
		for p in item.get_meta("blade"):
			out.append(item.global_transform * (p as Vector3))
	else:
		out.append(hand_pos)
	return out
