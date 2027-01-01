class_name VRPlayer
extends Node3D
## Arm-powered locomotion (port of the web build's player.js): hands are
## solid spheres; pushing on the world moves the body, letting go keeps the
## momentum of the last ~85 ms.

const G := 9.8
const HEAD_R := 0.2
const HAND_R := 0.05
const MAX_ARM := 1.3
const UNSTICK := 0.9
const RELEASE := 0.012
## most the hands may move the body in one frame (~11 m/s at 72 fps): faster than
## any real push, so it only ever smooths out yanks from a hand that was stuck
const MAX_CORR := 0.15
## no real hand moves faster than this (m/s) when it slaps something
const MAX_IMPACT := 12.0
## V2.0: letting go with one of two stuck hands. The other one was holding you
## a little off its spot (the two pulled different ways); that gap now closes
## smoothly over about this long (seconds) instead of jumping in one frame
const HANDOFF_EASE := 0.09
const VEL_WINDOW := 0.085
const VEL_LIMIT := 0.45
const JUMP_MULT := 1.15
const MAX_JUMP := 7.2
const MAX_SPEED := 18.0
const HAND_OFFSET := Vector3(0, -0.01, -0.03)
## slippery surfaces: share of gravity that drags held hands downhill, and top speed
const SLIDE_GRAVITY := 0.6
const SLIDE_MAX := 6.0
const COLORS := [Color("#5ec8ff"), Color("#ff9f43"), Color("#7bed9f"), Color("#ff6b9a"),
	Color("#c59bff"), Color("#fff176"), Color("#f4f1ea"), Color("#3d4f73")]
const HIST := 24


class Hand:
	var side := 0
	var tracked := false
	var local := Vector3.ZERO
	var basis_local := Basis.IDENTITY
	var world_basis := Basis.IDENTITY
	var pos := Vector3.ZERO
	var prev := Vector3.ZERO
	var target := Vector3.ZERO
	var contact := false
	var anchor := Vector3.ZERO
	var normal := Vector3.UP
	var col := -1
	var corr := Vector3.ZERO
	var lift := 0.0
	var bounce_cool := 0.0
	var last_tap := 0.0
	var last_dust := 0.0
	## where this hand's target was at the end of last frame (for slap speed)
	var last_t := Vector3.ZERO
	## (build 93) swimming: where it was, next to you, a moment ago; when it
	## last buzzed and swished
	var was_local := Vector3.ZERO
	var swim_buzz := 0.0
	var swim_said := 0.0
	var vel := Vector3.ZERO
	var slide_v := Vector3.ZERO
	## (both hands stuck) the part of this hand's pull you didn't get
	var leftover := Vector3.ZERO
	var pose_name := &""
	var node: Node3D
	var arm: MeshInstance3D
	var controller: XRController3D


var phys: Phys
var sfx: Sfx
var fx: FX
var origin: XROrigin3D
var camera: XRCamera3D

var is_bot := false
var pname := "YOU"
var color_idx := 0
var color: Color = COLORS[0]
var rig_pos := Vector3.ZERO
var yaw := 0.0
var rig_basis := Basis.IDENTITY
var vel := Vector3.ZERO
var head := Vector3(0, 1, 0)
var head_local := Vector3(0, 1.3, 0)
var head_basis_local := Basis.IDENTITY
var head_basis := Basis.IDENTITY
var body_pos := Vector3.ZERO
var hands: Array[Hand] = []
var near := PackedInt32Array()
var hist_t := PackedFloat64Array()
var hist_p := PackedVector3Array()
var hist_n := 0
var hist_i := 0
var bounce_lock := 0.0
var last_land := 0.0
## (soft hand-off) both hands were stuck last frame; what's still to ease in
var both_stuck := false
var owed := Vector3.ZERO
## (the self-test sets 0 to compare with the old jump)
var handoff_ease := HANDOFF_EASE
## how far that gap-closing has moved you in all (it isn't a push of yours, so
## the momentum you let go with leaves it out)
var hist_off := Vector3.ZERO
var snap_turn := true
## (SteamVR copy, the STEAMVR tab) turning smoothly with the right
## thumbstick instead of in steps (snap_turn still has to be on)
var smooth_turn := false
const SMOOTH_TURN_SPEED := 2.4
var stick_ready := true
var needs_spawn := true
var spawn_point := Vector3(0, 1.5, 17.5)
var spawn_wait := 0.0
var on_respawn: Callable
## in the wardrobe/name room: float in place, hands follow the controllers freely
var room_mode := false
## pinned (the glowshroom's weird places): your head is held at pin_at, so you
## just float there; even walking around your real room doesn't move you
var pinned := false
## under the ground (the vents' UNDERGROUND): you only bump into these
var phys_only := PackedInt32Array()
var pin_at := Vector3.ZERO
## on a swinging rope (ropes.gd): the hand holding it is put at rope_point,
## the body hangs from it; rope_push/rope_vel_after tell the rope when the
## head was pushed out of something
var rope_on := false
var rope_hand := 0
var rope_point := Vector3.ZERO
var rope_vel := Vector3.ZERO
var rope_push := Vector3.ZERO
var rope_vel_after := Vector3.ZERO
## mod build: the way to fly this frame (zero when not flying) and how fast
var fly_dir := Vector3.ZERO
const FLY_SPEED := 10.0
## the Modmenu's NOCLIP: nothing stops you and you don't fall
var noclip := false
## the Modmenu's FLY on a computer: no falling, fly the way you look
var desk_fly := false
## (V2.8.0) the Developer menu's LONG ARMS: your hands reach this many times
## as far from your head (1: normal)
var arm_scale := 1.0
## the NonSaver's hidden menu: FAST FLY flies this many times faster, SPEED
## BOOST throws you this many times harder (1: normal, as everywhere else)
var fly_mult := 1.0
var mod_boost := 1.0
## (REAL SCRAMBLE) what you ate: stronger, or weaker, for a while
var food_mult := 1.0
## counters for the self-test (touches started, tap sounds, dust bursts)
var stat_contacts := 0
var stat_taps := 0
var stat_dust := 0

# game state (same shape as bots)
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
## online: AFK or in the wardrobe (can't be tagged or be IT meanwhile)
var away := false
## SWORD FIGHT
var health := 150.0
var hurt_until := 0.0
var sword: Node3D
var sph_pos := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var sph_r := PackedFloat32Array([0.24, 0.26, 0.075, 0.075])

