class_name CraftTable
extends RefCounted
## (ShroomCraft V1.3, build 114) Crafting: three by three places, over the
## inventory's slots.
##  - touch a place with a block picked below: one of them goes in (slide over
##    a few to fill them); touch it again: it comes back out
##  - when what's in there makes something, it shows on the right: touch it, and
##    it's yours (blocks: the next one's put in already, so you can go on)
##  - on the left are the recipes: touch one and it fills in by itself, or
##    shows what's still missing
##  - (V1.4) under what comes out is the flashlight's button (CraftLight)
## Closing the inventory gives back whatever's still in there.

const PLACE := 0.064
const PLACE_GAP := 0.070
const MID := Vector3(-0.030, 0.242, 0.0)
const OUT_AT := Vector3(0.163, 0.242, 0.0)
const OUT_SIZE := 0.082
const BOOK_X := -0.178
const LIGHT_AT := Vector3(0.163, 0.160, 0.0)
const CAN := Color("#8fd46c")
const DIM := Color("#3b3f4a")

## a pickaxe, pixel by pixel (drawn for this game): its head, its handle
const PICTURE := [
	"...hHHHHHh...",
	".hHHHHHHHHHh.",
	"hHHHhBSBhHHHh",
	"HHh...S...hHH",
	"Hh....s....hH",
	"h.....S.....h",
	"......s......",
	"......S......",
	"......s......",
	"......S......",
	"......s......",
	"......S......",
	"......s......"]
const COLORS := {"H": Color("#cfa76d"), "h": Color("#a27a48"), "B": Color("#e4d9c3"), "S": Color("#7d5937"), "s": Color("#5b3d25")}
## ...and a flashlight, for its button
const LAMP := [
	".............",
	"..........y..",
	".........yyy.",
	"........Hyyyy",
	".......HHHyy.",
	"......sHHHH..",
	".....SSsHH...",
	"....SSSSs....",
	"...SSBSS.....",
	"..SSSSS......",
	".SSSSS.......",
	"..SSS........",
	"...S........."]
const LAMP_COLORS := {"H": Color("#4b505d"), "y": Color("#ffe98a"), "s": Color("#e9b44c"), "S": Color("#7b8296"), "B": Color("#e9b44c")}
## how big one of its pixels is (meters, in your hand)
const PX := 0.0225

var build: CraftBuild
## what's in the nine places (0: nothing), and what a recipe still misses there
var grid: Array = []
var ghost: Array = []
## everything a hand can touch: {what, i, at, half, pic, edge, inside, cool}
var spots: Array = []
var count: Label3D
var words: Label3D
## one touch that slides over the places only puts, or only takes
var stroke := ""
var stroke_at := -9.0
var made_n := 0


func setup(p_build: CraftBuild) -> void:
	build = p_build
	grid.resize(9)
	grid.fill(0)
	ghost.resize(9)
	ghost.fill(0)


# ================================================================ the recipes

static func recipes() -> Array:
	var p := BlockWorld.PLANKS
	return [
		{"id": BlockWorld.PLANKS, "n": 4, "in": [0, 0, 0, 0, BlockWorld.WOOD, 0, 0, 0, 0]},
		{"id": BlockWorld.PICKAXE, "n": 1, "in": [p, p, p, 0, p, 0, 0, p, 0]},
	]


## The same shape somewhere else in the nine places is still the same: only
## what's in it, without the empty rows and columns round it.
static func tight(g: Array) -> Array:
	var x0 := 3
	var x1 := -1
	var y0 := 3
	var y1 := -1
	for i in range(9):
		if int(g[i]) != 0:
			x0 = mini(x0, i % 3)
			x1 = maxi(x1, i % 3)
			y0 = mini(y0, i / 3)
			y1 = maxi(y1, i / 3)
	if x1 < 0:
		return []
	var out := [x1 - x0 + 1]
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			out.append(int(g[y * 3 + x]))
	return out


## Which recipe that is (-1: none).
static func makes(g: Array) -> int:
	var t := tight(g)
	if t.is_empty():
		return -1
	var all := recipes()
	for i in range(all.size()):
		if tight(all[i]["in"]) == t:
			return i
	return -1


## Do you have everything for it? (What's in the places counts too.)
func can(r: int) -> bool:
	var need := {}
	for id in recipes()[r]["in"]:
		if int(id) != 0:
			need[id] = int(need.get(id, 0)) + 1
	for id in need:
		if int(_bag()[id]) + grid.count(id) < int(need[id]):
			return false
	return true


# =============================================================== what you do

func _st() -> Dictionary:
	return build.craft.here


func _bag() -> Array:
	return _st()["bag"]


