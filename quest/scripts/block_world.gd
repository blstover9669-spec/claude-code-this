class_name BlockWorld
extends RefCounted
## (build 95) ShroomCraft's world: blocks, and only three kinds of them: grass,
## dirt and stone. Its world generation is 16-bit: the seed is a 16-bit number
## (65,536 different worlds), and so are all the numbers the land is made from
## (n16) and how high it is (height16). Plains, hills, mountains and caves, as
## far as you go. build() makes a piece of it and what you see of that, in the
## background (it only uses what it's given); the rest is what's solid (Phys:
## BLOCKS).
## (build 96) Blocks can be broken and placed: `edits` are all the changes,
## on top of the world as it was made. And dirt is never made bare: with air
## over it there's grass on it. (What you dig free or place yourself stays as
## it is.)

const CS := 16
## how high the world is, and how big a block is (meters)
const H := 64
const B := 0.6
## The last byte of a column (no block is ever that high) keeps how high its
## top block is; the highest you can put one, and the bottom you can't break.
const TOP := H - 1
const HIGHEST := H - 3
const BOTTOM := 0
const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const NAMES := ["", "Grass", "Dirt", "Stone"]
## what each of them sounds like
const SOUNDS := ["grass", "grass", "dirt", "stone"]
## a piece and the blocks right round it
const PAD := CS + 2
## how wide the caves are; from how high up, and on how big a step, it's bare
## stone
const CAVE := 0.095
const BARE := 40
const STEEP := 3
## the pictures: grass from above, grass from the side, dirt, stone
const PIC_TOP := 0
const PIC_SIDE := 1
const PIC_DIRT := 2
const PIC_STONE := 3

