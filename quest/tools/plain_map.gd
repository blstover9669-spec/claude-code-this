extends SceneTree
## The real map, saved without squeezing (tools/real_pack.sh squeezes it better),
## and read back: it has to be exactly the same.
##   godot --headless --path quest --script res://tools/plain_map.gd -- OUT.scn


func _init() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var a: PackedScene = load("res://data/real/map2.scn")
	var ok := ResourceSaver.save(a, out, 0) == OK
	var b: PackedScene = ResourceLoader.load(out, "", ResourceLoader.CACHE_MODE_IGNORE)
	var x := _sum(a.instantiate())
	var y := _sum(b.instantiate())
	print("PLAIN_MAP ", "same" if ok and x == y and x[1] > 0 else "DIFFERENT", " ", x, " ", y)
	quit()


## How many nodes and pieces, and a fingerprint of every shape in it.
func _sum(n: Node) -> Array:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	var c := [0, 0]
	_walk(n, h, c)
	n.free()
	return [c[0], c[1], h.finish().hex_encode().left(24)]


func _walk(n: Node, h: HashingContext, c: Array) -> void:
	c[0] += 1
	h.update((n.name + n.get_class() + (str((n as Node3D).transform) if n is Node3D else "")).to_utf8_buffer())
	var m = n.get("mesh")
	if m is ArrayMesh:
		for s in range(m.get_surface_count()):
			c[1] += 1
			h.update(var_to_bytes(RenderingServer.mesh_get_surface(m.get_rid(), s)))
	for k in n.get_children():
		_walk(k, h, c)