var hand_mat: StandardMaterial3D
var arm_mat: StandardMaterial3D
## your own fuzzling body: only on render layer 2, which mirrors see but your
## eyes don't, so it never blocks the view. Your first-person forearms are on
## the eyes-only layer; mirrors draw full arms from the body's shoulders instead.
const BODY_LAYER := 2
const EYES_ONLY := 4
## where your eyes sit on the body (local to it)
const EYE_SPOT := Vector3(0, 0.08, 0.3)
var body_root: Node3D
var body_mesh: MeshInstance3D
## cosmetics, saved with your name and color: Shrooms to spend, the hats you
## own, the one you wear, and the Hollow One's badge (wearing it turns you black)
const HAT_IDS := ["horns", "cap", "tuft", "leaf", "bow", "antenna"]
const BADGE_BLACK := Color(0.035, 0.035, 0.04)
var shrooms := 0
var owned := PackedStringArray()
var hat := ""
var badge := false
var badge_on := false
## DEATH (from the vents): your fuzz, hands and arms are its dark color
var death_look := false
## progress toward the next Shroom reward (3 tags in Tag, 3 spores in Spore Tag)
var tag_progress := 0
var spore_progress := 0
var hat_mesh: MeshInstance3D
var hat_models: Dictionary
var hat_vc: Material
## the face badge you're wearing ("" = none): a little sign seen in mirrors
var face_badge := ""
var face_node: Node3D
var badge_font: Font
## your role's cap (a Content Creator's CC cap), while you wear it
var role_cap_node: Node3D
var body_eyes: MeshInstance3D
## (V2.5) your mirror self's normal eyes (HORROR's monster has blank ones)
var eye_normal: Material
var body_mat: StandardMaterial3D
var mirror_arms: Array[MeshInstance3D] = []
var name_tag: Label3D
## your role's nametag (above your name) and your ID (under it), in the mirror
var role_tag: Label3D
var id_tag: Label3D
## wearing your role's nametag (from the NAMETAGS tab)
var nametag_on := false
## (SteamVR copy) the SteamVR logo above your name while you play in VR
## through SteamVR (everyone else sees it on you too)
const STEAMVR_LOGO := "res://data/steamvr_logo.png"
var svr_logo: Sprite3D
var svr_on := false
## the tag faces out of whichever mirror is showing you, so it reads correctly there
var tag_basis := Basis.IDENTITY
var blink_at := 2.0
var blink_end := 0.0
## the mouth, and how wide your voice opens it (0..1, set by the game each frame)
var mouth_node: MeshInstance3D
var talk := 0.0
## V2.1: the Monk (PLAYER MODEL in the Test place): the owner's own rigged
## model in place of your fuzz, posed from your head and hands (GHOSTFUZZ
## hides it too); and your paws, which it hides
var monk: MonkBody
var monk_on := false
var monk_hidden := false
var paws: Array = []
## (V2.8.1) The menus open right now: [panel, the hand holding it (-1: none),
## how far from its middle a hand is still at it] (main fills it in). Menus
## draw over the world so nothing can hide them; a hand at one is drawn over
## the menu too, so you always see your hand on it, even pushed into it.
var menus: Array = []
## your paw drawn over a menu (in front of it), and pushed into it
var hand_over_mat: StandardMaterial3D
var hand_thru_mat: StandardMaterial3D


func setup(p_phys: Phys, p_sfx: Sfx, p_fx: FX, p_origin: XROrigin3D, p_camera: XRCamera3D, ctrl: Array, meshes: Dictionary) -> void:
	phys = p_phys
	sfx = p_sfx
	fx = p_fx
	origin = p_origin
	camera = p_camera
	hist_t.resize(HIST)
	hist_p.resize(HIST)
	hand_mat = Level.lambert(color)
	arm_mat = Level.lambert(color * 0.8)
	for side in range(2):
		var h := Hand.new()
		h.side = side
		h.local = Vector3(0.22 if side == 1 else -0.22, 0.75, -0.25)
		h.controller = ctrl[side]
		h.node = Node3D.new()
		var mitt := MeshInstance3D.new()
		mitt.mesh = meshes.get("player_mitt_r" if side == 1 else "player_mitt_l", meshes["player_mitt"])
		mitt.material_override = hand_mat
		h.node.add_child(mitt)
		paws.append(mitt)
		# (the old mitt had a thumb; V2.0's paws have just three fingers)
		if not meshes.has("player_mitt_r"):
			var thumb := MeshInstance3D.new()
			thumb.mesh = meshes["player_thumb"]
			thumb.material_override = hand_mat
			thumb.position = Vector3(-0.035 if side == 1 else 0.035, 0.0, -0.04)
			h.node.add_child(thumb)
		h.arm = MeshInstance3D.new()
		h.arm.mesh = meshes["player_arm"]
		h.arm.material_override = arm_mat
		h.arm.layers = EYES_ONLY
		add_child(h.node)
		add_child(h.arm)
		hands.append(h)
		var ma := MeshInstance3D.new()
		ma.mesh = meshes["player_arm"]
		ma.material_override = arm_mat
		ma.layers = BODY_LAYER
		add_child(ma)
		if meshes.has("fuzz_joint"):
			FuzzModel.add_elbow(ma, meshes, arm_mat, BODY_LAYER)
		mirror_arms.append(ma)
	body_root = Node3D.new()
	add_child(body_root)
	body_mat = Level.fur(color)
	body_mesh = MeshInstance3D.new()
	body_mesh.mesh = meshes["bot_body"]
	body_mesh.material_override = body_mat
	body_mesh.layers = BODY_LAYER
	body_root.add_child(body_mesh)
	body_eyes = MeshInstance3D.new()
	body_eyes.mesh = meshes["bot_eyes"]
	body_eyes.material_override = Level.lambert(Color.WHITE, true)
	body_eyes.position = Vector3(0, 0.08, 0)
	body_eyes.layers = BODY_LAYER
	body_root.add_child(body_eyes)
	name_tag = Label3D.new()
	name_tag.text = pname
	name_tag.font_size = 48
	name_tag.pixel_size = 0.0036
	name_tag.outline_size = 14
	name_tag.outline_modulate = Color(0.1, 0.06, 0.18, 0.85)
	name_tag.modulate = Color(1, 0.97, 0.93)
	name_tag.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	name_tag.double_sided = true
	name_tag.top_level = true
	name_tag.layers = BODY_LAYER
	name_tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body_root.add_child(name_tag)
	# above your name: your role's nametag when you wear it; under it: your ID
	role_tag = name_tag.duplicate()
	role_tag.top_level = false
	role_tag.position = Vector3(0, 0.15, 0)
	role_tag.pixel_size = 0.003
	role_tag.visible = false
	name_tag.add_child(role_tag)
	id_tag = name_tag.duplicate()
	id_tag.top_level = false
	id_tag.position = Vector3(0, -0.12, 0)
	id_tag.pixel_size = 0.0019
	id_tag.modulate = Color("#cbb8f0")
	id_tag.text = ""
	name_tag.add_child(id_tag)
	hat_models = meshes
	sword = Level.make_sword()
	sword.visible = false
	hands[1].node.add_child(sword)
	var vc := Level.lambert(Color.WHITE, true)
	hat_vc = vc
	hat_mesh = MeshInstance3D.new()
	hat_mesh.material_override = vc
	hat_mesh.layers = BODY_LAYER
	hat_mesh.visible = false
	body_mesh.add_child(hat_mesh)
	# the mouth (in the mirror it opens wider while you talk)
	if meshes.has("fuzz_mouth") or meshes.has("mouth"):
		mouth_node = MeshInstance3D.new()
		mouth_node.mesh = meshes.get("fuzz_mouth", meshes.get("mouth"))
		mouth_node.material_override = vc
		mouth_node.layers = BODY_LAYER
		if meshes.has("fuzz_mouth"):
			mouth_node.position = FuzzModel.MOUTH_AT
		body_mesh.add_child(mouth_node)


func set_name_font(f: Font) -> void:
	name_tag.font = f
	role_tag.font = f
	id_tag.font = f


## Your tags in the mirror: your role's nametag (if you wear it) and your ID.
func set_tags(role_text: String, role_color: Color, id_text: String) -> void:
	role_tag.text = role_text
	role_tag.modulate = role_color
	role_tag.visible = role_text != "" and nametag_on
	id_tag.text = ("Id: " + id_text) if id_text != "" else ""
	set_steamvr_logo(svr_on)


