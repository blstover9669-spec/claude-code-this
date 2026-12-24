class_name RemoteAvatar
extends Node3D
## Another player in your room: the same fuzzy shrmonk as your mirror self,
## with their hands, name, color, hat and face badge, moving smoothly from the
## poses their headset sends (shown a tenth of a second late so there's always
## a next pose to glide toward).
##
## When they drop out or go AFK, everyone's headset plays the same little
## scene by itself: a chair poofs in, their fuzz turns ghostly, hops over and
## sits down. If they never come back, fuzz and chair turn blue and dissolve.

const INTERP := 0.1
const EYE_SPOT := Vector3(0, 0.08, 0.3)
const GHOST_ALPHA := 0.45
const DISSOLVE_TIME := 1.8
const SEAT_Y := 0.46
const SIT_UP := 0.3
const BADGE_BLACK := Color(0.035, 0.035, 0.04)
const DISSOLVE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float amount = 0.0;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float h(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}
float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1.0, 0.0, 0.0)), f.x), mix(h(i + vec3(0.0, 1.0, 0.0)), h(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(h(i + vec3(0.0, 0.0, 1.0)), h(i + vec3(1.0, 0.0, 1.0)), f.x), mix(h(i + vec3(0.0, 1.0, 1.0)), h(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
void fragment() {
	float n = n3(wpos * 11.0) * 0.7 + n3(wpos * 27.0) * 0.3;
	if (n < amount) {
		discard;
	}
	float edge = 1.0 - smoothstep(0.0, 0.08, n - amount);
	ALBEDO = mix(vec3(0.18, 0.5, 1.0), vec3(0.75, 0.95, 1.0), edge);
}
"""

var meshes: Dictionary
var phys: Phys
var fx: FX
var badge_font: Font
var body_root: Node3D
var body_mesh: MeshInstance3D
var body_mat: StandardMaterial3D
var eyes: MeshInstance3D
var hat_mesh: MeshInstance3D
var hat_id := ""
## (away) you can see through them
var see_through := false
var face_node: Node3D
var name_tag: Label3D
var hands: Array[Node3D] = []
var arms: Array[MeshInstance3D] = []
var hand_mat: StandardMaterial3D
var arm_mat: StandardMaterial3D
var vc_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
var pname := ""
var badge_id := ""
## their role's cap (a Content Creator's CC cap)
var cap_node: Node3D
var cap_id := ""
var snaps: Array = []
var cur := {}
var away := false
var away_t := 0.0
var chair: Node3D
var chair_mats: Array[StandardMaterial3D] = []
var walk_from := Vector3.ZERO
var seat := Vector3.ZERO
var chair_basis := Basis.IDENTITY
var start_yaw := 0.0
var dissolving := -1.0
var free_after := false
var dissolve_mat: ShaderMaterial
var blink_at := 2.0
var blink_end := 0.0
## the mouth, and how wide it's open while they talk (from their voice)
var mouth_node: MeshInstance3D
var talk_amp := 0.0
var talk_until := 0.0
## in the wardrobe (shown as "(In wardrobe)" instead of "(away)")
var in_wardrobe := false
## their player ID ("" for the owner: hidden), and their role
var pid := ""
var is_owner := false
var role := ""
var role_color := Color.WHITE
## (build 82) they're FIN (the host checked): their cap is the DEVELOPER cap
var fin := false
## (SteamVR copy) they play in VR through SteamVR: its logo above their name
var svr_logo: Sprite3D
var svr_on := false
var tag_on := false
var role_tag: Label3D
var id_tag: Label3D
## how purple a glowshroom made them (0..1), and the rope they hang on
## [rope, hand, how far down] (rope -1: none), from their latest pose
var tint := 0.0
var rope := [-1, 0, 0.0]
var base_color := Color.WHITE

# --- in a round: the same fields a bot has (the host's headset keeps score) ---
## the vents: they're in there (hidden unless you are too), DEATH, what they hold
var in_vents := false
## (build 89) they're on the other map (one of you hasn't been through the
## Christmas ending yet): out of sight
var elsewhere := false
## V2.1: they're the Monk (PLAYER MODEL in the Test place)
var monk: MonkBody
var monk_on := false
## GHOSTFUZZ: nobody sees them (and they're out of rounds)
var ghosted := false
var death_on := false
var death_node: Node3D
var death_claws: Array = []
var item_id := ""
var item_node: Node3D
var is_bot := false
var slot := -1
var it := false
var infected := false
var alive := true
var ghost := false
var score := 0
var it_time := 0.0
var tags := 0
var stun_until := 0.0
var immune_until := 0.0
var out_time := 0.0
var out_how := ""
var infected_at := 0.0
var speed_mult := 1.0
var health := 150.0
var hurt_until := 0.0
var color := Color.WHITE
var pos := Vector3.ZERO
var body_pos := Vector3.ZERO
var vel := Vector3.ZERO
var sph_pos := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var sph_r := PackedFloat32Array([0.24, 0.26, 0.075, 0.075])
var sword: Node3D
var hp_label: Label3D
var status_kind := ""
var last_head := Vector3.ZERO
var last_head_t := -1.0


func setup(p_meshes: Dictionary, fonts: Dictionary, p_phys: Phys, p_fx: FX) -> void:
	meshes = p_meshes
	phys = p_phys
	fx = p_fx
	badge_font = fonts["bold"]
	hand_mat = Level.lambert(Color.WHITE)
	arm_mat = Level.lambert(Color.WHITE)
	body_mat = Level.fur(Color.WHITE)
	vc_mat = Level.lambert(Color.WHITE, true)
	eye_mat = Level.lambert(Color.WHITE, true)
	for side in range(2):
		var n := Node3D.new()
		n.top_level = true
		var mitt := MeshInstance3D.new()
		mitt.mesh = meshes.get("player_mitt_r" if side == 1 else "player_mitt_l", meshes["player_mitt"])
		mitt.material_override = hand_mat
		n.add_child(mitt)
		# (the old mitt had a thumb; V2.0's paws have just three fingers)
		if not meshes.has("player_mitt_r"):
			var thumb := MeshInstance3D.new()
			thumb.mesh = meshes["player_thumb"]
			thumb.material_override = hand_mat
			thumb.position = Vector3(-0.035 if side == 1 else 0.035, 0.0, -0.04)
			n.add_child(thumb)
		add_child(n)
		hands.append(n)
		var arm := MeshInstance3D.new()
		arm.mesh = meshes["player_arm"]
		arm.material_override = arm_mat
		arm.top_level = true
		add_child(arm)
		if meshes.has("fuzz_joint"):
			FuzzModel.add_elbow(arm, meshes, arm_mat)
		arms.append(arm)
	body_root = Node3D.new()
	body_root.top_level = true
	add_child(body_root)
	body_mesh = MeshInstance3D.new()
	body_mesh.mesh = meshes["bot_body"]
	body_mesh.material_override = body_mat
	body_root.add_child(body_mesh)
	eyes = MeshInstance3D.new()
	eyes.mesh = meshes["bot_eyes"]
	eyes.material_override = eye_mat
	eyes.position = Vector3(0, 0.08, 0)
	body_root.add_child(eyes)
	# the mouth (it opens wider while they talk)
	if meshes.has("fuzz_mouth") or meshes.has("mouth"):
		mouth_node = MeshInstance3D.new()
		mouth_node.mesh = meshes.get("fuzz_mouth", meshes.get("mouth"))
		mouth_node.material_override = vc_mat
		if meshes.has("fuzz_mouth"):
			mouth_node.position = FuzzModel.MOUTH_AT
		body_mesh.add_child(mouth_node)
	hat_mesh = MeshInstance3D.new()
	hat_mesh.material_override = vc_mat
	hat_mesh.visible = false
	body_mesh.add_child(hat_mesh)
	name_tag = Label3D.new()
	name_tag.font = fonts.get("semibold", fonts["bold"])
	name_tag.font_size = 48
	name_tag.pixel_size = 0.0036
	name_tag.outline_size = 14
	name_tag.outline_modulate = Color(0.1, 0.06, 0.18, 0.85)
	name_tag.modulate = Color(1, 0.97, 0.93)
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.top_level = true
	add_child(name_tag)
	# their role's nametag above the name (when they wear it), their ID under it
	role_tag = name_tag.duplicate()
	role_tag.pixel_size = 0.003
	role_tag.visible = false
	add_child(role_tag)
	id_tag = name_tag.duplicate()
	id_tag.pixel_size = 0.0019
	id_tag.modulate = Color("#cbb8f0")
	id_tag.text = ""
	add_child(id_tag)
	# SWORD FIGHT: a sword in the right hand and their HP over their head
	sword = Level.make_sword()
	sword.visible = false
	hands[1].add_child(sword)
	hp_label = Label3D.new()
	hp_label.font = name_tag.font
	hp_label.font_size = 44
	hp_label.pixel_size = 0.0034
	hp_label.outline_size = 12
	hp_label.outline_modulate = Color(0.1, 0.06, 0.18, 0.85)
	hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hp_label.top_level = true
	hp_label.visible = false
	add_child(hp_label)
	dissolve_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = DISSOLVE_SHADER
	dissolve_mat.shader = sh
	visible = false


func set_profile(n: String, color_idx: int, hat: String, badge: String, black: bool) -> void:
	pname = n
	_name_text()
	base_color = BADGE_BLACK if black else VRPlayer.COLORS[posmod(color_idx, VRPlayer.COLORS.size())]
	color = base_color
	_apply_colors()
	_put_on(hat)
	var badge_key := badge + ("|" + role if badge == "role_badge" else "")
	if badge_key != badge_id:
		badge_id = badge_key
		if face_node:
			face_node.queue_free()
			face_node = null
		if badge == "role_badge" and role != "":
			face_node = Badges.make_info(Badges.role_info(Roles.badge_of(role), role_color), badge_font, false)
		elif badge != "" and Badges.INFO.has(badge):
			face_node = Badges.make(badge, badge_font, false)
		if face_node:
			face_node.position = Vector3(0, -0.17, 0.33)
			body_mesh.add_child(face_node)


## Their hat (or their role's cap, or FIN's GIFT BOX).
func _put_on(hat: String) -> void:
	hat_id = hat
	hat_mesh.visible = hat != "" and meshes.has("hatonly_" + hat)
	if hat_mesh.visible:
		Level.put_hat(hat_mesh, meshes["hatonly_" + hat], vc_mat, see_through)
	# (their role's cap: build 82, FIN's is the DEVELOPER cap, though his
	# nametag says OWNER)
	var cap_words := "DEVELOPER" if fin else Roles.badge_of(role)
	var cap_col := Roles.DEV_COLOR if fin else role_color
	var cap_key := ("%s|%s" % [cap_words, cap_col.to_html(false)]) if hat == "role_hat" and role != "" else ""
	# (build 84) FIN's GIFT BOX (from his Christmas present)
	if hat == GiftLooks.GIFT_BOX:
		cap_key = hat
	if cap_key != cap_id:
		cap_id = cap_key
		if cap_node:
			cap_node.queue_free()
			cap_node = null
		if cap_key == GiftLooks.GIFT_BOX:
			cap_node = GiftLooks.hat()
			body_mesh.add_child(cap_node)
		elif cap_key != "":
			cap_node = Badges.role_cap(cap_words, cap_col, badge_font, false)
			body_mesh.add_child(cap_node)


## (build 91) The new map's hats are on now: the same hat again, the new one.
func new_hats() -> void:
	cap_id = "-"
	_put_on(hat_id)


## DEATH (ribs, tentacles, sparks) and what's in their right hand (a scythe,
## the JUMPSCARE picture), from the vents. After set_profile (it sets the color).
func set_vent_look(p_death: bool, p_item: String) -> void:
	if p_death != death_on:
		death_on = p_death
		if death_on and death_node == null:
			death_node = DeathLook.build(body_root)
			# DEATH's hands too: bone claws (the hands and arms go dark with the body)
			for h in hands:
				death_claws.append(DeathLook.claws(h))
		elif not death_on and death_node:
			death_node.queue_free()
			death_node = null
			for c in death_claws:
				(c as Node).queue_free()
			death_claws.clear()
	if death_on:
		base_color = DeathLook.BODY
		color = base_color
		_apply_colors()
	if p_item != item_id:
		item_id = p_item
		if item_node:
			item_node.queue_free()
			item_node = null
		if p_item.begins_with("scythe"):
			item_node = DeathLook.scythe(p_item)
		elif p_item == "scare":
			item_node = DeathLook.scare_card()
		elif p_item == "hammer":
			item_node = DeathLook.hammer()
		elif p_item == "pickles":
			item_node = DeathLook.pickle_jar()
		elif Vents.BANANAS.has(p_item):
			item_node = DeathLook.banana(p_item)
		elif p_item == Pad64.ITEM:
			item_node = Pad64.new()
		if item_node:
			hands[1].add_child(item_node)


## Them as the Monk (or back to their fuzz): body, paws and arms swap for it.
func set_monk(on: bool) -> void:
	if on == monk_on:
		return
	monk_on = on
	if on and monk == null:
		monk = MonkBody.new()
		monk.top_level = true
		add_child(monk)
	if monk:
		monk.visible = on
	body_root.visible = not on
	for h in hands:
		((h as Node3D).get_child(0) as Node3D).visible = not on


## Their ID (hidden for the owner) and their role (from the host, who checked
## their pass): the nametag shows above their name while they wear it.
## (build 82) p_fin: they're FIN (the host checked his ID): the DEVELOPER cap.
func set_role(p_pid: String, p_owner: bool, p_role: String, p_color: Color, p_tag: bool, p_fin := false) -> void:
	pid = "" if p_owner else p_pid
	is_owner = p_owner
	fin = p_fin
	role = p_role
	role_color = p_color
	tag_on = p_tag
	id_tag.text = ("Id: " + pid) if pid != "" else ""
	role_tag.text = role
	role_tag.modulate = p_color
	role_tag.visible = tag_on and role != "" and dissolving < 0.0


func _name_text() -> void:
	var tag := ""
	if away:
		tag = " (In wardrobe)" if in_wardrobe else " (away)"
	name_tag.text = pname + tag


## Their color, greener while spored, purple after a glowshroom.
func _apply_colors() -> void:
	var c := base_color
	if status_kind == "infected":
		c = c.lerp(Color8(0x7d, 0xff, 0x8a), 0.45)
	elif status_kind == "monster":
		c = Horror.MONSTER
	if tint > 0.0:
		c = c.lerp(Glowshrooms.PURPLE, tint)
	for m in [body_mat, hand_mat]:
		m.albedo_color = Color(c, m.albedo_color.a)
	arm_mat.albedo_color = Color(c * 0.8, arm_mat.albedo_color.a)


## How they look in a round: glowing orange while IT, green with spores, see-
## through once they're out (like the shrmonks and your mirror self).
func set_status_look(kind: String) -> void:
	status_kind = kind
	# (V2.5) HORROR's monster: pale white-green with blank eyes
	var monster := kind == "monster"
	var glow := kind == "it" or kind == "infected" or monster
	for m in [body_mat, hand_mat]:
		m.emission_enabled = glow
		m.emission = Color8(0xff, 0x4a, 0x10) if kind == "it" else (Horror.MONSTER_GLOW if monster else Color8(0x2f, 0xd6, 0x5a))
		m.emission_energy_multiplier = 0.42 if kind == "it" else (0.22 if monster else 0.38)
	# (V2.5.1) the monster's own body, mouth and claws (see MonsterLook)
	MonsterLook.apply(body_mesh, [eyes, mouth_node, hat_mesh], hands, false, -1.0, monster)
	_apply_colors()
	if dissolving < 0.0:
		_set_ghost(away or kind == "ghost")


## Can be in a round: we've seen where they are.
func ready_to_play() -> bool:
	return not cur.is_empty() and dissolving < 0.0


func push_pose(t: float, pose: Dictionary) -> void:
	# (build 84: somewhere else at once, no gliding across the world)
	if not snaps.is_empty() and ((snaps[-1][1] as Dictionary)["h"] as Vector3).distance_to(pose["h"]) > 60.0:
		snaps.clear()
	snaps.append([t, pose])
	while snaps.size() > 12:
		snaps.pop_front()
	if cur.is_empty():
		cur = pose
	var nt: float = pose.get("tint", 0.0)
	if absf(nt - tint) > 0.01:
		tint = nt
		_apply_colors()
	rope = pose.get("rope", [-1, 0, 0.0])


func update(_dt: float, now: float) -> void:
	if dissolving >= 0.0:
		var k := (now - dissolving) / DISSOLVE_TIME
		dissolve_mat.set_shader_parameter("amount", clampf(k, 0.0, 1.0))
		name_tag.modulate.a = clampf(1.0 - k * 2.0, 0.0, 1.0)
		if k >= 1.0:
			visible = false
			if free_after:
				queue_free()
		return
	if away:
		_away_step(now)
		return
	if snaps.is_empty():
		return
	visible = true
	# a tenth of a second behind, gliding between the two poses around then
	var rt := now - INTERP
	var a: Array = snaps[0]
	var b: Array = snaps[snaps.size() - 1]
	for i in range(snaps.size() - 1):
		if float(snaps[i][0]) <= rt and float(snaps[i + 1][0]) >= rt:
			a = snaps[i]
			b = snaps[i + 1]
			break
	var span := float(b[0]) - float(a[0])
	var k := clampf((rt - float(a[0])) / span, 0.0, 1.0) if span > 1e-4 else 1.0
	if rt >= float(b[0]):
		k = 1.0
	cur = _mix(a[1], b[1], k)
	_show_pose(cur, now)
	if death_node:
		DeathLook.animate(death_node, now)


static func _mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	return {"h": (a["h"] as Vector3).lerp(b["h"], k), "hq": (a["hq"] as Quaternion).slerp(b["hq"], k),
		"l": (a["l"] as Vector3).lerp(b["l"], k), "lq": (a["lq"] as Quaternion).slerp(b["lq"], k),
		"r": (a["r"] as Vector3).lerp(b["r"], k), "rq": (a["rq"] as Quaternion).slerp(b["rq"], k)}


## Where the body goes for a head pose (the same as your own mirror self).
static func body_basis(hq: Quaternion) -> Basis:
	var f := Basis(hq) * Vector3(0, 0, -1)
	var flat := sqrt(f.x * f.x + f.z * f.z)
	var pitch := atan2(f.y, flat)
	return Basis(Vector3.UP, atan2(f.x, f.z)) * Basis(Vector3.RIGHT, clampf(-pitch * 0.35, -0.35, 0.45))


func _show_pose(pose: Dictionary, now: float) -> void:
	var head: Vector3 = pose["h"]
	var bb := body_basis(pose["hq"])
	var body_c := head - bb * EYE_SPOT
	body_root.global_transform = Transform3D(bb, body_c)
	body_mesh.scale = Vector3.ONE
	_place_tags(body_c + Vector3(0, 0.82, 0))
	hp_label.global_position = body_c + Vector3(0, 1.0, 0)
	_blink(now)
	var side_x := -bb.x.normalized()
	for i in range(2):
		var hp: Vector3 = pose["l"] if i == 0 else pose["r"]
		var hq: Quaternion = pose["lq"] if i == 0 else pose["rq"]
		hands[i].visible = true
		hands[i].global_transform = Transform3D(Basis(hq), hp)
		var out := side_x * (1.0 if i == 1 else -1.0)
		var shoulder := body_c + out * 0.25 + Vector3(0, 0.02, 0)
		# (the elbow bends down, out to the side, and a little back)
		_arm(i, shoulder, hp, Vector3.DOWN + out * 0.6 - bb.z * 0.3)
	if item_node is Pad64:
		(item_node as Pad64).hold((hands[0] as Node3D).global_transform, (hands[1] as Node3D).global_transform)
	if monk_on and monk:
		monk.pose(head, Basis(pose["hq"] as Quaternion), pose["l"], pose["r"])
	_talk_step(now)
	if MonsterLook.is_on(body_mesh):
		MonsterLook.animate(body_mesh, now, talk_amp if now < talk_until else 0.0)
	# where they are, for rounds (the same spheres your own fuzz uses)
	_track(head, pose["l"], pose["r"], now)


func _place_tags(at: Vector3) -> void:
	name_tag.global_position = at
	role_tag.global_position = at + Vector3(0, 0.15, 0)
	id_tag.global_position = at - Vector3(0, 0.12, 0)
	if svr_logo:
		svr_logo.global_position = at + Vector3(0, VRPlayer.logo_y(role_tag.visible), 0)


## (SteamVR copy) They play in VR through SteamVR (the host passes it on):
## the SteamVR logo above their name.
func set_steamvr(on: bool) -> void:
	svr_on = on
	if on and svr_logo == null:
		svr_logo = VRPlayer.make_steamvr_logo(true)
		svr_logo.top_level = true
		add_child(svr_logo)
	if svr_logo:
		svr_logo.visible = on and dissolving < 0.0


func _track(head: Vector3, l: Vector3, r: Vector3, now: float) -> void:
	if last_head_t >= 0.0 and now > last_head_t + 1e-3:
		var v := (head - last_head) / (now - last_head_t)
		vel = vel.lerp(v, 0.3) if v.length() < 30.0 else vel
	last_head = head
	last_head_t = now
	body_pos = head - Vector3(0, 0.3, 0)
	pos = body_pos
	sph_pos[0] = head
	sph_pos[1] = body_pos
	sph_pos[2] = l
	sph_pos[3] = r


func _arm(i: int, from: Vector3, to: Vector3, hint := Vector3.DOWN) -> void:
	var dv := to - from
	var dl := dv.length()
	arms[i].visible = dl > 0.08 and not monk_on
	if dl > 1e-4:
		FuzzModel.place_arm(arms[i], from, to, hint, 1.0, 0.04)


## Their voice: how loud (0..1) the last bit was.
func set_talk(amp: float, now: float) -> void:
	talk_amp = maxf(talk_amp * 0.5, amp)
	talk_until = now + 0.18


func _talk_step(now: float) -> void:
	if mouth_node == null:
		return
	var open := clampf(talk_amp, 0.0, 1.0) if now < talk_until else 0.0
	if now >= talk_until:
		talk_amp = 0.0
	mouth_node.scale = Vector3(1.0 + open * 0.15, lerpf(mouth_node.scale.y, 1.0 + open * 1.6, 0.4), 1.0)


func _blink(now: float) -> void:
	if now > blink_at:
		blink_end = now + 0.12
		blink_at = now + randf_range(2.0, 6.0)
	eyes.scale.y = 0.12 if now < blink_end else 1.0


# ============================================================ ghost + chair

func set_away(on: bool, now: float, wardrobe := false) -> void:
	if dissolving >= 0.0:
		return
	if on and wardrobe != in_wardrobe:
		in_wardrobe = wardrobe
		_name_text()
	if on == away:
		return
	away = on
	if not on:
		in_wardrobe = false
	_name_text()
	if on:
		away_t = now
		_place_chair()
		_set_ghost(true)
		if fx:
			fx.burst(seat + Vector3(0, 0.4, 0), Color("#fff7ec"), 14, 2.0, 0.5)
	else:
		_set_ghost(status_kind == "ghost")
		if chair:
			chair.visible = false
			if fx:
				fx.burst(seat + Vector3(0, 0.4, 0), Color("#fff7ec"), 14, 2.0, 0.5)
		snaps.clear()


func _set_ghost(on: bool) -> void:
	for m in [body_mat, hand_mat, arm_mat, vc_mat, eye_mat]:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if on else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.albedo_color.a = GHOST_ALPHA if on else 1.0
	see_through = on
	if hat_mesh.mesh:
		Level.put_hat(hat_mesh, hat_mesh.mesh, vc_mat, on)
	if face_node:
		face_node.visible = not on


## The chair goes a step in front of them, on the ground, facing back toward
## them: they hop over, turn round and sit.
func _place_chair() -> void:
	if cur.is_empty():
		return
	if not visible:
		_show_pose(cur, away_t)
	walk_from = body_root.global_position
	var fwd := body_root.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var spot := walk_from + fwd * 0.9
	var gy := _ground_y(spot, walk_from.y + 0.5)
	if gy == INF or not _clear(Vector3(spot.x, gy + 0.6, spot.z)):
		spot = walk_from
		gy = _ground_y(spot, walk_from.y + 0.5)
		if gy == INF:
			gy = walk_from.y - SEAT_Y - SIT_UP
	seat = Vector3(spot.x, gy, spot.z)
	var back := walk_from - seat
	back.y = 0.0
	var yaw := atan2(back.x, back.z) if back.length() > 0.05 else atan2(fwd.x, fwd.z) + PI
	chair_basis = Basis(Vector3.UP, yaw)
	start_yaw = atan2(-back.x, -back.z) if back.length() > 0.05 else yaw
	if chair == null:
		_build_chair()
	chair.global_transform = Transform3D(chair_basis, seat)
	chair.scale = Vector3.ONE * 0.01
	chair.visible = true


func _ground_y(p: Vector3, from_y: float) -> float:
	if phys == null:
		return INF
	var y := from_y
	var lst := phys.gather(p.x, from_y - 3.0, p.z, 4.0)
	while y > from_y - 6.0:
		if phys.sdf(p.x, y, p.z, lst) < 0.02:
			return y
		y -= 0.04
	return INF


func _clear(p: Vector3) -> bool:
	if phys == null:
		return true
	return phys.sdf(p.x, p.y, p.z, phys.gather(p.x, p.y, p.z, 1.0)) > 0.3


func _build_chair() -> void:
	chair = Node3D.new()
	chair.top_level = true
	add_child(chair)
	var wood := Level.lambert(Color("#b07a45"))
	var dark := Level.lambert(Color("#7d5230"))
	chair_mats = [wood, dark]
	var leg_h := SEAT_Y - 0.06
	_part(Vector3(0.46, 0.06, 0.44), Vector3(0, SEAT_Y - 0.03, 0), wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part(Vector3(0.05, leg_h, 0.05), Vector3(sx * 0.19, leg_h * 0.5, sz * 0.18), dark)
		_part(Vector3(0.05, 0.5, 0.05), Vector3(sx * 0.19, SEAT_Y + 0.25, -0.2), dark)
	_part(Vector3(0.42, 0.2, 0.04), Vector3(0, SEAT_Y + 0.36, -0.2), wood)


func _part(size: Vector3, pos: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	chair.add_child(mi)


## The little scene: chair pops in, fuzz hops over, turns round, sits.
func _away_step(now: float) -> void:
	if cur.is_empty():
		visible = false # never got a pose from them: nothing to show yet
		return
	visible = true
	var t := now - away_t
	if chair:
		var s := clampf(t / 0.35, 0.0, 1.0)
		chair.scale = Vector3.ONE * maxf(0.01, s + sin(s * PI) * 0.15)
	for a in arms:
		a.visible = false
	var sit_c := seat + chair_basis * Vector3(0, SEAT_Y + SIT_UP, 0.03)
	var pos := walk_from
	var yaw := start_yaw
	var squash := 1.0
	if t < 0.4:
		pos = walk_from
	elif t < 1.9:
		var p := (t - 0.4) / 1.5
		pos = walk_from.lerp(sit_c + Vector3(0, 0.1, 0), p) + Vector3(0, absf(sin(p * PI * 3.0)) * 0.25, 0)
	elif t < 2.3:
		pos = sit_c + Vector3(0, 0.1, 0)
		yaw = lerp_angle(start_yaw, _yaw_of(chair_basis), (t - 1.9) / 0.4)
	elif t < 2.6:
		var k := (t - 2.3) / 0.3
		pos = sit_c + Vector3(0, 0.1 * (1.0 - k), 0)
		yaw = _yaw_of(chair_basis)
		squash = 1.0 - sin(k * PI) * 0.15
	else:
		pos = sit_c
		yaw = _yaw_of(chair_basis)
		squash = 1.0 + sin(now * 2.0) * 0.02
	var bb := Basis(Vector3.UP, yaw)
	body_root.global_transform = Transform3D(bb, pos)
	body_mesh.scale = Vector3(1.0, squash, 1.0)
	_place_tags(pos + Vector3(0, 0.82, 0))
	_blink(now)
	var side_x := bb.x.normalized()
	for i in range(2):
		hands[i].visible = true
		var sg := 1.0 if i == 1 else -1.0
		hands[i].global_transform = Transform3D(bb, pos + side_x * (-sg * 0.33) + bb * Vector3(0, -0.12, 0.08))
	hp_label.global_position = pos + Vector3(0, 1.0, 0)
	_track(pos + bb * EYE_SPOT, hands[0].global_position, hands[1].global_position, now)


static func _yaw_of(b: Basis) -> float:
	var z := b.z
	return atan2(z.x, z.z)


# ================================================================ goodbyes

## Turn blue and dissolve away (with the chair, if they're sitting).
func dissolve(now: float, then_free := false) -> void:
	if dissolving >= 0.0:
		return
	dissolving = now
	free_after = then_free
	visible = true
	dissolve_mat.set_shader_parameter("amount", 0.0)
	_dissolve_all(self)


func _dissolve_all(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_override = dissolve_mat
		elif (c is Label3D and c != name_tag) or c is Sprite3D:
			(c as Node3D).visible = false
		_dissolve_all(c)


## Gone in a puff (they left on purpose).
func poof(then_free := false) -> void:
	if fx and visible:
		fx.burst(body_root.global_position, Color("#fff7ec"), 18, 2.5, 0.5)
	visible = false
	dissolving = 1e9
	if then_free:
		queue_free()
