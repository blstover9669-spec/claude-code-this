class_name MonkBody
extends Node3D
## The Monk: the owner's own rigged model (made in Blender: a mushroom-cap
## head, a round body and two long arms), all plain gray (it has no textures).
## You turn into it with PLAYER MODEL in the Test place, and everyone in your
## room sees it. Posed from a head and two hands every frame: the body turns
## the way you look, the cap sits where your head is (tipping as you look up
## and down), and each arm bends at the elbow to reach its hand. The rig has
## no IK poles, so the elbows bend down, out and a little back, like the fuzz's.

const MODEL := "res://data/monk.fbx"
## the model comes in about 3.8 m tall: this makes it fuzz size (arms ~0.85 m)
const SCALE := 0.16
const GRAY := Color(0.6, 0.6, 0.62)
## bones: [upper arm, forearm, arm end] for the left and the right arm
const ARMS := [["Larm1", "Larm2", "Larm2_end"], ["Rarm1", "Rarm2", "Rarm2_end"]]

static var _scene: PackedScene
static var _mat: StandardMaterial3D
static var _rest_box := AABB()

var pivot: Node3D
var model: Node3D
var skel: Skeleton3D
var mesh: MeshInstance3D
## this node's space from the skeleton's
var skel_xf := Transform3D.IDENTITY
## the cap's middle, in this node's space (your head goes here)
var head_at := Vector3.ZERO
var head_bone := -1
var arms: Array = []
## (for the self-test) where each arm's end really got to, last pose
var reached := [Vector3.ZERO, Vector3.ZERO]


func _init(layers := 1) -> void:
	if _scene == null:
		_scene = load(MODEL)
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = GRAY
		_mat.roughness = 0.85
	name = "Monk"
	pivot = Node3D.new()
	add_child(pivot)
	# (the model looks along its +X; this node, like the fuzz, along +Z)
	pivot.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5).scaled(Vector3.ONE * SCALE), Vector3.ZERO)
	model = _scene.instantiate()
	pivot.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	mesh = model.find_children("*", "MeshInstance3D", true, false)[0]
	for s in range(mesh.get_surface_override_material_count()):
		mesh.set_surface_override_material(s, _mat)
	mesh.layers = layers
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the skeleton's place in this node (worked out without the scene tree)
	var chain := Transform3D.IDENTITY
	var n: Node = skel
	while n != pivot:
		chain = (n as Node3D).transform * chain
		n = n.get_parent()
	skel_xf = pivot.transform * chain
	head_bone = skel.find_bone("Head")
	var tip := skel.find_bone("Head_end")
	var hp := skel.get_bone_global_rest(head_bone).origin
	var tp := skel.get_bone_global_rest(tip).origin if tip >= 0 else hp
	head_at = skel_xf * hp.lerp(tp, 0.5)
	for names in ARMS:
		var u := skel.find_bone(names[0])
		var l := skel.find_bone(names[1])
		var e := skel.find_bone(names[2])
		var ur := skel.get_bone_global_rest(u)
		var lr := skel.get_bone_global_rest(l)
		var er := skel.get_bone_global_rest(e)
		arms.append({"upper": u, "lower": l, "parent": skel.get_bone_parent(u),
			"upper_rest": ur, "lower_rest": lr, "s": ur.origin, "e": lr.origin, "h": er.origin,
			"la": ur.origin.distance_to(lr.origin), "lb": lr.origin.distance_to(er.origin)})


## Its box standing in its rest pose (arms out), in this node's space (its
## points go through the skin's first bind: they're stored in their own space).
func rest_box() -> AABB:
	if _rest_box.size != Vector3.ZERO:
		return _rest_box
	var sk: Skin = mesh.skin
	var bone := sk.get_bind_bone(0)
	if bone < 0:
		bone = skel.find_bone(sk.get_bind_name(0))
	var to_node := skel_xf * skel.get_bone_global_rest(bone) * sk.get_bind_pose(0)
	var verts: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var box := AABB(to_node * verts[0], Vector3.ZERO)
	for v in verts:
		box = box.expand(to_node * v)
	_rest_box = box
	return box


## Where an arm's end is right now (world): 0 the left, 1 the right.
func hand_at(i: int) -> Vector3:
	var e := skel.find_bone(ARMS[i][2])
	return (global_transform * skel_xf) * skel.get_bone_global_pose(e).origin


## How far a hand can be from its shoulder (meters, as it's shown).
func reach_m() -> float:
	var a: Dictionary = arms[0]
	return (float(a["la"]) + float(a["lb"])) * skel_xf.basis.get_scale().x


## Posed from your head (where and which way) and your two hands (world).
func pose(head: Vector3, head_basis: Basis, left: Vector3, right: Vector3) -> void:
	var f := head_basis * Vector3(0, 0, -1)
	var flat := Vector2(f.x, f.z).length()
	var bb := Basis(Vector3.UP, atan2(f.x, f.z)) if flat > 1e-4 else Basis.IDENTITY
	global_transform = Transform3D(bb, head - bb * head_at)
	# the cap tips up and down with your head
	var pitch := clampf(atan2(f.y, flat) * 0.7, -0.6, 0.6)
	var hr := skel.get_bone_global_rest(head_bone)
	var parent_g := skel.get_bone_global_pose(skel.get_bone_parent(head_bone)).basis
	var tilt := Basis(Vector3(0, -1, 0), pitch) * hr.basis
	skel.set_bone_pose_rotation(head_bone, (parent_g.inverse() * tilt).get_rotation_quaternion())
	# the arms: world targets into the skeleton's space
	var to_skel := (global_transform * skel_xf).affine_inverse()
	var fwd := bb.z
	var side_x := -bb.x
	for i in range(2):
		var out := side_x * (1.0 if i == 1 else -1.0)
		var hint := to_skel.basis * (Vector3.DOWN + out * 0.6 - fwd * 0.3)
		_reach(i, to_skel * (left if i == 0 else right), hint)


## One arm to its hand: two bones bending at the elbow toward hint.
func _reach(i: int, target: Vector3, hint: Vector3) -> void:
	var a: Dictionary = arms[i]
	var s: Vector3 = a["s"]
	var la: float = a["la"]
	var lb: float = a["lb"]
	var to := target - s
	var n := to.normalized() if to.length() > 1e-6 else Vector3.DOWN
	var d := clampf(to.length(), (la + lb) * 0.05, (la + lb) * 0.999)
	var cos_a := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var m := hint - n * hint.dot(n)
	if m.length() < 1e-5:
		m = Vector3.UP.cross(n)
		if m.length() < 1e-5:
			m = Vector3.RIGHT
	m = m.normalized()
	var e := s + n * (la * cos_a) + m * (la * sqrt(1.0 - cos_a * cos_a))
	var t := s + n * d
	var e_rest: Vector3 = a["e"]
	var h_rest: Vector3 = a["h"]
	var q1 := Quaternion((e_rest - s).normalized(), (e - s).normalized())
	var upper_g := Basis(q1) * (a["upper_rest"] as Transform3D).basis
	var fore_dir := (Basis(q1) * (h_rest - e_rest)).normalized()
	var q2 := Quaternion(fore_dir, (t - e).normalized())
	var lower_g := Basis(q2) * Basis(q1) * (a["lower_rest"] as Transform3D).basis
	var parent_g := skel.get_bone_global_pose(int(a["parent"])).basis
	skel.set_bone_pose_rotation(int(a["upper"]), (parent_g.inverse() * upper_g).get_rotation_quaternion())
	skel.set_bone_pose_rotation(int(a["lower"]), (upper_g.inverse() * lower_g).get_rotation_quaternion())
	reached[i] = t
