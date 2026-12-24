class_name XmasEnd
extends Node3D
## (build 84) What happens when the countdown on the scoreboard hits 0, live
## and just once (Countdown): the sky turns white, then blue, and the map
## dissolves; you shoot forward VERY FAST and your fuzz glitches out; 3 seconds
## later you slow down and drift past giant floating words: CHRISTMAS SEASON IS
## GONE, GGs; everything turns blue and you fall; a black platform glitches in
## under you, holds you for a bit, cracks and breaks.
## (Build 85) Then you fall into the Christmas map, all of it white, under a
## dark blue sky. On top of the big mushroom in the middle there's a swirl of
## glitchy blue particles (JoinBack): climb up and go in. Your screen turns
## blue, then black, and there's SHROOM SCRAMBLE with three of you and a
## loading bar (EndTitle). (Build 89) What it loads is the new map (NextMap),
## and you stay there: from then on the game starts on it.
##
## You never really move across the map: you float in an empty place far away
## (everyone in the room in a ring, so you fly side by side) and everything
## rushes past you. Kind to eyes and tummies: nothing big ever flashes fast
## (the glitches are pieces jumping about), and the edges of your view go dark
## while you're flying or falling.

const ARENA := Vector3(0, 900, 2600)
## when each part starts (seconds after 0)
const BLUE_AT := 1.0
const FLY_AT := 2.0
const SLOW_AT := 5.0
const FALL_AT := 11.0
const PLATFORM_AT := 13.0
const LAND_AT := 13.35
const CRACK_AT := 17.8
const BREAK_AT := 19.4
## into the white map
const HOME_AT := 20.5
## how high over the spawn you come in there (m), its sky, the particles' blue
const DROP := 11.0
const SKY := Color(0.012, 0.040, 0.235)
const INTO := Color(0.03, 0.22, 1.0)
## going in: all blue, then black (seconds)
const BLACK_FROM := 0.75
const BLACK_AT := 1.65
## the title is in an empty place of its own
const TITLE_AT := Vector3(0, 900, -2600)
const TITLE_SKY := Color(0.006, 0.018, 0.095)
const FAST := 150.0
const DRIFT := 2.1
const WHITE := Color(1, 1, 1)
const BLUE := Color(0.13, 0.42, 0.95)
const DEEP := Color(0.05, 0.22, 0.78)
## everyone in a ring this far from its middle
const RING := 1.7
const WORDS := "CHRISTMAS SEASON\nIS GONE"
const GG := "GGs"
const WORDS_W := 48.0
## the platform: tiles across, how big each is, how thick
const TILES := 8
const TILE := 1.4
const TILE_H := 0.35
const SOUNDS := ["end_rise", "end_warp", "end_glitch0", "end_glitch1", "end_glitch2", "end_text", "end_land", "end_crack",
	"end_portal", "end_enter", "end_title", "end_munch"]
## everything on the map, white: only its shape shows, in soft bluish shade
const WHITE_LOOK := """
shader_type spatial;
render_mode unshaded, cull_back;
// (REAL SCRAMBLE's engine works with light, not with screen colors)
uniform float lin = 0.0;
varying vec3 wn;
void vertex() { wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; }
void fragment() {
	vec3 n = normalize(wn);
	float s = 0.56 + 0.30 * (n.y * 0.5 + 0.5) + 0.16 * (dot(n, normalize(vec3(0.55, 0.15, 0.75))) * 0.5 + 0.5);
	vec3 c = mix(vec3(0.40, 0.49, 0.78), vec3(1.0), smoothstep(0.58, 0.96, s));
	ALBEDO = mix(c, pow(c, vec3(2.2)) * 0.92, lin);
}
"""

