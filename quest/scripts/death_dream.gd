class_name DeathDream
extends Node3D
## The DEATH dream: when you eat a glowshroom there's a 1 in 10 chance of
## this dream instead of the usual trip. It lasts 1 minute 15 seconds:
##   0:00  you wake up at the spawn of a broken Shroom world: the scoreboard
##         snapped in half, the SERVERS board cracked and leaning, the mirror
##         cracked, the console saying ERROR, the sky black with a red sun and
##         everything dead and gray;
##   0:20  Christmas comes, but reversed: the snow on everything is black, the
##         flakes fall up, and Jingle Bells plays backwards;
##   0:30  the ground goes and you fall into the Backrooms: yellow halls that go
##         on and on, buzzing lights, and nothing else to hear. Something tall
##         and grinning is in there, and it comes after you;
##   1:15  you wake up where you ate the glowshroom.
## If it catches you, you come back into the game with the map broken for good
## (the dead gray world, wrecked, the boards broken, no going online) and
## "You are in: DEATH" on your screen. That's saved forever: it stays until the
## game is deleted and installed again. (Build 121: that costs the save. Since
## saves are online, DEATH came back with it, and nobody got out any more. See
## OnlineSave.) You can still move around.
## (While you're in the dream everyone else sees you where you ate it.)

const CHANCE := 0.1
const LENGTH := 75.0
const XMAS_AT := 20.0
const FALL_AT := 30.0
const FADE := 0.6
const FALL_TIME := 0.9
## the Backrooms: far from everything; its cells, how many a side, the walls
const BACK_AT := Vector3(-400, 700, 0)
const CELL := 3.2
const GRID := 9
const WALL_H := 2.8
const WALL_T := 0.2
## the thing in there: how fast it starts (m/s), how much faster every second,
## how close catches you, and how long it waits before it starts coming
const SPEED := 2.5
const SPEED_UP := 0.045
const CATCH := 0.7
const GRACE := 3.0
## caught: its face in yours this long, then black, then DEATH
const SCARE := 1.2
const CURSE_AT := 2.8
const NOTIF := "You are in: DEATH"
const AMBIENCE := "res://data/sfx/backrooms_hum.ogg"
const XMAS_REV := "res://data/sfx/xmas_reversed.ogg"
const SCREAM := "res://data/sfx/hollow_scream.ogg"
const BROKEN_HUM := "res://data/sfx/hollow_ambience.ogg"
const SUN_DIR := Vector3(0.25, 0.3, -1.0)
const WALL := Color(0.84, 0.77, 0.42)
const CARPET := Color(0.5, 0.42, 0.22)
const CEILING := Color(0.86, 0.84, 0.7)
## a board snapped in half (each half is a bit more than half, so the cut can
## be jagged), with cracks running out from where it broke
const HALF_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color;
uniform float side = 0.0;
void fragment() {
	vec2 uv = vec2(UV.x * 0.56 + side * 0.44, UV.y);
	float zig = 0.5 + 0.035 * (abs(fract(uv.y * 7.0) - 0.5) * 4.0 - 1.0);
	if ((side < 0.5 && uv.x > zig) || (side > 0.5 && uv.x < zig)) {
		discard;
	}
	vec2 p = uv - vec2(0.5, 0.42);
	float a = atan(p.y, p.x);
	float r = length(p);
	float rays = abs(sin(a * 4.0 + sin(a * 3.0 + r * 11.0) * 0.8));
	float crack = smoothstep(0.06, 0.0, rays) * smoothstep(0.55, 0.05, r);
	vec3 c = texture(tex, uv).rgb * 0.75;
	ALBEDO = mix(c, vec3(0.9), crack * 0.85);
}
"""
## cracks over a board (the SERVERS board), and a jagged dark split down it
const CRACKS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	vec2 p = UV - vec2(0.47, 0.45);
	float a = atan(p.y, p.x);
	float r = length(p);
	float rays = abs(sin(a * 5.0 + sin(a * 2.0 + r * 13.0) * 0.9));
	float crack = smoothstep(0.05, 0.0, rays) * smoothstep(0.7, 0.03, r);
	float zig = 0.5 + 0.03 * (abs(fract(UV.y * 6.0) - 0.5) * 4.0 - 1.0);
	float split = smoothstep(0.012, 0.0, abs(UV.x - zig));
	ALBEDO = mix(vec3(0.92), vec3(0.0), split);
	ALPHA = clamp(crack * 0.9 + split, 0.0, 1.0);
}
"""
## V2.3: the radar on your hand in the Backrooms: you in the middle, the way
## you look is up, and the thing a red blip (it beats faster the closer it is)
const RADAR_RANGE := 24.0
const RADAR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;
uniform vec2 blip = vec2(0.0, 0.5);
uniform float near = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	vec3 c = vec3(0.01, 0.09, 0.04);
	float rings = smoothstep(0.025, 0.0, abs(r - 0.33)) + smoothstep(0.025, 0.0, abs(r - 0.66));
	float crs = smoothstep(0.015, 0.0, abs(p.x)) + smoothstep(0.015, 0.0, abs(p.y));
	c += vec3(0.05, 0.35, 0.12) * clamp(rings + crs * 0.6, 0.0, 1.0);
	float a = atan(p.x, p.y);
	float sw = fract(a / 6.2831853 - TIME * 0.6);
	c += vec3(0.08, 0.55, 0.2) * pow(1.0 - sw, 8.0) * 0.7;
	float d = length(p - blip);
	float beat = 0.55 + 0.45 * sin(TIME * (5.0 + near * 16.0));
	c = mix(c, vec3(1.0, 0.12, 0.08), smoothstep(0.13, 0.07, d) * beat);
	c = mix(c, vec3(0.95), smoothstep(0.07, 0.035, r));
	c = mix(c, vec3(0.3, 0.95, 0.45), smoothstep(0.92, 0.97, r));
	ALBEDO = c;
}
"""
## its wide white grin
const GRIN_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float lo = -0.8 + 0.7 * p.x * p.x;
	float hi = 0.1 + 0.6 * p.x * p.x;
	if (abs(p.x) > 0.95 || p.y < lo || p.y > hi) {
		discard;
	}
	float gap = step(0.86, fract(p.x * 4.5 + 0.5)) + smoothstep(0.03, 0.0, abs(p.y - (lo + hi) * 0.5));
	ALBEDO = mix(vec3(0.96, 0.95, 0.88), vec3(0.05), clamp(gap, 0.0, 1.0));
}
"""

