class_name JoinBack
extends Node3D
## (build 85) On top of the big mushroom in the white Christmas map (XmasEnd):
## a swirl of glitchy blue particles. Their picture says JOIN BACK over and
## over, and every particle shows some bit of it: J, JO, CK, whatever. Going
## into it takes you back (well: to the loading screen).

## the swirl: how high, how wide, how many
const HIGH := 3.6
const WIDE := 1.25
const COUNT := 130
## this close to its middle you're in it (m)
const IN := 0.95
const TILE := Vector2i(512, 256)
const WORDS := "JOIN BACK"

const LOOK := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D words : source_color, repeat_enable, filter_linear;
uniform float high = 3.6;
uniform float wide = 1.25;
uniform float show = 1.0;
varying vec2 at;
varying float tint;
float h(vec2 v) { return fract(sin(dot(v, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() {
	vec4 d = INSTANCE_CUSTOM;
	float life = fract(TIME * mix(0.10, 0.22, d.z) + d.x);
	float y = life * high * mix(0.75, 1.35, d.w);
	float a = d.y * 6.2832 + TIME * mix(0.7, 1.9, d.z) + y * 1.3;
	float r = wide * mix(1.0, 0.30, life) * mix(0.35, 1.0, d.w);
	vec3 p = vec3(cos(a) * r, y + 0.12, sin(a) * r);
	// glitching: every so often one jumps off to the side, stretched
	float beat = floor(TIME * 7.0 + d.x * 31.0);
	float jump = step(0.86, h(vec2(beat, d.y)));
	p += (vec3(h(vec2(beat, d.z)), h(vec2(beat, d.w)), h(vec2(beat, d.x))) - 0.5) * vec3(1.3, 0.5, 1.3) * jump;
	float big = mix(0.13, 0.46, d.w * d.w) * pow(sin(life * 3.1416), 0.35) * show;
	vec2 size = vec2(big * mix(1.0, 2.3, jump), big * mix(0.72, 0.30, jump));
	// its bit of the picture: another one now and then
	float turn = floor(TIME * mix(0.7, 2.2, d.x) + d.y * 20.0);
	vec2 mid = vec2(h(vec2(turn, d.x)), h(vec2(turn, d.w)));
	at = mid + (UV - 0.5) * vec2(mix(0.13, 0.42, d.z), mix(0.30, 0.52, d.z));
	tint = h(vec2(d.x, turn)) + jump;
	// (it faces you; the swirl itself is never turned, so its space is the world's)
	VERTEX = p + INV_VIEW_MATRIX[0].xyz * VERTEX.x * size.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y * size.y;
}
void fragment() {
	vec3 c = texture(words, at).rgb;
	c = mix(c, c.bgr * vec3(0.4, 0.8, 1.0) + vec3(0.0, 0.1, 0.25), step(1.0, tint) * 0.6);
	ALBEDO = c * mix(0.75, 1.35, fract(tint));
}
"""
const GLOW := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float show = 1.0;
void fragment() {
	float d = clamp(1.0 - length(UV * 2.0 - 1.0), 0.0, 1.0);
	ALBEDO = vec3(0.05, 0.28, 1.0) * d * d * (0.85 + 0.15 * sin(TIME * 3.0)) * show;
}
"""

var vp: SubViewport
var swirl: MultiMeshInstance3D
var glow: MeshInstance3D
var hum: AudioStreamPlayer
var sfx: Sfx


## at: the top of the mushroom.
func setup(p_sfx: Sfx, font: Font, at: Vector3) -> void:
	sfx = p_sfx
	top_level = true
	global_position = at
	_picture(font)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = COUNT
	mm.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 9, 8))
	var rng := RandomNumberGenerator.new()
	rng.seed = 85
	for i in range(COUNT):
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	swirl = MultiMeshInstance3D.new()
	swirl.multimesh = mm
	var m := XmasEnd._shader(LOOK)
	m.set_shader_parameter("words", vp.get_texture())
	m.set_shader_parameter("high", HIGH)
	m.set_shader_parameter("wide", WIDE)
	swirl.material_override = m
	swirl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(swirl)
	# blue light on the mushroom under it
	glow = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.0, 3.0)
	glow.mesh = pm
	glow.material_override = XmasEnd._shader(GLOW)
	glow.position.y = 0.06
	add_child(glow)
	hum = AudioStreamPlayer.new()
	hum.bus = "Sfx"
	hum.stream = Sfx.looped(sfx.streams["end_portal"])
	hum.volume_db = -60.0
	add_child(hum)
	if sfx.enabled:
		hum.play()


## JOIN BACK, over and over (it goes on past its edges without a seam).
func _picture(font: Font) -> void:
	vp = SubViewport.new()
	vp.size = TILE
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var c := GameUI.Canvas.new()
	c.size = Vector2(TILE)
	c.painter = func(cv: Control) -> void:
		cv.draw_rect(Rect2(Vector2.ZERO, Vector2(TILE)), Color("#0a2fd0"))
		var say := WORDS + " "
		var size := 78
		var w := font.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var k := float(TILE.x) / w
		for row in range(2):
			var y := 128.0 * row
			cv.draw_rect(Rect2(0, y + 122, TILE.x, 6), Color("#1c54ff"))
			for n in range(-1, 2):
				cv.draw_set_transform(Vector2((n + 0.5 * row) * TILE.x, y + 90.0), 0.0, Vector2(k, 1.25))
				cv.draw_string(font, Vector2.ZERO, say, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("#e8fbff") if row == 0 else Color("#7fe0ff"))
		cv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	vp.add_child(c)


## Is that spot (your head) in it?
func holds(p: Vector3) -> bool:
	var d := p - global_position
	return Vector2(d.x, d.z).length() < IN and d.y > -0.3 and d.y < HIGH + 0.6


func step(dt: float, ear: Vector3) -> void:
	if hum and hum.playing:
		var g := 0.75 * sfx.near(global_position + Vector3(0, 1.2, 0), 2.6, 40.0)
		hum.volume_db = lerpf(hum.volume_db, linear_to_db(maxf(g, 0.0008)), minf(1.0, dt * 8.0))
