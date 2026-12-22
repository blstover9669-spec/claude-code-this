extends SceneTree
## REAL SCRAMBLE's map maker, the last step: the meshes make_map.py wrote,
## as Godot meshes (smaller, with simpler versions for far away), all in one
## file the game loads.
## godot --headless --path quest --script ../tools/real/build_map.gd -- <in> <out.scn>


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var head: Array = JSON.parse_string(FileAccess.get_file_as_string(a[0] + ".json"))
	var bin := FileAccess.get_file_as_bytes(a[0] + ".bin")
	var root := Node3D.new()
	root.name = "RealMap"
	var tris := 0
	var kept := 0
	for e in head:
		var o: Dictionary = e["off"]
		var part := func(k: String) -> PackedByteArray: return bin.slice(int(o[k][0]), int(o[k][0]) + int(o[k][1]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _v3(part.call("p").to_float32_array())
		arr[Mesh.ARRAY_NORMAL] = _v3(part.call("n").to_float32_array())
		if bool(e["tangents"]):
			arr[Mesh.ARRAY_TANGENT] = part.call("t").to_float32_array()
		arr[Mesh.ARRAY_TEX_UV] = _v2(part.call("uv").to_float32_array())
		arr[Mesh.ARRAY_TEX_UV2] = _v2(part.call("uv2").to_float32_array())
		arr[Mesh.ARRAY_COLOR] = _col(part.call("c"))
		arr[Mesh.ARRAY_INDEX] = part.call("i").to_int32_array()
		var mat := String(e["name"]).split("_")[1]
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		if not mat in ["leaf", "plant", "metal"] and arr[Mesh.ARRAY_INDEX].size() > 600:
			im.generate_lods(25.0, 60.0, [])
			kept += im.get_surface_lod_count(0)
		var mi := MeshInstance3D.new()
		mi.name = e["name"]
		mi.mesh = im.get_mesh()
		root.add_child(mi)
		mi.owner = root
		tris += arr[Mesh.ARRAY_INDEX].size() / 3
	var ps := PackedScene.new()
	ps.pack(root)
	var err := ResourceSaver.save(ps, a[1], ResourceSaver.FLAG_COMPRESS)
	print("REAL MAP: %d meshes, %d triangles, %d simpler versions, saved %s (%.1f MB)" % [head.size(), tris, kept, error_string(err), FileAccess.get_file_as_bytes(a[1]).size() / 1e6])
	quit()


func _v3(f: PackedFloat32Array) -> PackedVector3Array:
	var v := PackedVector3Array()
	v.resize(f.size() / 3)
	for i in range(v.size()):
		v[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	return v


func _v2(f: PackedFloat32Array) -> PackedVector2Array:
	var v := PackedVector2Array()
	v.resize(f.size() / 2)
	for i in range(v.size()):
		v[i] = Vector2(f[i * 2], f[i * 2 + 1])
	return v


func _col(b: PackedByteArray) -> PackedColorArray:
	var v := PackedColorArray()
	v.resize(b.size() / 4)
	for i in range(v.size()):
		v[i] = Color(b[i * 4] / 255.0, b[i * 4 + 1] / 255.0, b[i * 4 + 2] / 255.0, b[i * 4 + 3] / 255.0)
	return v
