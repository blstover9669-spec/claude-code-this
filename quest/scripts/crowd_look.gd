class_name CrowdLook
extends Node3D
## (build 116) How the added bots (Crowd) are drawn: all of them at once, by
## the graphics chip. It gets only a few numbers for each bot (from where to
## where it's going, when it set off and when it's there) and works out the
## rest itself, every frame: where the bot is right now, how high the ground
## is there (CrowdGround's picture), its hops, its arms and hands, its
## blinking. A bot's numbers only change when it goes somewhere else.
##
## Each bot's 12 numbers (the "transform" of its copy of the model):
##   column 1  from (x, y, z)
##   column 2  to (x, y, z)
##   column 3  when it set off, when it's there, which way it faced
##   column 4  its run cycle then, its flags (F_...), and for a bot on the
##             ground map or between move points how high it leaps on the way
##             (otherwise: how high what's under it is, for its shadow)
## and 4 more: its color, and which name it has.
##
## (build 117) However many there are: the ones near you have the whole model,
## the ones farther away a simpler one, and the ones far away are a ball with
## eyes (each kind is drawn in one go). Who's which is looked at all the time,
## some of them each frame; with very many, the simpler ones start nearer.

const DIR := "res://data/crowd/"
const HATS := ["cap", "leaf", "tuft", "antenna", "horns", "bow"]
## the model's parts (UV.x)
const BODY := 0
const EYES := 1
const HAT := 2
const UPPER := 3
const FORE := 4
const ELBOW := 5
const HAND := 6
const RING := 7
const STARS := 8
const SWORD := 9
## the flags
const F_SHOWN := 1
const F_GROUND := 2
const F_IT := 4
const F_SPORES := 8
const F_MONSTER := 16
const F_DIZZY := 32
const F_SWORD := 64
const F_REACH := 128
const F_AIR := 256
const F_SETS_OFF := 512
const F_STOPS := 1024
const F_SWING := 2048
## (build 117) along a way between two move points; and: nobody told it where
## to go next, so it goes back and forth until someone does
const F_RAIL := 4096
const F_BEAT := 8192
## it rests this long at each end then
const REST := 0.2
## up to this near the whole model, up to there the simpler one; and about this
## many of each at most
const NEAR := 9.0
const MID := 26.0
const MOST_NEAR := 56
const MOST_MID := 320
## name tags: as far as this
const NAMES_FAR := 26.0
const HOP := 0.3

