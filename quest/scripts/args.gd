class_name Args
extends RefCounted
## (build 119) What the game was started with (what's after "--"). The PC game
## that's out for everyone only listens to what it tells itself when it opens
## itself again: the test switches, pictures and so on aren't for players.

const OURS := ["--real", "--real2", "--was-vr", "--xr-retry"]


static func all() -> PackedStringArray:
	var a := OS.get_cmdline_user_args()
	return only_ours(a) if is_public() else a


static func only_ours(a: PackedStringArray) -> PackedStringArray:
	return PackedStringArray(Array(a).filter(func(x: String) -> bool: return x in OURS))


## The PC game for everyone (the download that's posted).
static func is_public() -> bool:
	return OS.has_feature("public")
