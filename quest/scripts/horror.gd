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
const RINGS := 28
const AMBIENCE := "res://data/sfx/horror_ambience.ogg"
## what a monster sees of a fuzz: unlit, through any fog, brighter at the edges
const SEEN_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(0.86, 1.0, 0.89, 1.0);
uniform float dim = 1.0;
void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = color.rgb * dim * (0.62 + 0.65 * rim);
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


func setup(p_main) -> void:
	main = p_main
	level = main.level
	game = main.game
	player = main.player
	sfx = main.sfx
	ambience = load(AMBIENCE)
	seen_mesh = level.meshes["bot_body"]
	hand_mesh = SphereMesh.new()
	hand_mesh.radius = 0.07
	hand_mesh.height = 0.14
	hand_mesh.radial_segments = 10
	hand_mesh.rings = 5
	sfx.on_tap = _on_tap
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


## Every fuzz in the round, as a monster sees it (and a circle wherever one
## of their hands hits the ground: other players' taps aren't sent over the
## internet, and bots only make a sound when they land, so a monster watches
## their hands).
func _update_seen(dt: float) -> void:
	var here := {}
	for e in game.ents:
		if e == player or not is_instance_valid(e) or not e.alive:
			continue
		var body: Node3D = null
		var hands: Array = []
		if e is Bot:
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
		if body == null:
			continue
		here[e] = true
		if not seen.has(e):
			seen[e] = _make_seen()
		var sv: Dictionary = seen[e]
		# (other monsters show as monsters, the rest as fuzzes)
		var want_mesh: Mesh = MonsterLook.meshes()["body"] if e.infected else seen_mesh
		if (sv["body"] as MeshInstance3D).mesh != want_mesh:
			(sv["body"] as MeshInstance3D).mesh = want_mesh
		(sv["body"] as Node3D).global_transform = body.global_transform
		for i in range(2):
			var hn: Node3D = sv["hands"][i]
			hn.visible = i < hands.size()
			if hn.visible:
				hn.global_position = hands[i]
		(sv["mat"] as ShaderMaterial).set_shader_parameter("dim", SEEN_DIM if e.infected else 1.0)
		_hand_taps(sv, hands, dt)
	for e in seen.keys():
		if not here.has(e):
			_drop_seen(e)


## A hand that comes down onto something (moving, from clear of it) taps it.
func _hand_taps(sv: Dictionary, hands: Array, dt: float) -> void:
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
			_ring_at(h, clampf(speed / 6.0, 0.2, 1.0))
			hs["cool"] = clock + 0.2
		hs["far"] = d > 0.14
		hs["p"] = h
	sv["taps"] = st


func _make_seen() -> Dictionary:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SEEN_SHADER
	m.shader = sh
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


func _drop_seen(e) -> void:
	var sv: Dictionary = seen[e]
	(sv["body"] as Node).queue_free()
	for h in sv["hands"]:
		(h as Node).queue_free()
	seen.erase(e)


# ========================================================= tap circles

## Someone tapped something (a hand on the ground, a bump): a monster sees a
## circle there, lying on what was tapped.
func _on_tap(at: Vector3, s: float) -> void:
	last_tap = s
	if blind:
		_ring_at(at, s)


func _ring_at(at: Vector3, s: float) -> void:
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
	r["size"] = RING_R * clampf(0.55 + s, 0.6, 1.4)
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