const COMMON := """
uniform highp sampler2D ground : filter_nearest, repeat_disable;
uniform highp float now;
const float R = 0.36;
const float HOP = 0.3;
const float REST = 0.2;

highp float rnd(highp float i, highp float s) {
	return fract(sin(i * 12.9898 + s * 78.233) * 43758.5453);
}

// how high the ground is (the map from above, 20 cm a dot)
highp float ground_at(highp vec2 p) {
	highp vec2 g = clamp(p / 0.2 + 127.5, vec2(0.0), vec2(254.999));
	ivec2 i = ivec2(g);
	highp vec2 k = g - vec2(i);
	return mix(mix(texelFetch(ground, i, 0).r, texelFetch(ground, i + ivec2(1, 0), 0).r, k.x),
		mix(texelFetch(ground, i + ivec2(0, 1), 0).r, texelFetch(ground, i + ivec2(1, 1), 0).r, k.x), k.y);
}

struct Fuzz {
	highp vec3 at;
	highp float under;  // how high what it's on is
	highp float face;
	highp float speed;
	highp float rise;
	highp float cycle;
	bool air;
};

// where a bot is now, out of its 12 numbers
Fuzz fuzz(highp mat4 m, int fl, highp float id, highp vec3 eye) {
	highp vec3 a = m[0].xyz;
	highp vec3 b = m[1].xyz;
	highp float t0 = m[2].x;
	highp float t1 = m[2].y;
	highp float f0 = m[2].z;
	highp float dt = max(t1 - t0, 0.001);
	highp vec3 d = b - a;
	highp float len = length(d.xz);
	highp float f1 = len > 0.05 ? atan(d.x, d.z) : f0;
	// how long it's been on its way; nobody said where to next: back again,
	// and so on, with a little rest at each end
	highp float c = max(now - t0, 0.0);
	bool back = false;
	if (c > dt && (fl & 8192) != 0) {
		c = mod(c, 2.0 * (dt + REST));
		f0 = f1 + PI;
		if (c >= dt + REST) {
			c -= dt + REST;
			back = true;
			f0 = f1;
			f1 += PI;
		}
	}
	highp float k = min(c / dt, 1.0);
	bool going = c < dt && len > 0.02;
	float turned = smoothstep(0.0, 1.0, c * 4.5);
	highp float walked = len * k / 0.3;
	if (back) k = 1.0 - k;
	Fuzz f;
	f.at = mix(a, b, k);
	f.speed = going ? len / dt : 0.0;
	f.rise = going ? d.y / dt : 0.0;
	f.cycle = m[3].x + walked;
	f.face = f0 + (mod(f1 - f0 + PI, TAU) - PI) * turned;
	f.air = (fl & 256) != 0;
	f.under = m[3].z;
	if ((fl & 4098) != 0) {
		// no move points: its feet follow the ground, hop by hop (or from one
		// move point to the next: straight, or leaping)
		highp float leap = m[3].z;
		if ((fl & 2) != 0) {
			f.under = ground_at(f.at.xz);
			f.at.y = f.under + R;
		} else {
			f.under = leap > 0.01 ? -100.0 : f.at.y - R;
		}
		if (leap > 0.01) {
			f.at.y += 4.0 * leap * k * (1.0 - k);
			f.rise += going ? 4.0 * leap * (1.0 - 2.0 * k) / dt * (back ? -1.0 : 1.0) : 0.0;
			f.air = going;
		} else {
			highp float tt = 0.46 + 0.08 * rnd(id, 1.0);
			highp float u = fract(now / tt + rnd(id, 2.0));
			highp float amp = going ? HOP : 0.0;
			if ((fl & 512) != 0) amp *= smoothstep(0.0, 0.25, c);
			if ((fl & 1024) != 0) amp *= smoothstep(0.0, 0.25, dt - c);
			f.at.y += 4.0 * amp * u * (1.0 - u);
			f.rise = 4.0 * amp * (1.0 - 2.0 * u) / tt;
		}
	}
	if ((fl & 32) != 0) f.face = f0 + (now - t0) * 9.0;
	// never through your head: round it (you'd see it from the inside)
	highp vec2 off = f.at.xz - eye.xz;
	highp float near = length(off);
	float level = 1.0 - smoothstep(0.7, 1.1, abs(f.at.y - eye.y));
	f.at.xz += off / max(near, 0.01) * max(0.75 - near, 0.0) * level;
	return f;
}
"""