## (SteamVR copy) The SteamVR logo above your name (above your role's
## nametag when you wear it), in the mirror.
func set_steamvr_logo(on: bool) -> void:
	svr_on = on
	if on and svr_logo == null:
		svr_logo = make_steamvr_logo(false)
		svr_logo.layers = BODY_LAYER
		name_tag.add_child(svr_logo)
	if svr_logo:
		svr_logo.visible = on
		svr_logo.position = Vector3(0, logo_y(role_tag.visible), 0)


## How far above the name the SteamVR logo sits (higher over a nametag).
static func logo_y(role_shown: bool) -> float:
	return 0.34 if role_shown else 0.2


## The SteamVR logo (white with a dark edge, about 56 cm wide, like a name).
static func make_steamvr_logo(billboard: bool) -> Sprite3D:
	var s := Sprite3D.new()
	s.name = "SteamVRLogo"
	s.texture = MissingTexture.of(STEAMVR_LOGO, true)
	s.pixel_size = 0.00085
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	s.double_sided = true
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return s


func set_color(i: int) -> void:
	color_idx = posmod(i, COLORS.size())
	color = BADGE_BLACK if badge_on else COLORS[color_idx]
	var c := look_color()
	body_mat.albedo_color = c
	hand_mat.albedo_color = c
	arm_mat.albedo_color = c * 0.8
	arm_mat.albedo_color.a = hand_mat.albedo_color.a


## The color your fuzz, hands and arms are: your own, or DEATH's dark one
## while you're DEATH (whatever else sets your color keeps it dark).
func look_color() -> Color:
	return DeathLook.BODY if death_look else color


## The sword's grip and tip in the world (it's in the right hand).
func sword_ends() -> Array:
	var h := hands[1]
	var b := h.world_basis.orthonormalized()
	return [h.pos + b * Vector3(0, 0, -0.1), h.pos + b * Vector3(0, 0, -0.76)]


## Wear a hat ("" = none). show_hat() alone just tries one on.
func set_hat(id: String) -> void:
	hat = id if (id == "" or owned.has(id)) else ""
	show_hat(hat)


func show_hat(id: String) -> void:
	if role_cap_node:
		role_cap_node.queue_free()
		role_cap_node = null
	if id == "role_hat":
		# your role's cap: its badge words on the front, in its color
		hat_mesh.visible = false
		var rb: Dictionary = Badges.role_badge
		if not rb.is_empty() and badge_font:
			# (build 82: FIN's cap says DEVELOPER, though his nametag says OWNER)
			role_cap_node = Badges.role_cap(str(rb.get("cap", rb.get("text", ""))), rb.get("cap_color", rb.get("color", Color.WHITE)),
				badge_font, true, BODY_LAYER)
			body_mesh.add_child(role_cap_node)
		return
	if id == GiftLooks.GIFT_BOX:
		# (build 84) FIN's GIFT BOX, from his Christmas present (only mirrors
		# see it, so it's never in the way of your eyes)
		hat_mesh.visible = false
		role_cap_node = GiftLooks.hat(BODY_LAYER)
		body_mesh.add_child(role_cap_node)
		return
	hat_mesh.visible = id != "" and hat_models.has("hatonly_" + id)
	if hat_mesh.visible:
		Level.put_hat(hat_mesh, hat_models["hatonly_" + id], hat_vc)


## Wear a face badge (one at a time; "" takes it off).
func set_face_badge(id: String) -> void:
	face_badge = id if (id == "" or owned.has(id)) else ""
	if face_node:
		face_node.queue_free()
		face_node = null
	if face_badge != "" and badge_font:
		face_node = Badges.make(face_badge, badge_font, true, BODY_LAYER)
		# on the face, below the eyes, where the fuzz is widest
		face_node.position = Vector3(0, -0.17, 0.33)
		body_mesh.add_child(face_node)


## The Hollow One's badge: while it's on you're pitch black, whatever color you picked.
func set_badge_on(on: bool) -> void:
	badge_on = on and badge
	set_color(color_idx)


func set_status_look(kind: String) -> void:
	# (V2.5) HORROR's monster: pale white-green, blank eyes
	var monster := kind == "monster"
	hand_mat.emission_enabled = kind == "it" or kind == "infected" or monster
	if kind == "it":
		hand_mat.emission = Color8(0xff, 0x5a, 0x1f)
	elif kind == "infected":
		hand_mat.emission = Color8(0x3c, 0xff, 0x6a)
	elif monster:
		hand_mat.emission = Horror.MONSTER_GLOW
	hand_mat.emission_energy_multiplier = 0.22 if monster else 0.55
	hand_mat.albedo_color = Color(Horror.MONSTER if monster else look_color(), hand_mat.albedo_color.a)
	var ac: Color = (Horror.MONSTER if monster else look_color()) * 0.8
	ac.a = arm_mat.albedo_color.a
	arm_mat.albedo_color = ac
	# the body in the mirror gets the same looks as the shrmonks
	body_mat.emission_enabled = kind == "it" or kind == "infected" or monster
	body_mat.emission = Color8(0xff, 0x4a, 0x10) if kind == "it" else (Horror.MONSTER_GLOW if monster else Color8(0x2f, 0xd6, 0x5a))
	body_mat.emission_energy_multiplier = 0.42 if kind == "it" else (0.22 if monster else 0.38)
	body_mat.albedo_color = look_color().lerp(Color8(0x7d, 0xff, 0x8a), 0.45) if kind == "infected" else (Horror.MONSTER if monster else look_color())
	# (V2.5.1) the monster's own body, mouth and claws (see MonsterLook): your
	# mirror self's (only mirrors see it), and claws on your own hands
	var hand_nodes := []
	for h in hands:
		hand_nodes.append(h.node)
	MonsterLook.apply(body_mesh, [body_eyes, mouth_node, hat_mesh], hand_nodes, false, -1.0, monster, BODY_LAYER)
	var ghosty := kind == "ghost"
	for m in [hand_mat, arm_mat, body_mat]:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if ghosty else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.albedo_color.a = 0.35 if ghosty else 1.0


func setup_hidden(v: bool) -> void:
	visible = v


# ------------------------------------------------------------- helpers
func _update_head() -> void:
	head = rig_pos + rig_basis * head_local


func _target(h: Hand) -> Vector3:
	var out := rig_pos + rig_basis * h.local
	var d := out - head
	if arm_scale != 1.0:
		d *= arm_scale
		out = head + d
	var l := d.length()
	var most := MAX_ARM * arm_scale
	if l > most:
		out = head + d * (most / l)
	return out


func _push_hist(now: float) -> void:
	if hist_n == 0:
		hist_off = Vector3.ZERO
	hist_i = (hist_i + 1) % HIST
	hist_t[hist_i] = now
	hist_p[hist_i] = rig_pos - hist_off
	if hist_n < HIST:
		hist_n += 1


func _estimate_vel(now: float) -> Vector3:
	if hist_n < 2:
		return Vector3.ZERO
	var oldest := hist_i
	for k in range(1, hist_n):
		var j := (hist_i - k + HIST) % HIST
		oldest = j
		if now - hist_t[j] > VEL_WINDOW:
			break
	var dt := hist_t[hist_i] - hist_t[oldest]
	if dt < 1e-3:
		return Vector3.ZERO
	return (hist_p[hist_i] - hist_p[oldest]) / dt


