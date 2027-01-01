class_name ShroomCraft
extends Node3D
## (build 95) ShroomCraft BETA: a world of blocks, in through its button in the
## Testing place. Grass, dirt, stone and (build 97) trees, made by 16-bit world generation
## (BlockWorld), as far as you go, with its own day and night. You can break
## blocks and place them (CraftBuild). Alone the world is yours until you close
## the game (then it's another one); everyone in a room is in the same one, at
## the same time of day, and sees everyone's blocks (the host keeps them).
## EXIT, a sign that's always near you: back to the Testing place.
## Like in there, nobody outside sees or hears you.

const AT := Vector3(0, 2000, 0)
const VERSION := "V1.4"
## how far you see (in BlockWorld's pieces), and how far away one goes again
const SEE := 5
const GONE := 7
## a whole day and night (seconds), and when you come in alone: early morning
const DAY_LEN := 420.0
const START := 0.07
const PANEL := Color("#20232b")
const RIM := Color("#d0d4dc")
const INK := Color("#1d2028")
const ORANGE := Color("#ff8a5b")
const BTN_D := 0.03
const SIGN_H := 0.95
## the sign comes along when you're this far from it
const SIGN_FAR := 11.0

const BLOCK_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform sampler2DArray tiles : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D missing : source_color, filter_linear_mipmap, repeat_enable;
// (the copy with no textures)
uniform bool none = false;
// what the sky gives now, and what's far away turns into
uniform vec3 sky_light = vec3(1.0);
uniform vec2 far_at = vec2(26.0, 45.0);
// (the sky's own colors, as in its shader)
uniform vec3 top_col = vec3(0.1, 0.3, 0.9);
uniform vec3 low_col = vec3(0.6, 0.8, 1.0);
uniform vec3 glow_col = vec3(1.0, 0.4, 0.1);
uniform float glow = 0.0;
uniform float sun_side = 1.0;
// (build 115) the flashlights that are on: where, and which way
uniform int torches = 0;
uniform vec4 torch_at[4];
uniform vec3 torch_way[4];
varying vec3 world;
varying vec3 p;
varying float lit;
varying flat int side;
varying flat int pic;
void vertex() {
	p = VERTEX / 0.6;
	lit = COLOR.r;
	side = int(COLOR.g * 8.0 + 0.5);
	pic = int(COLOR.b * 8.0 + 0.5);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = side < 2 ? p.xz : (side < 4 ? vec2(p.z, -p.y) : vec2(p.x, -p.y));
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	// (no two blocks next to each other are the same)
	vec2 cell = floor(uv);
	vec2 r = fract(sin(vec2(dot(cell, vec2(12.99, 78.23)), dot(cell, vec2(39.35, 11.14)))) * 4375.85);
	bool gone = pic == 8 || none;
	if (r.x > 0.5 && !gone) { uv.x = -uv.x; dx.x = -dx.x; dy.x = -dy.x; }
	if (r.y > 0.5 && pic != 1 && pic != 7 && !gone) { uv.y = -uv.y; dx.y = -dx.y; dy.y = -dy.y; }
	// (sharp pixels, but smooth right on their edges: no flicker in a headset)
	vec2 px = uv * 16.0;
	vec2 seam = floor(px + 0.5);
	vec2 wide = max((abs(dx) + abs(dy)) * 16.0, vec2(1e-4));
	px = seam + clamp((px - seam) / wide, vec2(-0.5), vec2(0.5));
	vec3 c = textureGrad(tiles, vec3(px / 16.0, float(min(pic, 7))), dx, dy).rgb;
	if (gone) {
		// (a block this game has no picture for; not in a mirror on any side)
		vec2 way = side == 0 || side == 3 || side == 4 ? vec2(1.0) : vec2(-1.0, 1.0);
		c = textureGrad(missing, uv * way, dx * way, dy * way).rgb;
	}
	float shade = side == 0 ? 1.0 : (side == 1 ? 0.45 : (side < 4 ? 0.66 : 0.82));
	vec3 light = lit * lit * shade * sky_light;
	if (torches > 0) {
		vec3 out_ = side < 2 ? vec3(0.0, side == 0 ? 1.0 : -1.0, 0.0) : (side < 4 ? vec3(side == 2 ? 1.0 : -1.0, 0.0, 0.0) : vec3(0.0, 0.0, side == 4 ? 1.0 : -1.0));
		float sum = 0.0;
		for (int i = 0; i < torches; i++) {
			vec3 v = world - torch_at[i].xyz;
			float d = max(length(v), 0.05);
			v /= d;
			float beam = smoothstep(0.891, 0.974, dot(v, torch_way[i])) * (0.30 + 0.70 * max(-dot(v, out_), 0.0));
			sum += torch_at[i].w * (beam * 1.15 / (1.0 + d * d * 0.03) * (1.0 - smoothstep(11.0, 17.0, d)) + 0.14 / (1.0 + d * d * 1.5));
		}
		// (in the sun you hardly see it)
		light += sum * vec3(1.0, 0.94, 0.78) * (0.45 + 0.55 * lit) * (1.0 - 0.86 * min(light.g, 1.0));
	}
	c *= light;
	float far = smoothstep(far_at.x, far_at.y, length(VERTEX));
	if (far > 0.0) {
		vec3 d = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
		vec3 sky = mix(low_col, top_col, smoothstep(0.0, 0.62, d.y));
		float near = max(d.x * sun_side / max(length(d.xz), 1e-3), 0.0);
		sky = mix(sky, glow_col, glow * near * near * (1.0 - smoothstep(-0.05, 0.42, d.y)));
		c = mix(c, sky, far);
	}
	ALBEDO = c;
}
"""
## the sky: the sun goes over it and down, then the moon (both square), stars
const SKY_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 top_col = vec3(0.1, 0.3, 0.9);
uniform vec3 low_col = vec3(0.6, 0.8, 1.0);
uniform vec3 glow_col = vec3(1.0, 0.4, 0.1);
uniform float glow = 0.0;
uniform float night = 0.0;
uniform float turn = 0.0;
varying vec3 dir;
void vertex() { dir = VERTEX; }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec3 d = normalize(dir);
	vec3 sun = vec3(cos(turn), sin(turn), 0.0);
	vec3 c = mix(low_col, top_col, smoothstep(0.0, 0.62, d.y));
	// the sky glows where the sun comes up or goes down
	float near = max(dot(normalize(vec3(d.x, 0.0, d.z) + 1e-4), vec3(sign(sun.x), 0.0, 0.0)), 0.0);
	c = mix(c, glow_col, glow * pow(near, 2.0) * (1.0 - smoothstep(-0.05, 0.42, d.y)));
	// (turned with the sun: its own directions)
	vec3 q = vec3(dot(d, sun), dot(d, vec3(-sun.y, sun.x, 0.0)), d.z);
	if (night > 0.0) {
		vec3 a = abs(q);
		vec2 uv = a.x >= a.y && a.x >= a.z ? q.zy / a.x : (a.y >= a.z ? q.xz / a.y : q.xy / a.z);
		float f = a.x >= a.y && a.x >= a.z ? sign(q.x) : (a.y >= a.z ? sign(q.y) * 2.0 : sign(q.z) * 3.0);
		vec2 cell = floor(uv * 60.0);
		vec2 in_ = abs(fract(uv * 60.0) - 0.5);
		float r = h2(cell + f * 71.0);
		c += vec3(0.85, 0.9, 1.0) * step(0.988, r) * step(max(in_.x, in_.y), 0.12 + 0.20 * fract(r * 977.0)) * night * smoothstep(-0.02, 0.15, d.y) * (0.45 + 0.55 * fract(r * 313.0));
	}
	vec2 on = q.yz / max(abs(q.x), 1e-3);
	float m = max(abs(on.x), abs(on.y));
	if (q.x > 0.0) {
		c = mix(c, vec3(1.0, 0.86, 0.45), step(m, 0.105));
		c = mix(c, vec3(1.0, 0.97, 0.80), step(m, 0.075));
	} else {
		vec2 px = floor((on / 0.078 * 0.5 + 0.5) * 8.0);
		float dark = step(0.68, h2(px + 3.0));
		c = mix(c, mix(vec3(0.86, 0.89, 0.96), vec3(0.62, 0.66, 0.76), dark), step(m, 0.078) * smoothstep(0.0, 0.25, night + 0.05));
	}
	ALBEDO = c;
}
"""