const FUZZ_SHADER := "shader_type spatial;\nrender_mode skip_vertex_transform, diffuse_lambert, specular_disabled;\n" + COMMON + """
uniform vec3 monster : source_color = vec3(1.0);
uniform vec3 monster_glow : source_color = vec3(1.0);
varying vec3 tint;
varying vec3 glow;

vec3 spin(vec3 v, highp float f) {
	highp float s = sin(f);
	highp float c = cos(f);
	return vec3(c * v.x + s * v.z, v.y, c * v.z - s * v.x);
}

vec3 nod(vec3 v, highp float p) {
	highp float s = sin(p);
	highp float c = cos(p);
	return vec3(v.x, c * v.y - s * v.z, s * v.y + c * v.z);
}

// an arm's part: a tube from a to b
void limb(inout highp vec3 v, inout vec3 n, highp vec3 a, highp vec3 b, float thick, float trim) {
	highp vec3 d = b - a;
	highp float l = max(length(d), 0.0001);
	d /= l;
	vec3 x = normalize(cross(d, abs(d.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 z = cross(x, d);
	v = a + d * v.y * max(l - trim, 0.01) + (x * v.x + z * v.z) * thick;
	n = d * n.y + x * n.x + z * n.z;
}

void vertex() {
	int fl = int(MODEL_MATRIX[3].y + 0.5);
	highp float id = INSTANCE_CUSTOM.a;
	int part = int(UV.x + 0.5);
	Fuzz f = fuzz(MODEL_MATRIX, fl, id, INV_VIEW_MATRIX[3].xyz);
	bool it = (fl & 4) != 0;
	bool spores = (fl & 8) != 0;
	bool ghost = (fl & 16) != 0;
	bool dizzy = (fl & 32) != 0;
	bool hide = (fl & 1) == 0
		|| (part == 7 && !(it || spores) ) || (part == 8 && !dizzy) || (part == 9 && (fl & 64) == 0) || (part == 2 && ghost);
	tint = INSTANCE_CUSTOM.rgb;
	glow = vec3(0.0);
	if (hide) {
		// (all its corners in one place behind you: nothing to draw)
		VERTEX = vec3(0.0, 0.0, 1.0);
		NORMAL = vec3(0.0, 0.0, 1.0);
	} else {
		highp vec3 v = VERTEX;
		vec3 n = NORMAL;
		if (ghost) tint = monster;
		else if (spores) tint = mix(tint, vec3(0.205, 1.0, 0.254), 0.4);
		if (part <= 2) {
			// the body, its eyes (they blink) and its hat, squashing as it hops
			if (part == 1 && fract(now * 0.23 + rnd(id, 3.0)) < 0.03) v.y = 0.08 + (v.y - 0.08) * 0.12;
			float sy = clamp(1.0 + f.rise * 0.035, 0.84, 1.2);
			float sx = inversesqrt(sy);
			float lean = min(0.35, f.speed * 0.05);
			v = f.at + spin(nod(v * vec3(sx, sy, sx), lean), f.face);
			n = spin(nod(n, lean), f.face);
			if (part == 0) {
				if (ghost) glow = monster_glow * 0.22;
				else if (it) glow = vec3(1.0, 0.0685, 0.0052) * 0.42;
				else if (spores) glow = vec3(0.0284, 0.672, 0.102) * 0.38;
			}
		} else if (part == 7) {
			v = f.at + spin(v, now * 2.5) + vec3(0.0, 0.62 + sin(now * 4.0) * 0.03, 0.0);
			tint = vec3(0.0);
			glow = spores ? vec3(0.153, 1.0, 0.195) : vec3(1.0, 0.254, 0.0232);
		} else if (part == 8) {
			float a = UV.y / 3.0 * TAU + now * 6.0;
			v = f.at + v + vec3(cos(a) * 0.26, 0.5, -sin(a) * 0.26);
			tint = vec3(0.0);
			glow = vec3(1.0, 0.745, 0.133);
		} else {
			// its hands swing as it runs, and the arms go from the shoulders to them
			float sg = UV.y * 2.0 - 1.0;
			highp float ph = f.cycle + UV.y * PI;
			float fo = 0.14;
			float up = -R + 0.09;
			float so = 0.3;
			if (dizzy) {
				fo = 0.05;
				up = 0.32 + sin(now * 12.0 + UV.y * 3.0) * 0.08;
				so = 0.24;
			} else if ((fl & 128) != 0) {
				fo = 0.5;
				up = 0.05 + sin(now * 20.0 + UV.y * 2.0) * 0.05;
				so = 0.2;
			} else if (f.air) {
				fo = 0.12;
				up = 0.32;
				so = 0.42;
			} else if (f.speed > 0.5) {
				fo = 0.08 - cos(ph) * 0.32;
				up = -R + 0.1 + max(0.0, sin(ph)) * 0.22;
			}
			vec3 ahead = spin(vec3(0.0, 0.0, 1.0), f.face);
			vec3 side = spin(vec3(1.0, 0.0, 0.0), f.face);
			highp vec3 hand = f.at + ahead * fo + side * (sg * so) + vec3(0.0, up, 0.0);
			if (part == 6) {
				v = hand + spin(v, f.face);
				n = spin(n, f.face);
			} else if (part == 9) {
				float tip = (fl & 2048) != 0 ? mix(1.4, -0.5, fract(now * 3.3)) : 0.5;
				v = hand + spin(nod(v, tip), f.face);
				n = spin(nod(n, tip), f.face);
				glow = COLOR.rgb * 0.3;
			} else {
				highp vec3 s = f.at + side * (sg * 0.25) + vec3(0.0, 0.02, 0.0);
				highp vec3 d = hand - s;
				highp float l = max(length(d), 0.0001);
				d /= l;
				vec3 bend = side * (sg * 0.6) - ahead * 0.3 - vec3(0.0, 1.0, 0.0);
				bend = normalize(bend - d * dot(bend, d));
				highp vec3 e = s + d * (l * 0.5) + bend * sqrt(max(0.0, 0.1521 - l * l * 0.25));
				if (part == 3) limb(v, n, s, e, 1.0, 0.0);
				else if (part == 4) limb(v, n, e, hand, 0.84, 0.05);
				else v += e;
			}
		}
		VERTEX = (VIEW_MATRIX * vec4(v, 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * mix(vec3(1.0), tint, COLOR.a);
	EMISSION = glow;
	ROUGHNESS = 1.0;
	RIM = 0.22 * COLOR.a;
	RIM_TINT = 0.8;
}
"""