func haptic(h: Hand, amplitude: float, seconds: float) -> void:
	# haptics go through the tracker/action, independent of pose tracking
	if h.controller and h.controller.is_inside_tree():
		h.controller.trigger_haptic_pulse("haptic", 0.0, minf(1.0, amplitude), seconds, 0.0)


func _begin_contact(h: Hand, p: Vector3, n: Vector3, c: int, impact: float, now: float) -> void:
	h.contact = true
	h.anchor = p
	h.normal = n
	h.col = c
	h.lift = 0.0
	h.slide_v = Vector3.ZERO
	stat_contacts += 1
	if now - h.last_tap > 0.09 and impact > 0.2:
		h.last_tap = now
		stat_taps += 1
		var s := clampf(impact / 4.0, 0.12, 1.0)
		sfx.tap(phys.cmat[c], s, p)
		haptic(h, 0.12 + s * 0.6, 0.018 + s * 0.03)
		if impact > 2.2 and now - h.last_dust > 0.25:
			h.last_dust = now
			stat_dust += 1
			fx.dust(p, phys.cmat[c], s)


## How hard a hand slapped a surface: its real speed into it this frame (not
## how far it lagged behind the controller, which spikes when it was stuck).
func _impact(h: Hand, t: Vector3, n: Vector3, dt: float) -> float:
	return clampf(-(t - h.last_t).dot(n) / maxf(dt, 1e-4), 0.0, MAX_IMPACT)


## Put both hands straight on the controllers (after a spawn, turn or teleport).
func reset_hands() -> void:
	_update_head()
	both_stuck = false
	owed = Vector3.ZERO
	for h in hands:
		h.contact = false
		h.pos = _target(h)
		h.prev = h.pos
		h.target = h.pos
		h.last_t = h.pos
		h.vel = Vector3.ZERO


## Move the body by `delta` (pushed by the hands), sweeping the head so it can
## never pass through anything: it stops at the first surface it meets and
## slides along it for the rest of the way.
func _move_head(delta: Vector3) -> void:
	var r := HEAD_R * 0.9
	var to := head + delta
	if phys.sphere_cast(near, head, to, r):
		var hit := phys.res_pos
		var n := phys.res_n
		var rest := to - hit
		rest -= n * minf(rest.dot(n), 0.0)
		to = hit
		if rest.length_squared() > 1e-10:
			to = phys.res_pos if phys.sphere_cast(near, hit, hit + rest, r) else hit + rest
	rig_pos += to - head
	_update_head()


## Flung (a FLING HAMMER got you): let go of everything and fly.
func fling(v: Vector3, now: float) -> void:
	vel = v
	bounce_lock = now + 0.3
	for h in hands:
		h.contact = false
		haptic(h, 1.0, 0.12)
	hist_n = 0


func _bounce(n: Vector3, impact: float, now: float, at: Vector3) -> void:
	var strength := clampf(2.5 + impact * 0.92, 6.5, 11.5)
	vel -= n * vel.dot(n)
	vel *= 0.85
	vel += n * strength
	bounce_lock = now + 0.15
	hands[0].contact = false
	hands[1].contact = false
	hist_n = 0
	sfx.boing(at, strength / 11.5)
	for h in hands:
		haptic(h, 0.9, 0.06)
	fx.burst(at, Color8(0xff, 0x7a, 0xb8), 14, 3.5, 0.6)


func _reproject(h: Hand) -> void:
	var d := phys.sdf_one(h.col, h.anchor.x, h.anchor.y, h.anchor.z) - HAND_R
	var n := phys.normal_at(h.col, h.anchor.x, h.anchor.y, h.anchor.z)
	h.anchor -= n * d
	h.normal = n


# ------------------------------------------------------------------ VR
## Godot's OpenXR module exposes the action map's pose actions on the hand
## trackers under shortened names: grip_pose -> "grip", default_pose ->
## "default" (which is the aim pose), aim_pose -> "aim". Read the grip pose
## straight from the tracker, falling back to the others if a runtime lacks it.
const POSE_NAMES := [&"grip", &"default", &"aim"]
const TRACKERS := [&"left_hand", &"right_hand"]


func read_xr() -> void:
	head_local = camera.transform.origin
	head_basis_local = camera.transform.basis
	for h in hands:
		h.tracked = false
		var tracker := XRServer.get_tracker(TRACKERS[h.side]) as XRPositionalTracker
		if tracker == null:
			continue
		for pn in POSE_NAMES:
			var pose := tracker.get_pose(pn)
			if pose != null and pose.has_tracking_data:
				var t := pose.get_adjusted_transform()
				h.basis_local = t.basis
				# the aim pose sits ~6 cm ahead of the grip along the pointing ray
				var off := HAND_OFFSET if pn == &"grip" else HAND_OFFSET + Vector3(0, 0, 0.06)
				h.local = t.origin + t.basis * off
				h.tracked = true
				h.pose_name = pn
				break


func spawn_vr() -> void:
	var f := head_basis_local * Vector3(0, 0, -1)
	yaw = -atan2(-f.x, -f.z)
	rig_basis = Basis(Vector3.UP, yaw)
	rig_pos = spawn_point - rig_basis * head_local
	vel = Vector3.ZERO
	reset_hands()
	hist_n = 0
	needs_spawn = false


func respawn() -> void:
	needs_spawn = true
	sfx.whoosh_up()
	if on_respawn.is_valid():
		on_respawn.call()


func snap_turn_by(angle: float) -> void:
	_update_head()
	var keep := head
	yaw += angle
	rig_basis = Basis(Vector3.UP, yaw)
	rig_pos = keep - rig_basis * head_local
	reset_hands()
	hist_n = 0


func handle_input(dt := 0.0) -> void:
	if not snap_turn:
		return
	var c := hands[1].controller
	if c == null:
		return
	var x := c.get_vector2("primary").x
	if smooth_turn:
		# (around your head, a bit faster the further the stick goes)
		if absf(x) > 0.2:
			var amt := -signf(x) * (absf(x) - 0.2) / 0.8 * SMOOTH_TURN_SPEED * dt
			_update_head()
			var keep := head
			yaw += amt
			rig_basis = Basis(Vector3.UP, yaw)
			rig_pos = keep - rig_basis * head_local
		return
	if absf(x) < 0.35:
		stick_ready = true
	elif stick_ready and absf(x) > 0.75:
		stick_ready = false
		snap_turn_by(-PI / 4.0 if x > 0.0 else PI / 4.0)
		sfx.click(head)