var main
var player: VRPlayer
var level: Level
## 1 in 10 (the self-test changes it)
var chance := CHANCE
## (self-test) the next glowshroom gives this dream
var force := false
## (V2.8.0) started from the Developer menu: being caught can't curse you
## (you just wake up)
var dev_trip := false
var active := false
## caught: saved forever
var cursed := false
var t := 0.0
## "in", "broken", "xmas", "fall", "back", "caught", "wake"
var phase := ""
var phase_t := 0.0
var away := false
var saved_rig := Vector3.ZERO
var saved_yaw := 0.0
var saved_desk := Vector3.ZERO
var saved_body := Vector3.ZERO
var saved_sph := PackedVector3Array()
## what the broken world took over, to give back after
var saved := {}
var broken_on := false
var xmas_on := false
var board_halves: Array = []
var sb_crack: MeshInstance3D
var red_sun: Node3D
var flakes: MultiMeshInstance3D
var sound_saved := {}
var muted := false
## the Backrooms: walls (east of a cell / south of a cell), the room, its solid
## parts (made once and reused), the start and the thing
var east := PackedByteArray()
var south := PackedByteArray()
var back: Node3D
var back_cols := PackedInt32Array()
var used_cols := 0
var start_cell := Vector2i.ZERO
var monster: Node3D
var mon_pos := Vector3.ZERO
var mon_speed := SPEED
var mon_next := Vector2i.ZERO
## (self-test) it stays where it is
var mon_frozen := false
## the screen: the fade (black), and DEATH's line
var fade := 0.0
var fade_ball: MeshInstance3D
var fade_mat: StandardMaterial3D
var notif: Label3D
var hum: AudioStreamPlayer
var music: AudioStreamPlayer
var scream: AudioStreamPlayer
var broken_hum: AudioStreamPlayer
var clock := 0.0
var curse_fade := 0.0
## the radar on your left hand, its look, and how far the thing is
var radar: MeshInstance3D
var radar_mat: ShaderMaterial
## (the same, drawn over your arm when nothing solid is in the way, like the watch)
var radar_top_mat: ShaderMaterial
var radar_label: Label3D
var radar_watch_was := false


func setup(p_main) -> void:
	main = p_main
	player = main.player
	level = main.level
	fade_mat = Level.unshaded(Color(0, 0, 0, 0))
	fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fade_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	fade_mat.no_depth_test = true
	fade_mat.render_priority = 126
	fade_ball = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.24
	sm.height = 0.48
	sm.radial_segments = 24
	sm.rings = 12
	fade_ball.mesh = sm
	fade_ball.material_override = fade_mat
	fade_ball.layers = Mirror.EYES_ONLY
	fade_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fade_ball.visible = false
	main.camera.add_child(fade_ball)
	notif = Label3D.new()
	notif.font = main.fonts["bold"]
	notif.font_size = 64
	notif.pixel_size = 0.0009
	notif.text = NOTIF
	notif.modulate = Color("#ff2a2a")
	notif.outline_size = 14
	notif.outline_modulate = Color(0, 0, 0, 0.95)
	notif.no_depth_test = true
	notif.render_priority = 127
	notif.layers = Mirror.EYES_ONLY
	notif.position = Vector3(0, 0.14, -0.62)
	notif.visible = false
	main.camera.add_child(notif)
	_build_radar()
	hum = _sound(AMBIENCE, -4.0, true)
	music = _sound(XMAS_REV, -12.0, true)
	scream = _sound(SCREAM, 0.0, false)
	broken_hum = _sound(BROKEN_HUM, -6.0, true)
	cursed = is_cursed(main.profile)
	if cursed:
		_apply_curse()


func _sound(path: String, db: float, loop: bool) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	# (what plays on and on is background, the rest are sounds)
	p.bus = "Music" if loop else "Sfx"
	var s := MissingSound.of(path)
	p.stream = Sfx.looped(s) if loop and s else s
	p.volume_db = db
	add_child(p)
	return p


## Was DEATH saved on this game?
static func is_cursed(profile: ConfigFile) -> bool:
	return bool(profile.get_value("death", "cursed", false))


## While the dream (or DEATH) has the sky, the day and night leave it alone.
func owns_sky() -> bool:
	return cursed or broken_on or xmas_on


## While the dream lasts or after DEATH: no VENTS button, no OG stand.
func blocks_world() -> bool:
	return active or cursed


# ================================================================ starting

func _can_dream() -> bool:
	var tut = main.tutorial
	return not main.wardrobe.active and not (tut != null and tut.active) and not main.hollow.active \
		and not (main.vents != null and main.vents.hidden()) and not player.room_mode


## Does a roll (0 to 1) give this dream? (1 in 10)
func rolls(r: float) -> bool:
	return r < chance


## A glowshroom was eaten: 1 in 10, this dream instead of the usual trip.
func maybe_start() -> bool:
	if active or cursed or not _can_dream():
		return false
	if not force and not rolls(randf()):
		return false
	force = false
	start()
	return true


## (V2.8.0) The Developer menu's TELEPORT TO DREAM ERROR WORLD: the dream
## straight away, as a dev trip (caught: you wake up, no curse).
func dev_start() -> bool:
	if active or cursed or not _can_dream():
		return false
	dev_trip = true
	start()
	return true