## Everything in the places goes back to you.
func back() -> void:
	for i in range(9):
		if int(grid[i]) != 0:
			CraftBuild.give(_st(), int(grid[i]))
			grid[i] = 0
	ghost.fill(0)


func _fill(r: int) -> Dictionary:
	back()
	var miss := {}
	var need: Array = recipes()[r]["in"]
	for i in range(9):
		var id := int(need[i])
		if id == 0:
			continue
		if int(_bag()[id]) > 0:
			CraftBuild.take(_st(), id)
			grid[i] = id
		else:
			ghost[i] = id
			miss[id] = int(miss.get(id, 0)) + 1
	return miss


## A recipe's touched.
func _recipe(r: int) -> void:
	var miss := _fill(r)
	if miss.is_empty():
		_say("")
	for id in miss:
		_say("You need %d more: %s" % [miss[id], BlockWorld.name_of(id)])


## One of the nine is touched: in, or back out.
func _place(i: int) -> bool:
	if int(grid[i]) != 0:
		if stroke == "put":
			return false
		stroke = "take"
		CraftBuild.give(_st(), int(grid[i]))
		grid[i] = 0
		return true
	if stroke == "take":
		return false
	var id := int(_st()["held"])
	if id == 0 or int(_bag()[id]) <= 0:
		_say("Pick a block below first")
		return false
	stroke = "put"
	CraftBuild.take(_st(), id)
	grid[i] = id
	ghost[i] = 0
	return true


## What it makes is touched: it's yours.
func _make() -> bool:
	var r := makes(grid)
	if r < 0:
		if grid.max() > 0:
			_say("That doesn't make anything")
		return false
	var q: Dictionary = recipes()[r]
	var id := int(q["id"])
	grid.fill(0)
	ghost.fill(0)
	CraftBuild.give(_st(), id, int(q["n"]))
	made_n += 1
	# (a tool goes in your hand; a block only when there's nothing in it)
	if id >= BlockWorld.MOST_KINDS or int(_bag()[int(_st()["held"])]) <= 0:
		_st()["held"] = id
	if id < BlockWorld.MOST_KINDS and can(r):
		_fill(r)
	_say("+%d %s" % [q["n"], BlockWorld.name_of(id)])
	return true


# ============================================================ what you see

func _say(t: String) -> void:
	if words:
		words.text = t if t != "" else "Touch a recipe, or put blocks in"