## the round shadow under each
const SHADOW_SHADER := "shader_type spatial;\nrender_mode skip_vertex_transform, unshaded, depth_draw_never, shadows_disabled, cull_disabled;\n" + COMMON + """
varying vec2 at;
void vertex() {
	int fl = int(MODEL_MATRIX[3].y + 0.5);
	Fuzz f = fuzz(MODEL_MATRIX, fl, INSTANCE_CUSTOM.a, INV_VIEW_MATRIX[3].xyz);
	at = VERTEX.xz / 0.42;
	highp float y = f.under + 0.012;
	if ((fl & 1) == 0 || f.under < -50.0) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		float s = clamp(1.2 - (f.at.y - y) * 0.12, 0.3, 1.0);
		highp vec3 v = vec3(f.at.x, y, f.at.z) + VERTEX * s;
		if ((fl & 2) != 0) v.y = ground_at(v.xz) + 0.012;
		VERTEX = (VIEW_MATRIX * vec4(v, 1.0)).xyz;
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.55 * clamp(1.0 - length(at), 0.0, 1.0);
}
"""

## their names, facing you (not in mirrors: they'd be the wrong way round)
const NAME_SHADER := "shader_type spatial;\nrender_mode skip_vertex_transform, unshaded, depth_draw_never, shadows_disabled, cull_disabled;\n" + COMMON + """
uniform sampler2D names : filter_linear_mipmap, repeat_disable;
uniform float names_far = 26.0;
varying vec2 at;
varying float fade;
void vertex() {
	int fl = int(MODEL_MATRIX[3].y + 0.5);
	highp float id = INSTANCE_CUSTOM.a;
	Fuzz f = fuzz(MODEL_MATRIX, fl, id, INV_VIEW_MATRIX[3].xyz);
	highp vec3 c = (VIEW_MATRIX * vec4(f.at + vec3(0.0, 0.82, 0.0), 1.0)).xyz;
	float off = length(c);
	fade = clamp((names_far - off) * 0.25, 0.0, 1.0);
	if ((fl & 1) == 0 || fade <= 0.0 || (CAMERA_VISIBLE_LAYERS & 4u) == 0u) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		VERTEX = c + vec3(VERTEX.x * 0.5, VERTEX.y * 0.125, 0.0);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
	highp float n = floor(id + 0.5);
	at = (vec2(mod(n, 16.0), floor(n / 16.0)) + UV) / 16.0;
}
void fragment() {
	float d = texture(names, at).r;
	float w = max(fwidth(d), 0.004);
	float fill = smoothstep(0.5 - w, 0.5 + w, d);
	float edge = smoothstep(0.2 - w, 0.2 + w, d);
	ALBEDO = mix(vec3(0.0103, 0.0052, 0.0273), vec3(1.0, 0.93, 0.85), fill);
	ALPHA = edge * mix(0.85, 1.0, fill) * fade;
}
"""