func start() -> void:
	if main.horror:
		main.horror.release()
	active = true
	t = 0.0
	phase = "in"
	phase_t = 0.0
	main.ropes._let_go_all(false)
	main.sfx._play2d("whoosh", 0.6, 0.5)
	print("DEATH dream")


# ============================================================ every frame

func update(dt: float, now: float) -> void:
	clock = now
	if cursed:
		# coming round into DEATH
		if curse_fade > 0.0:
			curse_fade = maxf(0.0, curse_fade - dt / 1.2)
			fade = curse_fade
		_apply_fade()
		return
	if not active:
		return
	t += dt
	phase_t += dt
	match phase:
		"in":
			fade = minf(1.0, phase_t / FADE)
			if phase_t >= FADE:
				_go_broken()
				_phase("broken")
		"broken":
			fade = maxf(0.0, 1.0 - phase_t / FADE)
			if t >= XMAS_AT:
				_xmas(true)
				_phase("xmas")
		"xmas":
			fade = 0.0
			if t >= FALL_AT:
				_start_fall()
				_phase("fall")
		"fall":
			fade = clampf(phase_t / FALL_TIME, 0.0, 1.0)
			if phase_t >= FALL_TIME:
				_land()
				_phase("back")
		"back":
			fade = maxf(0.0, 1.0 - phase_t / FADE)
			if _monster_step(dt):
				_caught()
			elif t >= LENGTH:
				_phase("wake")
		"caught":
			fade = clampf((phase_t - SCARE) / 0.5, 0.0, 1.0)
			if phase_t >= CURSE_AT:
				if dev_trip:
					# (a dev trip: no curse, you just wake up, from the black)
					scream.stop()
					_phase("wake")
					phase_t = FADE
				else:
					_curse()
					return
		"wake":
			if phase_t < FADE:
				fade = phase_t / FADE
			else:
				if away:
					_wake_up()
				fade = maxf(0.0, 1.0 - (phase_t - FADE) / FADE)
				if phase_t >= FADE * 2.0:
					active = false
					phase = ""
					fade = 0.0
					dev_trip = false
	if away:
		# your body stays where you were (you can still be tagged or melted)
		player.body_pos = saved_body
		player.sph_pos = saved_sph.duplicate()
	if red_sun:
		red_sun.global_position = main.camera.global_position + SUN_DIR.normalized() * 300.0
	_radar_step()
	_apply_fade()


func _phase(p: String) -> void:
	phase = p
	phase_t = 0.0


## The radar, on the back of your left wrist (over the watch).
func _build_radar() -> void:
	radar = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.1, 0.1)
	radar.mesh = q
	radar_mat = _shader_mat(RADAR_SHADER)
	radar_mat.render_priority = 95
	radar_top_mat = _shader_mat(RADAR_SHADER.replace("depth_draw_never;", "depth_draw_never, depth_test_disabled;"))
	radar_top_mat.render_priority = 95
	radar.material_override = radar_mat
	radar.transform = GameUI.WRIST_LOCAL * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.004))
	radar.layers = Mirror.EYES_ONLY
	radar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	radar.visible = false
	player.hands[0].node.add_child(radar)
	radar_label = Label3D.new()
	radar_label.font = main.fonts["bold"]
	radar_label.font_size = 64
	radar_label.pixel_size = 0.00034
	radar_label.outline_size = 10
	radar_label.outline_modulate = Color(0, 0, 0, 0.9)
	radar_label.position = Vector3(0, -0.06, 0.001)
	radar_label.render_priority = 96
	radar_label.layers = Mirror.EYES_ONLY
	radar.add_child(radar_label)


## In the Backrooms: where the thing is (from the way you look) and how far.
func _radar_step() -> void:
	var on := phase == "back" and monster != null
	if on != radar.visible:
		radar.visible = on
		# (it takes the watch's place while it's on)
		if on:
			radar_watch_was = main.ui.hide_watch
			main.ui.hide_watch = true
		else:
			main.ui.hide_watch = radar_watch_was
	if not on:
		return
	var top: bool = player.phys.segment_clear(player.near, main.camera.global_position, radar.global_position, 0.005, 0.05)
	var want: ShaderMaterial = radar_top_mat if top else radar_mat
	if radar.material_override != want:
		radar.material_override = want
	radar_label.no_depth_test = top
	var me := player.head
	var rel := Vector3(mon_pos.x - me.x, 0, mon_pos.z - me.z)
	var f := player.head_basis * Vector3(0, 0, -1)
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	var right := Vector3(-f.z, 0, f.x)
	var b := Vector2(rel.dot(right), rel.dot(f)) / RADAR_RANGE
	if b.length() > 0.92:
		b = b.normalized() * 0.92
	var dist := rel.length()
	for m in [radar_mat, radar_top_mat]:
		(m as ShaderMaterial).set_shader_parameter("blip", b)
		(m as ShaderMaterial).set_shader_parameter("near", clampf(1.0 - dist / RADAR_RANGE, 0.0, 1.0))
	radar_label.text = "%d m" % int(round(dist))
	radar_label.modulate = Color("#ff4d4d") if dist < 6.0 else (Color("#ffd43b") if dist < 12.0 else Color("#69db7c"))


func _apply_fade() -> void:
	fade_ball.visible = fade > 0.0
	fade_mat.albedo_color.a = fade


## Everyone else sees you where you were (moving your head and hands like you).
func home_xform() -> Transform3D:
	var here := Transform3D(player.rig_basis, player.rig_pos)
	return Transform3D(Basis(Vector3.UP, saved_yaw), saved_rig) * here.affine_inverse()


## Your head here, facing that way (works for VR and a computer).
func _put(head_at: Vector3, face: Vector3) -> void:
	main.vents._move_to(head_at, face)
	player.hist_n = 0