func update_vr(dt: float, now: float) -> void:
	if needs_spawn:
		# wait for real head tracking before placing the player
		spawn_wait += dt
		if head_local.y < 0.3 and spawn_wait < 1.5:
			origin.transform = Transform3D(rig_basis, rig_pos)
			return
		spawn_vr()
		spawn_wait = 0.0
	for h in hands:
		h.bounce_cool -= dt
		h.prev = h.pos
		h.last_t = h.target
	_update_head()
	var any_prev := hands[0].contact or hands[1].contact
	in_water = Pool.wet(head) if phys_only.is_empty() and not noclip else 0.0
	if rope_on:
		_rope_frame(dt)
		return

	# 0. mod build fly: let go of everything and glide the way you point,
	# no gravity (the head still can't pass through things)
	if fly_dir != Vector3.ZERO:
		for h in hands:
			h.contact = false
		any_prev = false
		hist_n = 0
		bounce_lock = now + 0.05
		vel = vel.lerp(fly_dir.normalized() * FLY_SPEED * fly_mult, 1.0 - exp(-5.0 * dt))
		rig_pos += vel * dt
		_update_head()

	# 1. free flight (NOCLIP: no falling, you come to a stop instead)
	elif not any_prev:
		if noclip:
			vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-5.0 * dt))
		else:
			vel.y -= G * dt
			_swim(dt)
		rig_pos += vel * dt
		_update_head()

	# (build 93: hands that only rest on the bottom don't hold you down there)
	elif in_water > 0.0 and Pool.top - head.y > 0.05:
		rig_pos.y += Pool.RISE * dt
		_update_head()

	if noclip:
		near = PackedInt32Array()
	else:
		near = phys_only if not phys_only.is_empty() else phys.gather(head.x, head.y - 0.3, head.z, MAX_ARM * arm_scale + 0.9 + vel.length() * dt)

	# 2. hands: keep anchored hands stuck, detect new touches
	var bounced := false
	for h in hands:
		var t := _target(h)
		h.target = t
		h.corr = Vector3.ZERO
		if h.contact:
			var v := t - h.anchor
			var n := h.normal
			var vn := v.dot(n)
			if vn > RELEASE:
				h.contact = false
				continue
			if v.length_squared() > UNSTICK * UNSTICK:
				# stretched too far from where it's stuck: if nothing is between
				# your head and your real hand, the hand pops straight there (it
				# must not be dragged back through what it was stuck on, or it
				# re-hits it every frame); otherwise it stays stuck
				if not phys.sphere_cast(near, head, t, HAND_R):
					h.contact = false
					h.pos = t
					continue
			var tv := v - n * vn
			var slip := phys.cslip[h.col]
			if slip > 0.0:
				h.anchor += tv * slip
				_reproject(h)
				tv *= 1.0 - slip
			h.corr = -tv - n * minf(vn, 0.0)
			h.lift = maxf(vn, 0.0)
		elif phys.sphere_cast(near, h.pos, t, HAND_R):
			var impact := _impact(h, t, phys.res_n, dt)
			if phys.cbounce[phys.res_col] > 0.0 and impact > 1.0 and h.bounce_cool <= 0.0 and now >= bounce_lock:
				h.pos = phys.res_pos
				_bounce(phys.res_n, impact, now, h.pos)
				h.bounce_cool = 0.35
				bounced = true
				break
			if now < bounce_lock:
				continue
			var hp := phys.res_pos
			_begin_contact(h, hp, phys.res_n, phys.res_col, impact, now)
			h.corr = hp - t

	# 2b. ice: when every touching hand is on a slippery surface, gravity drags
	# the held spots downhill (accelerating), so you slide unless you scramble
	if not bounced:
		var touching := 0
		var all_slip := true
		for h in hands:
			if h.contact:
				touching += 1
				if phys.cslip[h.col] <= 0.0:
					all_slip = false
		for h in hands:
			if h.contact and touching > 0 and all_slip:
				var g_vec := Vector3(0, -G * SLIDE_GRAVITY, 0)
				var gt := g_vec - h.normal * g_vec.dot(h.normal)
				h.slide_v = (h.slide_v + gt * dt) * maxf(0.0, 1.0 - 0.6 * dt)
				if h.slide_v.length() > SLIDE_MAX:
					h.slide_v = h.slide_v.normalized() * SLIDE_MAX
				var before := h.anchor
				h.anchor += h.slide_v * dt
				_reproject(h)
				h.corr += h.anchor - before
			else:
				h.slide_v = Vector3.ZERO

	# 3. move the body by what the hands demand
	var c0 := hands[0].contact and not bounced
	var c1 := hands[1].contact and not bounced
	var handoff := both_stuck and c0 != c1
	both_stuck = c0 and c1
	if not (c0 or c1):
		owed = Vector3.ZERO
	if not bounced:
		if c0 or c1:
			var corr := hands[0].corr if c0 else hands[1].corr
			if c0 and c1:
				corr = (hands[0].corr + hands[1].corr) * 0.5
				hands[0].leftover = hands[0].corr - corr
				hands[1].leftover = hands[1].corr - corr
				owed = Vector3.ZERO
			else:
				if handoff:
					# one of two stuck hands just let go: the gap the other one was
					# holding open closes over a moment, not in one frame
					owed = (hands[0] if c0 else hands[1]).leftover
				if owed != Vector3.ZERO and handoff_ease > 0.0:
					var keep := exp(-dt / handoff_ease)
					corr -= owed * keep
					hist_off += owed * (1.0 - keep)
					owed *= keep
					if owed.length_squared() < 1e-8:
						owed = Vector3.ZERO
			# a hand that was stuck can demand a big jump all at once; ease it
			# in over a few frames, and never let it shove the head through things
			var cl := corr.length()
			if cl > MAX_CORR:
				corr *= MAX_CORR / cl
			_move_head(corr)

	# 4. head / body collision
	var any_now := hands[0].contact or hands[1].contact
	if phys.resolve_sphere(near, head, HEAD_R, vel, not any_now):
		rig_pos += phys.rs_pos - head
		_update_head()
		if not any_now:
			vel = phys.rs_vel
			if phys.cbounce[phys.rs_col] > 0.0 and phys.rs_impact > 2.0 and now >= bounce_lock:
				_bounce(phys.rs_n, phys.rs_impact * 0.8, now, head)
				bounced = true
			elif phys.rs_ground:
				# (build 89: hardly anything stops you on the slide)
				var f := maxf(0.0, 1.0 - (0.25 if phys.cmat[phys.rs_ground_col] == "slide" else 9.0) * dt)
				vel.x *= f
				vel.z *= f
				if phys.rs_impact > 2.5 and now - last_land > 0.3:
					last_land = now
					sfx.tap(phys.cmat[phys.rs_col], minf(1.0, phys.rs_impact / 7.0), head)

	# 5. free hands follow the controllers unless something is in the way
	for h in hands:
		if h.contact:
			h.pos = h.anchor + h.normal * h.lift
			continue
		var t := _target(h)
		h.target = t
		if phys.sphere_cast(near, h.pos, t, HAND_R):
			var impact := _impact(h, t, phys.res_n, dt)
			h.pos = phys.res_pos
			if now < bounce_lock:
				continue
			if phys.cbounce[phys.res_col] > 0.0 and impact > 1.0 and h.bounce_cool <= 0.0:
				_bounce(phys.res_n, impact, now, h.pos)
				h.bounce_cool = 0.35
				bounced = true
				continue
			_begin_contact(h, h.pos, phys.res_n, phys.res_col, impact, now)
		else:
			h.pos = t

	# 6. momentum: remember how the body moved while touching; throw on release
	var any_after := hands[0].contact or hands[1].contact
	if any_after:
		if not any_prev:
			hist_n = 0
		_push_hist(now)
		vel = _estimate_vel(now)
	elif any_prev and not bounced:
		var v := _estimate_vel(now)
		if v.length() > VEL_LIMIT:
			vel = v * JUMP_MULT * speed_mult * mod_boost * food_mult
			var mx := MAX_JUMP * speed_mult * mod_boost * food_mult
			if vel.length() > mx:
				vel = vel.normalized() * mx
		else:
			vel = Vector3.ZERO
		hist_n = 0
	var cap := MAX_SPEED * maxf(mod_boost, fly_mult)
	if vel.length_squared() > cap * cap:
		vel = vel.normalized() * cap

	_finish_frame(dt)