## put into the map's own shader: noise eats it away, its edge glowing, all of
## it turning blue
const EAT_HEAD := """
uniform float eat = 0.0;
uniform float eat_blue = 0.0;
float eat_h(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float eat_n(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(eat_h(i), eat_h(i + vec3(1.0, 0.0, 0.0)), f.x), mix(eat_h(i + vec3(0.0, 1.0, 0.0)), eat_h(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(eat_h(i + vec3(0.0, 0.0, 1.0)), eat_h(i + vec3(1.0, 0.0, 1.0)), f.x), mix(eat_h(i + vec3(0.0, 1.0, 1.0)), eat_h(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
"""
const EAT_IN := """
	float eat_v = eat_n(eat_p * 0.45) * 0.62 + eat_n(eat_p * 1.7) * 0.38;
	if (eat_v < eat) discard;
"""
const EAT_OUT := """
	float eat_e = (1.0 - smoothstep(0.0, 0.07, eat_v - eat)) * step(0.001, eat);
	ALBEDO = mix(ALBEDO, vec3(0.12, 0.36, 0.85), eat_blue * 0.8);
	EMISSION += vec3(0.45, 0.80, 1.0) * eat_e * 1.6 + vec3(0.03, 0.10, 0.28) * eat_blue;
"""
## anything else on the map: just its color, eaten the same way
const EAT_PLAIN := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 eat_p;
%s
void vertex() { eat_p = VERTEX; }
void fragment() {
%s
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	EMISSION = COLOR.rgb * 0.25;
%s
}
"""
## all around your eyes: a color over everything, or just dark edges
const VEIL := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(1.0);
uniform float a = 0.0;
uniform float edge = 0.0;
void fragment() {
	float off = degrees(acos(clamp(normalize(VIEW).z, -1.0, 1.0)));
	float e = smoothstep(27.0, 50.0, off) * edge;
	float al = max(a, e);
	ALBEDO = mix(vec3(0.0, 0.01, 0.04), color, a / max(al, 0.001));
	ALPHA = clamp(al, 0.0, 1.0);
}
"""
## lines (and little pieces of the map) rushing by: each one's place across,
## along and its own number are in its custom data
const RUSH := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform float travel = 0.0;
uniform float stretch = 1.0;
uniform float a = 1.0;
uniform float size = 1.0;
uniform float spin = 0.0;
uniform float L = 170.0;
varying float fade;
void vertex() {
	vec4 d = INSTANCE_CUSTOM;
	vec3 p = VERTEX * size * mix(0.6, 1.5, d.w);
	float an = spin * (travel * 0.35 * (d.w - 0.5) + d.w * 40.0);
	p.xy = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * p.xy;
	p.yz = mat2(vec2(cos(an * 0.7), sin(an * 0.7)), vec2(-sin(an * 0.7), cos(an * 0.7))) * p.yz;
	p.z *= stretch;
	float z = mod(d.z * L + travel * mix(0.75, 1.15, d.w), L) - L * 0.62;
	fade = smoothstep(-L * 0.62, -L * 0.40, z) * smoothstep(L * 0.38, L * 0.22, z);
	VERTEX = p + vec3(d.xy, z);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = fade * a;
}
"""
const WORDS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
uniform vec3 front : source_color = vec3(1.0);
uniform vec3 side : source_color = vec3(0.10, 0.25, 0.62);
uniform vec3 sky : source_color = vec3(0.13, 0.42, 0.95);
uniform float gone = 0.0;
uniform float glitch = 0.0;
uniform float high = 1.0;
varying vec3 op;
varying float fr;
float h1(float x) { return fract(sin(x * 91.345) * 47453.5453); }
void vertex() {
	op = VERTEX;
	fr = abs(NORMAL.z);
	// slices of it out of place while it glitches in
	float s = floor(VERTEX.y / high * 14.0);
	VERTEX.x += (h1(s + floor(TIME * 9.0)) - 0.5) * glitch * high * 3.0;
}
void fragment() {
	vec3 c = mix(side, front, smoothstep(0.4, 0.8, fr));
	ALBEDO = mix(c, sky, gone);
}
"""
const TILE_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform float glow = 0.0;
// (REAL SCRAMBLE's camera lets in more light: darker there, so black is black)
uniform float dim = 1.0;
varying vec3 op;
varying vec3 on;
void vertex() { op = VERTEX; on = NORMAL; }
void fragment() {
	vec3 q = abs(op) * vec3(2.0, 2.0, 2.0);
	float rim = max(q.x, q.z);
	float line = smoothstep(0.95, 0.985, rim) * step(0.5, on.y);
	vec3 c = vec3(0.006, 0.007, 0.012) + vec3(0.012, 0.016, 0.03) * step(0.5, on.y);
	c += vec3(0.02, 0.05, 0.12) * line;
	c *= dim;
	c = mix(c, vec3(0.25, 0.75, 1.0), line * glow);
	ALBEDO = mix(c, vec3(0.03, 0.06, 0.16) * dim, step(on.y, 0.5) * 0.6);
}
"""

## Someone's fuzz (or just your hands) glitching: pieces jump about, with
## cyan and pink copies beside them.
class Glitch:
	var parts: Array = []
	var ghosts: Array = []
	var rng := RandomNumberGenerator.new()
	var next := 0.0
	var home := {}

	func _init(list: Array) -> void:
		for p in list:
			if p == null or not is_instance_valid(p) or not p is MeshInstance3D:
				continue
			parts.append(p)
			home[p] = [(p as MeshInstance3D).position, (p as MeshInstance3D).scale]
			for col in [Color(0.0, 0.95, 1.0), Color(1.0, 0.1, 0.75)]:
				var g := MeshInstance3D.new()
				g.mesh = (p as MeshInstance3D).mesh
				g.material_override = Level.unshaded(col)
				g.layers = (p as MeshInstance3D).layers
				g.visible = false
				(p as MeshInstance3D).add_child(g)
				ghosts.append(g)

	## k: how badly (0 to 1)
	func step(t: float, k: float) -> void:
		if t < next:
			return
		next = t + rng.randf_range(0.06, 0.16)
		for p in parts:
			if not is_instance_valid(p):
				continue
			var h: Array = home[p]
			var hit := rng.randf() < 0.65 * k
			var j := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.07 * k if hit else Vector3.ZERO
			(p as MeshInstance3D).position = (h[0] as Vector3) + j
			(p as MeshInstance3D).scale = (h[1] as Vector3) * (Vector3(rng.randf_range(0.6, 1.7), rng.randf_range(0.5, 1.4), rng.randf_range(0.7, 1.5)) if hit and rng.randf() < 0.5 * k else Vector3.ONE)
		for g in ghosts:
			if is_instance_valid(g):
				(g as Node3D).visible = rng.randf() < 0.7 * k
				(g as Node3D).position = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1)) * 0.09

	func clear() -> void:
		for p in parts:
			if is_instance_valid(p):
				(p as MeshInstance3D).position = home[p][0]
				(p as MeshInstance3D).scale = home[p][1]
		for g in ghosts:
			if is_instance_valid(g):
				(g as Node).queue_free()
		parts.clear()
		ghosts.clear()


var main
var player: VRPlayer
var level: Level
var active := false
## the realistic look and the map's things are put away
var world_off := false
## a try-out by the owner: afterwards everything's as before, snow and all
var test := false
var t := 0.0
var done := {}
var dir := Vector3(0, 0, -1)
var travel := 0.0
var drop := 0.0
var speed := 0.0
var fall_v := 0.0
var stage: Node3D
var ball: MeshInstance3D
var ball_mat: StandardMaterial3D
var veil: MeshInstance3D
var veil_mat: ShaderMaterial
var lines: MultiMeshInstance3D
var bits: MultiMeshInstance3D
var falls: MultiMeshInstance3D
var words: Node3D
var word_mats: Array = []
var words_z := 0.0
var tiles: MultiMeshInstance3D
var tile_mat: ShaderMaterial
var tile_from: Array = []
var tile_v: Array = []
var tile_p: Array = []
var col := -1
var eaten: Array = []
var hidden: Array = []
var glitches: Array = []
var rng := RandomNumberGenerator.new()
var voice: Array[AudioStreamPlayer] = []
var saved := {}
var buzz := 0.0
var runs := 0
## called when it's all over (main.end_christmas, unless it was a try-out)
var on_done: Callable
## (pictures) time stops here
var hold_at := INF
## "ride" (the timed part, till you fall into the white map), "white" (until
## you go into the particles), "blue", "title"; and how long it's been that
var phase := "ride"
var pt := 0.0
var portal: JoinBack
var ending: EndTitle
## what got painted white: [it, its look, was it there]
var whites: Array = []
var bots_were: Array = []
var mirror_was := true
## is the new map there yet?
var got_map := false
var load_turn := 0


func setup(p_main) -> void:
	main = p_main
	player = main.player
	level = main.level
	rng.seed = 2512
	for n in SOUNDS:
		main.sfx.streams[n] = MissingSound.of("res://data/sfx/%s.ogg" % n)


## May it start? Not over the ending worlds, the tutorial or the rules.
func can_start() -> bool:
	var dd = main.death_dream
	# (on the new map it's all over already)
	return not active and main.level.map == "old" and not main.hollow.active and not (dd != null and dd.blocks_world()) and not (main.tutorial != null and main.tutorial.active) \
		and not (main.update_lock != null and main.update_lock.inside) and main.under_construction.allows_play() \
		and (not main.tos_needed() or main.shot_path != "") and main.mode in ["vr", "vrsim", "desktop"]


## 0! (try_out: the owner's test)
func begin(try_out := false) -> bool:
	if not can_start():
		return false
	active = true
	test = try_out
	runs += 1
	t = 0.0
	done.clear()
	travel = 0.0
	drop = 0.0
	speed = 0.0
	fall_v = 0.0
	phase = "ride"
	pt = 0.0
	_free_player()
	_build()
	_sound("end_rise", -3.0)
	print("CHRISTMAS SEASON IS GONE GGs", " (a try-out)" if test else "")
	return true


# ================================================================== getting ready

## Out of anything that holds you: the wardrobe, the vents, a rope, a round...
func _free_player() -> void:
	main.game.stop_round(true)
	if main.horror:
		main.horror.release()
	if main.wardrobe.active:
		main.wardrobe.exit_room()
	var v: Vents = main.vents
	if v.under:
		v.pop_up()
	if v.inside:
		v.leave()
	if v.rising:
		v._rise_step(10.0)
	if main.shroomcraft and main.shroomcraft.inside:
		main.shroomcraft.leave()
	if main.test_place and main.test_place.inside:
		main.test_place.leave()
	var gl: Glowshrooms = main.glowshrooms
	if gl.away:
		gl._go_home()
	if main.tv_games:
		main.tv_games.stop_mine()
	main.ropes._let_go_all(false)
	player.fly_dir = Vector3.ZERO


func _sound(n: String, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.bus = "Sfx"
	p.stream = main.sfx.streams.get(n)
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.queue_free)
	if main.sfx.enabled:
		p.play()


## 1 in the engine that works with light (REAL SCRAMBLE's), 0 in the usual one.
static func lin() -> float:
	return 0.0 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0


static func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var s := Shader.new()
	s.code = code
	m.shader = s
	return m


func _build() -> void:
	stage = Node3D.new()
	stage.top_level = true
	add_child(stage)
	stage.global_position = ARENA
	# the sky: a ball around you, inside the real one
	ball = MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 400.0
	bm.height = 800.0
	bm.radial_segments = 24
	bm.rings = 12
	ball.mesh = bm
	ball_mat = Level.unshaded(Color(1, 1, 1, 0))
	ball_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ball_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	ball_mat.disable_fog = true
	ball_mat.render_priority = -99
	ball.material_override = ball_mat
	ball.extra_cull_margin = 16384.0
	ball.top_level = true
	add_child(ball)
	veil = MeshInstance3D.new()
	var vm := SphereMesh.new()
	vm.radius = 0.3
	vm.height = 0.6
	vm.radial_segments = 24
	vm.rings = 12
	veil.mesh = vm
	veil_mat = _shader(VEIL)
	veil_mat.render_priority = 125
	veil.material_override = veil_mat
	veil.extra_cull_margin = 16.0
	veil.layers = VRPlayer.EYES_ONLY
	veil.visible = false
	main.camera.add_child(veil)
	# the lines, and pieces of the map
	lines = _rush(170, Vector2(3.0, 24.0), Vector3(0.05, 0.05, 1.0), [Color(0.75, 0.90, 1.0), Color(1, 1, 1), Color(0.35, 0.65, 1.0)])
	bits = _rush(130, Vector2(2.6, 17.0), Vector3(1, 1, 1), [Color(0.95, 0.97, 1.0), Color(0.36, 0.72, 0.38), Color(0.45, 0.29, 0.17), Color(0.85, 0.20, 0.20), Color(0.55, 0.40, 0.85), Color(1.0, 0.82, 0.35)])
	(bits.material_override as ShaderMaterial).set_shader_parameter("size", 0.42)
	(bits.material_override as ShaderMaterial).set_shader_parameter("spin", 1.0)
	falls = _rush(260, Vector2(2.2, 15.0), Vector3(0.05, 0.05, 1.0), [Color(0.55, 0.78, 1.0), Color(0.85, 0.94, 1.0), Color(0.30, 0.55, 1.0)])
	(falls.material_override as ShaderMaterial).set_shader_parameter("L", 72.0)
	falls.rotation.x = -PI * 0.5
	_build_words()
	_build_tiles()


## Things that rush along z past you. across: how far off to the side they are.
func _rush(n: int, across: Vector2, box: Vector3, cols: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var b := BoxMesh.new()
	b.size = box
	mm.mesh = b
	mm.instance_count = n
	mm.custom_aabb = AABB(Vector3(-60, -60, -120), Vector3(120, 120, 240))
	for i in range(n):
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		var a := rng.randf() * TAU
		var r := lerpf(across.x, across.y, sqrt(rng.randf()))
		mm.set_instance_color(i, cols[i % cols.size()])
		mm.set_instance_custom_data(i, Color(cos(a) * r, sin(a) * r, rng.randf(), rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _shader(RUSH)
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(mi)
	return mi


## The giant words, standing by themselves in the blue.
func _build_words() -> void:
	words = Node3D.new()
	words.visible = false
	stage.add_child(words)
	word_mats.clear()
	var y := 0.0
	for w in [[WORDS, WORDS_W, Color(1, 1, 1)], [GG, WORDS_W * 0.34, Color("#ffd43b")]]:
		var tm := TextMesh.new()
		tm.text = w[0]
		tm.font = main.fonts["bold"]
		tm.font_size = 64
		tm.pixel_size = 0.02
		tm.depth = 0.28
		tm.curve_step = 1.5
		var bb := tm.get_aabb()
		var k: float = float(w[1]) / maxf(bb.size.x, 0.01)
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.scale = Vector3.ONE * k
		mi.position = Vector3(0, y - (bb.position.y + bb.size.y) * k, 0)
		y -= bb.size.y * k + 1.1
		var m := _shader(WORDS_SHADER)
		var c: Color = w[2]
		m.set_shader_parameter("front", c)
		m.set_shader_parameter("side", c.lerp(DEEP, 0.75))
		m.set_shader_parameter("sky", BLUE)
		m.set_shader_parameter("high", bb.size.y)
		mi.material_override = m
		mi.extra_cull_margin = 40.0
		words.add_child(mi)
		word_mats.append(m)
	words.set_meta("tall", -y)


func _build_tiles() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var b := BoxMesh.new()
	b.size = Vector3.ONE
	mm.mesh = b
	mm.instance_count = TILES * TILES
	mm.custom_aabb = AABB(Vector3(-40, -80, -40), Vector3(80, 120, 80))
	tiles = MultiMeshInstance3D.new()
	tiles.multimesh = mm
	tile_mat = _shader(TILE_SHADER)
	tile_mat.set_shader_parameter("dim", 0.10 if main.real != null else 1.0)
	tiles.material_override = tile_mat
	tiles.visible = false
	stage.add_child(tiles)
	tile_from.clear()
	tile_v.clear()
	tile_p.clear()
	for i in range(TILES * TILES):
		tile_from.append([Vector3(rng.randf_range(-3, 3), rng.randf_range(-1.6, 1.0), rng.randf_range(-3, 3)), rng.randf_range(0.0, 0.22), rng.randf_range(0.2, 2.4)])
		tile_v.append(Vector3.ZERO)
		tile_p.append(Vector3.ZERO)


# ==================================================================== the map

## Behind the white: the map's things go away, and the map itself gets the
## look that can be eaten.
func _put_away() -> void:
	world_off = true
	var real = main.real
	if real != null and real.shown:
		real.show_real(false)
	saved = {"music": main.sfx.wind.volume_db}
	_hide_all(false)
	eaten.clear()
	for n in ["world_solid", "world_glow", "world_cloud", "world_hardcloud", "world_bed", "world_water"]:
		var mi := level.get_node_or_null(n) as MeshInstance3D
		if mi == null:
			continue
		var m: ShaderMaterial = null
		var was := mi.material_override
		if n == "world_solid" and was is ShaderMaterial:
			m = _eatable(was)
		if m == null:
			m = _shader(EAT_PLAIN % [EAT_HEAD, EAT_IN, EAT_OUT])
		eaten.append([mi, was, m, mi.transform, mi.visible])
		mi.material_override = m
	# everyone else: only those who fly along are there (they come as they start)
	player.room_mode = true
	player.pinned = false
	player.vel = Vector3.ZERO


## Everything out of sight but you (with_map: the map itself too).
func _hide_all(with_map: bool) -> void:
	hidden.clear()
	var keep := [level, player, main.fx, self, main.net]
	for c in main.get_children():
		if c is Node3D and not c in keep and not c is XROrigin3D:
			_hide(c)
	for c in level.get_children():
		if c is Node3D and (with_map or not String(c.name).begins_with("world_")) and not c is Light3D and c != level.sky:
			_hide(c)


func _hide(c: Node3D) -> void:
	hidden.append([c, c.visible])
	c.visible = false


## The map's own look, that can be eaten away (null: it can't be done).
static func _eatable(m: ShaderMaterial) -> ShaderMaterial:
	var code := m.shader.code
	var a := code.find("void vertex() {")
	var f := code.find("void fragment() {")
	var e := code.rfind("}")
	if a < 0 or f < 0 or e < f:
		return null
	# (its own place on the map, not the world's: the map moves away)
	code = code.substr(0, e) + EAT_OUT + "}\n"
	code = code.insert(f + "void fragment() {".length(), EAT_IN)
	code = code.insert(a + "void vertex() {".length(), "\n\teat_p = VERTEX;")
	code = code.insert(a, "varying vec3 eat_p;\n" + EAT_HEAD)
	code = code.replace("(MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz", "VERTEX")
	var out: ShaderMaterial = m.duplicate()
	out.shader = Shader.new()
	out.shader.code = code
	return out


## The map and its things again, as they were.
func _put_back() -> void:
	level.set_pool(true)
	for e in eaten:
		if is_instance_valid(e[0]):
			(e[0] as MeshInstance3D).material_override = e[1]
			(e[0] as MeshInstance3D).transform = e[3]
			(e[0] as MeshInstance3D).visible = e[4]
	eaten.clear()
	for q in whites:
		if is_instance_valid(q[0]):
			(q[0] as GeometryInstance3D).material_override = q[1]
			(q[0] as GeometryInstance3D).visible = q[2]
	if not whites.is_empty():
		main.spawn_mirror.enabled = mirror_was
	whites.clear()
	for h in hidden:
		if is_instance_valid(h[0]):
			(h[0] as Node3D).visible = h[1]
	hidden.clear()
	_bots_back()


func _bots_back() -> void:
	for i in range(mini(bots_were.size(), main.bots.size())):
		(main.bots[i] as Bot).set_active(bots_were[i])
	bots_were.clear()
	world_off = false


# ==================================================================== the ride

## Where you float: everyone in the room in a ring.
func _my_spot() -> Vector3:
	var slot: int = main.net.my_slot if main.net.in_room() else -1
	if slot < 0:
		return ARENA
	var a := TAU * slot / 8.0
	return ARENA + Vector3(cos(a), 0, sin(a)) * RING


func _place(head_at: Vector3) -> void:
	if main.mode == "desktop":
		player.desk_body = head_at - Vector3(0, VRPlayer.DESK_EYE, 0)
	player.rig_pos = head_at - player.rig_basis * player.head_local
	player.vel = Vector3.ZERO
	player.hist_n = 0
	player._update_head()
	player.reset_hands()


func _facing() -> Vector3:
	var f: Vector3 = main.camera.global_transform.basis * Vector3(0, 0, -1)
	f.y = 0.0
	return f.normalized() if f.length() > 0.05 else dir


func _once(what: String, at: float) -> bool:
	if t >= at and not done.has(what):
		done[what] = true
		return true
	return false


func _pulse(k: float, s: float) -> void:
	for h in player.hands:
		player.haptic(h, k, s)


func update(dt: float, now: float) -> void:
	if not active:
		return
	dt = minf(dt, 0.1)
	if t + dt > hold_at:
		dt = 0.0
	if int(t * 2.0) != int((t + dt) * 2.0) and "--endlog" in OS.get_cmdline_user_args():
		print("ending at %.1f s, %s, %d frames a second" % [t + dt, phase, Engine.get_frames_per_second()])
	t += dt
	ball.global_position = main.camera.global_position
	pt += dt
	match phase:
		"white":
			_white_part(dt)
		"blue":
			_blue_part(dt)
		"title":
			_title_part(dt, now)
		_:
			if t < FLY_AT:
				_dissolve_part()
			elif t < FALL_AT:
				_fly_part(dt)
			elif t < LAND_AT:
				_fall_part(dt)
			elif t < HOME_AT:
				_platform_part(dt)
			else:
				_into_white()
	if not active:
		return
	_colors()


## White, then blue; the map starts to go.
func _dissolve_part() -> void:
	if _once("away", BLUE_AT):
		_put_away()
	if main.sfx.wind:
		main.sfx.wind.volume_db = maxf(-60.0, main.sfx.wind.volume_db - 0.7)
	_eat()


func _eat() -> void:
	var k := clampf((t - BLUE_AT) / 1.75, 0.0, 1.0)
	for e in eaten:
		var m: ShaderMaterial = e[2]
		m.set_shader_parameter("eat", k * 1.02)
		m.set_shader_parameter("eat_blue", smoothstep(0.0, 0.5, k))
		if k >= 1.0:
			(e[0] as MeshInstance3D).visible = false


## VERY FAST, then slowly past the words.
func _fly_part(dt: float) -> void:
	if _once("fly", FLY_AT):
		dir = _facing()
		saved["shift"] = _my_spot() - player.head
		_place(_my_spot())
		stage.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), _my_spot())
		lines.visible = true
		bits.visible = true
		_sound("end_warp", 1.0)
		_start_glitches()
		_pulse(1.0, 0.3)
	_eat()
	# (you fly the way you look, until the words come)
	if t < SLOW_AT - 0.5:
		var f := _facing()
		dir = dir.slerp(f, minf(1.0, dt * 1.6)) if dir.dot(f) > -0.95 else f
		dir = Vector3(dir.x, 0, dir.z).normalized()
		stage.global_basis = Basis.looking_at(dir, Vector3.UP)
	var want := FAST if t < SLOW_AT else DRIFT
	speed = lerpf(speed, want, 1.0 - exp(-dt * (5.5 if t < SLOW_AT else 5.0)))
	travel += speed * dt
	var shift: Vector3 = saved["shift"]
	for e in eaten:
		(e[0] as MeshInstance3D).global_position = shift - dir * travel
	var fast := clampf(speed / FAST, 0.0, 1.0)
	_rush_set(lines, travel, 1.0 + fast * 16.0, smoothstep(0.02, 0.35, fast))
	_rush_set(bits, travel * 0.8, 1.0, 1.0)
	veil_mat.set_shader_parameter("edge", 0.82 * fast)
	# glitching
	var g := clampf((t - FLY_AT) / 0.4, 0.0, 1.0) * (1.0 - smoothstep(SLOW_AT, SLOW_AT + 0.9, t))
	for q in glitches:
		(q as Glitch).step(t, g)
	for i in range(4):
		if _once("buzz%d" % i, FLY_AT + 0.35 + i * 0.75):
			_sound("end_glitch%d" % (i % 3), -4.0)
	buzz -= dt
	if fast > 0.2 and buzz <= 0.0:
		buzz = 0.09
		_pulse(0.12 + 0.35 * fast, 0.05)
	if _once("words", SLOW_AT):
		words.visible = true
		# (so you glide up to them: near enough to fill your view)
		words_z = 24.0 + (FAST - DRIFT) / 5.0 + DRIFT * (FALL_AT - SLOW_AT)
		_sound("end_text", -1.0)
	if words.visible:
		words_z -= speed * dt
		var tall: float = words.get_meta("tall")
		words.position = Vector3(0, tall * 0.62, -words_z)
		for m in word_mats:
			(m as ShaderMaterial).set_shader_parameter("glitch", 0.5 * (1.0 - smoothstep(SLOW_AT + 0.15, SLOW_AT + 0.75, t)))
			(m as ShaderMaterial).set_shader_parameter("gone", smoothstep(FALL_AT - 0.9, FALL_AT + 0.05, t))
	if t > SLOW_AT + 1.0 and not glitches.is_empty():
		_stop_glitches()


func _rush_set(mi: MultiMeshInstance3D, tr: float, stretch: float, a: float) -> void:
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("travel", tr)
	m.set_shader_parameter("stretch", stretch)
	m.set_shader_parameter("a", a)


## Everything's blue, and down you go.
func _fall_part(dt: float) -> void:
	if _once("fall", FALL_AT):
		words.visible = false
		lines.visible = false
		falls.visible = true
		_stop_glitches()
	fall_v = minf(fall_v + 24.0 * dt, 34.0)
	drop += fall_v * dt
	speed = lerpf(speed, 0.0, minf(1.0, dt * 2.0))
	travel += speed * dt
	var k := clampf(fall_v / 30.0, 0.0, 1.0)
	_rush_set(falls, drop, 1.0 + k * 5.0, smoothstep(0.05, 0.5, k) * 0.9)
	_rush_set(bits, travel * 0.8, 1.0, 1.0 - smoothstep(FALL_AT, FALL_AT + 0.6, t))
	veil_mat.set_shader_parameter("edge", 0.7 * k)
	buzz -= dt
	if buzz <= 0.0:
		buzz = 0.12
		_pulse(0.08 + 0.2 * k, 0.05)
	if _once("platform", PLATFORM_AT):
		bits.visible = false
		tiles.visible = true
		stage.global_transform = Transform3D(Basis.IDENTITY, ARENA)
		_place(Vector3(player.head.x, ARENA.y + 1.6, player.head.z))
		_sound("end_glitch2", 0.0)
		_sound("end_glitch0", -2.0)
	if tiles.visible:
		_tiles_in(clampf((t - PLATFORM_AT) / (LAND_AT - PLATFORM_AT), 0.0, 1.0))


func _tile_home(i: int) -> Vector3:
	return Vector3((i % TILES - (TILES - 1) * 0.5) * TILE, -TILE_H * 0.5 - 0.9, (i / TILES - (TILES - 1) * 0.5) * TILE)


## The black platform, tile by tile, jumping into place.
func _tiles_in(k: float) -> void:
	var mm := tiles.multimesh
	for i in range(mm.instance_count):
		var f: Array = tile_from[i]
		var q := clampf((k - float(f[1])) / 0.55, 0.0, 1.0)
		# (in jumps, not smoothly)
		q = floorf(q * 4.0) / 4.0
		var s := Vector3(TILE * lerpf(float(f[2]), 1.0, q), TILE_H * lerpf(3.0, 1.0, q), TILE * lerpf(1.0 / maxf(float(f[2]), 0.3), 1.0, q))
		if k <= float(f[1]):
			s = Vector3.ONE * 0.0001
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(s), _tile_home(i) + (f[0] as Vector3) * (1.0 - q)))
		tile_p[i] = _tile_home(i)
	tile_mat.set_shader_parameter("glow", 1.0 - k * 0.72)


## On the platform: you can walk around on it, until it breaks.
func _platform_part(dt: float) -> void:
	if _once("land", LAND_AT):
		_tiles_in(1.0)
		falls.visible = false
		veil_mat.set_shader_parameter("edge", 0.0)
		var half := TILES * TILE * 0.5
		var c := ARENA + Vector3(0, -TILE_H * 0.5 - 0.9, 0)
		var ph: Phys = level.phys
		if col < 0:
			col = ph.add_box(c, Vector3(half, TILE_H * 0.5, half), Basis.IDENTITY, "stone")
		else:
			ph.set_box(col, c, Vector3(half, TILE_H * 0.5, half), Basis.IDENTITY)
		player.phys_only = PackedInt32Array([col])
		player.room_mode = false
		player.pinned = false
		_place(Vector3(player.head.x, ARENA.y - 0.9 + 1.0, player.head.z))
		player.vel = Vector3(0, -2.0, 0)
		_sound("end_land", 2.0)
		_pulse(1.0, 0.25)
	# (nobody falls off the edge)
	if t < BREAK_AT and player.head.y < ARENA.y - 4.0:
		_place(ARENA + Vector3(0, 0.6, 0))
	if _once("crack0", CRACK_AT):
		_sound("end_crack", 0.0)
		_pulse(0.5, 0.1)
	if _once("crack1", CRACK_AT + 0.75):
		_sound("end_crack", 1.0)
		_pulse(0.7, 0.15)
	if t > CRACK_AT:
		var k := clampf((t - CRACK_AT) / (BREAK_AT - CRACK_AT), 0.0, 1.0)
		tile_mat.set_shader_parameter("glow", lerpf(0.28, 1.0, k))
		var mm := tiles.multimesh
		for i in range(mm.instance_count):
			var h := _tile_home(i)
			var out := maxf(absf(h.x), absf(h.z)) / (TILES * TILE * 0.5)
			# the outside goes first
			var gone := k > 1.25 - out * 0.8 + float(tile_from[i][1]) or t >= BREAK_AT
			if gone:
				tile_v[i] = (tile_v[i] as Vector3) + Vector3(0, -16.0 * dt, 0)
				tile_p[i] = (tile_p[i] as Vector3) + (tile_v[i] as Vector3) * dt
			var shake := (tile_from[i][0] as Vector3) * 0.012 * k * sin(t * (31.0 + i % 7))
			var turn := Basis.from_euler((tile_from[i][0] as Vector3) * 0.35 * minf((h.y - (tile_p[i] as Vector3).y) * 0.25, 2.0))
			mm.set_instance_transform(i, Transform3D(turn * Basis.from_scale(Vector3(TILE * (1.0 - 0.03 * k), TILE_H, TILE * (1.0 - 0.03 * k))), (tile_p[i] as Vector3) + shake))
	if _once("break", BREAK_AT):
		_sound("end_crack", 3.0)
		_sound("end_warp", -8.0)
		_pulse(1.0, 0.3)
		level.phys.park(col)
		player.let_go_of(col)
		player.hist_n = 0
		falls.visible = true
		drop = 0.0
	if t >= BREAK_AT:
		drop += absf(player.vel.y) * dt
		_rush_set(falls, drop, 3.0, smoothstep(BREAK_AT, BREAK_AT + 0.4, t) * 0.8)
		stage.global_position = Vector3(ARENA.x, player.head.y, ARENA.z) if t > BREAK_AT + 0.6 else stage.global_position


# =============================================================== the white map

## Down into the Christmas map, but all of it is white.
func _into_white() -> void:
	phase = "white"
	pt = 0.0
	for n in [lines, bits, falls, words, tiles]:
		(n as Node3D).visible = false
	player.phys_only = PackedInt32Array()
	player.room_mode = false
	player.pinned = false
	saved["fog"] = [level.env.fog_depth_begin, level.env.fog_depth_end]
	_paint_white()
	# (the new map, read in the background from now on)
	main.next_map.prepare()
	portal = JoinBack.new()
	add_child(portal)
	portal.setup(main.sfx, main.fonts["bold"], mushroom_top())
	player.spawn_point = level.spawn
	player.needs_spawn = false
	if main.mode == "desktop":
		player.desk_was_room = false
	# (friends come down side by side)
	var slot: int = main.net.my_slot if main.net.in_room() else -1
	var off := Vector3.ZERO if slot < 0 else Vector3(cos(TAU * slot / 8.0), 0, sin(TAU * slot / 8.0)) * 0.9
	_place(level.spawn + off + Vector3(0, DROP, 0))
	player.vel = Vector3(0, -5.0, 0)


## The top of the big mushroom in the middle.
func mushroom_top() -> Vector3:
	var ph: Phys = level.phys
	var p := Vector3(0, 12.0, -3.0)
	var lst := ph.gather(p.x, p.y - 4.0, p.z, 8.0)
	while p.y > 1.0 and ph.sdf(p.x, p.y, p.z, lst) > 0.01:
		p.y -= 0.02
	return p


## The map back in its place, and white; so are the boards and all that stands
## on it. No shrmonks, nothing glows, nothing can be pressed.
func _paint_white() -> void:
	# (nobody falls into white water)
	level.set_pool(false)
	var w := _shader(WHITE_LOOK)
	w.set_shader_parameter("lin", lin())
	for e in eaten:
		var mi := e[0] as MeshInstance3D
		mi.transform = e[3]
		mi.visible = e[4]
		mi.material_override = w
	whites.clear()
	for n in [main.ui, main.server_board, main.spawn_mirror, main.mine_island, main.ropes]:
		if n == null:
			continue
		for h in hidden:
			if h[0] == n:
				(n as Node3D).visible = h[1]
		_whiten(n, w)
	mirror_was = main.spawn_mirror.enabled
	main.spawn_mirror.enabled = false
	if level.snowfall != null:
		for h in hidden:
			if h[0] == level.snowfall:
				level.snowfall.visible = h[1]
	bots_were.clear()
	for b in main.bots:
		bots_were.append((b as Bot).active)
		(b as Bot).set_active(false)


func _whiten(n: Node, w: Material) -> void:
	if n is SubViewport or (n is Node3D and not (n as Node3D).visible):
		return
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		whites.append([g, g.material_override, g.visible])
		if g is MeshInstance3D or g is MultiMeshInstance3D:
			g.material_override = w
		else:
			g.visible = false
	for c in n.get_children():
		_whiten(c, w)


## You're in there, for as long as you like: climb the big mushroom and go in.
func _white_part(dt: float) -> void:
	portal.step(dt, player.head)
	if not done.has("landed") and pt > 0.35 and player.vel.y > -1.5:
		done["landed"] = true
		main.sfx.tap("cloud", 1.0, player.head)
		main.sfx.tap("cloud", 0.8, player.head + Vector3(0.3, 0, 0))
		main.fx.burst(player.head - Vector3(0, 0.7, 0), Color.WHITE, 26, 3.0, 0.8)
		_pulse(0.8, 0.15)
	if portal.holds(player.head) or portal.holds(player.body_pos):
		_into_blue()
	elif pt > 3.0 and OS.has_feature("editor") and "--endgo" in OS.get_cmdline_user_args():
		# (tests here, never in the game you download)
		_place(portal.global_position + Vector3(0, 0.9, 0))


## In the particles: your screen turns blue, then black.
func _into_blue() -> void:
	phase = "blue"
	pt = 0.0
	main.ropes._let_go_all(false)
	player.room_mode = true
	player.pinned = false
	player.vel = Vector3.ZERO
	_sound("end_enter", 0.0)
	_sound("end_glitch1", -3.0)
	_pulse(1.0, 0.4)


func _blue_part(dt: float) -> void:
	portal.step(dt, player.head)
	if pt >= BLACK_AT:
		_into_title()


## SHROOM SCRAMBLE, the three of you, and the loading bar.
func _into_title() -> void:
	phase = "title"
	pt = 0.0
	portal.queue_free()
	portal = null
	# the old map's done for: all of it back in its own look (what's on both
	# maps keeps it), and out of sight
	var music: float = saved["music"]
	_put_back()
	_hide_all(true)
	saved["music"] = music
	got_map = false
	level.set_night(0.0)
	var face := _facing()
	_place(TITLE_AT)
	ending = EndTitle.new()
	add_child(ending)
	ending.setup(main, player.head, face)
	dir = face


## The bar loads the new map, a bit of it every other frame (the first bits
## while it's still black).
func _title_part(dt: float, now: float) -> void:
	ending.step(dt, now)
	load_turn += 1
	if not got_map and load_turn % 2 == 0:
		got_map = main.next_map.step()
	ending.wait = not got_map
	if got_map and ending.finished():
		_into_next()


## Loaded: you're on the new map, in the mushroom house (friends side by
## side), looking out of its door.
func _into_next() -> void:
	ending.queue_free()
	ending = null
	_put_back()
	main.sfx.wind.volume_db = saved["music"]
	# (a try-out too: only that it isn't saved)
	if on_done.is_valid():
		on_done.call()
	level.env.fog_depth_begin = saved["fog"][0]
	level.env.fog_depth_end = saved["fog"][1]
	level.set_night(level.night)
	player.phys_only = PackedInt32Array()
	player.room_mode = false
	player.pinned = false
	player.spawn_point = level.spawn
	player.needs_spawn = false
	if main.mode == "desktop":
		player.desk_was_room = false
	var slot: int = main.net.my_slot if main.net.in_room() else -1
	var off := Vector3.ZERO if slot < 0 else Vector3(cos(TAU * slot / 8.0), 0, sin(TAU * slot / 8.0)) * 1.1
	main.vents._move_to(level.spawn + off, Vector3(0, 0, -1))
	player.vel = Vector3.ZERO
	main.dark(0.5)
	_finish()


func _finish() -> void:
	active = false
	_stop_glitches()
	if stage:
		stage.queue_free()
		stage = null
	if ball:
		ball.queue_free()
		ball = null
	if veil:
		veil.queue_free()
		veil = null
	if portal:
		portal.queue_free()
		portal = null
	if ending:
		ending.queue_free()
		ending = null
	if test and main.countdown:
		main.countdown.fake_left = INF


## The same after the ride: the white map's sky, blue, black, the title.
func _late_colors() -> void:
	var c := SKY if phase != "title" else TITLE_SKY
	ball_mat.albedo_color = Color(c, 1.0)
	ball.visible = true
	level.env.background_color = c
	level.env.fog_light_color = c
	level.env.fog_depth_begin = 45.0
	level.env.fog_depth_end = 260.0
	var over := WHITE
	var a := 0.0
	var e := 0.0
	match phase:
		"white":
			a = 1.0 - smoothstep(0.0, 0.8, pt)
			e = 0.65 * smoothstep(5.0, 13.0, -player.vel.y)
		"blue":
			a = smoothstep(0.0, 0.32, pt)
			over = INTO.lerp(Color.BLACK, smoothstep(BLACK_FROM, BLACK_AT - 0.1, pt))
		"title":
			over = Color.BLACK
			a = maxf(1.0 - smoothstep(0.0, 0.3, pt), smoothstep(EndTitle.FULL_AT + 0.15, EndTitle.END_AT, ending.bar_time() if ending else 0.0))
	veil_mat.set_shader_parameter("color", over)
	veil_mat.set_shader_parameter("a", a)
	veil_mat.set_shader_parameter("edge", e)
	veil.visible = a > 0.002 or e > 0.01


## The sky's color, and the white over everything (behind it, things change).
func _colors() -> void:
	if phase != "ride":
		_late_colors()
		return
	var a := smoothstep(0.0, BLUE_AT * 0.85, t)
	var c := WHITE.lerp(BLUE, smoothstep(BLUE_AT + 0.1, FLY_AT - 0.1, t))
	c = c.lerp(DEEP, smoothstep(FALL_AT, FALL_AT + 1.0, t) * 0.55)
	ball_mat.albedo_color = Color(c, a)
	ball.visible = a > 0.0
	if world_off:
		level.env.background_color = c
		level.env.fog_light_color = c
	# white behind which the map's things go (once, slowly), and at the end
	var v := smoothstep(0.55, BLUE_AT, t) * (1.0 - smoothstep(BLUE_AT + 0.05, BLUE_AT + 0.6, t)) * 0.96
	v = maxf(v, smoothstep(HOME_AT - 0.45, HOME_AT, t))
	veil_mat.set_shader_parameter("a", v)
	var e: float = veil_mat.get_shader_parameter("edge") if veil_mat.get_shader_parameter("edge") != null else 0.0
	veil.visible = v > 0.002 or e > 0.01


# ==================================================================== glitching

func _start_glitches() -> void:
	_stop_glitches()
	var mine := []
	for h in player.hands:
		for c in h.node.get_children():
			if c is MeshInstance3D and (c as Node3D).visible:
				mine.append(c)
	mine.append_array([player.body_mesh, player.body_eyes])
	glitches.append(Glitch.new(mine))
	for s in main.net.avatars:
		var a: RemoteAvatar = main.net.avatars[s]
		if is_instance_valid(a):
			glitches.append(Glitch.new([a.body_mesh, a.eyes, a.hands[0].get_child(0), a.hands[1].get_child(0)]))


func _stop_glitches() -> void:
	for g in glitches:
		(g as Glitch).clear()
	glitches.clear()
