extends SceneTree
## Exports the player model (V2.0's fuzz: body, eyes, mouth, three-finger
## paws, arms with elbows) as a .glb for Blender (File > Import > glTF 2.0).
## Run from the repo:
##   godot --headless --path quest --script ../tools/export_fuzz_glb.gd -- OUT.glb [#rrggbb]
## The fuzz stands in a relaxed pose, facing the front (glTF +Z), its middle
## 0.4 m up. Every part is its own object. The eyes and mouth get one material
## per color (so they look right in any app); the fur is the player's color
## (sky blue unless you give one), with its light and dark kept as vertex colors.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "fuzz.glb"
	var color := Color(args[1]) if args.size() > 1 else Color("#5ec8ff")
	var m := FuzzModel.meshes()
	var root := Node3D.new()
	root.name = "Fuzz"
	var body_c := Vector3(0, 0.4, 0)
	# the body, its eyes and mouth
	var fur := _mat("Fur", color, true)
	_part(root, "Body", m["bot_body"], fur, Transform3D(Basis.IDENTITY, body_c))
	_split(root, "Eyes", m["bot_eyes"], Transform3D(Basis.IDENTITY, body_c + FuzzModel.EYES_AT),
		{"ffffff": "Eye White", "120a1c": "Pupil"})
	_split(root, "Mouth", m["fuzz_mouth"], Transform3D(Basis.IDENTITY, body_c + FuzzModel.MOUTH_AT),
		{"2a0b16": "Mouth Inside", "ff6f91": "Tongue"})
	# arms (upper arm, elbow, forearm) and paws; the fuzz faces +Z, so its
	# right side is -X
	var hand_mat := _mat("Paw", color, false)
	var arm_mat := _mat("Arm", Color(color.r * 0.8, color.g * 0.8, color.b * 0.8), false)
	for side in ["Left", "Right"]:
		var sx := 1.0 if side == "Left" else -1.0
		var shoulder := body_c + Vector3(sx * 0.25, 0.02, 0)
		var hand := body_c + Vector3(sx * 0.92, -0.2, 0.06)
		var hint := Vector3.DOWN + Vector3(sx, 0, 0) * 0.6 - Vector3(0, 0, 1) * 0.3
		var e := FuzzModel.elbow(shoulder, hand, hint)
		_part(root, side + " Upper Arm", m["player_arm"], arm_mat, FuzzModel.tube(shoulder, e, FuzzModel.UPPER))
		_part(root, side + " Elbow", m["fuzz_joint"], arm_mat, Transform3D(Basis.from_scale(Vector3.ONE * FuzzModel.ELBOW), e))
		_part(root, side + " Forearm", m["player_arm"], arm_mat, FuzzModel.tube(e, hand, FuzzModel.FORE, 0.04))
		# (paws hang with the fingers down, palms toward the body)
		var paw: Mesh = m["player_mitt_l"] if side == "Left" else m["player_mitt_r"]
		_part(root, side + " Paw", paw, hand_mat, Transform3D(Basis(Vector3.UP, PI), hand))
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, out)
	print("EXPORT_FUZZ ", out, " ", error_string(err))
	root.free()
	quit(0 if err == OK else 1)


func _mat(n: String, c: Color, vertex_colors: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = n
	mat.albedo_color = c
	mat.vertex_color_use_as_albedo = vertex_colors
	mat.roughness = 0.9
	return mat


func _part(root: Node3D, n: String, mesh: Mesh, mat: Material, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.set_surface_override_material(0, mat)
	mi.transform = xf
	root.add_child(mi)
	mi.owner = root


## A part made of a few colors: one surface (and material) per color.
func _split(root: Node3D, n: String, mesh: Mesh, xf: Transform3D, names: Dictionary) -> void:
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var groups := {}
	var tri_count := idx.size() / 3 if idx.size() > 0 else v.size() / 3
	for t in range(tri_count):
		var ids := [idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]] if idx.size() > 0 else [t * 3, t * 3 + 1, t * 3 + 2]
		var key := c[ids[0]].to_html(false)
		if not groups.has(key):
			groups[key] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		for i in ids:
			groups[key][0].append(v[i])
			groups[key][1].append(nr[i])
			groups[key][2].append(c[i])
	var am := ArrayMesh.new()
	var mats := []
	for key in groups:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = groups[key][0]
		arr[Mesh.ARRAY_NORMAL] = groups[key][1]
		arr[Mesh.ARRAY_COLOR] = groups[key][2]
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mats.append(_mat(names.get(key, n + " " + key), Color(key), false))
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = am
	for i in range(mats.size()):
		mi.set_surface_override_material(i, mats[i])
	mi.transform = xf
	root.add_child(mi)
	mi.owner = root
