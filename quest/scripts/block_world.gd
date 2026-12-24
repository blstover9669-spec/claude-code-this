class_name BlockWorld
extends RefCounted
## (build 95) ShroomCraft's world: blocks, and only three kinds of them: grass,
## dirt and stone. Its world generation is 16-bit: the seed is a 16-bit number
## (65,536 different worlds), and so are all the numbers the land is made from
## (n16) and how high it is (height16). Plains, hills, mountains and caves, as
## far as you go.
## build() makes a chunk and what you see of it, in the background (it only
## uses what it's given); the rest is what's solid (Phys: BLOCKS).

const CS := 16
## how high the world is, and how big a block is (meters)
const H := 64
const B := 0.6
const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
## what each of them sounds like
const SOUNDS := ["grass", "grass", "dirt", "stone"]
## a chunk and the blocks right round it
const PAD := CS + 2
## how wide the caves are; from how high up, and on how big a step, it's bare
## stone; where there's a patch of dirt instead of grass
const CAVE := 0.095
const BARE := 40
const STEEP := 3
const PATCH := 0.50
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
## how much light a corner gets with this many blocks round it out of the way
const CORNER_LIGHT := [0.52, 0.70, 0.86, 1.0]

var seed_num := 0
## where block 0, 0, 0 is
var origin := Vector3.ZERO
var ns: Array = []
## Vector2i -> its blocks (column by column, from the bottom up)
var chunks := {}
## the kind of block nearest to the last spot looked at (what a hand touches)
var near := GRASS
var _kx := 1 << 30
var _kz := 0
var _c := PackedByteArray()


func setup(p_seed: int, p_origin: Vector3) -> void:
	seed_num = p_seed & 0xffff
	origin = p_origin
	ns = noises(seed_num)
	chunks.clear()
	_kx = 1 << 30


# ============================================================ making the world

## The numbers it's all made from: how high the land is, hills, mountain tops,
## two for the caves, and bare patches.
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


## What's on top of a column, without making all of it: grass, dirt, stone, or
## nothing (a cave comes out there). The same rules as in build().
static func top_kind(n: Array, x: int, z: int) -> int:
	var h := height(n, x, z)
	if absf((n[3] as FastNoiseLite).get_noise_3d(x, h * 1.5, z)) < CAVE and absf((n[4] as FastNoiseLite).get_noise_3d(x, h * 1.5, z)) < CAVE:
		return AIR
	var rough: float = (n[5] as FastNoiseLite).get_noise_2d(x, z)
	var low := mini(mini(height(n, x - 1, z), height(n, x + 1, z)), mini(height(n, x, z - 1), height(n, x, z + 1)))
	if h > BARE + int(rough * 7.0) or h - low >= STEEP:
		return STONE
	return GRASS if rough < PATCH else DIRT


