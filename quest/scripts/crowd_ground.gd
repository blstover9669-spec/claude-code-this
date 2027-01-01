class_name CrowdGround
extends RefCounted
## (build 116) The ground, as GPU bots see it (Crowd): a picture of the map
## from above, 20 cm a dot, that says how high a shrmonk stands there, and if
## it can stand there at all. The graphics chip reads it to keep their feet on
## the ground, and a bot that wants to go somewhere looks along it to see how
## far the way is free. That's why they need no move points.
## The file is made from the real map by tools/ground_map.sh.

const FILE := "res://data/ground.bin"
const N := 256
const CELL := 0.2
## heights are kept as whole millimeters, from this far under the sea
const LOW := -8.0

static var h := PackedFloat32Array()
static var walk := PackedByteArray()
## every dot you can stand on
static var spots := PackedInt32Array()
static var tex: ImageTexture


static func cell_at(i: int) -> float:
	return (i + 0.5 - N * 0.5) * CELL


static func cell_of(x: float, z: float) -> int:
	return clampi(floori(z / CELL + N * 0.5), 0, N - 1) * N + clampi(floori(x / CELL + N * 0.5), 0, N - 1)


static func ready() -> bool:
	if h.size() == N * N:
		return true
	var f := FileAccess.open_compressed(FILE, FileAccess.READ, FileAccess.COMPRESSION_DEFLATE)
	if f == null:
		return false
	var b := f.get_buffer(N * N * 3)
	if b.size() != N * N * 3:
		return false
	put(b)
	return true


static func put(b: PackedByteArray) -> void:
	h.resize(N * N)
	walk = b.slice(N * N * 2)
	spots = PackedInt32Array()
	for i in range(N * N):
		h[i] = b.decode_u16(i * 2) / 1000.0 + LOW
		if walk[i] == 1:
			spots.append(i)
	tex = null


static func pack(heights: PackedFloat32Array, w: PackedByteArray) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(N * N * 2)
	for i in range(N * N):
		b.encode_u16(i * 2, clampi(roundi((heights[i] - LOW) * 1000.0), 0, 65535) if heights[i] < INF else 0)
	b.append_array(w)
	return b


static func save(b: PackedByteArray, path: String) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_DEFLATE)
	f.store_buffer(b)
	f.close()


## The same heights for the graphics chip.
static func texture() -> ImageTexture:
	if tex == null and ready():
		tex = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RF, h.to_byte_array()))
	return tex


## How high a shrmonk's feet are there (between the dots: a bit of each).
static func height(x: float, z: float) -> float:
	var gx := clampf(x / CELL + N * 0.5 - 0.5, 0.0, N - 1.001)
	var gz := clampf(z / CELL + N * 0.5 - 0.5, 0.0, N - 1.001)
	var i := int(gx)
	var j := int(gz)
	var kx := gx - i
	var q := j * N + i
	return lerpf(lerpf(h[q], h[q + 1], kx), lerpf(h[q + N], h[q + N + 1], kx), gz - j)


static func can(x: float, z: float) -> bool:
	return walk[cell_of(x, z)] == 1


## How far the way is free from x, z in a direction (at most `far`).
static func free_way(x: float, z: float, dx: float, dz: float, far: float) -> float:
	var gx := x / CELL + N * 0.5
	var gz := z / CELL + N * 0.5
	var was := h[clampi(int(gz), 0, N - 1) * N + clampi(int(gx), 0, N - 1)]
	var s := 1.6 # dots a step: 32 cm
	var d := 0.0
	var steps := ceili(far / (s * CELL))
	for k in range(steps):
		gx += dx * s
		gz += dz * s
		if gx < 0.0 or gz < 0.0 or gx >= N or gz >= N:
			return d
		var q := int(gz) * N + int(gx)
		if walk[q] == 0 or absf(h[q] - was) > 0.45:
			return d
		was = h[q]
		d += s * CELL
	return minf(d, far)


static func any_spot() -> Vector3:
	var q := spots[randi() % spots.size()]
	return Vector3(cell_at(q % N), h[q], cell_at(q / N))


## The nearest dot to stand on (when something put a bot where it can't be).
static func near_spot(x: float, z: float) -> Vector3:
	var ci := clampi(floori(x / CELL + N * 0.5), 0, N - 1)
	var cj := clampi(floori(z / CELL + N * 0.5), 0, N - 1)
	for r in range(0, 40):
		var best := -1
		var bd := 1e9
		for a in range(-r, r + 1):
			for b in ([-r, r] if absi(a) != r else range(-r, r + 1)):
				var i: int = ci + a
				var j: int = cj + b
				if i < 0 or j < 0 or i >= N or j >= N or walk[j * N + i] == 0:
					continue
				var d := float(a * a + b * b)
				if d < bd:
					bd = d
					best = j * N + i
		if best >= 0:
			return Vector3(cell_at(best % N), h[best], cell_at(best / N))
	return any_spot()
