class_name Horror
extends Node3D
## HORROR (V2.5), a game mode (Game "horror", with spore tag's rules: whoever
## a monster tags becomes a monster too, and whoever's left at the end wins).
## When the round starts, your world fades into the dark: the sky goes pitch
## black and black fog (#000000) closes in around you.
## The monster is a pale white-green fuzz with blank eyes, because it's blind:
## it can't see the world at all (just the normal sky, with no fog), but it
## sees every fuzz, glowing pale white-green, and a circle wherever someone
## taps the ground (when that's in front of it).
## When a monster tags you, you're a monster: your fog lifts and your sky is
## normal again, and you're blind like it.
## The sound changes for the whole round: every sound and button echoes, and
## there's no music, just a creepy ambience.
## (V2.6) The monster can't see a fuzz that stands still: every footstep (a
## hand coming down on the ground) shows that fuzz for 1 second, and a fuzz
## near the monster (3 m) shows for as long as it's that close. The monster
## can place up to 3 fuzz detectors (right trigger, R on a computer): when a
## fuzz comes within 5 m of one, it beeps, says FUZZ DETECTED! and shows that
## fuzz for 10 seconds.

const MONSTER := Color("#cdf3d3")
const MONSTER_GLOW := Color("#9ee8b0")
## how fuzzes look to a monster (survivors bright, other monsters dim)
const SEEN := Color("#dcffe3")
const SEEN_DIM := 0.32
const FADE_IN := 2.5
const FADE_OUT := 1.6
## the black fog around survivors: from this close, all black this far out
const FOG_BEGIN := 0.6
const FOG_END := 9.0
## a monster's eyes see only this render layer (plus your own HUD)
const VISION := 1024
## a tap's circle: how long it lasts and how wide it gets
const RING_LIFE := 1.2
const RING_R := 0.9
const RINGS := 48
const AMBIENCE := "res://data/sfx/horror_ambience.ogg"
## (V2.6) a footstep shows the fuzz this long (the last bit fades out)
const STEP_SHOW := 1.0
const STEP_FADE := 0.3
## a fuzz this close to the monster shows (fading out over the next bit)
const NEAR := 3.0
const NEAR_FADE := 0.6
## a fuzz detector: how far it feels, how long it shows a fuzz, how many
const DETECT_R := 5.0
const DETECT_SHOW := 10.0
const DETECTORS := 3
const DETECTOR_COLOR := Color("#ffb35c")
## what a monster sees of a fuzz: unlit, through any fog, brighter at the edges
## (and see-through while it fades in and out)
const SEEN_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_always;
uniform vec4 color : source_color = vec4(0.86, 1.0, 0.89, 1.0);
uniform float dim = 1.0;
uniform float alpha = 1.0;
void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = color.rgb * dim * (0.62 + 0.65 * rim);
	ALPHA = alpha;
}
"""
## a tap's circle: a bright ring that spreads out and fades
const RING_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
uniform float age = 0.0;
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float edge = 1.0 - smoothstep(0.0, 0.07, abs(r - 0.92));
	float inner = (1.0 - smoothstep(0.0, 0.92, r)) * 0.18;
	float a = (edge + inner) * (1.0 - age) * step(r, 1.0);
	ALBEDO = vec3(0.93, 1.0, 0.95);
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

static var _blind_eyes: StandardMaterial3D

var main
var level: Level
var game: Game
var player: VRPlayer
var sfx: Sfx
## 0..1: how dark it is for you (a survivor in a HORROR round)
var dark := 0.0
## the sky, fog and lights as they were, while it's dark
var saved := {}
## you're a monster: blind (the world hidden from you)
var blind := false
var cam_mask := -1
var round_on := false
var ambience: AudioStream
## what a monster sees of each fuzz: entity -> {"body", "hands", "mat"}
var seen := {}
var seen_mesh: Mesh
var hand_mesh: SphereMesh
## the tap circles: [{"mesh", "mat", "born"}], reused
var rings: Array = []
var ring_i := 0
var ring_count := 0
var clock := 0.0
## (self-test) the strength of the last tap passed on
var last_tap := -1.0
## (V2.6) entity -> until when a footstep shows it
var step_until := {}
## entity -> until when a fuzz detector shows it
var detect_until := {}
## a bot's last footstep count (its run cycle): entity -> int
var bot_steps := {}
## (self-test) footsteps seen so far
var step_count := 0
## your fuzz detectors: [{"node", "bulb", "mat", "at", "flash", "felt": {entity: until}}]
var detectors: Array = []
var place_cool := 0.0
var trig_was := false
## when to tell a new monster how to place a detector (-1: told)
var hint_at := -1.0
## (self-test) FUZZ DETECTED! alerts so far
var alerts := 0
## (self-test) the trigger instead of the controller (0..1)
var fake_trigger := -1.0
var detector_mesh: Mesh
var bulb_mesh: SphereMesh


func setup(p_main) -> void:
	main = p_main
	level = main.level
	game = main.game
	player = main.player
	sfx = main.sfx
	ambience = MissingSound.of(AMBIENCE)
	seen_mesh = level.meshes["bot_body"]
	hand_mesh = SphereMesh.new()
	hand_mesh.radius = 0.07
	hand_mesh.height = 0.14
	hand_mesh.radial_segments = 10
	hand_mesh.rings = 5
	sfx.on_tap = _on_tap
	# a fuzz detector: a little stake with a glowing bulb on top
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025
	cyl.bottom_radius = 0.06
	cyl.height = 0.32
	cyl.radial_segments = 10
	cyl.rings = 1
	detector_mesh = cyl
	bulb_mesh = SphereMesh.new()
	bulb_mesh.radius = 0.055
	bulb_mesh.height = 0.11
	bulb_mesh.radial_segments = 12
	bulb_mesh.rings = 6
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var rsh := Shader.new()
	rsh.code = RING_SHADER
	for i in range(RINGS):
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		var m := ShaderMaterial.new()
		m.shader = rsh
		mi.material_override = m
		mi.layers = VISION
		mi.visible = false
		mi.top_level = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		rings.append({"mesh": mi, "mat": m, "born": -10.0})


## A monster's blank eyes (no pupils: it's blind).
static func blind_eyes() -> StandardMaterial3D:
	if _blind_eyes == null:
		_blind_eyes = Level.lambert(Color("#f6fff8"))
		_blind_eyes.emission_enabled = true
		_blind_eyes.emission = Color("#cfe9d4")
		_blind_eyes.emission_energy_multiplier = 0.3
	return _blind_eyes


## While it's dark, HORROR has the sky (the day and night cycle waits).
func owns_sky() -> bool:
	return dark > 0.0 or not saved.is_empty()


## Something else takes the sky over (the DEATH dream, the ERROR world): put
## it all back to normal right now, so that's what it keeps.
func release() -> void:
	if not saved.is_empty():
		dark = 0.0
		_apply_dark()
	_set_blind(false)
	sfx.set_echo(false)
	sfx.horror_ambience(false, null)


func update(dt: float, now: float) -> void:
	clock = now
	var busy: bool = main.hollow.active or main.death_dream.owns_sky()
	round_on = not busy and game.mode()["id"] == "horror" and game.state == "play" and game.ents.has(player)
	var monster: bool = round_on and player.infected and player.alive
	var want := 1.0 if round_on and player.alive and not player.infected else 0.0
	if want > dark:
		dark = minf(want, dark + dt / FADE_IN)
	elif want < dark:
		dark = maxf(want, dark - dt / FADE_OUT)
	_apply_dark()
	_set_blind(monster)
	sfx.set_echo(round_on)
	sfx.horror_ambience(round_on, ambience)
	if blind:
		_update_detectors()
		_update_seen(dt)
	_update_rings(now)


# ================================================================ the dark

func _apply_dark() -> void:
	var env: Environment = level.env
	if dark <= 0.0:
		if not saved.is_empty():
			# back to how it was
			env.background_color = saved["bg"]
			env.fog_light_color = saved["fog"]
			env.fog_depth_begin = saved["begin"]
			env.fog_depth_end = saved["end"]
			env.ambient_light_color = saved["amb_c"]
			env.ambient_light_energy = saved["amb_e"]
			level.sun.light_energy = saved["sun"]
			level.sky_fill.light_energy = saved["fill"]
			level.ground_fill.light_energy = saved["ground"]
			Level.set_lamps(level.night)
			level.sky.transparency = 0.0
			level.sky.visible = saved["sky"]
			level.sea_mat.albedo_color = saved["sea"]
			saved = {}
		return
	if saved.is_empty():
		saved = {"bg": env.background_color, "fog": env.fog_light_color, "begin": env.fog_depth_begin, "end": env.fog_depth_end,
			"amb_c": env.ambient_light_color, "amb_e": env.ambient_light_energy, "sun": level.sun.light_energy,
			"fill": level.sky_fill.light_energy, "ground": level.ground_fill.light_energy, "sky": level.sky.visible,
			"sea": level.sea_mat.albedo_color}
	var k := smoothstep(0.0, 1.0, dark)
	env.background_color = (saved["bg"] as Color).lerp(Color.BLACK, k)
	env.fog_light_color = (saved["fog"] as Color).lerp(Color.BLACK, k)
	env.fog_depth_begin = lerpf(saved["begin"], FOG_BEGIN, k)
	env.fog_depth_end = lerpf(saved["end"], FOG_END, k)
	env.ambient_light_color = (saved["amb_c"] as Color).lerp(Color(0.5, 0.55, 0.7), k)
	env.ambient_light_energy = lerpf(saved["amb_e"], 0.24, k)
	level.sun.light_energy = lerpf(saved["sun"], 0.07, k)
	level.sky_fill.light_energy = lerpf(saved["fill"], 0.04, k)
	level.ground_fill.light_energy = lerpf(saved["ground"], 0.0, k)
	# (build 90) the lamps go out
	Level.set_lamps(level.night * (1.0 - k))
	level.sea_mat.albedo_color = (saved["sea"] as Color).lerp(Color.BLACK, k)
	# the sky itself fades out to pitch black
	level.sky.visible = saved["sky"] and k < 0.995
	level.sky.transparency = k


# ============================================================= blindness

func _set_blind(on: bool) -> void:
	if on == blind:
		return
	blind = on
	var cam: Camera3D = main.camera
	if on:
		# the world is gone: only the sky, the fuzzes, tap circles, your own
		# paws and your HUD are left
		if cam:
			cam_mask = cam.cull_mask
			cam.cull_mask = Mirror.EYES_ONLY | VISION
		level.sky.layers |= VISION
		for p in player.paws:
			(p as VisualInstance3D).layers |= VISION
		for h in player.hands:
			for c in h.node.get_children():
				if c is VisualInstance3D:
					(c as VisualInstance3D).layers |= VISION
		# (in a moment) how to place a fuzz detector
		hint_at = clock + 2.5
		trig_was = true
	else:
		if cam and cam_mask >= 0:
			cam.cull_mask = cam_mask
		level.sky.layers &= ~VISION
		for h in player.hands:
			for c in h.node.get_children():
				if c is VisualInstance3D:
					(c as VisualInstance3D).layers &= ~VISION
		for e in seen.keys():
			_drop_seen(e)
		for r in rings:
			(r["mesh"] as Node3D).visible = false
		step_until.clear()
		detect_until.clear()
		bot_steps.clear()
		while not detectors.is_empty():
			_drop_detector(0)
		hint_at = -1.0


## Every fuzz in the round, as a monster sees it: only for a second after
## each of its footsteps, while a fuzz detector shows it, or while it's near
## you (and a circle wherever one of its hands comes down: other players'
## taps aren't sent over the internet, so a monster watches their hands, and
## a bot's footsteps follow its run).
func _update_seen(dt: float) -> void:
	var here := {}
	# (build 117: of the added bots, the ones around it)
	for e in game.around(player.body_pos, 16.0, 60):
		if e == player or not is_instance_valid(e) or not e.alive:
			continue
		var body: Node3D = null
		var hands: Array = []
		if e is CrowdBot:
			# (build 116: it has no body of its own, only a place)
			if not (e as CrowdBot).visible:
				continue
			hands = (e as CrowdBot).hand_pos.duplicate()
		elif e is Bot:
			if not (e as Bot).visible:
				continue
			body = (e as Bot).body
			for h in (e as Bot).hand_nodes:
				hands.append((h as Node3D).global_position)
		elif e is RemoteAvatar:
			var a := e as RemoteAvatar
			if not a.visible or a.dissolving >= 0.0:
				continue
			body = a.body_mesh
			for h in a.hands:
				hands.append((h as Node3D).global_position)
		if body == null and not e is CrowdBot:
			continue
		here[e] = true
		if not seen.has(e):
			seen[e] = _make_seen()
		var sv: Dictionary = seen[e]
		if e is Bot:
			_bot_steps(e as Bot, hands)
		else:
			_hand_taps(e, sv, hands, dt)
		var show := shown(e)
		var on := show > 0.01
		(sv["body"] as Node3D).visible = on
		# (its name only shows with it)
		var tag := _tag_of(e)
		if tag:
			tag.visible = on
			tag.layers |= VISION
		for i in range(2):
			var hn: Node3D = sv["hands"][i]
			hn.visible = on and i < hands.size()
			if hn.visible:
				hn.global_position = hands[i]
		if not on:
			continue
		# (other monsters show as monsters, the rest as fuzzes)
		var want_mesh: Mesh = MonsterLook.meshes()["body"] if e.infected else seen_mesh
		if (sv["body"] as MeshInstance3D).mesh != want_mesh:
			(sv["body"] as MeshInstance3D).mesh = want_mesh
		(sv["body"] as Node3D).global_transform = body.global_transform if body else Transform3D(Basis(Vector3.UP, e.facing), e.pos)
		var m := sv["mat"] as ShaderMaterial
		m.set_shader_parameter("dim", SEEN_DIM if e.infected else 1.0)
		m.set_shader_parameter("alpha", show)
	for e in seen.keys():
		if not here.has(e):
			_drop_seen(e)


## How much a monster sees of a fuzz right now (0 nothing .. 1 all of it):
## after a footstep, while a fuzz detector shows it, or while it's near.
func shown(e) -> float:
	var a := 0.0
	var su: float = step_until.get(e, -1.0)
	if su > clock:
		a = clampf((su - clock) / STEP_FADE, 0.0, 1.0)
	var du: float = detect_until.get(e, -1.0)
	if du > clock:
		a = maxf(a, clampf((du - clock) / STEP_FADE, 0.0, 1.0))
	var d: float = (e.body_pos as Vector3).distance_to(player.body_pos)
	return maxf(a, clampf((NEAR + NEAR_FADE - d) / NEAR_FADE, 0.0, 1.0))


## A fuzz took a step: the monster sees it for a second, and a circle there.
func _step(e, at: Vector3, s: float) -> void:
	step_count += 1
	step_until[e] = maxf(float(step_until.get(e, -1.0)), clock + STEP_SHOW)
	_ring_at(at, s)


## A running bot's hands come down one after the other (its run cycle: one
## hand every half turn of it), on the ground.
func _bot_steps(b: Bot, hands: Array) -> void:
	var n := int(floor(b.anim_phase / PI))
	var was: int = bot_steps.get(b, n)
	bot_steps[b] = n
	if n == was or hands.size() < 2:
		return
	var grounded := clock - b.ground_time < 0.3 and not b.jumping
	if not grounded:
		return
	# (hand 0 comes down on an odd half turn, hand 1 on an even one)
	var hand: Vector3 = hands[0 if posmod(n, 2) == 1 else 1]
	var hs := Vector2(b.vel.x, b.vel.z).length()
	_step(b, hand, clampf(hs / 12.0, 0.15, 0.45))


## A hand that comes down onto something (moving, from clear of it) taps it.
func _hand_taps(e, sv: Dictionary, hands: Array, dt: float) -> void:
	var st: Array = sv.get("taps", [])
	var ph: Phys = level.phys
	for i in range(hands.size()):
		var h: Vector3 = hands[i]
		if st.size() <= i:
			st.append({"p": h, "far": true, "cool": 0.0})
		var hs: Dictionary = st[i]
		var speed := (h - (hs["p"] as Vector3)).length() / maxf(dt, 1e-3)
		var lst := ph.gather(h.x, h.y, h.z, 0.3)
		var d := ph.sdf(h.x, h.y, h.z, lst) if not lst.is_empty() else 1.0
		if d < 0.09 and bool(hs["far"]) and clock >= float(hs["cool"]) and speed > 0.5:
			_step(e, h, clampf(speed / 6.0, 0.2, 1.0))
			hs["cool"] = clock + 0.2
		hs["far"] = d > 0.14
		hs["p"] = h
	sv["taps"] = st


static var seen_sh: Shader


func _make_seen() -> Dictionary:
	var m := ShaderMaterial.new()
	# (one shader for all of them: there can be 200 now)
	if seen_sh == null:
		seen_sh = Shader.new()
		seen_sh.code = SEEN_SHADER
	m.shader = seen_sh
	m.set_shader_parameter("color", SEEN)
	var body := MeshInstance3D.new()
	body.mesh = seen_mesh
	body.material_override = m
	body.layers = VISION
	body.top_level = true
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	var hands := []
	for i in range(2):
		var hm := MeshInstance3D.new()
		hm.mesh = hand_mesh
		hm.material_override = m
		hm.layers = VISION
		hm.top_level = true
		hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(hm)
		hands.append(hm)
	return {"body": body, "hands": hands, "mat": m}


## A fuzz's name tag.
func _tag_of(e) -> Label3D:
	if e is Bot:
		return (e as Bot).tag_label
	if e is RemoteAvatar:
		return (e as RemoteAvatar).name_tag
	return null


func _drop_seen(e) -> void:
	var sv: Dictionary = seen[e]
	if is_instance_valid(e):
		var tag := _tag_of(e)
		if tag:
			tag.visible = true
			tag.layers &= ~VISION
	(sv["body"] as Node).queue_free()
	for h in sv["hands"]:
		(h as Node).queue_free()
	seen.erase(e)


# ========================================================= tap circles

## Someone tapped something (a hand on the ground, a bump): a monster sees a
## circle there, lying on what was tapped.
func _on_tap(at: Vector3, s: float) -> void:
	last_tap = s
	if not blind:
		return
	_ring_at(at, s)
	# whose was it (a bot landing, say)? that fuzz shows for a second too
	# (not when it was you)
	if at.distance_to(player.body_pos) < 0.9:
		return
	for h in player.hands:
		if at.distance_to(h.pos) < 0.35:
			return
	var best = null
	var bd := 1.3
	for e in game.ents:
		if e == player or not is_instance_valid(e) or not e.alive:
			continue
		var d := at.distance_to(e.body_pos)
		if d < bd:
			bd = d
			best = e
	if best != null:
		step_count += 1
		step_until[best] = maxf(float(step_until.get(best, -1.0)), clock + STEP_SHOW)


## A circle lying on whatever's at that spot (size: how wide, in meters;
## 0 goes by how hard the tap was).
func _ring_at(at: Vector3, s: float, size := 0.0) -> void:
	var ph: Phys = level.phys
	var lst := ph.gather(at.x, at.y, at.z, 0.5)
	var n := Vector3.UP
	var p := at
	if not lst.is_empty():
		var d := ph.sdf(at.x, at.y, at.z, lst)
		if ph.hit_col >= 0 and d < 0.4:
			n = ph.normal_at(ph.hit_col, at.x, at.y, at.z)
			p = at - n * d
	var r: Dictionary = rings[ring_i]
	ring_i = (ring_i + 1) % rings.size()
	ring_count += 1
	var mi: MeshInstance3D = r["mesh"]
	var side := n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.FORWARD).normalized()
	var basis := Basis(side, n.cross(side), n)
	r["born"] = clock
	r["size"] = size if size > 0.0 else RING_R * clampf(0.55 + s, 0.6, 1.4)
	mi.global_transform = Transform3D(basis, p + n * 0.012)
	mi.scale = Vector3.ONE * 0.05
	mi.visible = true


func _update_rings(now: float) -> void:
	for r in rings:
		var mi: MeshInstance3D = r["mesh"]
		if not mi.visible:
			continue
		var age := (now - float(r["born"])) / RING_LIFE
		if age >= 1.0 or not blind:
			mi.visible = false
			continue
		var grow := 1.0 - pow(1.0 - age, 2.0)
		mi.scale = Vector3.ONE * maxf(0.05, float(r["size"]) * grow)
		(r["mat"] as ShaderMaterial).set_shader_parameter("age", age)


# ======================================================= fuzz detectors

## The right trigger (R on a computer), 0..1.
func _trigger() -> float:
	if fake_trigger >= 0.0:
		return fake_trigger
	if main.mode == "desktop":
		var typing: bool = main.flat_giver.visible or (main.wardrobe.active and main.wardrobe.view == "name")
		return 1.0 if Input.is_key_pressed(KEY_R) and not typing else 0.0
	var c: XRController3D = player.hands[1].controller
	return c.get_float(&"trigger") if c != null else 0.0


## A monster's fuzz detectors: pull the trigger to put one on the ground below
## your right hand (3 at most: a 4th takes the oldest away). A fuzz that comes
## within 5 m of one: it beeps, flashes, says FUZZ DETECTED! and shows that
## fuzz for 10 seconds (again 10 seconds later if it's still there).
func _update_detectors() -> void:
	if hint_at > 0.0 and clock >= hint_at:
		hint_at = -1.0
		game.toast("Place fuzz detectors: %s" % ("press R" if main.mode == "desktop" else "RIGHT TRIGGER"), DETECTOR_COLOR)
	var t := _trigger()
	var down := t > 0.6
	var in_menu: bool = main.settings.open or main.modmenu.open
	if down and not trig_was and not in_menu and clock >= place_cool:
		place_cool = clock + 1.0
		place_detector(player.hands[1].pos)
	if t < 0.3:
		trig_was = false
	elif down:
		trig_was = true
	var toasted := false
	for d in detectors:
		var felt: Dictionary = d["felt"]
		var at: Vector3 = d["at"]
		for e in game.ents:
			if e == player or not is_instance_valid(e) or not e.alive or e.infected or not seen.has(e):
				continue
			if (e.body_pos as Vector3).distance_to(at) > DETECT_R or clock < float(felt.get(e, -1.0)):
				continue
			felt[e] = clock + DETECT_SHOW
			detect_until[e] = maxf(float(detect_until.get(e, -1.0)), clock + DETECT_SHOW)
			d["flash"] = clock
			alerts += 1
			_ring_at(at, 1.0, DETECT_R * 0.6)
			if not toasted:
				toasted = true
				game.toast("FUZZ DETECTED!", DETECTOR_COLOR, true)
				sfx.beep(true)
				player.haptic(player.hands[1], 0.6, 0.12)
		# the bulb: a slow glow, bright flashes for a moment after an alert
		var since := clock - float(d["flash"])
		var k := 0.45 + 0.15 * sin(clock * 3.0)
		if since < 1.2:
			k = 1.0 if fmod(since, 0.3) < 0.15 else 0.35
		var f := 0.5 + k
		(d["mat"] as StandardMaterial3D).albedo_color = Color(DETECTOR_COLOR.r * f, DETECTOR_COLOR.g * f, DETECTOR_COLOR.b * f)
		(d["bulb"] as Node3D).scale = Vector3.ONE * (1.0 + (0.35 if since < 1.2 and k > 0.9 else 0.0))


## Put a fuzz detector on the ground below a spot (false: no ground there).
func place_detector(above: Vector3) -> bool:
	var ph: Phys = level.phys
	var from := above + Vector3(0, 0.3, 0)
	var lst := ph.gather(from.x, from.y - 1.7, from.z, 2.2)
	if lst.is_empty() or not ph.sphere_cast(lst, from, from - Vector3(0, 3.3, 0), 0.04):
		game.toast("No ground below your hand!", DETECTOR_COLOR)
		return false
	var at := ph.res_pos - Vector3(0, 0.04, 0)
	if detectors.size() >= DETECTORS:
		_drop_detector(0)
	var node := Node3D.new()
	node.top_level = true
	add_child(node)
	node.global_position = at
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SEEN_SHADER
	m.shader = sh
	m.set_shader_parameter("color", Color("#c9d6cf"))
	var stake := MeshInstance3D.new()
	stake.mesh = detector_mesh
	stake.material_override = m
	stake.position = Vector3(0, 0.16, 0)
	stake.layers = VISION
	stake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(stake)
	var bm := Level.unshaded(DETECTOR_COLOR)
	var bulb := MeshInstance3D.new()
	bulb.mesh = bulb_mesh
	bulb.material_override = bm
	bulb.position = Vector3(0, 0.36, 0)
	bulb.layers = VISION
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(bulb)
	detectors.append({"node": node, "bulb": bulb, "mat": bm, "at": at, "flash": -10.0, "felt": {}})
	sfx.click(at)
	# (how far it feels)
	_ring_at(at, 1.0, DETECT_R)
	return true


func _drop_detector(i: int) -> void:
	(detectors[i]["node"] as Node).queue_free()
	detectors.remove_at(i)