var main
var player: VRPlayer
var sfx: Sfx
var level
var inside := false
var world: BlockWorld
var build: CraftBuild
## The worlds there are, by name ("solo", or "room ..."): {seed, edits: every
## block that was broken or placed, bag: how many blocks of each kind you have,
## bar: which kind is in which of the inventory's slots (0: empty), held: the
## kind you'd place}; and the one that's here now.
var stores := {}
var here := {}
var here_key := ""
## which world it is (a new one starts from nothing), and what's being made
var epoch := 0
var tasks: Array = []
var busy := {}
var done: Array = []
## (build 96) after a block changed: the pieces that have to be looked at again
## (all of one change show together), how often each was changed, and which
## time is the one you see
var quick: Array = []
var quick_done: Array = []
var jobs := {}
var job_n := 0
var ver := {}
var seen_ver := {}
## pieces to be made again from nothing
var stale := {}
var lock := Mutex.new()
var shown := {}
var order: Array = []
var most_tasks := 2
var col := -1
var mat: ShaderMaterial
var sky: MeshInstance3D
var sky_mat: ShaderMaterial
## the time of day (0: the sun comes up, 0.5: it's down)
var time := START
## (pictures, tests) hold the time here
var hold := -1.0
var saved := {}
var night := 0.0
## the EXIT sign
var sign: Node3D
var sign_cols := PackedInt32Array()
## (when it's looked for a new place again)
var sign_next := 0.0
var btn_mat: ShaderMaterial
var btn_in := [false, false]
var cool := 0.0
var start := Vector3i.ZERO
var clock := 0.0
## (self-test) hands to poke with; how long the slowest chunk's mesh took
var fake_hands: Array = []
var worst_us := 0


func setup(p_main) -> void:
	main = p_main
	player = main.player
	sfx = main.sfx
	level = main.level
	most_tasks = clampi(OS.get_processor_count() - 3, 1, 3)
	for z in range(-SEE, SEE + 1):
		for x in range(-SEE, SEE + 1):
			if x * x + z * z <= SEE * SEE + 1:
				order.append(Vector2i(x, z))
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	build = CraftBuild.new()
	add_child(build)
	build.setup(self)
	light = CraftLight.new()
	add_child(light)
	light.setup(self)
	share = CraftShare.new()
	add_child(share)
	share.setup(self)


func _exit_tree() -> void:
	for t in tasks + quick:
		WorkerThreadPool.wait_for_task_completion(t)
	tasks.clear()
	quick.clear()


## Is a hand's trigger (grip) busy with blocks? (FLY and PLATFORMS ask.)
func uses(side: int, what: String) -> bool:
	return inside and build.using(side, what)


## Is that spot (someone's head) in here? (Nothing else is up this high.)
static func holds(p: Vector3) -> bool:
	return p.y > AT.y - 200.0


# ==================================================================== the look