## A chunk: {key, blocks, verts, cols, idx, faces, us}.
static func build(s: int, key: Vector2i) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var n := noises(s)
	var cave_a: FastNoiseLite = n[3]
	var cave_b: FastNoiseLite = n[4]
	var patch: FastNoiseLite = n[5]
	var x0 := key.x * CS - 1
	var z0 := key.y * CS - 1
	# the ground's height, a block further out (to see how steep it is)
	const W := PAD + 2
	var hs := PackedInt32Array()
	hs.resize(W * W)
	for z in range(W):
		for x in range(W):
			hs[z * W + x] = height(n, x0 - 1 + x, z0 - 1 + z)
	# the blocks: stone, three or four of dirt, grass on top; bare stone where
	# it's steep or high up, a patch of dirt here and there; caves
	var b := PackedByteArray()
	b.resize(PAD * PAD * H)
	var tops := PackedInt32Array()
	tops.resize(PAD * PAD)
	for z in range(PAD):
		for x in range(PAD):
			var hi := (z + 1) * W + x + 1
			var h := hs[hi]
			var o := (z * PAD + x) * H
			var wx := x0 + x
			var wz := z0 + z
			var steep := maxi(maxi(h - hs[hi - 1], h - hs[hi + 1]), maxi(h - hs[hi - W], h - hs[hi + W]))
			var rough := patch.get_noise_2d(wx, wz)
			var bare := h > BARE + int(rough * 7.0) or steep >= STEEP
			var earth := h - (4 if rough > 0.05 else 3)
			for y in range(h + 1):
				b[o + y] = STONE if bare or y < earth else DIRT
			if not bare and rough < PATCH:
				b[o + h] = GRASS
			for y in range(maxi(2, h - 22), h + 1):
				var a := cave_a.get_noise_3d(wx, y * 1.5, wz)
				if a > -CAVE and a < CAVE:
					var c := cave_b.get_noise_3d(wx, y * 1.5, wz)
					if c > -CAVE and c < CAVE:
						b[o + y] = AIR
			while h > 0 and b[o + h] == AIR:
				h -= 1
			tops[z * PAD + x] = h
	# what you see of it: every side with air in front of it
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	const SX := H
	const SZ := PAD * H
	var steps := [1, -1, SX, -SX, SZ, -SZ]
	var col_steps := [0, 0, 1, -1, PAD, -PAD]
	# for each side's four corners: where to look for the three blocks that keep
	# light away from it
	var look := []
	for f in range(6):
		var four := []
		for c in CORNER[f]:
			var u := Vector3i.ZERO
			var v := Vector3i.ZERO
			for k in range(3):
				if WAY[f][k] != 0:
					continue
				var one := Vector3i.ZERO
				one[k] = 1 if c[k] == 1 else -1
				if u == Vector3i.ZERO:
					u = one
				else:
					v = one
			var su: int = u.x * SX + u.y + u.z * SZ
			var sv: int = v.x * SX + v.y + v.z * SZ
			four.append([steps[f] + su, steps[f] + sv, steps[f] + su + sv, Vector3(c) * B])
		look.append(four)
	for z in range(1, CS + 1):
		for x in range(1, CS + 1):
			var ci := z * PAD + x
			var o := ci * H
			var top := tops[ci]
			var low := mini(top, mini(mini(tops[ci - 1], tops[ci + 1]), mini(tops[ci - PAD], tops[ci + PAD])))
			for y in range(maxi(1, low - 23), top + 1):
				var i := o + y
				var id := b[i]
				if id == AIR:
					continue
				if b[i + 1] and b[i - 1] and b[i + SX] and b[i - SX] and b[i + SZ] and b[i - SZ]:
					continue
				var at := Vector3(x - 1, y, z - 1) * B
				for f in range(6):
					if b[i + int(steps[f])] != AIR:
						continue
					# how light it is there: under the open sky, or deeper and
					# deeper in the dark
					var deep: int = tops[ci + int(col_steps[f])] - y - (1 if f == 0 else (-1 if f == 1 else 0))
					var sky := 1.0 if deep < 0 else maxf(0.13, 0.86 - 0.13 * deep)
					var pic := id if id != GRASS else (PIC_TOP if f == 0 else (PIC_DIRT if f == 1 else PIC_SIDE))
					var first := verts.size()
					var four: Array = look[f]
					var ao := [0, 0, 0, 0]
					for c in range(4):
						var q: Array = four[c]
						var s1 := int(b[i + int(q[0])] != AIR)
						var s2 := int(b[i + int(q[1])] != AIR)
						ao[c] = 0 if s1 + s2 == 2 else 3 - s1 - s2 - int(b[i + int(q[2])] != AIR)
						verts.append(at + (q[3] as Vector3))
						cols.append(Color(sky * float(CORNER_LIGHT[ao[c]]), f / 8.0, pic / 8.0))
					# (cut the way that makes the shadow in the corner even)
					if ao[0] + ao[2] >= ao[1] + ao[3]:
						idx.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
					else:
						idx.append_array([first + 1, first + 2, first + 3, first + 1, first + 3, first])
	var inner := PackedByteArray()
	for z in range(1, CS + 1):
		var o := (z * PAD + 1) * H
		inner.append_array(b.slice(o, o + CS * H))
	return {"key": key, "blocks": inner, "verts": verts, "cols": cols, "idx": idx, "faces": idx.size() / 6, "us": Time.get_ticks_usec() - t0}


## A made chunk joins the world.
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


# =============================================================== what's solid

## Which block is there (0: none). (Where there's no chunk yet: the ground as
## it's going to be, without its caves.)
func at(x: int, y: int, z: int) -> int:
	if y < 0:
		return STONE
	if y >= H:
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
			if h > 26 or top_kind(ns, x, z) != GRASS:
				continue
			var bad := 0.0
			for q in [[4, 0], [-4, 0], [0, 4], [0, -4], [2, 2], [-2, 2], [2, -2], [-2, -2], [7, 0], [-7, 0], [0, 7], [0, -7],
					[1, 0], [-1, 0], [0, 1], [0, -1]]:
				bad += absf(height(ns, x + int(q[0]), z + int(q[1])) - h)
				# (no holes)
				if top_kind(ns, x + int(q[0]), z + int(q[1])) == AIR:
					bad += 6.0
			bad += r * 0.15
			if bad < worst:
				worst = bad
				best = Vector3i(x, h, z)
			if bad < 3.0:
				return best
	return best
