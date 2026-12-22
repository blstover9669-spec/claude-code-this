class_name VoxelTerrain
extends Node3D
## V2.4.1: ground made of math. The ground is a grid of numbers, one every
## `h` metres: how far that point is from the ground's surface (below 0 means
## inside the ground). Digging a ball out of it only raises the numbers inside
## the ball (d = max(d, r - distance)), so every dig and every tunnel is just
## more math on the same grid.
## What you see is built from the numbers (surface nets: one corner in every
## grid cell the surface passes through, joined into flat low-poly facets), in
## chunks of CS cells, so a dig only rebuilds the chunks it touched.
## The physics reads the very same numbers (Phys.GRID), so what you see is what
## is solid, and a tunnel you dig is a real tunnel you can climb through.

const CS := 8

var origin := Vector3.ZERO
var size := Vector3.ONE
var h := 0.4
var inv_h := 2.5
## grid points along x, y, z (and the steps between them in `d`)
var nx := 0
var ny := 0
var nz := 0
var sy := 0
var sz := 0
## the numbers now, and as they were before any digging
var d := PackedFloat32Array()
var d0 := PackedFloat32Array()
## chunks along x, y, z, and each one's MeshInstance3D (or null: no surface)
var cnx := 0
var cny := 0
var cnz := 0
var chunk_mi: Array = []
## chunks waiting to be (re)built: digs first, then everything else
var urgent := PackedInt32Array()
var queue := PackedInt32Array()
var queued := PackedByteArray()
## chunks changed by digging since the last reset
var touched := PackedByteArray()
## (REAL SCRAMBLE, the SteamVR copy) round, not faceted: each corner faces the
## way the facets that meet there do, on average
var smooth := false


static func smoothed(v: PackedVector3Array, n: PackedVector3Array) -> PackedVector3Array:
	var sum := {}
	var keys: Array[Vector3i] = []
	keys.resize(v.size())
	for i in range(v.size()):
		var k := Vector3i(v[i] * 400.0)
		keys[i] = k
		sum[k] = (sum[k] as Vector3) + n[i] if sum.has(k) else n[i]
	var out := PackedVector3Array()
	out.resize(v.size())
	for i in range(v.size()):
		out[i] = (sum[keys[i]] as Vector3).normalized()
	return out


## the colour of a facet: colorer.call(centre, outward normal) -> Color
var colorer: Callable
## called before each chunk with something to build: (lo, hi) in world space
var chunk_begin: Callable
var mat: Material
## stats (self-test)
var built := 0
var build_us := 0
var max_chunk_us := 0
var tri_count := 0

var _verts := PackedVector3Array()
var _norms := PackedVector3Array()
var _cols := PackedColorArray()
## a chunk's cell corners while it's built (CS + 1 cells a side)
const S1 := CS + 1
const S2 := S1 * S1
var _lc := PackedVector3Array()
var _lf := PackedByteArray()


func setup(p_origin: Vector3, p_size: Vector3, cell: float) -> void:
	origin = p_origin
	h = cell
	inv_h = 1.0 / cell
	nx = ceili(p_size.x * inv_h) + 1
	ny = ceili(p_size.y * inv_h) + 1
	nz = ceili(p_size.z * inv_h) + 1
	size = Vector3(nx - 1, ny - 1, nz - 1) * h
	sy = nx
	sz = nx * ny
	d.resize(nx * ny * nz)
	d.fill(1.0)
	cnx = ceili((nx - 1) / float(CS))
	cny = ceili((ny - 1) / float(CS))
	cnz = ceili((nz - 1) / float(CS))
	chunk_mi.resize(cnx * cny * cnz)
	chunk_mi.fill(null)
	queued.resize(cnx * cny * cnz)
	queued.fill(0)
	touched.resize(cnx * cny * cnz)
	touched.fill(0)
	_lc.resize(S1 * S2)
	_lf.resize(S1 * S2)


func point(x: int, y: int, z: int) -> Vector3:
	return origin + Vector3(x, y, z) * h


## Fill the grid from a shape (shape.call(world point) -> distance). The outer
## layer of points is always kept outside the ground.
func fill(shape: Callable) -> void:
	var i := 0
	for z in range(nz):
		for y in range(ny):
			for x in range(nx):
				var v: float = shape.call(point(x, y, z))
				if x == 0 or y == 0 or z == 0 or x == nx - 1 or y == ny - 1 or z == nz - 1:
					v = maxf(v, h)
				d[i] = v
				i += 1
	d0 = d.duplicate()
	touched.fill(0)