## The blocks' pictures: grass from above and from the side, dirt, stone, bark,
## the rings in wood, leaves, planks. (All made up here, pixel by pixel.)
static func tiles() -> Texture2DArray:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 95
	var pick := func(list: Array, w: Array) -> Color:
		var r := rnd.randf()
		for i in range(list.size()):
			r -= float(w[i])
			if r <= 0.0:
				return Color(list[i])
		return Color(list[0])
	var green := ["#6cb950", "#5dab46", "#7cc65c", "#4f993c", "#8fd46c"]
	var brown := ["#8a5a3a", "#9a6642", "#7a4d31", "#a97650", "#6a4229"]
	var gray := ["#8c8a96", "#9a98a4", "#7e7c88", "#a8a6b2", "#6f6d79"]
	var out: Array[Image] = []
	var bark := ["#6e4c2f", "#5b3d25", "#7d5937", "#4a311d", "#8b6641"]
	var leaf := ["#3f8f3a", "#347a30", "#4da246", "#296527", "#66b556"]
	for t in range(8):
		var im := Image.create(16, 16, false, Image.FORMAT_RGB8)
		var streak := []
		for x in range(16):
			streak.append(pick.call(bark, [0.36, 0.26, 0.20, 0.10, 0.08]))
		for y in range(16):
			for x in range(16):
				var c: Color
				if t == 0:
					c = pick.call(green, [0.40, 0.25, 0.20, 0.10, 0.05])
				elif t == 3:
					c = pick.call(gray, [0.46, 0.22, 0.20, 0.07, 0.05])
				elif t == 4:
					# (bark runs up and down, broken here and there)
					c = streak[x] if rnd.randf() > 0.20 else pick.call(bark, [0.30, 0.30, 0.10, 0.25, 0.05])
				elif t == 5:
					# (a ring every other pixel, bark round it)
					var ring := int(maxf(absf(x - 7.5), absf(y - 7.5)))
					c = pick.call(bark, [0.4, 0.3, 0.2, 0.1, 0.0]) if ring == 7 else (Color("#bd9560") if ring % 2 == 0 else Color("#a27a48"))
					c = c.darkened(rnd.randf() * 0.07)
				elif t == 6:
					c = pick.call(leaf, [0.34, 0.26, 0.20, 0.13, 0.07])
				elif t == 7:
					# (three boards, each with its own color and grain, a dark
					# gap under it, and somewhere a joint with a nail on each side)
					var board := 0 if y < 5 else (1 if y < 11 else 2)
					var row: int = y - [0, 5, 11][board]
					c = Color(["#c59a63", "#b98d57", "#cca46e"][board])
					c = c.darkened(0.10 if (row * 5 + int(x / 4) * 3 + board * 2) % 7 == 0 else rnd.randf() * 0.05)
					var joint: int = [11, 4, 8][board]
					if y == [4, 10, 15][board] or x == joint:
						c = Color("#7c5a34")
					elif row == 1 and absi(x - joint) == 2:
						c = Color("#6a4a2b")
				else:
					c = pick.call(brown, [0.42, 0.24, 0.20, 0.08, 0.06])
				im.set_pixel(x, y, c)
		if t == 3:
			# a few cracks
			for k in range(5):
				var x := rnd.randi_range(0, 15)
				var y := rnd.randi_range(0, 15)
				for q in range(rnd.randi_range(3, 6)):
					im.set_pixel(posmod(x, 16), posmod(y, 16), Color("#66646f"))
					im.set_pixel(posmod(x, 16), posmod(y - 1, 16), Color("#a4a2ae"))
					x += 1
					y += rnd.randi_range(0, 1) if k % 2 == 0 else -rnd.randi_range(0, 1)
		if t == 2 or t == 1:
			# little stones in the earth
			for k in range(6):
				im.set_pixel(rnd.randi_range(0, 15), rnd.randi_range(5, 15), Color("#b7a698"))
		if t == 1:
			# the grass hangs over the edge
			for x in range(16):
				var down := 3 + rnd.randi_range(0, 2)
				for y in range(down):
					im.set_pixel(x, y, pick.call(green, [0.40, 0.25, 0.20, 0.10, 0.05]))
				im.set_pixel(x, down, Color("#5a3a24"))
		im.generate_mipmaps()
		out.append(im)
	var a := Texture2DArray.new()
	a.create_from_images(out)
	return a


func _make_look() -> void:
	if mat != null:
		return
	mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BLOCK_SHADER
	mat.shader = sh
	mat.set_shader_parameter("tiles", tiles())
	mat.set_shader_parameter("missing", MissingTexture.tile())
	mat.set_shader_parameter("none", MissingTexture.none)
	var far := SEE * BlockWorld.CS * BlockWorld.B
	mat.set_shader_parameter("far_at", Vector2(far * 0.52, far * 0.94))
	sky_mat = ShaderMaterial.new()
	var ss := Shader.new()
	ss.code = SKY_SHADER
	sky_mat.shader = ss
	sky_mat.render_priority = -99
	sky = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 400.0
	sm.height = 800.0
	sm.radial_segments = 24
	sm.rings = 12
	sky.mesh = sm
	sky.material_override = sky_mat
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.extra_cull_margin = 16384.0
	sky.visible = false
	add_child(sky)


# ================================================================== the world

## Everyone in a room is in the same world; alone you have your own.
func which() -> String:
	if main.net.in_room():
		return "room " + str(main.net.my_id if main.net.mode == Net.HOSTING else main.net.host_id)
	return "solo"


func store(k: String) -> Dictionary:
	if not stores.has(k):
		var s := randi() if k == "solo" else hash("ShroomCraft " + k.substr(5))
		stores[k] = CraftBuild.fresh(s)
	return stores[k]


## A world starts to make itself (already while you're in the Testing place, so
## it's there when you push the button).
func prepare() -> void:
	if inside:
		return
	if world == null or here_key != which():
		_new_world(which())
		_ask()


## where you were when everything round you was made (nothing to do till you move)
var full_at := Vector2i(1 << 30, 0)


func _new_world(k: String) -> void:
	_forget()
	_make_look()
	here_key = k
	here = store(k)
	world = BlockWorld.new()
	world.setup(int(here["seed"]), AT, here["edits"])
	start = world.start_block()