## (build 93) In the water: it holds you up and slows you down, and you go where
## your hands pull and push it away from (only hands that are in it, and that
## aren't holding on to something).
var in_water := 0.0


func _swim(dt: float) -> void:
	if in_water <= 0.0:
		return
	vel = Pool.carry(vel, head, in_water, dt)
	var look := rig_basis * (head_basis_local * Vector3(0, 0, -1))
	for h in hands:
		if h.contact or not Pool.has(h.pos):
			continue
		var hv := rig_basis * (h.local - h.was_local) / maxf(dt, 1e-4) * arm_scale
		# (tracking that jumped isn't a pull)
		if hv.length_squared() > 144.0:
			continue
		var push := Pool.pull(hv, look, dt) * minf(speed_mult, 1.5)
		vel += push
		var hard := push.length() / maxf(dt, 1e-4)
		h.swim_buzz -= dt
		h.swim_said -= dt
		if hard > 1.6:
			if h.swim_buzz <= 0.0:
				h.swim_buzz = 0.05
				haptic(h, clampf(hard * 0.035, 0.05, 0.4), 0.05)
			if hard > 2.6 and h.swim_said <= 0.0:
				h.swim_said = 0.38
				sfx.swish(h.pos, hard)


## (build 84) Something solid just went away: hands on it aren't holding on to
## the air where it was.
func let_go_of(solid: int) -> void:
	for h in hands:
		if h.contact and h.col == solid:
			h.contact = false
			both_stuck = false
			owed = Vector3.ZERO


## Hanging on a rope: the rope moves the hand that holds it, the body hangs
## from that hand, and the head still can't go through things.
func _rope_frame(dt: float) -> void:
	for h in hands:
		h.contact = false
	both_stuck = false
	owed = Vector3.ZERO
	hist_n = 0
	rig_pos += rope_point - _target(hands[rope_hand])
	_update_head()
	vel = rope_vel
	rope_push = Vector3.ZERO
	near = phys_only if not phys_only.is_empty() else phys.gather(head.x, head.y - 0.3, head.z, MAX_ARM * arm_scale + 0.9)
	if phys.resolve_sphere(near, head, HEAD_R, vel, true):
		rope_push = phys.rs_pos - head
		rig_pos += rope_push
		vel = phys.rs_vel
		_update_head()
	rope_vel_after = vel
	for h in hands:
		h.pos = _target(h)
	_finish_frame(dt)


func _finish_frame(dt: float) -> void:
	for h in hands:
		h.was_local = h.local
		h.vel = (h.pos - h.prev) / maxf(dt, 1e-4)
		h.world_basis = rig_basis * h.basis_local
		h.target = _target(h)
	head_basis = rig_basis * head_basis_local
	if head.y < -28.0:
		respawn()
	origin.transform = Transform3D(rig_basis, rig_pos)
	update_body()
	update_visuals()


## Floating in the dark room: no gravity or collisions, hands just follow.
func update_room(dt: float, _now: float) -> void:
	if pinned:
		rig_pos = pin_at - rig_basis * head_local
	_update_head()
	for h in hands:
		h.prev = h.pos
		h.pos = _target(h)
		h.target = h.pos
		h.last_t = h.pos
		h.vel = (h.pos - h.prev) / maxf(dt, 1e-4)
		h.world_basis = rig_basis * h.basis_local
		h.contact = false
	head_basis = rig_basis * head_basis_local
	vel = Vector3.ZERO
	origin.transform = Transform3D(rig_basis, rig_pos)
	update_body()
	update_visuals()


func update_body() -> void:
	body_pos = head - Vector3(0, 0.3, 0)
	sph_pos[0] = head
	sph_pos[1] = body_pos
	sph_pos[2] = hands[0].pos
	sph_pos[3] = hands[1].pos


## Into the Monk (or back to your fuzz): your body, paws and arms swap for it.
func set_monk(on: bool) -> void:
	if on == monk_on:
		return
	monk_on = on
	if on and monk == null:
		monk = MonkBody.new()
		monk.top_level = true
		add_child(monk)
	_monk_show()


## (GHOSTFUZZ) hidden from everyone, the Monk too (and your paws stay hidden:
## you see blue balls instead).
func set_monk_hidden(on: bool) -> void:
	monk_hidden = on
	_monk_show()


## (V2.8.1) Each paw at an open menu (not the one holding it) is drawn over
## the menu: after it, still hidden by the world in front of it; pushed into
## the menu, over everything.
func hands_over_menus() -> void:
	for h in hands:
		if h.side >= paws.size():
			continue
		var how := 0
		var at: Vector3 = h.node.global_position
		for e in menus:
			var p = e[0]
			if int(e[1]) == h.side or p == null or not is_instance_valid(p) or not (p as Node3D).is_visible_in_tree():
				continue
			var lp: Vector3 = (p as Node3D).global_transform.affine_inverse() * at
			if absf(lp.z) < 0.25 and Vector2(lp.x, lp.y).length() < float(e[2]):
				how = maxi(how, 2 if lp.z < 0.07 else 1)
		var want: StandardMaterial3D = hand_mat
		if how > 0:
			if hand_over_mat == null:
				hand_over_mat = _menu_paw(false)
				hand_thru_mat = _menu_paw(true)
			want = hand_thru_mat if how == 2 else hand_over_mat
			want.albedo_color = hand_mat.albedo_color
			want.emission_enabled = hand_mat.emission_enabled
			want.emission = hand_mat.emission
			want.emission_energy_multiplier = hand_mat.emission_energy_multiplier
		var mitt: MeshInstance3D = paws[h.side]
		if mitt.material_override != want:
			mitt.material_override = want


func _menu_paw(thru: bool) -> StandardMaterial3D:
	var m: StandardMaterial3D = hand_mat.duplicate()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = 121 if thru else 120
	m.no_depth_test = thru
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	return m


func _monk_show() -> void:
	if monk:
		monk.visible = monk_on and not monk_hidden
	# (your name stays over you either way; GHOSTFUZZ hides the whole body)
	body_mesh.visible = not monk_on
	body_eyes.visible = not monk_on and not MonsterLook.is_on(body_mesh)
	for pw in paws:
		(pw as Node3D).visible = not monk_on and not monk_hidden and not MonsterLook.is_on(body_mesh)