## Its part of the panel.
func make() -> void:
	build._words("CRAFTING", 0.00046, Vector3(0, 0.390, 0.002), Color("#f4f6fa"))
	words = build._words("", 0.00030, Vector3(0, 0.360, 0.002), Color("#cfd4de"))
	_say("")
	for i in range(recipes().size()):
		_spot("recipe", i, Vector3(BOOK_X, MID.y + PLACE_GAP * (1 - i), 0.0), PLACE)
	for i in range(9):
		_spot("place", i, MID + Vector3((i % 3 - 1) * PLACE_GAP, (1 - i / 3) * PLACE_GAP, 0.0), PLACE)
	# an arrow to what comes out
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in [[-0.5, 0.18], [0.05, 0.18], [0.05, -0.18], [-0.5, 0.18], [0.05, -0.18], [-0.5, -0.18], [0.05, 0.45], [0.55, 0.0], [0.05, -0.45]]:
		st.add_vertex(Vector3(p[0], p[1], 0.0) * 0.026)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = CraftBuild._on_top(Color("#cfd4de"), 95)
	(mi.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.layers = Mirror.EYES_ONLY
	mi.position = Vector3((MID.x + PLACE_GAP + PLACE * 0.5 + OUT_AT.x - OUT_SIZE * 0.5) * 0.5, MID.y, 0.004)
	build.panel.add_child(mi)
	_spot("out", 0, OUT_AT, OUT_SIZE)
	_spot("light", 0, LIGHT_AT, 0.060)
	count = build._words("", 0.00036, OUT_AT + Vector3(0, -OUT_SIZE * 0.5 + 0.012, 0.008), Color.WHITE)


func _spot(what: String, i: int, at: Vector3, size: float) -> void:
	var edge := build._box(Vector3(size + 0.005, size + 0.005, 0.010), at, CraftBuild.EDGE, 94)
	build._box(Vector3(size, size, 0.012), at + Vector3(0, 0, 0.001), Color("#3b3f4a") if what != "recipe" else Color("#2f4a3a"), 95)
	var pic := build.new_pic()
	spots.append({"what": what, "i": i, "at": at, "half": size * 0.5 + 0.002, "size": size, "pic": pic, "edge": edge, "inside": false, "cool": 0.0, "shows": ""})


func paint() -> void:
	var r := makes(grid)
	for s in spots:
		var id := 0
		var faint := false
		var edge := CraftBuild.EDGE
		match str(s["what"]):
			"recipe":
				id = int(recipes()[s["i"]]["id"])
				faint = not can(s["i"])
				edge = CraftBuild.EDGE if faint else CAN
			"place":
				id = int(grid[s["i"]])
				if id == 0:
					id = int(ghost[s["i"]])
					faint = true
			"out":
				id = int(recipes()[r]["id"]) if r >= 0 else 0
				edge = CAN if r >= 0 else CraftBuild.EDGE
			"light":
				id = CraftBuild.LAMP_PIC
				faint = not build.craft.light.on
				edge = Color("#ffe98a") if not faint else CraftBuild.EDGE
		var k := "%d %s" % [id, faint]
		if k != s["shows"]:
			s["shows"] = k
			build.show_pic(s["pic"], s["at"], s["size"], id, faint)
		((s["edge"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = edge
	var n := int(recipes()[r]["n"]) if r >= 0 else 1
	count.text = str(n) if n > 1 else ""
	count.position.x = OUT_AT.x + OUT_SIZE * 0.5 - 0.006 - count.font.get_string_size(count.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * count.pixel_size * 0.5


## The inventory opens: a hand that's already at it doesn't press anything.
func opened() -> void:
	for s in spots:
		s["inside"] = true
	stroke = ""
	_say("")


## lp: your right hand, in the panel's own space.
func poke(lp: Vector3, now: float) -> void:
	var deep := lp.z < 0.03 + VRPlayer.HAND_R and lp.z > -0.08
	if not deep or now - stroke_at > 0.35:
		stroke = ""
	for s in spots:
		var at: Vector3 = s["at"]
		var on: bool = deep and absf(lp.x - at.x) < float(s["half"]) and absf(lp.y - at.y) < float(s["half"])
		if on and s["what"] == "place":
			stroke_at = now
		if on and not s["inside"] and now > float(s["cool"]):
			s["cool"] = now + 0.2
			var did := true
			match str(s["what"]):
				"recipe":
					_recipe(s["i"])
				"place":
					did = _place(s["i"])
				"out":
					did = _make()
					if did:
						build.sfx.tap("wood", 1.0, build.panel.global_position)
				"light":
					build.craft.light.toggle()
			build.presses += 1
			build._paint()
			build.sfx.click(build.panel.global_position)
			build.player.haptic(build.player.hands[1], 0.5 if did else 0.15, 0.04)
		s["inside"] = on


# ================================================================ the pickaxe

static var _meshes := {}


## It, made of little cubes (flat: only its front, for a picture of it). Its
## handle's foot is at 0, 0, 0 and it stands up; its two points are along x.
static func pickaxe(flat := false) -> ArrayMesh:
	return pixels("pickaxe %s" % flat, PICTURE, COLORS, flat)


static func lamp_picture() -> ArrayMesh:
	return pixels("lamp", LAMP, LAMP_COLORS, true)


static func pixels(key: String, rows: Array, colors: Dictionary, flat: bool) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	var v := PackedVector3Array()
	var col := PackedColorArray()
	var h := rows.size()
	var is_in := func(x: int, y: int) -> bool:
		return y >= 0 and y < h and x >= 0 and x < 13 and (rows[y] as String)[x] != "."
	for y in range(h):
		for x in range(13):
			if not is_in.call(x, y):
				continue
			var c: Color = colors[(rows[y] as String)[x]]
			var m := Vector3(x - 6, h - 1 - y, 0.0) * PX
			var e := PX * 0.5
			# [which way, two ways along that side, how light it is, a neighbor's there]
			var sides := [[Vector3.BACK, Vector3.RIGHT, Vector3.UP, 0.94, false]]
			if not flat:
				sides.append_array([[Vector3.FORWARD, Vector3.LEFT, Vector3.UP, 0.94, false],
					[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP, 0.76, is_in.call(x + 1, y)], [Vector3.LEFT, Vector3.BACK, Vector3.UP, 0.76, is_in.call(x - 1, y)],
					[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD, 1.0, is_in.call(x, y - 1)], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK, 0.55, is_in.call(x, y + 1)]])
			for s in sides:
				if s[4]:
					continue
				var o: Vector3 = m + (s[0] as Vector3) * e
				var a: Vector3 = (s[1] as Vector3) * e
				var b: Vector3 = (s[2] as Vector3) * e
				var cc := Color(c.r * float(s[3]), c.g * float(s[3]), c.b * float(s[3]))
				# (the way Godot draws fronts: clockwise)
				for p in [o - a - b, o - a + b, o + a + b, o - a - b, o + a + b, o + a - b]:
					v.append(p)
					col.append(cc)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = col
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes[key] = out
	return out
