class_name CraftLight
extends Node3D
## (ShroomCraft V1.4, build 115) Flashlights: yours is in your left hand. Click
## the left thumbstick (on a computer: F), or its button on the inventory, and
## it's on or off. Everyone in there sees everyone's: the lamp, its beam, and
## what it shines on (the blocks light up in their own shader, see
## ShroomCraft.BLOCK_SHADER; players by a real light).

## how many can shine on the blocks at once (the nearest ones; yours always)
const MOST := 4
const FAR := 17.0
const WIDE := 27.0
const CORE := 13.0
const DARK := Color("#2f333d")
const GRAY := Color("#4b505d")
const GOLD := Color("#e9b44c")
const GLASS := Color("#fff6cf")

const LAMP_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform vec3 sky_light = vec3(1.0);
uniform bool big = false;
varying float shade;
void vertex() {
	shade = 0.76 + 0.24 * NORMAL.y - 0.10 * abs(NORMAL.x);
}
void fragment() {
	vec3 c = big ? pow(COLOR.rgb, vec3(2.2)) : COLOR.rgb;
	// (the glass glows by itself)
	ALBEDO = COLOR.a < 0.5 ? c : c * shade * max(sky_light, vec3(0.35));
}
"""
const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float strong = 0.2;
varying float along;
void vertex() {
	along = UV.y;
}
void fragment() {
	float side = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = vec3(1.0, 0.94, 0.74);
	ALPHA = strong * pow(1.0 - along, 1.7) * smoothstep(0.0, 0.75, side);
}
"""

var craft: ShroomCraft
var main
var player: VRPlayer
var on := false
## who has one on: -1 (you) or their slot -> the lamp in their hand
var lamps := {}
var stick_was := true
var said := false
var clicks := 0
## (self-test) how many shine on the blocks now
var shining := 0


func setup(p_craft: ShroomCraft) -> void:
	craft = p_craft
	main = craft.main
	player = craft.player


func start() -> void:
	on = false
	said = false
	stick_was = true
	_tell_blocks([])


func stop() -> void:
	on = false
	for k in lamps.keys():
		_drop(k)
	_tell_blocks([])


func toggle() -> void:
	on = not on
	said = true
	clicks += 1
	if craft.build.open:
		craft.build._paint()
	craft.sfx.click(player.hands[0].pos)
	player.haptic(player.hands[0], 0.5, 0.03)


## Which way yours points, as your left hand sees it (that's how the others
## know: they only get your hand).
func way_in_hand() -> Vector3:
	return ((player.hands[0].world_basis as Basis).orthonormalized().inverse() * craft.build._aim(0)).normalized()


func update(_dt: float, now: float) -> void:
	var b := craft.build
	var stick := b._pressed(0, &"primary_click")
	if stick and not stick_was:
		toggle()
	stick_was = stick
	# the first time it's dark round you: how to turn it on
	if not said and not on and now >= b.hinted_at + 6.0 and (craft.night > 0.75 or _in_a_cave()):
		said = true
		main.ui.toast("It's dark! F: flashlight" if b._desktop() else "It's dark! Click your left thumbstick: flashlight", Color("#ffe9a8"), false, 5.0)
	var list := []
	if on:
		_lamp(-1, player.hands[0].node, way_in_hand(), b._desktop())
		list.append([-1.0, lamps[-1]["node"]])
	elif lamps.has(-1):
		_drop(-1)
	for s in craft.share.who:
		var w: Dictionary = craft.share.who[s]
		var av: RemoteAvatar = craft.share.avatar_of(s, now)
		if av == null or w["f"] == Vector3.ZERO:
			_drop(s)
			continue
		_lamp(s, av.hands[0], w["f"])
		list.append([av.sph_pos[0].distance_to(player.head), lamps[s]["node"]])
	for k in lamps.keys():
		if k >= 0 and not craft.share.who.has(k):
			_drop(k)
	list.sort_custom(func(a: Array, c: Array) -> bool: return float(a[0]) < float(c[0]))
	_tell_blocks(list.slice(0, MOST))


## Lots of blocks over your head.
func _in_a_cave() -> bool:
	var at := craft.world.block_of(player.head)
	for y in range(at.y + 1, at.y + 6):
		if craft.world.at(at.x, y, at.z) == BlockWorld.AIR:
			return false
	return craft.world.top_at(at.x, at.z) > at.y + 5