## What you see of it all goes (the blocks you broke and placed are kept).
func _forget() -> void:
	for k in shown:
		(shown[k] as Node).queue_free()
	shown.clear()
	busy.clear()
	jobs.clear()
	ver.clear()
	seen_ver.clear()
	stale.clear()
	lock.lock()
	done.clear()
	quick_done.clear()
	lock.unlock()
	if world != null:
		world.forget()
	world = null
	full_at = Vector2i(1 << 30, 0)
	epoch += 1


func _work(e: int, s: int, key: Vector2i, v: int, changed: Array) -> void:
	var r := BlockWorld.build(s, key, changed)
	r["epoch"] = e
	r["ver"] = v
	lock.lock()
	done.append(r)
	lock.unlock()


func _work_quick(e: int, job: int, key: Vector2i, v: int, b: PackedByteArray) -> void:
	var r := BlockWorld.mesh(b)
	r["epoch"] = e
	r["job"] = job
	r["key"] = key
	r["ver"] = v
	lock.lock()
	quick_done.append(r)
	lock.unlock()


func _here() -> Vector2i:
	var b := world.block_of(player.head) if inside else start
	return Vector2i(b.x >> 4, b.z >> 4)


func _clear_done(list: Array) -> void:
	for i in range(list.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(list[i]):
			WorkerThreadPool.wait_for_task_completion(list[i])
			list.remove_at(i)


## Changed pieces that are ready show (all of one change in the same moment).
func _quick_step() -> void:
	_clear_done(quick)
	if jobs.is_empty():
		return
	lock.lock()
	var got := quick_done
	quick_done = []
	lock.unlock()
	for r in got:
		if int(r["epoch"]) != epoch or not jobs.has(r["job"]):
			continue
		var j: Dictionary = jobs[r["job"]]
		(j["got"] as Array).append(r)
		if (j["got"] as Array).size() < int(j["all"]):
			continue
		jobs.erase(r["job"])
		for q in j["got"]:
			if shown.has(q["key"]) and int(q["ver"]) > int(seen_ver.get(q["key"], -1)):
				seen_ver[q["key"]] = int(q["ver"])
				(shown[q["key"]] as MeshInstance3D).mesh = _mesh_of(q)


## What's near gets made (the nearest first), what's far goes.
func _grow(many: int) -> void:
	_clear_done(tasks)
	if world == null:
		return
	_quick_step()
	var at := _here()
	if at == full_at and stale.is_empty():
		return
	while many > 0:
		lock.lock()
		var r = done.pop_front() if not done.is_empty() else null
		lock.unlock()
		if r == null:
			break
		if int(r["epoch"]) != epoch:
			continue
		busy.erase(r["key"])
		_show(r)
		many -= 1
	var missing := tasks.size() >= most_tasks
	if not missing:
		for o in order:
			var key: Vector2i = at + (o as Vector2i)
			if world.chunks.has(key) and not stale.has(key):
				continue
			missing = true
			if busy.has(key):
				continue
			busy[key] = true
			stale.erase(key)
			tasks.append(WorkerThreadPool.add_task(_work.bind(epoch, world.seed_num, key, int(ver.get(key, 0)), world.changed_near(key))))
			if tasks.size() >= most_tasks:
				break
	if not missing:
		full_at = at
	for k in shown.keys():
		if maxi(absi(k.x - at.x), absi(k.y - at.y)) > GONE or (stale.has(k) and (k - at).length_squared() > SEE * SEE + 1):
			(shown[k] as Node).queue_free()
			shown.erase(k)
			stale.erase(k)
			world.drop(k)
	for k in stale.keys():
		if not world.chunks.has(k):
			stale.erase(k)


func _show(r: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var key: Vector2i = r["key"]
	if int(r["ver"]) != int(ver.get(key, 0)):
		# (a block changed while it was being made: once more)
		stale[key] = true
		if shown.has(key):
			return
	world.put(r)
	seen_ver[key] = int(r["ver"])
	if shown.has(key):
		(shown[key] as Node).queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_of(r)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = AT + Vector3(key.x, 0, key.y) * BlockWorld.CS * BlockWorld.B
	add_child(mi)
	shown[key] = mi
	worst_us = maxi(worst_us, Time.get_ticks_usec() - t0)


func _mesh_of(r: Dictionary) -> ArrayMesh:
	if (r["idx"] as PackedInt32Array).is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = r["verts"]
	arr[Mesh.ARRAY_COLOR] = r["cols"]
	arr[Mesh.ARRAY_INDEX] = r["idx"]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


# ============================================================= blocks changing

## A block breaks (AIR) or is placed, here and now: it's solid (or not) at
## once, and shows a moment later. False: nothing changed.
func change(c: Vector3i, id: int) -> bool:
	if world == null or not world.set_block(c, id):
		return false
	var keys := []
	for z in range(-1, 2):
		for x in range(-1, 2):
			var k := BlockWorld.key_of(c + Vector3i(x, 0, z))
			if k not in keys:
				keys.append(k)
	job_n += 1
	var all := 0
	for k in keys:
		ver[k] = int(ver.get(k, 0)) + 1
		if not shown.has(k):
			continue
		var b := world.with_border(k)
		if b.is_empty():
			stale[k] = true
			continue
		all += 1
		quick.append(WorkerThreadPool.add_task(_work_quick.bind(epoch, job_n, k, ver[k], b), true))
	if all > 0:
		jobs[job_n] = {"all": all, "got": []}
	# hands that held on to it let go; one that's in the way of it does too
	for h in player.hands:
		if h.contact and h.col == col and absf(world.sample(h.anchor.x, h.anchor.y, h.anchor.z) - VRPlayer.HAND_R) > 0.03:
			h.contact = false
	# the EXIT sign doesn't float, or stand in a block
	if sign != null and inside:
		var s := world.block_of(sign.global_position + Vector3(0, 0.1, 0))
		if absi(s.x - c.x) <= 1 and absi(s.z - c.z) <= 1 and (world.at(s.x, s.y - 1, s.z) == BlockWorld.AIR \
				or world.at(s.x, s.y, s.z) != BlockWorld.AIR or world.at(s.x, s.y + 1, s.z) != BlockWorld.AIR):
			var look: Vector3 = player.head_basis * Vector3(0, 0, -1)
			look.y = 0.0
			_plant_sign(player.head, look.normalized() if look.length() > 0.1 else Vector3(0, 0, -1), 3.0)
	return true


# --- in a room: the host keeps everyone's blocks. Someone who comes in asks for
# all of them ("cbq" -> "cba"); whoever breaks or places one says so ("cb"), the
# host tells everyone else, or says no when someone else was quicker ("cbn").

## (build 115) the flashlights, and what the others in there are doing
var light: CraftLight
var share: CraftShare
## (hosting) who asked for the blocks, and how many changes they may still make
## right now; (joined) do we have them all, and what came so far
var told := {}
var told_room := ""
var budget := {}
var have_all := false
var coming: Array = []


var asked_at := -99.0


## (build 115) In someone's room, until all their blocks are here: what you broke
## or placed meanwhile would be gone for you again, but not for them. (A few
## seconds at most: an older game may never answer.)
func waiting() -> bool:
	return main.net.mode == Net.JOINED and not have_all and clock - asked_at < 6.0


func _ask() -> void:
	asked_at = clock
	have_all = main.net.mode != Net.JOINED
	coming.clear()
	if not have_all:
		main.net.send_event_host({"t": "cbq"})


## You broke or placed one (was: what you broke).
func tell(c: Vector3i, id: int, was: int) -> void:
	if not main.net.in_room() or here_key != which():
		return
	if main.net.mode == Net.JOINED:
		main.net.send_event_host({"t": "cb", "e": [c.x, c.y, c.z, id], "w": was})
	else:
		_pass_on(c, id, 0)


func _pass_on(c: Vector3i, id: int, from: int) -> void:
	for s in told.keys():
		if not main.net.players.has(s):
			told.erase(s)
		elif s != from:
			main.net.send_event_to(s, {"t": "cb", "e": [c.x, c.y, c.z, id]})


## What's there in a world, also when it isn't the one you're in.
func _now_at(st: Dictionary, c: Vector3i) -> int:
	if world != null and is_same(st, here) and world.chunks.has(BlockWorld.key_of(c)):
		return world.at(c.x, c.y, c.z)
	var some: Dictionary = (st["edits"] as Dictionary).get(BlockWorld.key_of(c), {})
	return int(some[c]) if some.has(c) else BlockWorld.made_at(_noises_of(st), c.x, c.y, c.z)


func _noises_of(st: Dictionary) -> Array:
	if not st.has("ns"):
		st["ns"] = BlockWorld.noises(int(st["seed"]))
	return st["ns"]


func _set_in(st: Dictionary, c: Vector3i, id: int) -> void:
	if world != null and is_same(st, here):
		var was := world.at(c.x, c.y, c.z)
		if change(c, id) and inside and world.middle(c).distance_to(player.head) < 25.0:
			build.bits(c, was if id == BlockWorld.AIR else id, id == BlockWorld.AIR)
	else:
		BlockWorld.keep(st["edits"], _noises_of(st), c, id)


## A place in a message, or null.
static func _cell(e) -> Variant:
	if typeof(e) != TYPE_ARRAY or (e as Array).size() != 4:
		return null
	for v in e:
		if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
			return null
	var c := Vector3i(int(e[0]), int(e[1]), int(e[2]))
	if absi(c.x) > 1000000 or absi(c.z) > 1000000 or c.y <= BlockWorld.BOTTOM or c.y > BlockWorld.HIGHEST or int(e[3]) < 0 or int(e[3]) >= BlockWorld.MOST_KINDS:
		return null
	return c


## Hosting: someone in the room asks for the blocks, or changed one.
func host_event(s: int, ev: Dictionary) -> void:
	# (build 115: whoever's in there. Their own game says who may go in, and
	# that's some without a rank too, like who may see GUS: the host didn't
	# answer them, so they were all alone with their blocks)
	var p: Dictionary = main.net.players.get(s, {})
	var st := store(which())
	if told_room != which():
		told.clear()
		told_room = which()
	if str(ev["t"]) == "cbq":
		told[s] = true
		var all := pack(st["edits"])
		var parts := maxi(1, ceili(all.size() / float(PART)))
		for i in range(parts):
			var piece := all.slice(i * PART, (i + 1) * PART)
			main.net.send_event_to(s, {"t": "cba", "i": i, "n": parts, "d": Marshalls.raw_to_base64(piece) if not piece.is_empty() else ""})
		return
	if str(ev["t"]) == "ch":
		# what they hold and do: everyone in there sees it
		var head: Vector3 = (p.get("pose", {}) as Dictionary).get("h", Vector3.ZERO)
		if told.has(s) and holds(head):
			share.heard(s, ev, clock)
			if clock - float(share.who[s].get("passed", -9.0)) > 0.04:
				share.who[s]["passed"] = clock
				share.pass_on(CraftShare.clean(share.who[s]), s)
		return
	var c = _cell(ev.get("e"))
	if c == null or not told.has(s):
		return
	# (only near where they are, and not faster than anyone can)
	var id := int(ev["e"][3])
	var h: Vector3 = (p.get("pose", {}) as Dictionary).get("h", Vector3.ZERO)
	var mid := AT + (Vector3(c) + Vector3(0.5, 0.5, 0.5)) * BlockWorld.B
	var left: Array = budget.get(s, [12.0, clock])
	left[0] = minf(12.0, float(left[0]) + (clock - float(left[1])) * 8.0)
	left[1] = clock
	budget[s] = left
	var was := _now_at(st, c)
	if not holds(h) or h.distance_to(mid) > 6.0 or float(left[0]) < 1.0 or (id == BlockWorld.AIR) == (was == BlockWorld.AIR):
		# (b: what they think they broke: someone else has that one)
		main.net.send_event_to(s, {"t": "cbn", "e": [c.x, c.y, c.z, was], "w": id, "b": ev.get("w", 0) if id == BlockWorld.AIR else 0})
		return
	left[0] = float(left[0]) - 1.0
	_set_in(st, c, id)
	_pass_on(c, id, s)


## In someone's room: all the blocks, one that changed, or a no.
func client_event(ev: Dictionary) -> void:
	var st := store(which())
	if str(ev["t"]) == "cba":
		if int(ev.get("i", 0)) == 0:
			coming.clear()
		coming.append(str(ev.get("d", "")))
		if coming.size() == int(ev.get("n", 1)):
			var raw := PackedByteArray()
			for d in coming:
				if d != "":
					raw.append_array(Marshalls.base64_to_raw(d))
			coming.clear()
			_take_all(st, raw)
			have_all = true
		return
	if str(ev["t"]) == "ch":
		if inside and CraftShare._num(ev.get("s")) and int(ev["s"]) != main.net.my_slot:
			share.heard(int(ev["s"]), ev, clock)
		return
	var c = _cell(ev.get("e"))
	if c == null or not have_all:
		return
	_set_in(st, c, int(ev["e"][3]))
	var w := int(ev.get("w", 0))
	if str(ev["t"]) == "cbn" and w > BlockWorld.AIR and w < BlockWorld.MOST_KINDS:
		# (someone was quicker: you keep the block you wanted to place)
		CraftBuild.give(st, w)
		build._paint()
	# (...and only one of you gets a block you both broke)
	var b = ev.get("b", 0)
	if str(ev["t"]) == "cbn" and CraftShare._num(b) and int(b) > BlockWorld.AIR and int(b) < BlockWorld.MOST_KINDS and int(st["bag"][int(b)]) > 0:
		CraftBuild.take(st, int(b))
		build._paint()


## All the changes in a world, 10 bytes each (x, z, y, kind), and back.
const PART := 20000


static func pack(edits: Dictionary) -> PackedByteArray:
	var b := PackedByteArray()
	for k in edits:
		for c: Vector3i in edits[k]:
			var o := b.size()
			b.resize(o + 10)
			b.encode_s32(o, c.x)
			b.encode_s32(o + 4, c.z)
			b[o + 8] = c.y
			b[o + 9] = int(edits[k][c])
	return b


func _take_all(st: Dictionary, raw: PackedByteArray) -> void:
	var edits: Dictionary = st["edits"]
	var touched := {}
	for k in edits:
		touched[k] = true
	edits.clear()
	for o in range(0, raw.size() - 9, 10):
		var c := Vector3i(raw.decode_s32(o), raw[o + 8], raw.decode_s32(o + 4))
		if _cell([c.x, c.y, c.z, raw[o + 9]]) == null:
			continue
		var k := BlockWorld.key_of(c)
		if not edits.has(k):
			edits[k] = {}
		edits[k][c] = int(raw[o + 9])
		touched[k] = true
	if world == null or not is_same(st, here):
		return
	# (what's there already is made again with them)
	for k in touched:
		for z in range(-1, 2):
			for x in range(-1, 2):
				var q: Vector2i = k + Vector2i(x, z)
				ver[q] = int(ver.get(q, 0)) + 1
				if world.chunks.has(q):
					stale[q] = true


## The ground round a block is all there.
func _ready_round(b: Vector3i, r := 1) -> bool:
	for z in range(-r, r + 1):
		for x in range(-r, r + 1):
			if not world.chunks.has(Vector2i((b.x >> 4) + x, (b.z >> 4) + z)):
				return false
	return true


# =============================================================== in and out

func enter() -> void:
	if inside or not main.vents.may_enter():
		return
	prepare()
	# (it's been making itself since you came into the Testing place: if you
	# were quicker, this is what's left of the ground right round you)
	var t0 := Time.get_ticks_msec()
	while not _ready_round(start) and Time.get_ticks_msec() - t0 < 6000:
		_grow(4)
		OS.delay_msec(2)
	inside = true
	main.dark(0.25)
	sfx._play2d("whoosh", 0.6, 0.9)
	var ph: Phys = player.phys
	if col < 0:
		col = ph.add_blocks(world)
		# (the EXIT sign: its board and its post)
		for k in range(2):
			sign_cols.append(ph.add_box(Vector3(0, -5000, 0), Vector3(0.01, 0.01, 0.01), Basis.IDENTITY, "wood"))
	ph.blocks = world
	player.phys_only = PackedInt32Array([col, sign_cols[0], sign_cols[1]])
	time = START
	_tick(0.0)
	_borrow_sky()
	var at := _on_top(start)
	main.vents._move_to(at, Vector3(0, 0, -1))
	_plant_sign(at, Vector3(0, 0, -1), 1.9)
	build.start()
	light.start()
	share.start()
	main.ui.toast("ShroomCraft BETA %s (EXIT is behind you)" % VERSION, Color("#8fd46c"))


## Where your head goes, standing on top of a column.
func _on_top(b: Vector3i) -> Vector3:
	return AT + Vector3(b.x + 0.5, world.top_at(b.x, b.z) + 1.0, b.z + 0.5) * BlockWorld.B + Vector3(0, 0.95, 0)


## EXIT: back to the Testing place, in front of the button.
func leave() -> void:
	if not inside:
		return
	_out()
	main.blink()
	sfx._play2d("whoosh", 0.6, 1.1)
	main.test_place.enter()
	if main.test_place.inside:
		main.vents._move_to(TestPlace.AT + TestPlace.CRAFT + Vector3(-1.5, -0.25, 0), Vector3(1, 0, 0))


## Out, wherever you are now: the world goes, the sky's given back.
func _out() -> void:
	inside = false
	build.stop()
	light.stop()
	share.stop()
	player.phys_only = PackedInt32Array()
	for i in sign_cols:
		player.phys.set_box(i, Vector3(0, -5000, 0), Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)
	if sign != null:
		sign.queue_free()
		sign = null
	_give_sky_back()
	_forget()


# ============================================================ day and night

func _borrow_sky() -> void:
	var env: Environment = level.env
	saved = {"sky": level.sky.visible, "bare": level.bare, "sun": level.sun.basis, "begin": env.fog_depth_begin, "end": env.fog_depth_end,
		"snow": level.snowfall.visible if level.snowfall else false}
	level.sky.visible = false
	level.bare = true
	if level.snowfall:
		level.snowfall.visible = false
	sky.visible = true
	_paint_sky(true)


func _give_sky_back() -> void:
	if sky:
		sky.visible = false
	if saved.is_empty():
		return
	var env: Environment = level.env
	level.sky.visible = saved["sky"]
	level.bare = saved["bare"]
	level.sun.basis = saved["sun"]
	env.fog_depth_begin = saved["begin"]
	env.fog_depth_end = saved["end"]
	if level.snowfall:
		level.snowfall.visible = saved["snow"]
	saved = {}
	level.set_night(level.night)


## Time goes on. (In a room it's the same time for everyone.)
func _tick(dt: float) -> void:
	if hold >= 0.0:
		time = hold
	elif main.net.in_room():
		time = fposmod(main.identity.now_unix() / DAY_LEN, 1.0)
	else:
		time = fposmod(time + dt / DAY_LEN, 1.0)


## How much of the day it is at a time (1: day, 0: night), and how much the sky
## glows (the sun coming up or going down).
static func daylight(t: float) -> float:
	return smoothstep(-0.16, 0.20, sin(t * TAU))


static func glow_at(t: float) -> float:
	var h := sin(t * TAU)
	return smoothstep(-0.24, -0.02, h) * (1.0 - smoothstep(0.04, 0.34, h))


## The sky, the light on the blocks, and the light on you and everyone.
func _paint_sky(all := false) -> void:
	var d := daylight(time)
	var g := glow_at(time)
	var top := Vector3(0.007, 0.012, 0.050).lerp(Vector3(0.11, 0.33, 0.88), d)
	var low := Vector3(0.028, 0.045, 0.120).lerp(Vector3(0.52, 0.76, 0.98), d)
	low = low.lerp(Vector3(0.80, 0.42, 0.22), g * 0.45)
	sky_mat.set_shader_parameter("top_col", top)
	sky_mat.set_shader_parameter("low_col", low)
	sky_mat.set_shader_parameter("glow", g * 0.85)
	sky_mat.set_shader_parameter("night", 1.0 - smoothstep(0.05, 0.75, d))
	sky_mat.set_shader_parameter("turn", time * TAU)
	mat.set_shader_parameter("sky_light", Vector3(0.27, 0.34, 0.54).lerp(Vector3(1.0, 1.0, 1.0), d).lerp(Vector3(0.95, 0.72, 0.52), g * 0.45))
	mat.set_shader_parameter("top_col", top)
	mat.set_shader_parameter("low_col", low)
	mat.set_shader_parameter("glow", g * 0.85)
	mat.set_shader_parameter("sun_side", signf(cos(time * TAU)))
	if all or absf((1.0 - d) - night) > 0.004:
		night = 1.0 - d
		level.set_night(night)
	var env: Environment = level.env
	env.fog_light_color = Color(low.x, low.y, low.z).linear_to_srgb()
	var far := SEE * BlockWorld.CS * BlockWorld.B
	env.fog_depth_begin = far * 0.52
	env.fog_depth_end = far * 0.94
	# (from the sun, or the moon)
	var an := time * TAU
	var up := Vector3(cos(an), sin(an), 0.25).normalized()
	if up.y < 0.0:
		up = Vector3(-up.x, -up.y, up.z)
	up.y = maxf(up.y, 0.2)
	level.sun.basis = Basis.looking_at(-up.normalized(), Vector3.FORWARD)


# ================================================================ the EXIT sign

func _make_sign() -> void:
	sign = Node3D.new()
	add_child(sign)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.07, SIGN_H, 0.07)
	post.mesh = pm
	post.material_override = Level.lambert(Color("#6b4a32"))
	post.position = Vector3(0, SIGN_H * 0.5 - 0.1, -0.05)
	sign.add_child(post)
	for q in [[Vector3(0.80, 0.42, 0.03), PANEL, 0.0], [Vector3(0.85, 0.47, 0.02), RIM, -0.01]]:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = q[0]
		b.mesh = bm
		b.material_override = Level.unshaded(q[1])
		b.position = Vector3(0, SIGN_H, q[2])
		sign.add_child(b)
	var btn := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.62, 0.24, BTN_D)
	btn.mesh = bx
	btn_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GameUI.BTN_SHADER
	btn_mat.shader = sh
	btn_mat.set_shader_parameter("size", Vector2(0.62, 0.24))
	btn_mat.set_shader_parameter("color", ORANGE)
	btn.material_override = btn_mat
	btn.position = Vector3(0, SIGN_H, 0.015 + BTN_D * 0.5)
	sign.add_child(btn)
	var l := Label3D.new()
	l.font = main.fonts["bold"]
	l.font_size = 64
	l.pixel_size = 0.24 * 0.5 / 64.0
	l.text = "EXIT"
	l.modulate = INK
	l.outline_size = 0
	l.position = Vector3(0, 0, BTN_D * 0.5 + 0.002)
	btn.add_child(l)