# ======================================================== the broken world

func _go_broken() -> void:
	away = true
	saved_rig = player.rig_pos
	saved_yaw = player.yaw
	saved_desk = player.desk_body
	saved_body = player.body_pos
	saved_sph = player.sph_pos.duplicate()
	_broken_look(true)
	_put(level.spawn, Vector3(0, 0, -1))
	_pause_music(true)
	broken_hum.play()


static func _shader_mat(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = code
	m.shader = sh
	return m


func _node(n: String) -> MeshInstance3D:
	return level.get_node(n) as MeshInstance3D if level.has_node(n) else null


## The broken Shroom world (only while the dream lasts): black sky and a red
## sun, everything dead and gray, the boards and the mirror broken, the
## console saying ERROR, no bots, no glowshrooms.
func _broken_look(on: bool) -> void:
	if on == broken_on:
		return
	broken_on = on
	level.dead_extras(on)
	var env: Environment = level.env
	if on:
		saved = {"fog_begin": env.fog_depth_begin, "fog_end": env.fog_depth_end, "sky": level.sky.visible,
			"sun_xf": level.sun.global_transform, "lava": level.lava.visible, "mats": {}, "bots": [],
			"shrooms": main.glowshrooms.visible, "snow": level.snowfall != null and level.snowfall.visible}
		for n in ["world_solid", "world_cloud", "world_hardcloud", "world_glow"]:
			var mi := _node(n)
			if mi:
				saved["mats"][n] = mi.material_override
		var gray := _shader_mat(Level.GRAY_SHADER)
		for n in ["world_solid", "world_cloud", "world_hardcloud"]:
			var mi := _node(n)
			if mi:
				mi.material_override = gray
		var glow := _node("world_glow")
		if glow:
			glow.material_override = _shader_mat(Level.RED_GLOW_SHADER)
		_dark_sky()
		for b in main.bots:
			saved["bots"].append((b as Node3D).visible)
			(b as Node3D).visible = false
		main.glowshrooms.visible = false
		if level.snowfall:
			level.snowfall.visible = false
		_break_boards(true)
	else:
		for n in saved["mats"]:
			var mi := _node(n)
			if mi:
				mi.material_override = saved["mats"][n]
		env.fog_depth_begin = saved["fog_begin"]
		env.fog_depth_end = saved["fog_end"]
		level.sky.visible = saved["sky"]
		level.sun.global_transform = saved["sun_xf"]
		level.lava.visible = saved["lava"]
		level.set_night(level.night)
		if red_sun:
			red_sun.queue_free()
			red_sun = null
		var bots: Array = saved["bots"]
		for i in range(mini(bots.size(), main.bots.size())):
			(main.bots[i] as Node3D).visible = bots[i]
		main.glowshrooms.visible = saved["shrooms"]
		if level.snowfall:
			level.snowfall.visible = saved["snow"]
		_break_boards(false)


## Black sky, black fog close in, a dim red sun (like the Hollow One's world).
func _dark_sky() -> void:
	var env: Environment = level.env
	level.sky.visible = false
	env.background_color = Color.BLACK
	env.fog_light_color = Color.BLACK
	env.fog_depth_begin = 12.0
	env.fog_depth_end = 85.0
	env.ambient_light_color = Color(0.6, 0.6, 0.66)
	env.ambient_light_energy = 0.45
	level.sun.global_transform = Transform3D(Basis.looking_at(-SUN_DIR.normalized(), Vector3.UP), Vector3.ZERO)
	level.sun.light_color = Color(1.0, 0.16, 0.1)
	level.sun.light_energy = 0.55
	level.sky_fill.light_energy = 0.04
	level.ground_fill.light_energy = 0.0
	Level.set_lamps(0.0)
	level.sea_mat.albedo_color = Color.BLACK
	level.fireflies.visible = false
	level.lava.visible = false
	red_sun = Node3D.new()
	level.add_child(red_sun)
	for layer in [[24.0, Color(1.0, 0.1, 0.06), 1.0], [40.0, Color(0.7, 0.02, 0.02), 0.28]]:
		var disc := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = layer[0]
		s.height = layer[0] * 2.0
		disc.mesh = s
		var m := Level.unshaded(layer[1])
		m.disable_fog = true
		if layer[2] < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = layer[2]
		disc.material_override = m
		red_sun.add_child(disc)
	red_sun.global_position = main.camera.global_position + SUN_DIR.normalized() * 300.0


## The scoreboard snapped in half (the halves hang apart), the SERVERS board
## cracked and leaning (no going online), the console saying ERROR, the mirror
## cracked and crooked. (on: false puts it all back.)
func _break_boards(on: bool) -> void:
	var ui: GameUI = main.ui
	var bm: MeshInstance3D = ui.board_mesh
	var sb: ServerBoard = main.server_board
	var mirror: Mirror = main.spawn_mirror
	for h in board_halves:
		(h as Node).queue_free()
	board_halves.clear()
	if sb_crack:
		sb_crack.queue_free()
		sb_crack = null
	if on:
		saved["error_mode"] = ui.error_mode
		saved["sb_xf"] = sb.transform
		saved["mirror_xf"] = mirror.transform
		saved["mirror_mat"] = mirror.glass.material_override
		saved["mirror_on"] = mirror.enabled
		if bm:
			bm.visible = false
			var size: Vector2 = (bm.mesh as QuadMesh).size
			# [side, how it hangs: turn, drop, out]
			for half in [[0.0, -0.07, -0.05, 0.0], [1.0, 0.2, -0.16, 0.05]]:
				var q := MeshInstance3D.new()
				var qm := QuadMesh.new()
				qm.size = Vector2(size.x * 0.56, size.y)
				q.mesh = qm
				var mat := _shader_mat(HALF_SHADER)
				mat.set_shader_parameter("tex", ui.board_vp.get_texture())
				mat.set_shader_parameter("side", half[0])
				q.material_override = mat
				var cx: float = (-0.22 if half[0] < 0.5 else 0.22) * size.x
				# turned about its outer corner, as if it snapped and sagged
				var pivot := Vector3((-0.5 if half[0] < 0.5 else 0.5) * size.x, size.y * 0.5, 0)
				var off := Transform3D(Basis.IDENTITY, pivot) * Transform3D(Basis(Vector3.BACK, half[1]), Vector3.ZERO) \
					* Transform3D(Basis.IDENTITY, Vector3(cx, 0, 0) - pivot)
				q.transform = bm.transform * Transform3D(Basis.IDENTITY, Vector3(0, half[2], half[3])) * off
				bm.get_parent().add_child(q)
				board_halves.append(q)
		ui.error_mode = true
		sb.broken = true
		sb.transform = sb.transform * Transform3D(Basis(Vector3.BACK, 0.22), Vector3(0.06, -0.08, 0))
		sb_crack = MeshInstance3D.new()
		var cq := QuadMesh.new()
		cq.size = Vector2(ServerBoard.W, ServerBoard.H)
		sb_crack.mesh = cq
		var cm := _shader_mat(CRACKS_SHADER)
		cm.render_priority = 2
		sb_crack.material_override = cm
		sb_crack.position = Vector3(0, 0, 0.012)
		sb.face.add_child(sb_crack)
		mirror.enabled = false
		mirror.glass.material_override = _shader_mat(Mirror.CRACK_SHADER)
		mirror.transform = mirror.transform * Transform3D(Basis(Vector3.BACK, -0.14), Vector3.ZERO)
	else:
		if bm:
			bm.visible = true
		ui.error_mode = bool(saved.get("error_mode", false))
		sb.broken = false
		if saved.has("sb_xf"):
			sb.transform = saved["sb_xf"]
		if saved.has("mirror_xf"):
			mirror.transform = saved["mirror_xf"]
			mirror.glass.material_override = saved["mirror_mat"]
			mirror.enabled = saved["mirror_on"]
	ui.labels_dirty = true
	ui.dirty = true
	sb.refresh()


## Christmas, reversed: snow on everything, but black; the flakes fall up;
## Jingle Bells backwards. (on: false takes it away.)
func _xmas(on: bool) -> void:
	if on == xmas_on:
		return
	xmas_on = on
	if on:
		var code: String = (Level.SNOW_WORLD_SHADER % [Level.SNOW_FN, Level.DETAIL_FN]).replace(
			"ALBEDO = c;", "ALBEDO = vec3(1.0) - clamp(c, vec3(0.0), vec3(1.0));")
		var sm := _shader_mat(code)
		sm.set_shader_parameter("detail", level.detail_tex)
		var solid := _node("world_solid")
		if solid:
			solid.material_override = sm
		# the black sky turned around: pale
		level.env.background_color = Color("#d9dde5")
		level.env.fog_light_color = Color("#d9dde5")
		flakes = MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		mm.mesh = q
		mm.instance_count = 360
		var rng := RandomNumberGenerator.new()
		rng.seed = 5221
		for i in range(mm.instance_count):
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
		flakes.multimesh = mm
		var fm := _shader_mat(Level.SNOWFALL_SHADER.replace("-t * (0.9", "t * (0.9").replace("ALBEDO = vec3(1.0);", "ALBEDO = vec3(0.0);"))
		fm.render_priority = 10
		flakes.material_override = fm
		flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flakes.extra_cull_margin = 16384.0
		level.add_child(flakes)
		broken_hum.stop()
		music.play()
	else:
		if flakes:
			flakes.queue_free()
			flakes = null
		music.stop()
		# (the broken look puts the world's own look back)
		if broken_on:
			var solid := _node("world_solid")
			if solid:
				solid.material_override = _shader_mat(Level.GRAY_SHADER)


## The music and the wind paused (and back).
func _pause_music(on: bool) -> void:
	var sfx: Sfx = main.sfx
	if sfx.wind:
		sfx.wind.stream_paused = on


## Only the Backrooms' hum: every other sound off (and back).
func _mute(on: bool) -> void:
	if on == muted:
		return
	muted = on
	var sfx: Sfx = main.sfx
	if on:
		sound_saved = {"enabled": sfx.enabled}
		sfx.enabled = false
		if sfx.rush:
			sfx.rush.stream_paused = true
		_pause_music(true)
	else:
		sfx.enabled = bool(sound_saved.get("enabled", true))
		if sfx.rush:
			sfx.rush.stream_paused = false


# ============================================================ the Backrooms

## The ground goes: you fall (into the Backrooms).
func _start_fall() -> void:
	_build_backrooms()
	# nothing on the island holds you up now
	player.phys_only = back_cols.slice(0, used_cols)
	player.vel = Vector3(0, -2.0, 0)
	music.stop()
	main.sfx._play2d("whoosh", 0.8, 0.55)


func _land() -> void:
	_xmas(false)
	_broken_look(false)
	_mute(true)
	hum.play()
	# face an open way out of the cell you land in
	var face := Vector3(0, 0, -1)
	for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		if _passable(start_cell, start_cell + d):
			face = Vector3(d.x, 0, d.y)
			break
	_put(cell_pos(start_cell) + Vector3(0, 1.3, 0), face)
	player.vel = Vector3.ZERO


func _idx(c: Vector2i) -> int:
	return c.x + c.y * GRID


func _inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < GRID and c.y < GRID


## The middle of a cell, on the floor.
func cell_pos(c: Vector2i) -> Vector3:
	var half := GRID * CELL * 0.5
	return BACK_AT + Vector3((c.x + 0.5) * CELL - half, 0, (c.y + 0.5) * CELL - half)


func cell_of(p: Vector3) -> Vector2i:
	var half := GRID * CELL * 0.5
	return Vector2i(clampi(int(floor((p.x - BACK_AT.x + half) / CELL)), 0, GRID - 1),
		clampi(int(floor((p.z - BACK_AT.z + half) / CELL)), 0, GRID - 1))


func _open(a: Vector2i, b: Vector2i) -> void:
	if b.x == a.x + 1:
		east[_idx(a)] = 0
	elif b.x == a.x - 1:
		east[_idx(b)] = 0
	elif b.y == a.y + 1:
		south[_idx(a)] = 0
	elif b.y == a.y - 1:
		south[_idx(b)] = 0


## Can you walk straight from one cell to the next (no wall between)?
func _passable(a: Vector2i, b: Vector2i) -> bool:
	if not _inside(a) or not _inside(b):
		return false
	if b.x == a.x + 1 and b.y == a.y:
		return east[_idx(a)] == 0
	if b.x == a.x - 1 and b.y == a.y:
		return east[_idx(b)] == 0
	if b.y == a.y + 1 and b.x == a.x:
		return south[_idx(a)] == 0
	if b.y == a.y - 1 and b.x == a.x:
		return south[_idx(b)] == 0
	return false


## Halls that wind about (a maze), with walls knocked through here and there so
## there's more than one way round.
func _make_maze(rng: RandomNumberGenerator) -> void:
	east.resize(GRID * GRID)
	east.fill(1)
	south.resize(GRID * GRID)
	south.fill(1)
	var seen := PackedByteArray()
	seen.resize(GRID * GRID)
	var stack: Array[Vector2i] = [Vector2i(0, 0)]
	seen[0] = 1
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not stack.is_empty():
		var c: Vector2i = stack.back()
		var opts: Array[Vector2i] = []
		for d in dirs:
			var n: Vector2i = c + d
			if _inside(n) and seen[_idx(n)] == 0:
				opts.append(n)
		if opts.is_empty():
			stack.pop_back()
			continue
		var n: Vector2i = opts[rng.randi() % opts.size()]
		_open(c, n)
		seen[_idx(n)] = 1
		stack.append(n)
	for k in range(GRID * GRID / 3):
		var c := Vector2i(rng.randi() % GRID, rng.randi() % GRID)
		var n: Vector2i = c + (Vector2i(1, 0) if rng.randi() % 2 == 0 else Vector2i(0, 1))
		if _inside(n):
			_open(c, n)


## How far every cell is from one (in steps through the halls).
func _steps_from(from: Vector2i) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(GRID * GRID)
	dist.fill(-1)
	dist[_idx(from)] = 0
	var q: Array[Vector2i] = [from]
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if _passable(c, n) and dist[_idx(n)] < 0:
				dist[_idx(n)] = dist[_idx(c)] + 1
				q.append(n)
	return dist


## The next cell on the way from one cell to another.
func _next_step(from: Vector2i, to: Vector2i) -> Vector2i:
	if from == to:
		return to
	var dist := _steps_from(to)
	var best := from
	var bd := dist[_idx(from)]
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = from + d
		if _passable(from, n) and dist[_idx(n)] >= 0 and (bd < 0 or dist[_idx(n)] < bd):
			bd = dist[_idx(n)]
			best = n
	return best


func _wall_x(bx: int, j: int) -> bool:
	return bx == 0 or bx == GRID or east[(bx - 1) + j * GRID] == 1


func _wall_z(i: int, bz: int) -> bool:
	return bz == 0 or bz == GRID or south[i + (bz - 1) * GRID] == 1


static func _st_box(st: SurfaceTool, c: Vector3, s: Vector3) -> void:
	var h := s * 0.5
	for ax in range(3):
		for sg in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = h[(ax + 2) % 3]
			var fc: Vector3 = c + n * h[ax]
			var p := [fc - u - v, fc + u - v, fc + u + v, fc - u + v]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(n)
				st.add_vertex(p[k])


func _hall_mat(col: Color, stripes: float, glow: float) -> ShaderMaterial:
	var m := _shader_mat(Glowshrooms.HALL_SHADER)
	m.set_shader_parameter("base", col)
	m.set_shader_parameter("stripes", stripes)
	m.set_shader_parameter("glow", glow)
	return m


## The Backrooms (made as you fall in, gone when you leave): yellow walls,
## damp carpet, buzzing lights in the ceiling (a few dead), and the thing, as
## far from you as the halls go.
func _build_backrooms() -> void:
	_teardown_backrooms()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_make_maze(rng)
	back = Node3D.new()
	back.name = "Backrooms"
	back.top_level = true
	add_child(back)
	back.global_position = BACK_AT
	var size := GRID * CELL
	var half := size * 0.5
	var walls := []
	for bx in range(GRID + 1):
		var j := 0
		while j < GRID:
			if not _wall_x(bx, j):
				j += 1
				continue
			var j0 := j
			while j < GRID and _wall_x(bx, j):
				j += 1
			walls.append([Vector3(-half + bx * CELL, WALL_H * 0.5, -half + (j0 + j) * CELL * 0.5), Vector3(WALL_T, WALL_H, (j - j0) * CELL + WALL_T)])
	for bz in range(GRID + 1):
		var i := 0
		while i < GRID:
			if not _wall_z(i, bz):
				i += 1
				continue
			var i0 := i
			while i < GRID and _wall_z(i, bz):
				i += 1
			walls.append([Vector3(-half + (i0 + i) * CELL * 0.5, WALL_H * 0.5, -half + bz * CELL), Vector3((i - i0) * CELL + WALL_T, WALL_H, WALL_T)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for w in walls:
		_st_box(st, w[0], w[1])
	var wm := MeshInstance3D.new()
	wm.mesh = st.commit()
	wm.material_override = _hall_mat(WALL, 1.0, 0.0)
	back.add_child(wm)
	var floor_box := [Vector3(0, -0.1, 0), Vector3(size + 0.4, 0.2, size + 0.4)]
	var roof_box := [Vector3(0, WALL_H + 0.1, 0), Vector3(size + 0.4, 0.2, size + 0.4)]
	for part in [[floor_box, CARPET], [roof_box, CEILING]]:
		var mi := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = part[0][1]
		mi.mesh = bx
		mi.position = part[0][0]
		mi.material_override = _hall_mat(part[1], 0.0, 0.0)
		back.add_child(mi)
	# the lights: a panel over most cells
	var lights := MultiMeshInstance3D.new()
	var lmm := MultiMesh.new()
	lmm.transform_format = MultiMesh.TRANSFORM_3D
	var lb := BoxMesh.new()
	lb.size = Vector3(1.1, 0.03, 0.55)
	lmm.mesh = lb
	var spots := []
	for j in range(GRID):
		for i in range(GRID):
			if rng.randf() > 0.15:
				spots.append(cell_pos(Vector2i(i, j)) - BACK_AT + Vector3(0, WALL_H - 0.016, 0))
	lmm.instance_count = spots.size()
	for k in range(spots.size()):
		lmm.set_instance_transform(k, Transform3D(Basis.IDENTITY, spots[k]))
	lights.multimesh = lmm
	lights.material_override = _hall_mat(Color(0.9, 0.88, 0.7), 0.0, 1.0)
	back.add_child(lights)
	# solid: the walls, the floor and the roof (made once, put back after)
	var ph: Phys = level.phys
	var all := walls + [floor_box, roof_box]
	for k in range(all.size()):
		var c: Vector3 = BACK_AT + (all[k][0] as Vector3)
		var hs: Vector3 = (all[k][1] as Vector3) * 0.5
		if k < back_cols.size():
			ph.set_box(back_cols[k], c, hs, Basis.IDENTITY)
		else:
			back_cols.append(ph.add_box(c, hs, Basis.IDENTITY, "stone"))
	for k in range(all.size(), back_cols.size()):
		ph.park(back_cols[k])
	used_cols = all.size()
	# you land somewhere; it waits as far away as the halls go
	start_cell = Vector2i(rng.randi() % GRID, rng.randi() % GRID)
	var dist := _steps_from(start_cell)
	var far := start_cell
	for k in range(GRID * GRID):
		if dist[k] > dist[_idx(far)]:
			far = Vector2i(k % GRID, k / GRID)
	monster = _make_monster()
	back.add_child(monster)
	mon_pos = cell_pos(far)
	monster.global_position = mon_pos
	mon_next = far
	mon_speed = SPEED


func _teardown_backrooms() -> void:
	if back:
		back.queue_free()
		back = null
		monster = null
	var ph: Phys = level.phys
	for i in back_cols:
		ph.park(i)
	player.phys_only = PackedInt32Array()


## Tall, thin and black, with long arms, white eyes and a wide white grin.
func _make_monster() -> Node3D:
	var m := Node3D.new()
	m.name = "Thing"
	var black := Level.unshaded(Color("#050505"))
	var white := Level.unshaded(Color("#f4f1e6"))
	var add := func(mesh: Mesh, pos: Vector3, rot: Vector3, mat: Material) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = pos
		mi.rotation = rot
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.add_child(mi)
	var body := CapsuleMesh.new()
	body.radius = 0.2
	body.height = 1.3
	add.call(body, Vector3(0, 1.35, 0), Vector3.ZERO, black)
	var head := SphereMesh.new()
	head.radius = 0.24
	head.height = 0.5
	add.call(head, Vector3(0, 2.15, 0), Vector3.ZERO, black)
	for sx in [-1.0, 1.0]:
		var leg := CylinderMesh.new()
		leg.top_radius = 0.05
		leg.bottom_radius = 0.04
		leg.height = 0.9
		add.call(leg, Vector3(sx * 0.1, 0.45, 0), Vector3.ZERO, black)
		var arm := CylinderMesh.new()
		arm.top_radius = 0.045
		arm.bottom_radius = 0.03
		arm.height = 1.3
		add.call(arm, Vector3(sx * 0.29, 1.25, 0.04), Vector3(0, 0, sx * 0.13), black)
		var eye := SphereMesh.new()
		eye.radius = 0.042
		eye.height = 0.084
		add.call(eye, Vector3(sx * 0.085, 2.21, 0.2), Vector3.ZERO, white)
	var grin := QuadMesh.new()
	grin.size = Vector2(0.3, 0.13)
	add.call(grin, Vector3(0, 2.06, 0.225), Vector3.ZERO, _shader_mat(GRIN_SHADER))
	return m


## It comes for you through the halls (faster and faster). True: caught.
func _monster_step(dt: float) -> bool:
	if monster == null:
		return false
	var me := player.head
	if phase_t >= GRACE and not mon_frozen:
		mon_speed += SPEED_UP * dt
		var mc := cell_of(mon_pos)
		var pc := cell_of(me)
		var target := Vector3(me.x, BACK_AT.y, me.z)
		if mc != pc:
			# from the middle of one hall to the middle of the next (so it never
			# cuts through a wall), choosing the way to you each time
			var mid := cell_pos(mon_next)
			var there := Vector2(mon_pos.x - mid.x, mon_pos.z - mid.z).length() < 0.25
			if there or (mon_next != mc and not _passable(mc, mon_next)):
				mon_next = _next_step(mc, pc)
			target = cell_pos(mon_next)
		var flat := Vector3(target.x - mon_pos.x, 0, target.z - mon_pos.z)
		var d := flat.length()
		if d > 0.001:
			mon_pos += flat / d * minf(mon_speed * dt, d)
	monster.global_position = mon_pos + Vector3(0, absf(sin(clock * 5.0)) * 0.05, 0)
	var look := Vector3(me.x - mon_pos.x, 0, me.z - mon_pos.z)
	if look.length() > 0.01:
		monster.rotation.y = atan2(look.x, look.z)
	return look.length() < CATCH and absf(me.y - BACK_AT.y) < 3.0


## Caught: its face in yours, a scream, then black.
func _caught() -> void:
	_phase("caught")
	hum.stop()
	scream.play()
	var f := player.head_basis * Vector3(0, 0, -1)
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	mon_pos = player.head + f * 0.45 - Vector3(0, 2.15, 0)
	monster.global_position = mon_pos
	monster.rotation.y = atan2(-f.x, -f.z)
	print("Caught in the Backrooms")


## Not caught by 1:15: you wake up where you ate the glowshroom.
func _wake_up() -> void:
	_teardown_backrooms()
	_xmas(false)
	_broken_look(false)
	_mute(false)
	hum.stop()
	music.stop()
	broken_hum.stop()
	_pause_music(false)
	away = false
	player.room_mode = false
	player.pinned = false
	player.yaw = saved_yaw
	player.rig_basis = Basis(Vector3.UP, saved_yaw)
	player.rig_pos = saved_rig
	player.desk_body = saved_desk
	player.vel = Vector3.ZERO
	player.hist_n = 0
	player.reset_hands()
	main.ui.toast("You woke up", Color("#cbb8f0"))


# ================================================================== DEATH

## Caught: you come back into the game, but the map is broken for good and
## you're in DEATH (saved: it never goes away).
func _curse() -> void:
	cursed = true
	main.profile.set_value("death", "cursed", true)
	main.profile.save(main.profile_path)
	if main.online:
		main.online.hurry()
	print(NOTIF)
	_teardown_backrooms()
	_xmas(false)
	_broken_look(false)
	_mute(false)
	hum.stop()
	music.stop()
	broken_hum.stop()
	_pause_music(false)
	away = false
	active = false
	phase = ""
	if main.net.in_room():
		main.net.leave("")
	_apply_curse()
	_put(level.spawn, Vector3(0, 0, -1))
	player.vel = Vector3.ZERO
	player.reset_hands()
	curse_fade = 1.0
	fade = 1.0
	_apply_fade()


## The broken map (from now on, every time the game starts): the Shroom world
## dead and gray under a black sky and a red sun, wrecked (fallen trees,
## snapped platforms), the scoreboard snapped in half, the SERVERS board
## broken (no going online), the console saying ERROR, the mirror cracked, no
## bots, ropes, glowshrooms or pickaxe, no VENTS and no OG stand, and "You are
## in: DEATH" on your screen. You can still move around.
func _apply_curse() -> void:
	if main.horror:
		main.horror.release()
	main.game.stop_round(true)
	for b in main.bots:
		b.set_active(false)
	main.mining.visible = false
	main.mining.crashed = true
	if main.mine_island:
		main.mine_island.set_broken()
	main.ropes._let_go_all(false)
	main.ropes.enabled = false
	main.ropes.visible = false
	var gl: Glowshrooms = main.glowshrooms
	if gl.away:
		gl._go_home()
	gl.visible = false
	if gl.music:
		gl.music.stop()
	level.set_error_world(true)
	main.spawn_mirror.set_broken()
	_break_boards(true)
	if main.og_stand:
		main.og_stand._check()
	main.sfx.set_music(MissingSound.of(BROKEN_HUM), -8.0, false)
	notif.visible = true


## (pictures) the dream at one of its moments; where to look from and at.
func debug_view(which: String) -> Array:
	var sp: Vector3 = level.spawn
	var wide := [sp + Vector3(1.0, 0.9, 6.0), sp + Vector3(0.8, -0.5, -3.5)]
	match which:
		"dd_broken", "dd_xmas":
			active = true
			_go_broken()
			if which == "dd_xmas":
				_xmas(true)
			if main.og_stand:
				main.og_stand._check()
			return wide
		"dd_back", "dd_caught":
			active = true
			_build_backrooms()
			var c := start_cell
			var d := Vector2i(0, -1)
			for k in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
				if _passable(c, c + k):
					d = k
					break
			var dir := Vector3(d.x, 0, d.y)
			var from := cell_pos(c) + Vector3(0, 1.45, 0) - dir * 1.1
			if which == "dd_caught":
				mon_pos = from + dir * 0.45 - Vector3(0, 2.15, 0)
				monster.global_position = mon_pos
				monster.rotation.y = atan2(-dir.x, -dir.z)
				return [from, from + dir]
			var n := c + d
			var n2: Vector2i = n + d if _passable(n, n + d) else n
			mon_pos = cell_pos(n2)
			monster.global_position = mon_pos
			monster.rotation.y = atan2(-dir.x, -dir.z)
			return [from, cell_pos(n2) + Vector3(0, 1.5, 0)]
		"dd_cursed":
			cursed = true
			_apply_curse()
			return wide
		"dd_radar":
			# (you're in the Backrooms, looking at the radar on your hand)
			active = true
			_build_backrooms()
			phase = "back"
			phase_t = GRACE
			t = FALL_AT + 2.0
			mon_frozen = true
			saved_rig = player.rig_pos
			saved_yaw = player.yaw
			saved_body = player.body_pos
			saved_sph = player.sph_pos.duplicate()
			away = true
			player.phys_only = back_cols.slice(0, used_cols)
			var c2 := start_cell
			var far2 := c2
			for k in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
				if _passable(c2, c2 + k):
					far2 = c2 + k
					if _passable(far2, far2 + k):
						far2 = far2 + k
					break
			mon_pos = cell_pos(far2)
			monster.global_position = mon_pos
			var at := cell_pos(c2) + Vector3(0, 1.3, 0)
			return [at, at + Vector3(0, 0, -1)]
	return [sp, sp + Vector3(0, 0, -1)]