## The blocks' shader: where each light is, which way, and how strong.
func _tell_blocks(list: Array) -> void:
	shining = list.size()
	var at := PackedVector4Array()
	var way := PackedVector3Array()
	for i in range(MOST):
		if i < list.size():
			var n: Node3D = list[i][1]
			var xf := n.global_transform
			var d := -xf.basis.z.normalized()
			var p := xf.origin + d * 0.10
			at.append(Vector4(p.x, p.y, p.z, 1.0))
			way.append(d)
		else:
			at.append(Vector4.ZERO)
			way.append(Vector3.DOWN)
	if craft.mat:
		craft.mat.set_shader_parameter("torches", shining)
		craft.mat.set_shader_parameter("torch_at", at)
		craft.mat.set_shader_parameter("torch_way", way)


# ================================================================== the lamp

func _drop(k: int) -> void:
	if not lamps.has(k):
		return
	var n = lamps[k]["node"]
	if is_instance_valid(n):
		n.queue_free()
	lamps.erase(k)


func _lamp(k: int, hand: Node3D, way: Vector3, low := false) -> void:
	if lamps.has(k) and (not is_instance_valid(lamps[k]["node"]) or (lamps[k]["node"] as Node3D).get_parent() != hand):
		_drop(k)
	if not lamps.has(k):
		lamps[k] = _make(k)
		hand.add_child(lamps[k]["node"])
	var l: Dictionary = lamps[k]
	var n: Node3D = l["node"]
	var up := Vector3.UP if absf(way.y) < 0.95 else Vector3.BACK
	# (in the fist; on a computer a bit to the side of what you look at)
	n.transform = Transform3D(Basis.looking_at(way, up), Vector3(0.012, -0.012, 0.0) if not low else Vector3(0.0, -0.02, 0.0))
	(l["mat"] as ShaderMaterial).set_shader_parameter("sky_light", craft.mat.get_shader_parameter("sky_light"))
	(l["beam"] as ShaderMaterial).set_shader_parameter("strong", (0.05 if k < 0 else 0.10) + craft.night * (0.10 if k < 0 else 0.30))
	(l["spot"] as SpotLight3D).light_energy = 0.8 + craft.night * 2.6


func _make(k: int) -> Dictionary:
	var n := Node3D.new()
	var st := GiftLooks._st()
	for q in [[Vector3(0.032, 0.032, 0.115), 0.010, GRAY], [Vector3(0.037, 0.037, 0.012), -0.050, GOLD], [Vector3(0.050, 0.050, 0.036), -0.074, DARK],
			[Vector3(0.038, 0.038, 0.004), -0.0935, Color(GLASS, 0.0)], [Vector3(0.014, 0.006, 0.022), 0.0, GOLD]]:
		var bm := BoxMesh.new()
		bm.size = q[0]
		GiftLooks.add(st, bm, Transform3D(Basis.IDENTITY, Vector3(0, 0.018 if (q[0] as Vector3).y < 0.01 else 0.0, q[1])), q[2])
	var body := MeshInstance3D.new()
	body.mesh = st.commit()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = LAMP_SHADER
	m.set_shader_parameter("big", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	body.material_override = m
	n.add_child(body)
	# the beam you see in the air
	var cone := CylinderMesh.new()
	cone.top_radius = 0.022
	cone.bottom_radius = 0.022 + 2.6 * tan(deg_to_rad(CORE))
	cone.height = 2.6
	cone.radial_segments = 20
	cone.rings = 6
	cone.cap_top = false
	cone.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.mesh = cone
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (its thin end at the glass, the wide one ahead)
	beam.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -0.096 - 1.3))
	var bm2 := ShaderMaterial.new()
	bm2.shader = Shader.new()
	bm2.shader.code = BEAM_SHADER
	beam.material_override = bm2
	n.add_child(beam)
	# the light on players and hands
	var spot := SpotLight3D.new()
	spot.light_color = Color("#fff0cc")
	spot.spot_range = FAR
	spot.spot_angle = WIDE
	spot.spot_attenuation = 0.8
	spot.shadow_enabled = false
	spot.position = Vector3(0, 0, -0.10)
	n.add_child(spot)
	return {"node": n, "mat": m, "beam": bm2, "spot": spot}