## The sign stands behind you (as you look), on the ground, facing you: the
## first spot that way that's about as high as where you are. (No room for it,
## deep in a hole or a tunnel: it stays where it is.)
func _plant_sign(from: Vector3, look: Vector3, far: float) -> void:
	var first := sign == null
	if sign == null:
		_make_sign()
	var me := world.block_of(from)
	var ground := world.top_at(me.x, me.z)
	var y0 := me.y
	while y0 > 0 and world.at(me.x, y0, me.z) == BlockWorld.AIR:
		y0 -= 1
	ground = mini(ground, y0) if y0 > 0 else ground
	var back := atan2(-look.x, -look.z)
	var best := Vector3.INF
	var worst := 1e9
	for a in [0.0, 0.45, -0.45, 0.9, -0.9, 1.4, -1.4, 2.0, -2.0]:
		for r in [far, far * 0.8, far * 1.25, 1.8]:
			var q := from + Vector3(sin(back + float(a)), 0, cos(back + float(a))) * float(r)
			var b := world.block_of(q)
			# (its floor: down from as high as your head is, or up a few steps)
			var y := me.y
			if world.at(b.x, y, b.z) == BlockWorld.AIR:
				while y > 0 and world.at(b.x, y, b.z) == BlockWorld.AIR:
					y -= 1
			else:
				while y < me.y + 3 and world.at(b.x, y + 1, b.z) != BlockWorld.AIR:
					y += 1
			if world.at(b.x, y + 1, b.z) != BlockWorld.AIR or world.at(b.x, y + 2, b.z) != BlockWorld.AIR:
				continue
			var bad := absf(y - ground) + absf(float(a)) * 0.3
			if bad < worst:
				worst = bad
				best = Vector3(q.x, AT.y + (y + 1) * BlockWorld.B, q.z)
	if best == Vector3.INF:
		if not first:
			sign_next = clock + 1.0
			return
		best = Vector3(from.x, AT.y + (ground + 1) * BlockWorld.B, from.z) + Vector3(sin(back), 0, cos(back)) * far
	var to := Vector3(from.x - best.x, 0, from.z - best.z)
	var face := Basis(Vector3.UP, atan2(to.x, to.z))
	sign.global_transform = Transform3D(face, best)
	player.phys.set_box(sign_cols[0], best + face * Vector3(0, SIGN_H, 0), Vector3(0.425, 0.235, 0.025), face)
	player.phys.set_box(sign_cols[1], best + face * Vector3(0, SIGN_H * 0.5 - 0.1, -0.05), Vector3(0.035, SIGN_H * 0.5, 0.035), face)
	for h in player.hands:
		if h.contact and h.col in sign_cols:
			h.contact = false


