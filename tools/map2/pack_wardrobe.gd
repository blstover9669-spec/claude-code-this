extends SceneTree
## The new map's wardrobe (NewWardrobe.make) into its file. In quest/:
##   godot --headless --path . -s ../tools/map2/pack_wardrobe.gd
## Run it again whenever the room in scripts/new_wardrobe.gd changes (the
## self-test says so if it wasn't).

func _init() -> void:
	var made := NewWardrobe.make()
	print("wardrobe: ", ResourceSaver.save(made, NewWardrobe.FILE, ResourceSaver.FLAG_COMPRESS))
	quit()