## the six sides of a block: which way, and its four corners (seen from outside,
## the way Godot draws fronts)
const WAY := [Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
const CORNER := [
	[Vector3i(0, 1, 0), Vector3i(1, 1, 0), Vector3i(1, 1, 1), Vector3i(0, 1, 1)],
	[Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(1, 0, 0), Vector3i(0, 0, 0)],
	[Vector3i(1, 1, 1), Vector3i(1, 1, 0), Vector3i(1, 0, 0), Vector3i(1, 0, 1)],
	[Vector3i(0, 1, 0), Vector3i(0, 1, 1), Vector3i(0, 0, 1), Vector3i(0, 0, 0)],
	[Vector3i(0, 1, 1), Vector3i(1, 1, 1), Vector3i(1, 0, 1), Vector3i(0, 0, 1)],
	[Vector3i(1, 1, 0), Vector3i(0, 1, 0), Vector3i(0, 0, 0), Vector3i(1, 0, 0)],
]

var seed_num := 0
## where block 0, 0, 0 is
var origin := Vector3.ZERO
var ns: Array = []
## Vector2i -> its blocks (column by column, from the bottom up)
var chunks := {}
## every block that was broken or placed: Vector2i -> {Vector3i -> its kind now}
var edits := {}
## the kind of block nearest to the last spot looked at (what a hand touches)
var near := GRASS
var _kx := 1 << 30
var _kz := 0
var _c := PackedByteArray()


func setup(p_seed: int, p_origin: Vector3, p_edits := {}) -> void:
	seed_num = p_seed & 0xffff
	origin = p_origin
	edits = p_edits
	ns = noises(seed_num)
	chunks.clear()
	_kx = 1 << 30


# ============================================================ making the world

## The numbers it's all made from: how high the land is, hills, mountain tops,
## two for the caves, and how deep the dirt goes.
static func noises(s: int) -> Array:
	var out := []
	for q in [[0.0042, FastNoiseLite.FRACTAL_NONE, 1], [0.016, FastNoiseLite.FRACTAL_FBM, 3], [0.0105, FastNoiseLite.FRACTAL_RIDGED, 3],
			[0.046, FastNoiseLite.FRACTAL_NONE, 1], [0.046, FastNoiseLite.FRACTAL_NONE, 1], [0.075, FastNoiseLite.FRACTAL_FBM, 2]]:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = (s & 0xffff) + out.size() * 65536
		n.frequency = q[0]
		n.fractal_type = q[1]
		n.fractal_octaves = q[2]
		n.fractal_gain = 0.45
		out.append(n)
	return out


## One of them at a spot, as a 16-bit number (-32768 to 32767).
static func n16(n: FastNoiseLite, x: int, z: int) -> int:
	return clampi(int(n.get_noise_2d(x, z) * 32768.0), -32768, 32767)


## How high the land is there, as a 16-bit number (0 to 65535: from the bottom
## of the world to its top).
static func height16(n: Array, x: int, z: int) -> int:
	var broad := n16(n[0], x, z)
	var hill := n16(n[1], x, z)
	# how much of a mountain it is (0 to 65536)
	var mt := clampi((broad - 2600) * 65536 / 17700, 0, 65536)
	mt = (mt * mt >> 16) * (3 * 65536 - 2 * mt) >> 16
	var top := 17400 + (broad * 6144 >> 15) + (hill * (5120 + (7168 * mt >> 16)) >> 15)
	if mt > 0:
		top += (maxi(n16(n[2], x, z) + 14700, 0) * 24576 >> 15) * mt >> 16
	return clampi(top, 0, 65535)


## ...and in blocks: a column's top one.
static func height(n: Array, x: int, z: int) -> int:
	return clampi(height16(n, x, z) * H >> 16, 4, H - 5)


## The lowest of the columns next to one.
static func lowest_next_to(n: Array, x: int, z: int) -> int:
	return mini(mini(height(n, x - 1, z), height(n, x + 1, z)), mini(height(n, x, z - 1), height(n, x, z + 1)))


## A column as the world is made (h: how high, low: the lowest next to it):
## stone, three or four of dirt, grass on top; bare stone where it's steep or
## high up; caves.
static func column(n: Array, x: int, z: int, h: int, low: int) -> PackedByteArray:
	var c := PackedByteArray()
	c.resize(H)
	var rough: float = (n[5] as FastNoiseLite).get_noise_2d(x, z)
	var earth := h - (4 if rough > 0.05 else 3)
	if h > BARE + int(rough * 7.0) or h - low >= STEEP:
		earth = h + 1
	for y in range(earth):
		c[y] = STONE
	for y in range(earth, h + 1):
		c[y] = DIRT
	var cave_a: FastNoiseLite = n[3]
	var cave_b: FastNoiseLite = n[4]
	for y in range(maxi(2, h - 22), h + 1):
		var a := cave_a.get_noise_3d(x, y * 1.5, z)
		if a > -CAVE and a < CAVE:
			var b := cave_b.get_noise_3d(x, y * 1.5, z)
			if b > -CAVE and b < CAVE:
				c[y] = AIR
	# (dirt never lies there bare: wherever there's air over it, grass grows on
	# it, in a cave's entrance too)
	for y in range(earth, h + 1):
		if c[y] == DIRT and c[y + 1] == AIR:
			c[y] = GRASS
	while h > 0 and c[h] == AIR:
		h -= 1
	c[TOP] = h
	return c


## One block as the world is made (nobody's changes).
static func made_at(n: Array, x: int, y: int, z: int) -> int:
	if y < 0:
		return STONE
	if y >= TOP:
		return AIR
	return column(n, x, z, height(n, x, z), lowest_next_to(n, x, z))[y]


## A piece of the world: {key, blocks, verts, cols, idx, faces, us}. changed:
## what was broken or placed in it and right round it ([Vector3i, kind], ...).
static func build(s: int, key: Vector2i, changed: Array = []) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var n := noises(s)
	var x0 := key.x * CS - 1
	var z0 := key.y * CS - 1
	# the ground's height, a block further out (to see how steep it is)
	const W := PAD + 2
	var hs := PackedInt32Array()
	hs.resize(W * W)
	for z in range(W):
		for x in range(W):
			hs[z * W + x] = height(n, x0 - 1 + x, z0 - 1 + z)
	var b := PackedByteArray()
	for z in range(PAD):
		for x in range(PAD):
			var hi := (z + 1) * W + x + 1
			b.append_array(column(n, x0 + x, z0 + z, hs[hi], mini(mini(hs[hi - 1], hs[hi + 1]), mini(hs[hi - W], hs[hi + W]))))
	for e in changed:
		var c: Vector3i = e[0]
		_change(b, ((c.z - z0) * PAD + c.x - x0) * H, c.y, int(e[1]))
	var r := mesh(b)
	var inner := PackedByteArray()
	for z in range(1, CS + 1):
		var o := (z * PAD + 1) * H
		inner.append_array(b.slice(o, o + CS * H))
	r["key"] = key
	r["blocks"] = inner
	r["us"] = Time.get_ticks_usec() - t0
	return r


## A block in a column becomes another one (o: where the column starts).
static func _change(b: PackedByteArray, o: int, y: int, id: int) -> void:
	b[o + y] = id
	var top := b[o + TOP]
	if id != AIR and y > top:
		b[o + TOP] = y
	elif id == AIR and y == top:
		while top > 0 and b[o + top] == AIR:
			top -= 1
		b[o + TOP] = top


## What you see of a piece (b: its blocks and the ones right round it): every
## side with air in front of it, how light it is there, and its picture.
## (Runs in the background, several at once: so it never looks into a constant
## list like WAY. Those hand out what's in them through one shared place, and
## threads doing that at the same time spoil it for each other, or crash.)
static func mesh(b: PackedByteArray) -> Dictionary:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	const SX := H
	const SZ := PAD * H
	var steps := PackedInt32Array([1, -1, SX, -SX, SZ, -SZ])
	var cover := PackedFloat32Array([1.0, 0.82, 0.72, 0.63, 0.55, 0.48, 0.42])
	var light := PackedFloat32Array([0.52, 0.70, 0.86, 1.0])
	# every side's four corners (as in CORNER), and for each of them where to
	# look for the three blocks that keep light away from it
	var corner := PackedVector3Array([
		Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1),
		Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0),
		Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(1, 0, 0), Vector3(1, 0, 1),
		Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1), Vector3(0, 0, 0),
		Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 0, 1), Vector3(0, 0, 1),
		Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3(0, 0, 0), Vector3(1, 0, 0)])
	var beside_a := PackedInt32Array()
	var beside_b := PackedInt32Array()
	for k in range(24):
		var c := corner[k]
		var sx := SX if c.x > 0.5 else -SX
		var sy := 1 if c.y > 0.5 else -1
		var sz := SZ if c.z > 0.5 else -SZ
		var f := k >> 2
		beside_a.append(sx if f < 2 or f > 3 else sy)
		beside_b.append(sz if f < 4 else sy)
		corner[k] = c * B
	# the lowest air in every column: below that there's nothing to see
	var air := PackedInt32Array()
	air.resize(PAD * PAD)
	for i in range(PAD * PAD):
		air[i] = b.find(AIR, i * H) - i * H
	for z in range(1, CS + 1):
		for x in range(1, CS + 1):
			var ci := z * PAD + x
			var o := ci * H
			var low := mini(air[ci] - 1, mini(mini(air[ci - 1], air[ci + 1]), mini(air[ci - PAD], air[ci + PAD])))
			for y in range(maxi(BOTTOM, low), b[o + TOP] + 1):
				var i := o + y
				var id := b[i]
				if id == AIR:
					continue
				if b[i + 1] and (y == 0 or b[i - 1]) and b[i + SX] and b[i - SX] and b[i + SZ] and b[i - SZ]:
					continue
				var at := Vector3(x - 1, y, z - 1) * B
				for f in range(6):
					var front := i + steps[f]
					if b[front] != AIR or (f == 1 and y == 0):
						continue
					# how light it is there: how many blocks are over it
					var o2 := front - (front % H)
					var over := 0
					for q in range(front + 1, o2 + b[o2 + TOP] + 1):
						if b[q] != AIR:
							over += 1
							if over == 6:
								break
					var sky := cover[over]
					var pic := id
					if id == GRASS:
						pic = PIC_TOP if f == 0 else (PIC_DIRT if f == 1 else PIC_SIDE)
					var first := verts.size()
					var even := 0
					for c in range(4):
						var k := f * 4 + c
						var s1 := int(b[front + beside_a[k]] != AIR)
						var s2 := int(b[front + beside_b[k]] != AIR)
						var ao := 0 if s1 + s2 == 2 else 3 - s1 - s2 - int(b[front + beside_a[k] + beside_b[k]] != AIR)
						even += ao if c & 1 == 0 else -ao
						verts.append(at + corner[k])
						cols.append(Color(sky * light[ao], f / 8.0, pic / 8.0))
					# (cut the way that makes the shadow in the corner even)
					if even >= 0:
						idx.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
					else:
						idx.append_array(PackedInt32Array([first + 1, first + 2, first + 3, first + 1, first + 3, first]))
	return {"verts": verts, "cols": cols, "idx": idx, "faces": idx.size() / 6}


