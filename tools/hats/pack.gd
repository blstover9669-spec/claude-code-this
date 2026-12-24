extends SceneTree
## The new hats (make_hats.py) as Godot meshes, with simpler copies for when
## they're far away:
##   godot --headless --path quest -s ../tools/hats/pack.gd -- RAW
## (RAW: what make_hats.py wrote, without .bin/.json)


func _init() -> void:
	var raw := OS.get_cmdline_user_args()[0]
	var f := FileAccess.open(raw + ".bin", FileAccess.READ)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/hats"))
	for h in JSON.parse_string(FileAccess.get_file_as_string(raw + ".json")):
		f.seek(int(h["at"]))
		var n := int(h["points"])
		var p := _three(f.get_buffer(n * 12).to_float32_array())
		var nr := _three(f.get_buffer(n * 12).to_float32_array())
		var c := _three(f.get_buffer(n * 12).to_float32_array())
		var q := f.get_buffer(n * 8).to_float32_array()
		var i := f.get_buffer(int(h["tris"]) * 12).to_int32_array()
		var col := PackedColorArray()
		var s := PackedVector2Array()
		for k in range(n):
			col.append(Color(c[k].x, c[k].y, c[k].z))
			s.append(Vector2(q[k * 2], q[k * 2 + 1]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = p
		arr[Mesh.ARRAY_NORMAL] = nr
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_TEX_UV] = s
		arr[Mesh.ARRAY_INDEX] = i
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
		im.generate_lods(60.0, 25.0, [])
		var m := im.get_mesh()
		m.resource_name = String(h["name"])
		var e := ResourceSaver.save(m, "res://data/hats/%s.res" % h["name"], ResourceSaver.FLAG_COMPRESS)
		var lods := PackedStringArray()
		for k in range(im.get_surface_lod_count(0)):
			lods.append(str(im.get_surface_lod_indices(0, k).size() / 3))
		print("HAT %s: %d triangles, farther away %s%s" % [h["name"], int(h["tris"]), "/".join(lods), "" if e == OK else " NOT SAVED %d" % e])
	quit()


func _three(a: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(a.size() / 3)
	for k in range(out.size()):
		out[k] = Vector3(a[k * 3], a[k * 3 + 1], a[k * 3 + 2])
	return out
