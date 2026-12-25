class_name NextMap
extends Node
## (build 89) From the old map to the new one while the game runs, behind the
## ending's loading bar (XmasEnd), or at once if the headset slept through the
## ending. The game stays the same game (your room, your friends in it, the
## bots): the old map's meshes, solid shapes and paths go, the new one's come,
## and everything that stands somewhere on the map moves to its place there.
## From then on you start on the new map (main: season_gone).
## prepare(): loads what it can in the background; step(): one bit of it, true
## when it's all done.

const FILES := ["solid", "glow", "cloud", "hardcloud", "water", "flow", "bed"]
## (builds 86 to 88) the bare island the ending went to: someone with one of
## those can still be in your room, over there
const OLD_ISLAND := Vector3(0, 620, -1700)
const NEAR := 300.0

var main
var steps: Array = []
var asked := false
var at_once := false
var real_asked := false
var task := -1
var parsed := {}
## (build 90) where its lamps' light falls
var lamp_pics: Array[Image] = []
var done_steps := 0
var all_steps := 1
## (self-test) how long each step took (ms)
var took: Array = []


func setup(p_main) -> void:
	main = p_main


## Is that spot on the bare island of builds 86 to 88?
static func holds(p: Vector3) -> bool:
	return absf(p.x - OLD_ISLAND.x) < NEAR and absf(p.z - OLD_ISLAND.z) < NEAR and absf(p.y - OLD_ISLAND.y) < NEAR


func prepare() -> void:
	if asked or main.level.map == "new":
		return
	asked = true
	for n in FILES:
		ResourceLoader.load_threaded_request(Level.NEW_MAP + n + ".res")
	if ResourceLoader.exists(NewWardrobe.FILE):
		ResourceLoader.load_threaded_request(NewWardrobe.FILE)
	if not OS.has_feature("web"):
		task = WorkerThreadPool.add_task(_read)


func _read() -> void:
	parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/level2.json"))
	lamp_pics = Level.read_lamps(parsed)


## 0 to 1
func progress() -> float:
	if main.level.map == "new" and steps.is_empty():
		return 1.0
	return float(done_steps) / all_steps


func step() -> bool:
	if steps.is_empty():
		if main.level.map == "new":
			return true
		prepare()
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1
		else:
			_read()
		steps = _steps()
		all_steps = steps.size()
		done_steps = 0
		return false
	var t0 := Time.get_ticks_usec()
	var r = (steps[0] as Callable).call()
	took.append((Time.get_ticks_usec() - t0) / 1000.0)
	if r is bool and not r:
		# (not done yet: the same again next time)
		return false
	steps.pop_front()
	done_steps += 1
	if steps.is_empty():
		parsed = {}
		lamp_pics = []
		print("Loaded: the new map")
		return true
	return false


## Now, all of it. (REAL SCRAMBLE's own map comes a moment later: till it's
## there you see the normal one.)
func all_at_once() -> void:
	at_once = true
	while not step():
		pass
	at_once = false


func _steps() -> Array:
	var lv: Level = main.level
	var out := [
		func() -> void:
			var ready := {}
			for n in FILES:
				ready["world_" + n] = ResourceLoader.load_threaded_get(Level.NEW_MAP + n + ".res")
			lv.switch_meshes(ready),
		func() -> void:
			# (all at once: the bots must never look for a spot of the old
			# map's on the new one's list)
			lv.switch_map("new", parsed, lamp_pics)
			main.mine_island._add_nav()
			for b in main.bots:
				(b as Bot).new_map()
			main.glowshrooms.scatter(20261225),
		func() -> void:
			main.ui._console(lv.data)
			lv.nav.block_colliders(lv.phys, main.ui.console_cols)
			main.ui.labels_dirty = true
			main.ui.dirty = true,
		func() -> void:
			main._place_mirror(),
		func() -> void:
			main.wardrobe.revamp(lv),
		func() -> void:
			main._make_board()
			main._place_rules(),
		func() -> void:
			main.mining.map_changed()
			main.ropes.map_changed(lv)
			main.vents.map_changed()
			main.player.spawn_point = lv.spawn,
	]
	if main.devmenu:
		out.append(func() -> void: main.devmenu.map_changed())
	if main.real:
		out.append(func() -> bool:
			if not real_asked:
				real_asked = true
				main.real.change_map()
			return at_once or not main.real.changing)
	return out