## The starting ground from a file (made with save_ground): much faster than
## working it all out. false: no file, or not this size.
func load_ground(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() != nx * ny * nz * 4:
		return false
	d = bytes.to_float32_array()
	d0 = d.duplicate()
	touched.fill(0)
	return true


func save_ground(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(d0.to_byte_array())
	f.close()


## Back to before any digging.
func reset() -> void:
	d = d0.duplicate()
	for c in range(touched.size()):
		if touched[c] == 1:
			_enqueue(c, true)
	touched.fill(0)


## The distance to the surface at any point (between the grid points: blended).
func sample(x: float, y: float, z: float) -> float:
	return _sample(d, x, y, z)


## ...as it was before any digging.
func sample0(x: float, y: float, z: float) -> float:
	return _sample(d0, x, y, z)


func _sample(a: PackedFloat32Array, x: float, y: float, z: float) -> float:
	var fx := (x - origin.x) * inv_h
	var fy := (y - origin.y) * inv_h
	var fz := (z - origin.z) * inv_h
	var gx := clampf(fx, 0.0, nx - 1.0001)
	var gy := clampf(fy, 0.0, ny - 1.0001)
	var gz := clampf(fz, 0.0, nz - 1.0001)
	var out := 0.0
	if gx != fx or gy != fy or gz != fz:
		# outside the grid: from its edge, plus how far out
		var ex := (fx - gx) * h
		var ey := (fy - gy) * h
		var ez := (fz - gz) * h
		out = sqrt(ex * ex + ey * ey + ez * ez)
	var ix := int(gx)
	var iy := int(gy)
	var iz := int(gz)
	var tx := gx - ix
	var ty := gy - iy
	var tz := gz - iz
	var i := ix + iy * sy + iz * sz
	var a00 := a[i] + (a[i + 1] - a[i]) * tx
	var a10 := a[i + sy] + (a[i + sy + 1] - a[i + sy]) * tx
	var a01 := a[i + sz] + (a[i + sz + 1] - a[i + sz]) * tx
	var a11 := a[i + sy + sz] + (a[i + sy + sz + 1] - a[i + sy + sz]) * tx
	var b0 := a00 + (a10 - a00) * ty
	var b1 := a01 + (a11 - a01) * ty
	return b0 + (b1 - b0) * tz + out


## Dig a ball out of the ground. Returns how many grid points it changed.
func carve(c: Vector3, r: float) -> int:
	var g := (c - origin) * inv_h
	var e := r * inv_h + 1.0
	var x0 := clampi(floori(g.x - e), 1, nx - 2)
	var x1 := clampi(ceili(g.x + e), 1, nx - 2)
	var y0 := clampi(floori(g.y - e), 1, ny - 2)
	var y1 := clampi(ceili(g.y + e), 1, ny - 2)
	var z0 := clampi(floori(g.z - e), 1, nz - 2)
	var z1 := clampi(ceili(g.z + e), 1, nz - 2)
	if x0 > x1 or y0 > y1 or z0 > z1:
		return 0
	var changed := 0
	var lo := Vector3i(nx, ny, nz)
	var hi := Vector3i(-1, -1, -1)
	for z in range(z0, z1 + 1):
		var pz := origin.z + z * h - c.z
		for y in range(y0, y1 + 1):
			var py := origin.y + y * h - c.y
			var i := x0 + y * sy + z * sz
			for x in range(x0, x1 + 1):
				var px := origin.x + x * h - c.x
				var v := r - sqrt(px * px + py * py + pz * pz)
				if v > d[i]:
					d[i] = v
					changed += 1
					lo = Vector3i(mini(lo.x, x), mini(lo.y, y), mini(lo.z, z))
					hi = Vector3i(maxi(hi.x, x), maxi(hi.y, y), maxi(hi.z, z))
				i += 1
	if changed > 0:
		# (a point's change reaches the surface's corners and facets one
		# grid step around it)
		var first := chunk_at(c)
		touched[first] = 1
		_enqueue(first, true)
		_dirty(lo.x - 1, lo.y - 1, lo.z - 1, hi.x + 1, hi.y + 1, hi.z + 1)
	return changed


## The chunk a point is in.
func chunk_at(p: Vector3) -> int:
	var g := (p - origin) * inv_h
	var ci := clampi(floori(g.x / CS), 0, cnx - 1)
	var cj := clampi(floori(g.y / CS), 0, cny - 1)
	var ck := clampi(floori(g.z / CS), 0, cnz - 1)
	return ci + cj * cnx + ck * cnx * cny


## Rebuild the chunks around a point (its colours changed, say).
func refresh(p: Vector3, r: float) -> void:
	var g := (p - origin) * inv_h
	var e := r * inv_h + 1.0
	_dirty(floori(g.x - e), floori(g.y - e), floori(g.z - e), ceili(g.x + e), ceili(g.y + e), ceili(g.z + e))


## Grid points x0..x1 (etc.) changed: their chunks get rebuilt, first.
func _dirty(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int) -> void:
	var a := Vector3i(clampi(floori(x0 / float(CS)), 0, cnx - 1), clampi(floori(y0 / float(CS)), 0, cny - 1), clampi(floori(z0 / float(CS)), 0, cnz - 1))
	var b := Vector3i(clampi(floori(x1 / float(CS)), 0, cnx - 1), clampi(floori(y1 / float(CS)), 0, cny - 1), clampi(floori(z1 / float(CS)), 0, cnz - 1))
	for ck in range(a.z, b.z + 1):
		for cj in range(a.y, b.y + 1):
			for ci in range(a.x, b.x + 1):
				var c := ci + cj * cnx + ck * cnx * cny
				touched[c] = 1
				_enqueue(c, true)


func _enqueue(c: int, now: bool) -> void:
	if queued[c] == 2 or (queued[c] == 1 and not now):
		return
	if queued[c] == 1:
		# waiting at the back: move it to the front
		var at := queue.find(c)
		if at >= 0:
			queue.remove_at(at)
	queued[c] = 2 if now else 1
	if now:
		urgent.append(c)
	else:
		queue.append(c)


## Build every chunk (in the background, a few per frame: see pump()).
func queue_all() -> void:
	for c in range(cnx * cny * cnz):
		_enqueue(c, false)


func busy() -> bool:
	return not urgent.is_empty() or not queue.is_empty()


## Rebuild waiting chunks for up to `budget_us` microseconds (always at least
## one, so digging never waits long).
func pump(budget_us: int) -> void:
	var t0 := Time.get_ticks_usec()
	var first := true
	while busy():
		if not first and Time.get_ticks_usec() - t0 >= budget_us:
			break
		first = false
		var c: int
		if not urgent.is_empty():
			c = urgent[0]
			urgent.remove_at(0)
		else:
			c = queue[0]
			queue.remove_at(0)
		queued[c] = 0
		_mesh_chunk(c)


## Everything at once (shots, the self-test, the first build if it must).
func build_all() -> void:
	while busy():
		pump(1000000)


# ================================================================ meshing

func _mesh_chunk(c: int) -> void:
	var t0 := Time.get_ticks_usec()
	var x0 := (c % cnx) * CS
	var y0 := ((c / cnx) % cny) * CS
	var z0 := (c / (cnx * cny)) * CS
	var x1 := mini(x0 + CS, nx - 1)
	var y1 := mini(y0 + CS, ny - 1)
	var z1 := mini(z0 + CS, nz - 1)
	_verts = PackedVector3Array()
	_norms = PackedVector3Array()
	_cols = PackedColorArray()
	if _has_surface(x0, y0, z0, x1, y1, z1):
		if chunk_begin.is_valid():
			chunk_begin.call(point(x0, y0, z0), point(x1, y1, z1))
		# the corners of this chunk's cells (and one more on the low sides),
		# worked out once each
		_lf.fill(0)
		for z in range(z0, z1):
			for y in range(y0, y1):
				var i := x0 + y * sy + z * sz
				var l := 1 + (y - y0 + 1) * S1 + (z - z0 + 1) * S2
				for x in range(x0, x1):
					var sa := d[i] < 0.0
					if y > 0 and z > 0 and (d[i + 1] < 0.0) != sa:
						_quad(i - sy - sz, i - sz, i, i - sy, l - S1 - S2, l - S2, l, l - S1, Vector3.RIGHT if sa else Vector3.LEFT)
					if x > 0 and z > 0 and (d[i + sy] < 0.0) != sa:
						_quad(i - 1 - sz, i - sz, i, i - 1, l - 1 - S2, l - S2, l, l - 1, Vector3.UP if sa else Vector3.DOWN)
					if x > 0 and y > 0 and (d[i + sz] < 0.0) != sa:
						_quad(i - 1 - sy, i - sy, i, i - 1, l - 1 - S1, l - S1, l, l - 1, Vector3.BACK if sa else Vector3.FORWARD)
					i += 1
					l += 1
	var mi: MeshInstance3D = chunk_mi[c]
	if _verts.is_empty():
		if mi != null:
			mi.queue_free()
			chunk_mi[c] = null
	else:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts
		arrays[Mesh.ARRAY_NORMAL] = smoothed(_verts, _norms) if smooth else _norms
		arrays[Mesh.ARRAY_COLOR] = _cols
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mi == null:
			mi = MeshInstance3D.new()
			mi.name = "chunk%d" % c
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			chunk_mi[c] = mi
		mi.mesh = am
		mi.material_override = mat
	tri_count += _verts.size() / 3
	built += 1
	var us := Time.get_ticks_usec() - t0
	build_us += us
	max_chunk_us = maxi(max_chunk_us, us)


## Does the surface pass through this chunk at all?
func _has_surface(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int) -> bool:
	var first := d[x0 + y0 * sy + z0 * sz] < 0.0
	for z in range(z0, z1 + 1):
		for y in range(y0, y1 + 1):
			var i := x0 + y * sy + z * sz
			for x in range(x0, x1 + 1):
				if (d[i] < 0.0) != first:
					return true
				i += 1
	return false


## The corner the surface gets in one grid cell: the middle of where it
## crosses the cell's edges.
func _vertex(c: int, l: int) -> Vector3:
	if _lf[l] == 1:
		return _lc[l]
	var v0 := d[c]
	var v1 := d[c + 1]
	var v2 := d[c + sy]
	var v3 := d[c + sy + 1]
	var v4 := d[c + sz]
	var v5 := d[c + sz + 1]
	var v6 := d[c + sy + sz]
	var v7 := d[c + sy + sz + 1]
	var s0 := v0 < 0.0
	var s1 := v1 < 0.0
	var s2 := v2 < 0.0
	var s3 := v3 < 0.0
	var s4 := v4 < 0.0
	var s5 := v5 < 0.0
	var s6 := v6 < 0.0
	var s7 := v7 < 0.0
	var sx := 0.0
	var syy := 0.0
	var szz := 0.0
	var n := 0
	if s0 != s1:
		sx += v0 / (v0 - v1); n += 1
	if s2 != s3:
		sx += v2 / (v2 - v3); syy += 1.0; n += 1
	if s4 != s5:
		sx += v4 / (v4 - v5); szz += 1.0; n += 1
	if s6 != s7:
		sx += v6 / (v6 - v7); syy += 1.0; szz += 1.0; n += 1
	if s0 != s2:
		syy += v0 / (v0 - v2); n += 1
	if s1 != s3:
		syy += v1 / (v1 - v3); sx += 1.0; n += 1
	if s4 != s6:
		syy += v4 / (v4 - v6); szz += 1.0; n += 1
	if s5 != s7:
		syy += v5 / (v5 - v7); sx += 1.0; szz += 1.0; n += 1
	if s0 != s4:
		szz += v0 / (v0 - v4); n += 1
	if s1 != s5:
		szz += v1 / (v1 - v5); sx += 1.0; n += 1
	if s2 != s6:
		szz += v2 / (v2 - v6); syy += 1.0; n += 1
	if s3 != s7:
		szz += v3 / (v3 - v7); sx += 1.0; syy += 1.0; n += 1
	var cz := c / sz
	var cy := (c % sz) / sy
	var cx := c % sy
	var p: Vector3
	if n == 0:
		p = point(cx, cy, cz) + Vector3.ONE * (h * 0.5)
	else:
		p = origin + Vector3(cx + sx / n, cy + syy / n, cz + szz / n) * h
	_lc[l] = p
	_lf[l] = 1
	return p


func _quad(c0: int, c1: int, c2: int, c3: int, l0: int, l1: int, l2: int, l3: int, out_dir: Vector3) -> void:
	var p0 := _vertex(c0, l0)
	var p1 := _vertex(c1, l1)
	var p2 := _vertex(c2, l2)
	var p3 := _vertex(c3, l3)
	# split along the shorter diagonal (fewer slivers)
	if p0.distance_squared_to(p2) <= p1.distance_squared_to(p3):
		_tri(p0, p1, p2, out_dir)
		_tri(p0, p2, p3, out_dir)
	else:
		_tri(p0, p1, p3, out_dir)
		_tri(p1, p2, p3, out_dir)


func _tri(a: Vector3, b: Vector3, c: Vector3, out_dir: Vector3) -> void:
	var n := (b - a).cross(c - a)
	var l := n.length()
	if l < 1e-7:
		return
	n /= l
	# (Godot's front faces wind clockwise, seen from the front)
	if n.dot(out_dir) > 0.0:
		_verts.append(a)
		_verts.append(c)
		_verts.append(b)
	else:
		_verts.append(a)
		_verts.append(b)
		_verts.append(c)
		n = -n
	var col := Color(0.5, 0.5, 0.5)
	if colorer.is_valid():
		col = colorer.call((a + b + c) / 3.0, n)
	for k in range(3):
		_norms.append(n)
		_cols.append(col)