static var names_tex: ImageTexture
static var _shaders := {}

const KINDS := 6
## the last pile: the tiny ones
const TINY := KINDS * 2

var mats: Array[ShaderMaterial] = []
## one pile for each model (near with each hat, farther with each hat, tiny),
## and the bots in it, in the order they're in there
var piles: Array[MultiMesh] = []
var order: Array = []
## times start over from here now and then, so they stay small numbers
var base := 0.0
var writes := 0
## whose turn it is to be looked at; how near is near right now
var turn := 0
var close := []
var close_i := 0
var near_to := NEAR
var mid_to := MID
var fit_at := 0.0


func setup() -> void:
	name = "CrowdLook"
	top_level = true
	var skin := _mat(FUZZ_SHADER)
	skin.set_shader_parameter("monster", Horror.MONSTER)
	skin.set_shader_parameter("monster_glow", Horror.MONSTER_GLOW)
	var shadow := _mat(SHADOW_SHADER)
	shadow.render_priority = 1
	var tags := _mat(NAME_SHADER)
	tags.render_priority = 2
	tags.set_shader_parameter("names", names_picture())
	tags.set_shader_parameter("names_far", NAMES_FAR)
	for k in range(TINY + 1):
		var file := "tiny" if k == TINY else ("near_" if k < KINDS else "mid_") + str(HATS[k % KINDS])
		var mesh := (load(DIR + file + ".res") as ArrayMesh).duplicate() as ArrayMesh
		var i := 0
		for m in [skin, shadow, tags]:
			if i < mesh.get_surface_count():
				mesh.surface_set_material(i, m)
			i += 1
		piles.append(_many(mesh, 16))
		order.append([])


func _mat(code: String) -> ShaderMaterial:
	# (each shader made ready only once)
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code
		_shaders[code] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	m.set_shader_parameter("ground", CrowdGround.texture())
	mats.append(m)
	return m


func _many(mesh: Mesh, room: int) -> MultiMesh:
	var q := MultiMesh.new()
	q.transform_format = MultiMesh.TRANSFORM_3D
	# (the color isn't used, but without it the Quest's renderer multiplies the
	# model's own colors by nothing: all black)
	q.use_colors = true
	q.use_custom_data = true
	q.mesh = mesh
	q.instance_count = room
	q.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = q
	mi.custom_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 90, 120))
	add_child(mi)
	return q


## The name tags (tools/crowd_names.py).
static func names_picture() -> ImageTexture:
	if names_tex == null:
		var b := FileAccess.get_file_as_bytes(DIR + "names.bin").decompress(2048 * 512, FileAccess.COMPRESSION_DEFLATE)
		if b.size() == 2048 * 512:
			var img := Image.create_from_data(2048, 512, false, Image.FORMAT_L8, b)
			img.generate_mipmaps()
			names_tex = ImageTexture.create_from_image(img)
	return names_tex


## How many are drawn in all.
func count() -> int:
	var n := 0
	for o: Array in order:
		n += o.size()
	return n


## Onto a pile (off the one it was on): 0 near, 1 farther, 2 tiny.
func put(b: CrowdBot, far: int) -> void:
	var k := TINY if far == 2 else far * KINDS + b.slot % KINDS
	if b.pile == k:
		return
	take(b)
	var o: Array = order[k]
	b.pile = k
	b.pile_at = o.size()
	o.append(b)
	var q := piles[k]
	if o.size() > q.instance_count:
		# (more room, twice as much: that empties it, so all of them again)
		q.instance_count = q.instance_count * 2
		for c: CrowdBot in o:
			_paint(c)
			write(c)
	else:
		_paint(b)
		write(b)
	q.visible_instance_count = o.size()


