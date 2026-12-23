class_name NextMap
extends Node3D
## (build 85) What the loading bar loads. One day that's the new map; for now
## it's a room with "test" written all over it. It isn't saved: the next time
## the game's opened you're on the normal map.

const AT := Vector3(0, 620, -900)
const HALF := Vector3(6.0, 2.2, 6.0)
const THICK := 0.4
const PIC := Vector2i(512, 512)
const LOOK := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D words : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 n;
void vertex() { p = VERTEX; n = NORMAL; }
void fragment() {
	vec3 a = abs(n);
	// (the right way round on every wall)
	vec2 uv = a.y > 0.5 ? vec2(p.x, p.z) : (a.x > 0.5 ? vec2(p.z * sign(p.x), -p.y) : vec2(-p.x * sign(p.z), -p.y));
	vec3 c = texture(words, uv * 0.36).rgb;
	ALBEDO = c * (a.y > 0.5 ? (p.y > 0.0 ? 1.0 : 0.80) : (a.x > 0.5 ? 0.92 : 0.86));
}
"""

var main
var inside := false
var room: Node3D
var cols := PackedInt32Array()
var vp: SubViewport


func setup(p_main) -> void:
	main = p_main


## Is that spot in the room?
static func holds(p: Vector3) -> bool:
	var d := (p - AT).abs()
	return d.x < HALF.x + 1.0 and d.y < HALF.y + 1.0 and d.z < HALF.z + 1.0


func enter(turn := Vector3(0, 0, -1)) -> void:
	_build()
	inside = true
	print("Loaded: the test room")
	# (friends don't land inside each other)
	var slot: int = main.net.my_slot if main.net.in_room() else -1
	var off := Vector3.ZERO if slot < 0 else Vector3(cos(TAU * slot / 8.0), 0, sin(TAU * slot / 8.0)) * 1.6
	main.vents._move_to(AT + off + Vector3(0, -HALF.y + 0.95, 0), turn)


func _build() -> void:
	if room != null:
		return
	room = Node3D.new()
	room.top_level = true
	add_child(room)
	room.global_position = AT
	vp = SubViewport.new()
	vp.size = PIC
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	room.add_child(vp)
	var c := GameUI.Canvas.new()
	c.size = Vector2(PIC)
	c.painter = _paint
	vp.add_child(c)
	var m := XmasEnd._shader(LOOK)
	m.set_shader_parameter("words", vp.get_texture())
	# the inside of a box
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = HALF * 2.0
	b.flip_faces = true
	mi.mesh = b
	mi.material_override = m
	room.add_child(mi)
	var ph: Phys = main.level.phys
	var h := THICK * 0.5
	for s in [[Vector3(0, -HALF.y - h, 0), Vector3(HALF.x + THICK, h, HALF.z + THICK)], [Vector3(0, HALF.y + h, 0), Vector3(HALF.x + THICK, h, HALF.z + THICK)],
			[Vector3(-HALF.x - h, 0, 0), Vector3(h, HALF.y + THICK, HALF.z + THICK)], [Vector3(HALF.x + h, 0, 0), Vector3(h, HALF.y + THICK, HALF.z + THICK)],
			[Vector3(0, 0, -HALF.z - h), Vector3(HALF.x + THICK, HALF.y + THICK, h)], [Vector3(0, 0, HALF.z + h), Vector3(HALF.x + THICK, HALF.y + THICK, h)]]:
		cols.append(ph.add_box(AT + (s[0] as Vector3), s[1], Basis.IDENTITY, "wood"))


## "test", everywhere, big and small (it goes on past the edges without a seam).
func _paint(c: Control) -> void:
	var f: Font = main.fonts["bold"]
	c.draw_rect(Rect2(Vector2.ZERO, Vector2(PIC)), Color("#f4f5f8"))
	for k in range(8):
		c.draw_line(Vector2(k * 64, 0), Vector2(k * 64, 512), Color("#dfe3ea"), 2.0)
		c.draw_line(Vector2(0, k * 64), Vector2(512, k * 64), Color("#dfe3ea"), 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for row in range(8):
		for n in range(4):
			var size: int = [34, 46, 28, 58][(row + n) % 4]
			var at := Vector2(n * 128 + (64 if row % 2 == 1 else 0) + rng.randf_range(-10, 10), row * 64 + 32 + rng.randf_range(-6, 6))
			var turn := rng.randf_range(-0.30, 0.30)
			var w := f.get_string_size("test", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			for wx in [-512.0, 0.0, 512.0]:
				for wy in [-512.0, 0.0, 512.0]:
					c.draw_set_transform(at + Vector2(wx, wy), turn, Vector2.ONE)
					c.draw_string(f, Vector2(-w * 0.5, size * 0.35), "test", HORIZONTAL_ALIGNMENT_LEFT, -1, size, [Color("#1d1f26"), Color("#4a4f5c"), Color("#7a808f")][(row * 3 + n) % 3])
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func update(_dt: float, _now: float) -> void:
	if inside and not holds(main.player.head):
		# (sent somewhere else: the room's not needed any more)
		inside = false
