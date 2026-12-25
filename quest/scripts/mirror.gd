class_name Mirror
extends Node3D
## A live stereo mirror. Each eye gets its own camera, placed at that eye's
## reflection behind the glass and given an off-axis frustum whose near plane
## is exactly the glass. That way the picture lines up with the frame, objects
## behind the mirror are clipped, and the reflection has real depth in VR.
## It only renders while you are close and facing it.

## render layers (bit values): the player's own body is only seen by mirrors,
## and things on EYES_ONLY (glass, HUD, first-person forearms) only by your eyes
const BODY_LAYER := 2
const EYES_ONLY := 4
const ALL_LAYERS := 0xFFFFF
const TEX_H := 720
const RANGE := 10.0
const FAR := 460.0

const SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_back;

uniform sampler2D left_eye : source_color, filter_linear, repeat_disable;
uniform sampler2D right_eye : source_color, filter_linear, repeat_disable;
uniform float live = 0.0;
uniform vec2 glass_size = vec2(1.0, 1.0);

varying float eye;

void vertex() {
	eye = float(VIEW_INDEX);
}

void fragment() {
	// the eye cameras look back out of the mirror, so their image is flipped left-right
	vec2 uv = vec2(1.0 - UV.x, UV.y);
	vec3 refl = eye > 0.5 ? texture(right_eye, uv).rgb : texture(left_eye, uv).rgb;
	vec3 idle = mix(vec3(0.62, 0.78, 0.92), vec3(0.30, 0.42, 0.58), UV.y);
	float band = UV.x * 0.9 + UV.y * 0.55;
	float sheen = smoothstep(0.035, 0.0, abs(band - 0.42)) * 0.35 + smoothstep(0.018, 0.0, abs(band - 0.52)) * 0.25;
	// a cool bevel round the edge of the glass, so it reads as a mirror, not a window
	vec2 to_edge = min(UV, 1.0 - UV) * glass_size;
	float bevel = smoothstep(0.0, 0.06, min(to_edge.x, to_edge.y));
	refl = mix(refl * vec3(0.62, 0.74, 0.86) + vec3(0.03, 0.05, 0.08), refl * vec3(0.94, 0.97, 1.0), bevel);
	ALBEDO = mix(idle + sheen, refl + sheen * 0.07, live);
}
"""

## (set before setup())
var new_look := false
var framed := true
var half := Vector2(0.65, 0.8)
var vps: Array[SubViewport] = []
var cams: Array[Camera3D] = []
var glass: MeshInstance3D
var mat: ShaderMaterial
## false hides the reflection (e.g. the wardrobe's name screen)
var enabled := true
var live := false
var n_live := 0
var collider := -1


## Shattered (the Hollow One's ERROR world): no reflection, just dark glass
## with white cracks running out from where it broke.
const CRACK_SHADER := """
shader_type spatial;
render_mode unshaded;
void fragment() {
	vec2 p = UV - vec2(0.41, 0.57);
	float a = atan(p.y, p.x);
	float r = length(p);
	float rays = abs(sin(a * 4.5 + sin(a * 3.0 + r * 9.0) * 0.9));
	float crack = smoothstep(0.07, 0.0, rays) * step(0.015, r);
	float ring = smoothstep(0.02, 0.0, abs(r - 0.12 - 0.02 * sin(a * 7.0))) + smoothstep(0.02, 0.0, abs(r - 0.27 - 0.03 * sin(a * 5.0)));
	float c = clamp(crack + ring * step(0.5, fract(a * 1.6)), 0.0, 1.0);
	vec3 base = vec3(0.04, 0.045, 0.06) + vec3(0.05) * (1.0 - r);
	ALBEDO = mix(base, vec3(0.82), c);
}
"""


func set_broken() -> void:
	enabled = false
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CRACK_SHADER
	m.shader = sh
	glass.material_override = m


func setup(size: Vector2, wood: Color, stereo: bool) -> void:
	half = size * 0.5
	var w := int(round(TEX_H * size.x / size.y))
	for i in range(2 if stereo else 1):
		var vp := SubViewport.new()
		vp.size = Vector2i(w, TEX_H)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.msaa_3d = Viewport.MSAA_2X
		vp.positional_shadow_atlas_size = 0
		vp.audio_listener_enable_3d = false
		vp.gui_disable_input = true
		add_child(vp)
		var cam := Camera3D.new()
		cam.cull_mask = ALL_LAYERS & ~EYES_ONLY
		vp.add_child(cam)
		cam.current = true
		vps.append(vp)
		cams.append(cam)
	var sh := Shader.new()
	sh.code = SHADER
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("left_eye", vps[0].get_texture())
	mat.set_shader_parameter("right_eye", vps[vps.size() - 1].get_texture())
	mat.set_shader_parameter("live", 0.0)
	mat.set_shader_parameter("glass_size", size)
	glass = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	glass.mesh = q
	glass.material_override = mat
	glass.layers = EYES_ONLY
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)
	# wooden frame and back board
	var bar := 0.085
	var wm := Level.lambert(wood)
	var back := Level.lambert(wood.darkened(0.35))
	if new_look:
		# (build 89: the new map's, an arch with leaves and mushrooms)
		glass.mesh = NewBoards.arch_glass(half)
		if framed:
			NewBoards.mirror(self, half)
		return
	_box(Vector3(size.x + bar * 2.0, bar, 0.08), Vector3(0, half.y + bar * 0.5, -0.01), wm)
	_box(Vector3(size.x + bar * 2.0, bar, 0.08), Vector3(0, -half.y - bar * 0.5, -0.01), wm)
	_box(Vector3(bar, size.y, 0.08), Vector3(-half.x - bar * 0.5, 0, -0.01), wm)
	_box(Vector3(bar, size.y, 0.08), Vector3(half.x + bar * 0.5, 0, -0.01), wm)
	_box(Vector3(size.x + 0.02, size.y + 0.02, 0.03), Vector3(0, 0, -0.035), back)


## Wooden feet down to the ground `drop` metres below the glass's lower edge.
func add_feet(drop: float, wood: Color) -> void:
	var wm := Level.lambert(wood.darkened(0.15))
	for s in [-1.0, 1.0]:
		_box(Vector3(0.12, drop, 0.12), Vector3(s * (half.x - 0.1), -half.y - drop * 0.5, -0.02), wm)
		_box(Vector3(0.2, 0.06, 0.42), Vector3(s * (half.x - 0.1), -half.y - drop + 0.03, -0.02), wm)


## A matching solid so hands can push on it (and bots walk around it).
func add_collider(phys: Phys, drop: float) -> int:
	var bar := 0.085
	var hy := half.y + bar * 0.5 + drop * 0.5
	# front face 1 cm proud of the glass, so a hand on it meets its reflection
	var center := global_transform * Vector3(0, (bar - drop) * 0.5, -0.04)
	collider = phys.add_box(center, Vector3(half.x + bar, hy, 0.05), global_transform.basis, "wood")
	return collider


func _box(size: Vector3, pos: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	add_child(mi)


## eyes: world positions of the eyes (one in mono, two in VR); fwd: view direction.
## Returns true while the reflection is rendering.
func update(eyes: Array, fwd: Vector3) -> bool:
	var xf := global_transform
	var r := xf.basis.x.normalized()
	var u := xf.basis.y.normalized()
	var n := xf.basis.z.normalized()
	var c := xf.origin
	var head: Vector3 = eyes[0]
	if eyes.size() > 1:
		head = (eyes[0] + eyes[1]) * 0.5
	var rel := head - c
	var dist := rel.length()
	var want := enabled and is_visible_in_tree() and rel.dot(n) > 0.05 and dist < RANGE
	if want and dist > 1.8:
		# skip the extra rendering when you're not looking towards it
		want = fwd.dot(-rel / dist) > 0.3
	var count := mini(eyes.size(), cams.size()) if want else 0
	if count != n_live:
		n_live = count
		for i in range(vps.size()):
			vps[i].render_target_update_mode = SubViewport.UPDATE_ALWAYS if i < count else SubViewport.UPDATE_DISABLED
	if want != live:
		live = want
		mat.set_shader_parameter("live", 1.0 if want else 0.0)
	if not want:
		return false
	var cam_basis := Basis(-r, u, -n)
	for i in range(count):
		var e: Vector3 = eyes[i]
		var d := maxf((e - c).dot(n), 0.02)
		cams[i].global_transform = Transform3D(cam_basis, e - n * (2.0 * d))
		# frustum window = the glass, as seen from this eye's reflection
		cams[i].set_frustum(2.0 * half.y, Vector2((e - c).dot(r), (c - e).dot(u)), d, FAR)
	return true