## Is the EXIT sign where that block would go?
func sign_at(c: Vector3i) -> bool:
	if sign == null:
		return false
	var d := world.middle(c) - sign.global_position
	return absf(d.x) < 0.75 and absf(d.z) < 0.75 and d.y > -0.05 and d.y < 1.55


## Is the EXIT sign's board in front of what you point at?
func sign_in_the_way(from: Vector3, way: Vector3, far: float) -> bool:
	if sign == null:
		return false
	var inv := sign.global_transform.affine_inverse()
	var p := inv * from
	var w := inv.basis * way
	if absf(w.z) < 1e-4:
		return false
	var t := -p.z / w.z
	var q := p + w * t
	return t > 0.0 and t < far and absf(q.x) < 0.44 and absf(q.y - SIGN_H) < 0.25


func _poke(now: float) -> void:
	if sign == null:
		return
	var inv := sign.global_transform.affine_inverse()
	for hi in range(2):
		var h: Vector3 = fake_hands[hi] if fake_hands.size() == 2 else player.hands[hi].pos
		var lp := inv * h
		var on: bool = absf(lp.x) < 0.32 and absf(lp.y - SIGN_H) < 0.13 and lp.z < 0.015 + BTN_D + VRPlayer.HAND_R + 0.01 and lp.z > -0.1
		if on and not btn_in[hi] and now > cool:
			cool = now + 0.5
			btn_in[hi] = true
			sfx.click(sign.global_position)
			leave()
			return
		btn_in[hi] = on


