extends SceneTree
## Turns the raw meshes build.mjs wrote into the ones the game loads:
## quest/data/map2/<name>.res (packed small, loads at once).
##   godot --headless --path quest -s ../tools/map2/pack.gd -- <work dir>

func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var head: Array = JSON.parse_string(FileAccess.get_file_as_string(dir + "/raw.json"))
	var bytes := FileAccess.get_file_as_bytes(dir + "/raw.bin")
	# (which texture, in how see-through the color is: only the SteamVR copy's
	# look reads that)
	var cls := FileAccess.get_file_as_bytes(dir + "/raw_cls.bin")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/map2"))
	for h in head:
		var n := int(h["n"])
		var off := int(h["off"])
		var p := bytes.slice(off, off + n * 12).to_float32_array()
		var m := bytes.slice(off + n * 12, off + n * 24).to_float32_array()
		var c := bytes.slice(off + n * 24, off + n * 36).to_float32_array()
		var v := PackedVector3Array()
		var nn := PackedVector3Array()
		var cc := PackedColorArray()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var water := String(h["name"]) == "flow"
		var solid := String(h["name"]) == "solid"
		for i in range(n):
			var j := i * 3
			v.append(Vector3(p[j], p[j + 1], p[j + 2]))
			nn.append(Vector3(m[j], m[j + 1], m[j + 2]))
			if water:
				# (across it, how far along in meters, what kind of water)
				uv.append(Vector2(c[j], c[j + 1]))
				uv2.append(Vector2(c[j + 2], 0.0))
			else:
				cc.append(Color(c[j], c[j + 1], c[j + 2], 0.5 + (float(mini(cls[i / 3], 15)) + 0.5) / 64.0 if solid else 1.0))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		if water:
			arr[Mesh.ARRAY_TEX_UV] = uv
			arr[Mesh.ARRAY_TEX_UV2] = uv2
		else:
			arr[Mesh.ARRAY_COLOR] = cc
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, 0 if water else Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		var path := "res://data/map2/%s.res" % h["name"]
		var err := ResourceSaver.save(am, path, ResourceSaver.FLAG_COMPRESS)
		print("%s: %d triangles, %d KB (%s)" % [path, n / 3, FileAccess.get_file_as_bytes(path).size() / 1024, error_string(err)])
	# (build 94) the water's little picture (Pool: how deep it is, how far along
	# the stream and across it, how far from the shore)
	var ws: Array = JSON.parse_string(FileAccess.get_file_as_string(dir + "/raw_water.json"))
	var wi := Image.create_from_data(int(ws[0]), int(ws[1]), false, Image.FORMAT_RGBAF, FileAccess.get_file_as_bytes(dir + "/raw_water.bin"))
	wi.convert(Image.FORMAT_RGBAH)
	print("res://data/map2/water_map.res: %s (%s)" % [wi.get_size(), error_string(ResourceSaver.save(wi, "res://data/map2/water_map.res", ResourceSaver.FLAG_COMPRESS))])
	# (build 90) where the lamps' light falls (Level.read_lamps reads it)
	var lb := FileAccess.get_file_as_bytes(dir + "/raw_light.bin")
	var lp := "res://data/map2/light.bin"
	var lf := FileAccess.open_compressed(lp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	lf.store_buffer(lb)
	lf.close()
	print("%s: %d KB" % [lp, FileAccess.get_file_as_bytes(lp).size() / 1024])
	quit()