func update_visuals() -> void:
	var f := head_basis * Vector3(0, 0, -1)
	var hy := atan2(-f.x, -f.z)
	var cyw := cos(hy)
	var syw := sin(hy)
	# body faces where you look and leans a little with your head, placed so
	# its eyes sit exactly at your eyes
	var flat := sqrt(f.x * f.x + f.z * f.z)
	var pitch := atan2(f.y, flat)
	var bb := Basis(Vector3.UP, atan2(f.x, f.z)) * Basis(Vector3.RIGHT, clampf(-pitch * 0.35, -0.35, 0.45))
	var body_c := head - bb * EYE_SPOT
	body_root.global_transform = Transform3D(bb, body_c)
	var now := Time.get_ticks_msec() * 0.001
	if now > blink_at:
		blink_end = now + 0.12
		blink_at = now + randf_range(2.0, 6.0)
	body_eyes.scale.y = 0.12 if now < blink_end else 1.0
	if mouth_node:
		var open := clampf(talk, 0.0, 1.0)
		mouth_node.scale = Vector3(1.0 + open * 0.15, lerpf(mouth_node.scale.y, 1.0 + open * 1.6, 0.4), 1.0)
	if MonsterLook.is_on(body_mesh):
		MonsterLook.animate(body_mesh, now, talk)
	if name_tag.text != pname:
		name_tag.text = pname
	name_tag.global_transform = Transform3D(tag_basis, body_c + Vector3(0, 0.82, 0))
	# full arms for the mirror, from the body's shoulders to the hands
	# (the body's +Z is forward, so its +X is your LEFT; right is -X)
	var side_x := -bb.x.normalized()
	for i in range(2):
		var sg := 1.0 if i == 1 else -1.0
		var shoulder := body_c + side_x * (sg * 0.25) + Vector3(0, 0.02, 0)
		var dv := hands[i].pos - shoulder
		var dl := dv.length()
		mirror_arms[i].visible = dl > 0.08 and not monk_on
		if dl > 1e-4:
			# (the elbow bends down, out to the side, and a little back)
			FuzzModel.place_arm(mirror_arms[i], shoulder, hands[i].pos, Vector3.DOWN + side_x * (sg * 0.6) - bb.z * 0.3, 1.0, 0.04)
	for h in hands:
		h.node.global_transform = Transform3D(h.world_basis.orthonormalized(), h.pos)
		var s := 1.0 if h.side == 1 else -1.0
		var lx := 0.17 * s
		var lz := 0.07
		var sh := Vector3(head.x + lx * cyw + lz * syw, head.y - 0.26, head.z - lx * syw + lz * cyw)
		# draw only the forearm end (the part near the hand) and keep it slim,
		# so the arm never fills the view when the hand comes up to the face
		var start := sh.lerp(h.pos, 0.4)
		var d := h.pos - start
		var l := d.length()
		h.arm.visible = l > 0.06 and h.pos.distance_to(head) > 0.24 and not monk_on
		if l > 1e-4:
			var q := Quaternion(Vector3.UP, d / l)
			h.arm.global_transform = Transform3D(Basis(q) * Basis.from_scale(Vector3(0.72, maxf(0.01, l - 0.03), 0.72)), start)
	if monk_on and monk:
		monk.pose(head, head_basis, hands[0].pos, hands[1].pos)


func speed() -> float:
	return vel.length()


# ============================================================== on a computer
# The web version's PLAY ON COMPUTER: WASD to move, the mouse to look, Space
# to jump, Shift to sprint, push into a wall to climb, and click to reach out
# with your right hand (it presses buttons, tags and swings), holding the
# click to keep reaching (for the shop's hold-to-buy).

const DESK_R := 0.3
const DESK_EYE := 0.36
const DESK_REACH := 1.0
var desk_body := Vector3.ZERO
var desk_ground_t := -1.0
var desk_jump_t := -1.0
var desk_wall := false
var desk_wall_n := Vector3.ZERO
var desk_wall_mat := "wood"
var desk_phase := 0.0
var desk_reach := 0.0
var desk_climb_sfx := 0.0
var desk_was_room := false
## this click already pressed something: stop reaching (no pressing it twice)
var desk_freeze := false
## an owner panel is open: hold the left hand so it shows in front of you
var desk_panel := false
## (build 114) that panel stays where it opened (which way that was), so you can
## look at any spot on it and click that: it only comes along when you look past
## its edge (how far that is, sideways and up). null: always right in front of you
var desk_panel_at = null
const DESK_PANEL_EDGE := Vector2(0.60, 0.72)
## (build 89) on the slide
var desk_sliding := false
## where the hands are drawn (resting hands are drawn bobbing but kept tucked in,
## so only a click's reach presses or touches things)
var desk_show: Array = [Vector3.ZERO, Vector3.ZERO]


func start_desktop() -> void:
	desk_body = spawn_point
	vel = Vector3.ZERO
	needs_spawn = false
	desk_was_room = room_mode
	for h in hands:
		h.contact = false


## inp: fwd, strafe (-1..1), jump, sprint, reach (bools), yaw, pitch (radians)
func update_desktop(dt: float, now: float, inp: Dictionary) -> void:
	var cam_b := Basis.from_euler(Vector3(float(inp["pitch"]), float(inp["yaw"]), 0.0))
	if room_mode:
		# in the dark room you stand where it put you; look and poke
		head = rig_pos + rig_basis * head_local
		vel = Vector3.ZERO
		desk_was_room = true
	else:
		if desk_was_room:
			# back from the dark room, where the room put you back (a first
			# visit sends you to the spawn instead)
			desk_was_room = false
			if not needs_spawn:
				desk_body = rig_pos + rig_basis * head_local - Vector3(0, DESK_EYE, 0)
			vel = Vector3.ZERO
		if needs_spawn:
			desk_body = spawn_point
			vel = Vector3.ZERO
			needs_spawn = false
		_desk_move(dt, now, inp)
		head = desk_body + Vector3(0, DESK_EYE, 0)
	# the rig stays upright; the camera does the looking
	rig_basis = Basis.IDENTITY
	yaw = 0.0
	rig_pos = head - head_local
	head_basis_local = cam_b
	head_basis = cam_b
	origin.transform = Transform3D(Basis.IDENTITY, rig_pos)
	camera.transform = Transform3D(cam_b, head_local)
	_desk_hands(dt, now, cam_b, bool(inp["reach"]))
	if head.y < -28.0:
		respawn()
	update_body()
	sph_r[3] = 0.16 if desk_reach > 0.3 else 0.075
	update_visuals()
	for h in hands:
		h.arm.visible = false
		if not ((h.side == 1 and desk_reach > 0.05) or (h.side == 0 and desk_panel)):
			h.node.global_transform = Transform3D(cam_b, desk_show[h.side])