## Off its pile (the last one takes its place).
func take(b: CrowdBot) -> void:
	if b.pile < 0:
		return
	var o: Array = order[b.pile]
	var last: CrowdBot = o.pop_back()
	piles[b.pile].visible_instance_count = o.size()
	if last != b:
		last.pile_at = b.pile_at
		o[b.pile_at] = last
		_paint(last)
		write(last)
	b.pile = -1


## Nobody left.
func empty() -> void:
	for k in range(order.size()):
		for b: CrowdBot in order[k]:
			b.pile = -1
		order[k].clear()
		piles[k].visible_instance_count = 0
		if piles[k].instance_count > 1024:
			piles[k].instance_count = 16
	near_to = NEAR
	mid_to = MID


## A bot's numbers, for the graphics chip.
func write(b: CrowdBot) -> void:
	if b.pile < 0:
		return
	writes += 1
	piles[b.pile].set_instance_transform(b.pile_at, Transform3D(Basis(b.from_p, b.to_p, Vector3(b.t0 - base, b.t1 - base, b.face0)),
		Vector3(b.cycle0, b.flags, b.lift)))


## Its color and its name (once, when it comes onto a pile).
func _paint(b: CrowdBot) -> void:
	var c := b.color.srgb_to_linear()
	c.a = b.slot % Crowd.names_count()
	piles[b.pile].set_instance_color(b.pile_at, Color.WHITE)
	piles[b.pile].set_instance_custom_data(b.pile_at, c)


## Every frame: what time it is. (True: times started over, so every bot's
## numbers have to be written again.)
func tick(now: float) -> bool:
	var over := now - base > 2000.0 or now < base
	if over:
		base = now - 10.0
	for m in mats:
		m.set_shader_parameter("now", now - base)
	return over


## Near, farther or far away? The ones in the squares around you are looked at
## several times a second (build 118: or one that jumps up to you still has the
## face of one far away), the others take turns.
func sort(crowd: Crowd, eye: Vector3, now: float) -> void:
	var list := crowd.list
	var n := list.size()
	if n == 0:
		return
	if now >= fit_at:
		# very many: fewer of them with the better models
		fit_at = now + 0.4
		var a := 0
		var m := 0
		for k in range(KINDS):
			a += (order[k] as Array).size()
			m += (order[k + KINDS] as Array).size()
		near_to = clampf(near_to * (0.88 if a > MOST_NEAR else (1.08 if a < MOST_NEAR * 0.7 else 1.0)), 2.5, NEAR)
		mid_to = clampf(mid_to * (0.9 if m > MOST_MID else (1.06 if m < MOST_MID * 0.75 else 1.0)), near_to + 2.0, MID)
	var left := mini(n, clampi(n / 40, 16, 90))
	var again := true
	while left > 0:
		if close_i >= close.size():
			if not again:
				break
			again = false
			close_i = 0
			close = crowd.in_squares(eye)
			continue
		var i: int = close[close_i]
		close_i += 1
		if i < n:
			left -= 1
			_fit(list[i], eye, now)
	for i in range(mini(n, clampi(n / 50, 8, 50))):
		turn = (turn + 1) % n
		_fit(list[turn], eye, now)


func _fit(b: CrowdBot, eye: Vector3, now: float) -> void:
	var d := b.where(now).distance_to(eye)
	# (it doesn't go back and forth when it's right at the edge)
	var was := 2 if b.pile == TINY else (1 if b.pile >= KINDS else 0)
	var far := 0 if d < near_to * (1.0 if was > 0 else 1.12) else (1 if d < mid_to * (1.0 if was > 1 else 1.08) or b.it else 2)
	if far != was or b.pile < 0:
		put(b, far)