## A made piece joins the world.
func put(r: Dictionary) -> void:
	chunks[r["key"]] = r["blocks"]
	_kx = 1 << 30


func forget() -> void:
	chunks.clear()
	_c = PackedByteArray()
	_kx = 1 << 30


func drop(key: Vector2i) -> void:
	chunks.erase(key)
	_kx = 1 << 30


# ========================================================= breaking and placing

static func key_of(c: Vector3i) -> Vector2i:
	return Vector2i(c.x >> 4, c.z >> 4)


## A block becomes another one (AIR: broken). True if that changed anything.
func set_block(c: Vector3i, id: int) -> bool:
	if c.y <= BOTTOM or c.y > HIGHEST or at(c.x, c.y, c.z) == id:
		return false
	keep(edits, ns, c, id)
	var key := key_of(c)
	if chunks.has(key):
		var a: PackedByteArray = chunks[key]
		_change(a, (((c.z & 15) << 4) | (c.x & 15)) * H, c.y, id)
		chunks[key] = a
	_kx = 1 << 30
	return true


## A change, kept (or, if it's back to how the world was made, forgotten).
static func keep(all: Dictionary, n: Array, c: Vector3i, id: int) -> void:
	var key := key_of(c)
	if made_at(n, c.x, c.y, c.z) == id:
		if all.has(key):
			(all[key] as Dictionary).erase(c)
		return
	if not all.has(key):
		all[key] = {}
	all[key][c] = id


