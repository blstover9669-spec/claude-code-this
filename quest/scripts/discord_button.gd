class_name DiscordButton
extends Node3D
## (build 113) "Discord", the button at the bottom of the RULES board: it opens
## the invite to the game's Discord server in the headset's (or PC's) browser.
## - The link can change without a new build: "discord" in updates.json. If that
##   isn't a Discord invite (or it's ""), the button goes away.
## - The board is right by the door: running past and bumping into the button
##   doesn't press it, you have to stand (nearly) still.

const LINK := "https://discord.gg/XuNpBX4P6v"
const SAFE := "https://discord.gg/"
const SIZE := Vector3(0.64, 0.165, 0.045)
const BLUE := Color("#5865f2")
## how fast you may move to press it (m/s), and how long until the next press
const RUNNING := 1.5
const AGAIN := 3.0

var main
var player: VRPlayer
## the part that goes in
var cap: Node3D
var touching := [false, false]
var cool := 0.0
var look_at_ := 0.0
var presses := 0
## (self-test) hands, and what opens the link
var fake_hands: Array = []
var opener := Callable()


func setup(p_main) -> void:
	main = p_main
	player = main.player
	var st := GiftLooks._st()
	NewBoards.plate(st, SIZE.x + 0.03, SIZE.y + 0.03, 0.016, Vector3(0, 0, 0.008), 0.06, BLUE.darkened(0.5))
	NewBoards._put(self, st, NewBoards._mat())
	cap = Node3D.new()
	add_child(cap)
	st = GiftLooks._st()
	NewBoards.plate(st, SIZE.x, SIZE.y, SIZE.z, Vector3(0, 0, SIZE.z * 0.5), 0.05, BLUE)
	NewBoards._put(cap, st, NewBoards._mat())
	for q in [["Discord", 0.00215, Vector3(-0.035, 0.0, 0), Color.WHITE], ["13+", 0.0009, Vector3(SIZE.x * 0.5 - 0.062, 0.0, 0), Color("#cfd4ff")]]:
		var l := NewBoards._ink(cap, main.fonts["bold"], q[0], q[1], (q[2] as Vector3) + Vector3(0, 0, SIZE.z + 0.002), q[3])
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED


## Where it goes ("": nowhere, and the button's gone).
func url() -> String:
	var d = main.update_log.discord
	if d == null:
		return LINK
	return d if is_invite(d) else ""


static func is_invite(u: String) -> bool:
	if not u.begins_with(SAFE):
		return false
	var code := u.trim_prefix(SAFE)
	for c in code:
		if not ((c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-"):
			return false
	return code.length() >= 2 and code.length() <= 40


func update(dt: float, now: float) -> void:
	visible = url() != ""
	if not visible:
		return
	# (near the board: is there a newer link? It asks at most every 10 minutes)
	if now >= look_at_ and player.head.distance_to(global_position) < 3.0:
		look_at_ = now + 30.0
		main.update_log.refresh(now)
	var inv := global_transform.affine_inverse()
	var down := false
	for hi in range(2):
		var lp: Vector3 = inv * (fake_hands[hi] if fake_hands.size() == 2 else player.hands[hi].pos)
		var on := absf(lp.x) < SIZE.x * 0.5 + 0.01 and absf(lp.y) < SIZE.y * 0.5 + 0.01 \
			and lp.z < SIZE.z + VRPlayer.HAND_R + 0.01 and lp.z > -0.1
		if on and not touching[hi] and now >= cool and player.vel.length() < RUNNING:
			cool = now + AGAIN
			press()
			player.haptic(player.hands[hi], 0.6, 0.05)
		touching[hi] = on
		down = down or on
	cap.position.z = move_toward(cap.position.z, -0.02 if down else 0.0, dt * 0.3)


func press() -> void:
	presses += 1
	main.sfx.click(global_position)
	if opener.is_valid():
		opener.call(url())
	else:
		OS.shell_open(url())