# ============================================================== every frame

func update(dt: float, now: float) -> void:
	clock = now
	if not inside:
		# (in the Testing place: the world's getting ready; elsewhere: nothing)
		if world != null or not tasks.is_empty():
			if not main.test_place.inside and world != null:
				_forget()
			_grow(1)
		return
	if not main.vents.may_enter():
		_out()
		main.blink()
		main.vents._move_to(level.spawn, Vector3(0, 0, -1))
		return
	# gone some other way (sent back to the spawn...): it all goes.
	# (Where your head is put this frame: player.head catches up next frame.)
	var head: Vector3 = player.rig_pos + player.rig_basis * player.head_local
	if not main.wardrobe.active and not player.room_mode and not holds(head):
		_out()
		return
	# (flown out through the bottom of the world: back on top of it)
	if head.y < AT.y - 4.0:
		main.blink()
		main.vents._move_to(_on_top(start), Vector3(0, 0, -1))
		return
	_grow(1)
	_tick(dt)
	_paint_sky()
	var look: Vector3 = player.head_basis * Vector3(0, 0, -1)
	look.y = 0.0
	if sign != null and sign.global_position.distance_to(head) > SIGN_FAR and look.length() > 0.2 and now >= sign_next \
			and _ready_round(world.block_of(head), 0):
		_plant_sign(head, look.normalized(), 4.0)
	build.update(dt, now)
	share.update(dt, now)
	light.update(dt, now)
	_poke(now)


## The sky goes where you go.
func follow(view_pos: Vector3) -> void:
	if inside and sky:
		sky.global_position = view_pos