## What was changed in a piece and right round it.
func changed_near(key: Vector2i) -> Array:
	var out := []
	if edits.is_empty():
		return out
	var x0 := key.x * CS - 1
	var z0 := key.y * CS - 1
	for z in range(-1, 2):
		for x in range(-1, 2):
			var some: Dictionary = edits.get(key + Vector2i(x, z), {})
			for c: Vector3i in some:
				if c.x >= x0 and c.x < x0 + PAD and c.z >= z0 and c.z < z0 + PAD:
					out.append([c, some[c]])
	return out


## A piece and the blocks right round it, as they are now (empty: not all of
## it is made yet).
func with_border(key: Vector2i) -> PackedByteArray:
	var nine := []
	for z in range(-1, 2):
		for x in range(-1, 2):
			var a: PackedByteArray = chunks.get(key + Vector2i(x, z), PackedByteArray())
			if a.is_empty():
				return a
			nine.append(a)
	const ROW := CS * H
	var b := PackedByteArray()
	for z in range(-1, CS + 1):
		var r := 0 if z < 0 else (3 if z < CS else 6)
		var o := (z & 15) * ROW
		b.append_array((nine[r] as PackedByteArray).slice(o + ROW - H, o + ROW))
		b.append_array((nine[r + 1] as PackedByteArray).slice(o, o + ROW))
		b.append_array((nine[r + 2] as PackedByteArray).slice(o, o + H))
	return b


## The first block along a line: {c: which, n: the side it's met on, d: how
## far} or {} (nothing that near).
func ray(from: Vector3, way: Vector3, reach: float) -> Dictionary:
	var p := (from - origin) / B
	var c := Vector3i(p.floor())
	var n := Vector3i.ZERO
	var step := Vector3i.ZERO
	var next := Vector3(INF, INF, INF)
	var each := Vector3(INF, INF, INF)
	for k in range(3):
		if absf(way[k]) < 1e-6:
			continue
		step[k] = 1 if way[k] > 0.0 else -1
		each[k] = 1.0 / absf(way[k])
		next[k] = ((floorf(p[k]) + 1.0 - p[k]) if way[k] > 0.0 else (p[k] - floorf(p[k]))) * each[k]
	var d := 0.0
	var far := reach / B
	while d <= far:
		if at(c.x, c.y, c.z) != AIR:
			return {"c": c, "n": n, "d": d * B}
		var k := next.min_axis_index()
		d = next[k]
		next[k] += each[k]
		c[k] += step[k]
		n = Vector3i.ZERO
		n[k] = -step[k]
	return {}


## Where the middle of a block is.
func middle(c: Vector3i) -> Vector3:
	return origin + (Vector3(c) + Vector3(0.5, 0.5, 0.5)) * B


# =============================================================== what's solid

## Which block is there (0: none). (Where there's no piece yet: the ground as
## it's going to be, without its caves.)
func at(x: int, y: int, z: int) -> int:
	if y < 0:
		return STONE
	if y >= TOP:
		return AIR
	var kx := x >> 4
	var kz := z >> 4
	if kx != _kx or kz != _kz:
		_kx = kx
		_kz = kz
		_c = chunks.get(Vector2i(kx, kz), PackedByteArray())
	if _c.is_empty():
		return STONE if y <= height(ns, x, z) else AIR
	return _c[(((z & 15) << 4) | (x & 15)) * H + y]