func _desk_move(dt: float, now: float, inp: Dictionary) -> void:
	var fwd := float(inp["fwd"])
	var strafe := float(inp["strafe"])
	var y := float(inp["yaw"])
	var wx := -sin(y) * fwd + cos(y) * strafe
	var wz := -cos(y) * fwd - sin(y) * strafe
	var wl := sqrt(wx * wx + wz * wz)
	if wl > 1.0:
		wx /= wl
		wz /= wl
	if desk_fly or noclip:
		# the Modmenu's FLY / NOCLIP: no falling, go the way you look (Space up,
		# C down); NOCLIP goes through everything
		var cb := Basis.from_euler(Vector3(float(inp["pitch"]), y, 0.0))
		var wish := cb * Vector3(strafe, 0.0, -fwd)
		wish.y += (1.0 if bool(inp["jump"]) else 0.0) - (1.0 if bool(inp.get("down", false)) else 0.0)
		if wish.length() > 1.0:
			wish = wish.normalized()
		vel = vel.lerp(wish * FLY_SPEED * fly_mult * (1.6 if bool(inp["sprint"]) else 1.0), 1.0 - exp(-6.0 * dt))
		desk_body += vel * dt
		desk_wall = false
		if not noclip:
			var fl := phys_only if not phys_only.is_empty() else phys.gather(desk_body.x, desk_body.y, desk_body.z, 1.2 + vel.length() * dt)
			if phys.resolve_sphere(fl, desk_body, DESK_R, vel, true):
				desk_body = phys.rs_pos
				vel = phys.rs_vel
		return
	in_water = Pool.wet(desk_body + Vector3(0, DESK_EYE, 0)) if phys_only.is_empty() else 0.0
	if in_water > 0.3 and _desk_swim(dt, inp):
		_desk_touch(dt, now)
		return
	var top := (7.0 if bool(inp["sprint"]) else 4.8) * speed_mult * mod_boost * food_mult
	var grounded := now - desk_ground_t < 0.12
	var accel := (38.0 if grounded else 9.0) * dt
	var ax := wx * top - vel.x
	var az := wz * top - vel.z
	if grounded and desk_sliding:
		# (on the slide: down you go, you can only steer a little)
		accel = 5.0 * dt
		ax = wx * 6.0 if fwd != 0.0 or strafe != 0.0 else 0.0
		az = wz * 6.0 if fwd != 0.0 or strafe != 0.0 else 0.0
	var al := sqrt(ax * ax + az * az)
	if al > accel:
		ax *= accel / al
		az *= accel / al
	vel.x += ax
	vel.z += az
	if grounded and bool(inp["jump"]) and now - desk_jump_t > 0.3:
		vel.y = 5.6
		desk_jump_t = now
		sfx.tap("grass", 0.3, desk_body)
	# climbing: push into a steep wall to scramble up it
	if desk_wall and fwd > 0.0 and wx * -desk_wall_n.x + wz * -desk_wall_n.z > 0.35:
		vel.y = maxf(vel.y, 3.4)
		if now - desk_climb_sfx > 0.22:
			desk_climb_sfx = now
			sfx.tap(desk_wall_mat, 0.25, desk_body)
	vel.y -= G * dt
	_desk_touch(dt, now)


## (build 93) Swimming with the keys: you go where you look (along the top
## unless you look down steeply), Space up, C down; push on at the edge to
## climb out. False: you're climbing.
func _desk_swim(dt: float, inp: Dictionary) -> bool:
	var fwd := float(inp["fwd"])
	var strafe := float(inp["strafe"])
	var pitch := float(inp["pitch"])
	var eyes := desk_body + Vector3(0, DESK_EYE, 0)
	if absf(pitch) < 0.5 and eyes.y > Pool.top - 0.05:
		pitch = 0.0
	var wish := Basis.from_euler(Vector3(pitch, float(inp["yaw"]), 0.0)) * Vector3(strafe, 0.0, -fwd)
	# at the edge: up the side
	if desk_wall and fwd > 0.0 and wish.x * -desk_wall_n.x + wish.z * -desk_wall_n.z > 0.35:
		return false
	wish.y += (1.0 if bool(inp["jump"]) else 0.0) - (1.0 if bool(inp.get("down", false)) else 0.0)
	if wish.length() > 1.0:
		wish = wish.normalized()
	vel.y -= G * dt
	vel = Pool.carry(vel, eyes, in_water, dt)
	if wish != Vector3.ZERO:
		var speed2 := (3.4 if bool(inp["sprint"]) else 2.4) * speed_mult * mod_boost * food_mult
		var more := wish * speed2 + Pool.flow(eyes) - vel
		if absf(wish.y) < 0.05:
			more.y = 0.0
		vel += more.limit_length(11.0 * dt)
	desk_ground_t = -1.0
	return true


## Moves you, and out of anything solid.
func _desk_touch(dt: float, now: float) -> void:
	desk_body += vel * dt
	var near := phys_only if not phys_only.is_empty() else phys.gather(desk_body.x, desk_body.y, desk_body.z, 1.2 + vel.length() * dt)
	desk_wall = false
	if phys.resolve_sphere(near, desk_body, DESK_R, vel, true):
		desk_body = phys.rs_pos
		vel = phys.rs_vel
		var c := phys.rs_col
		if phys.rs_ground:
			desk_ground_t = now
			desk_sliding = phys.cmat[phys.rs_ground_col] == "slide"
		if absf(phys.rs_n.y) < 0.5:
			desk_wall = true
			desk_wall_n = phys.rs_n
			desk_wall_mat = phys.cmat[c]
		if phys.cbounce[c] > 0.0 and phys.rs_impact > 2.0:
			vel.y = clampf(phys.rs_impact * 1.1 + 4.5, 8.5, 13.0)
			sfx.boing(desk_body, 0.8)
			fx.burst(desk_body - Vector3(0, 0.3, 0), Color("#ff7ab8"), 12, 3.0, 0.6)
		elif phys.rs_impact > 3.0 and now - last_land > 0.25:
			last_land = now
			sfx.tap(phys.cmat[c], minf(1.0, phys.rs_impact / 8.0), desk_body)


## Hands bob as you run; click reaches the right one out to what you look at.
func _desk_hands(dt: float, now: float, cam_b: Basis, reach: bool) -> void:
	var speed2 := Vector2(vel.x, vel.z).length()
	if now - desk_ground_t < 0.12:
		desk_phase += dt * (speed2 * 2.2 + 0.5)
	if not (reach and desk_freeze):
		desk_reach = move_toward(desk_reach, 1.0 if reach else 0.0, dt * (7.0 if reach else 5.0))
	for h in hands:
		var s := 1.0 if h.side == 1 else -1.0
		var bob := sin(desk_phase * 2.0 + h.side * PI) * minf(1.0, speed2 / 5.0)
		var local := Vector3(0.23 * s, -0.27 + bob * 0.06, -0.42 + bob * 0.08)
		if h.side == 1 and desk_reach > 0.0:
			# onto the crosshair first, then straight out along it, so the hand
			# lands on exactly what you're looking at
			var out := clampf((desk_reach - 0.25) / 0.75, 0.0, 1.0)
			var on_ray := Vector3(0.02, -0.03, -lerpf(0.42, DESK_REACH, out))
			local = local.lerp(on_ray, minf(1.0, desk_reach / 0.25))
		h.prev = h.pos
		h.world_basis = cam_b
		desk_show[h.side] = head + cam_b * local
		var active := (h.side == 1 and desk_reach > 0.05) or (h.side == 0 and desk_panel)
		h.pos = desk_show[h.side] if active else head + cam_b * Vector3(0.12 * s, -0.25, -0.05)
		if h.side == 0 and desk_panel:
			# an owner panel (console, Budget, Testing) faces you, just ahead
			var view := cam_b
			if desk_panel_at != null:
				var to := cam_b * Vector3(0, 0, -1)
				var f: Vector3 = desk_panel_at
				for n in range(24):
					view = Basis.from_euler(Vector3(asin(clampf(f.y, -1.0, 1.0)), atan2(-f.x, -f.z), 0.0))
					var d := view.inverse() * to
					if d.z < -0.3 and absf(d.x) < -d.z * DESK_PANEL_EDGE.x and absf(d.y) < -d.z * DESK_PANEL_EDGE.y:
						break
					f = (f.lerp(to, 0.15) if f.dot(to) > -0.8 else to).normalized()
				desk_panel_at = f
			var pb := view * InGameConsole.PANEL.basis.inverse()
			h.world_basis = pb
			h.pos = head + view * Vector3(0.0, -0.05, -0.45) - pb * InGameConsole.PANEL.origin
		h.vel = (h.pos - h.prev) / maxf(dt, 1e-4)
		h.target = h.pos
		h.last_t = h.pos
		h.contact = false
