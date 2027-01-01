extends RefCounted
## Makes quest/data/ground.bin: the ground that GPU bots (Crowd) look at, so
## they need no move points. It starts at the spawn and goes on from one
## little square (20 cm) to the next, wherever a shrmonk can walk: how high
## it stands there, and if it can stand there at all (not inside things, not
## in the water, not at the edge over the void).
##   tools/ground_map.sh      makes it again (after the map changed)
## The self-test looks if the file still fits the map (GROUND).

const R := Bot.BOT_R
const UP := 0.42     # a step this high is no wall
const DOWN := 0.5    # and this far down isn't the void
const EDGE := 23.7   # the island's round edge


static func bake(main) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var phys: Phys = main.level.phys
	var n := CrowdGround.N
	var h := PackedFloat32Array()
	h.resize(n * n)
	h.fill(INF)
	var walk := PackedByteArray()
	walk.resize(n * n)
	var tried := PackedByteArray()
	tried.resize(n * n)
	var s: Vector3 = main.level.spawn
	var start := CrowdGround.cell_of(s.x, s.z)
	var y0 := INF
	for k in range(40):
		y0 = stand(phys, s.x, s.z, s.y + 0.5 - k * 0.1)
		if y0 < INF:
			break
	h[start] = y0
	walk[start] = 1
	tried[start] = 1
	var open := PackedInt32Array([start])
	var at := 0
	while at < open.size():
		var c := open[at]
		at += 1
		var i := c % n
		var j := c / n
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var a: int = i + d[0]
			var b: int = j + d[1]
			if a < 1 or b < 1 or a >= n - 1 or b >= n - 1:
				continue
			var q: int = b * n + a
			if walk[q] == 1 or tried[q] >= 4:
				continue
			tried[q] += 1
			var x := CrowdGround.cell_at(a)
			var z := CrowdGround.cell_at(b)
			# (not over to the mine island: its ground can be dug away)
			if Pool.over(x, z, 0.3) or x * x + z * z > EDGE * EDGE:
				tried[q] = 9
				continue
			var y := stand(phys, x, z, h[c])
			if y == INF:
				continue
			h[q] = y
			walk[q] = 1
			open.append(q)
	# not right at the edge over the void (or next to a wall it can't see past)
	var edge := PackedByteArray()
	edge.resize(n * n)
	for q in range(n * n):
		if walk[q] == 1:
			continue
		var x := CrowdGround.cell_at(q % n)
		var z := CrowdGround.cell_at(q / n)
		if h[q] == INF and _near_walk(walk, q, n) and _void(phys, x, z, _walk_h(h, walk, q, n)):
			edge[q] = 1
	var out := walk.duplicate()
	for q in range(n * n):
		if edge[q] == 0:
			continue
		for a in range(-2, 3):
			for b in range(-2, 3):
				if a * a + b * b <= 5:
					out[clampi(q + b * n + a, 0, n * n - 1)] = 0
	# only what's still all one piece with the spawn
	out = _one_piece(out, start, n)
	# what's not ground gets its neighbor's height (so nothing dips at a wall)
	var known := h.duplicate()
	for pass_ in range(8):
		var next := known.duplicate()
		for j in range(1, n - 1):
			for i in range(1, n - 1):
				var q := j * n + i
				if known[q] < INF:
					continue
				var sum := 0.0
				var k := 0
				for o in [1, -1, n, -n]:
					if known[q + o] < INF:
						sum += known[q + o]
						k += 1
				if k > 0:
					next[q] = sum / k
		known = next
	var cells := 0
	for q in range(n * n):
		cells += out[q]
	return {"h": known, "walk": out, "cells": cells, "ms": Time.get_ticks_msec() - t0}


## How high a shrmonk's feet are if it stands at x, z, coming from a place
## this high (INF: it can't).
static func stand(phys: Phys, x: float, z: float, from: float) -> float:
	for up in [UP, 0.2, 0.05]:
		var o := Vector3(x, from + R + up, z)
		var lst := phys.gather(x, o.y, z, R + 1.2)
		if phys.sdf(o.x, o.y, o.z, lst) < R - 0.01:
			continue
		if phys.sphere_cast(lst, o, o - Vector3(0, up + DOWN, 0), R):
			# (standing on it, not hanging on the side of something steep)
			if phys.res_n.y > 0.62:
				return phys.res_pos.y - R
		return INF
	return INF


static func _near_walk(walk: PackedByteArray, q: int, n: int) -> bool:
	for o in [1, -1, n, -n]:
		if q + o >= 0 and q + o < n * n and walk[q + o] == 1:
			return true
	return false


static func _walk_h(h: PackedFloat32Array, walk: PackedByteArray, q: int, n: int) -> float:
	for o in [1, -1, n, -n]:
		if q + o >= 0 and q + o < n * n and walk[q + o] == 1:
			return h[q + o]
	return 0.0


## Nothing to stand on for a good way down.
static func _void(phys: Phys, x: float, z: float, y: float) -> bool:
	var o := Vector3(x, y + R + 0.05, z)
	var lst := phys.gather(x, y - 1.0, z, 3.0)
	if phys.sdf(o.x, o.y, o.z, lst) < R * 0.6:
		return false
	return not phys.sphere_cast(lst, o, o - Vector3(0, 1.5, 0), 0.1)


static func _one_piece(walk: PackedByteArray, start: int, n: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(n * n)
	if walk[start] == 0:
		return out
	var open := PackedInt32Array([start])
	out[start] = 1
	var at := 0
	while at < open.size():
		var c := open[at]
		at += 1
		for o in [1, -1, n, -n]:
			var q: int = c + o
			if q >= 0 and q < n * n and walk[q] == 1 and out[q] == 0:
				out[q] = 1
				open.append(q)
	return out


## (view "groundmap") Makes it, saves it, and a picture of it to look at.
static func run(main, out: String) -> void:
	var r := bake(main)
	var b := CrowdGround.pack(r["h"], r["walk"])
	CrowdGround.save(b, ProjectSettings.globalize_path(CrowdGround.FILE))
	CrowdGround.put(b)
	var n := CrowdGround.N
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for q in range(n * n):
		var y := CrowdGround.h[q]
		var c := Color.from_hsv(clampf(0.6 - y * 0.12, 0.0, 0.8), 0.7, 0.95) if CrowdGround.walk[q] == 1 else Color(0.12, 0.12, 0.14)
		img.set_pixel(q % n, q / n, c)
	img.resize(n * 4, n * 4, Image.INTERPOLATE_NEAREST)
	img.save_png(out)
	print("GROUND MAP: %d dots (%.0f square meters), %d ms, %d bytes" % [r["cells"], r["cells"] * CrowdGround.CELL * CrowdGround.CELL, r["ms"],
		FileAccess.get_file_as_bytes(CrowdGround.FILE).size()])