## The highest block in a column.
func top_at(x: int, z: int) -> int:
	var y := H - 1
	while y > 0 and at(x, y, z) == AIR:
		y -= 1
	return y


func block_of(p: Vector3) -> Vector3i:
	return Vector3i(((p - origin) / B).floor())


## How far a point is from the blocks (below 0: inside them). Never more than
## REACH (in blocks): that's how far round it looks.
const REACH := 0.65


func sample(px: float, py: float, pz: float) -> float:
	var gx := (px - origin.x) / B
	var gy := (py - origin.y) / B
	var gz := (pz - origin.z) / B
	var x0 := floori(gx - REACH)
	var y0 := floori(gy - REACH)
	var z0 := floori(gz - REACH)
	var x1 := floori(gx + REACH) + 1
	var y1 := floori(gy + REACH) + 1
	var z1 := floori(gz + REACH) + 1
	var mx := floori(gx)
	var my := floori(gy)
	var mz := floori(gz)
	if at(mx, my, mz) != AIR:
		return -_way_out(gx - mx, gy - my, gz - mz, mx, my, mz) * B
	var best := REACH * REACH
	for x in range(x0, x1):
		var dx := maxf(maxf(x - gx, gx - x - 1.0), 0.0)
		dx *= dx
		for z in range(z0, z1):
			var dz := maxf(maxf(z - gz, gz - z - 1.0), 0.0)
			dz = dz * dz + dx
			if dz >= best:
				continue
			for y in range(y0, y1):
				var id := at(x, y, z)
				if id == AIR:
					continue
				var dy := maxf(maxf(y - gy, gy - y - 1.0), 0.0)
				var d := dy * dy + dz
				if d < best:
					best = d
					near = id
	return sqrt(best) * B


## Inside a block: how far it is to the air (in blocks).
func _way_out(fx: float, fy: float, fz: float, x: int, y: int, z: int) -> float:
	near = at(x, y, z)
	var sx := 1 if fx > 0.5 else -1
	var sy := 1 if fy > 0.5 else -1
	var sz := 1 if fz > 0.5 else -1
	var ex := 1.0 - fx if sx > 0 else fx
	var ey := 1.0 - fy if sy > 0 else fy
	var ez := 1.0 - fz if sz > 0 else fz
	var best := 0.5
	if ex < best and at(x + sx, y, z) == AIR:
		best = ex
	if ey < best and at(x, y + sy, z) == AIR:
		best = ey
	if ez < best and at(x, y, z + sz) == AIR:
		best = ez
	if best < 0.5:
		return best
	for q in [[ex, ey, sx, sy, 0], [ex, ez, sx, 0, sz], [ey, ez, 0, sy, sz]]:
		var d := sqrt(float(q[0]) * float(q[0]) + float(q[1]) * float(q[1]))
		if d < best and at(x + int(q[2]), y + int(q[3]), z + int(q[4])) == AIR:
			best = d
	return best


## A good place to start: grass, nearly flat, open sky, near the middle.
func start_block() -> Vector3i:
	var best := Vector3i(8, 0, 8)
	var worst := 1e9
	for r in range(0, 30):
		for a in range(maxi(1, r * 3)):
			var an := TAU * a / maxi(1, r * 3)
			var x := int(cos(an) * r * 9.0) + 8
			var z := int(sin(an) * r * 9.0) + 8
			var h := height(ns, x, z)
			if h > 26 or not _whole(x, z, h) or h - lowest_next_to(ns, x, z) >= STEEP:
				continue
			var bad := 0.0
			for q in [[4, 0], [-4, 0], [0, 4], [0, -4], [2, 2], [-2, 2], [2, -2], [-2, -2], [7, 0], [-7, 0], [0, 7], [0, -7],
					[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var h2 := height(ns, x + int(q[0]), z + int(q[1]))
				bad += absf(h2 - h)
				# (no holes)
				if not _whole(x + int(q[0]), z + int(q[1]), h2):
					bad += 6.0
			bad += r * 0.15
			if bad < worst:
				worst = bad
				best = Vector3i(x, h, z)
			if bad < 3.0:
				return best
	return best


## No cave comes out on top of this column.
func _whole(x: int, z: int, h: int) -> bool:
	return absf((ns[3] as FastNoiseLite).get_noise_3d(x, h * 1.5, z)) >= CAVE or absf((ns[4] as FastNoiseLite).get_noise_3d(x, h * 1.5, z)) >= CAVE
