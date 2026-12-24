class_name MissingSound
extends RefCounted
## (build 97) Like MissingTexture, for sounds: a sound whose file isn't there
## (or is broken) is just silence, and nothing else goes wrong. It's said once
## in the console.

## (tests) files to pretend aren't there
static var pretend: Array = []
## The copy with no sounds at all (export feature "nosounds"): none of the files
## are in it, and the few sounds made in code are kept quiet too. Only people
## talking are heard.
static var none: bool = OS.has_feature("nosounds") or "--nosounds" in OS.get_cmdline_user_args()
## which ones were missing
static var gone := {}


static func of(path: String) -> AudioStream:
	var s: AudioStream = null
	if not none and ResourceLoader.exists(path) and not path.get_file().get_basename() in pretend:
		s = load(path) as AudioStream
	if s != null:
		return s
	if not gone.has(path):
		gone[path] = true
		print("Missing sound: " + path.get_file())
	return silence()


## Half a second of nothing.
static func silence() -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 11025
	var d := PackedByteArray()
	d.resize(11025)
	w.data = d
	return w


## May this bus be heard? (In the copy with no sounds: only the voices.)
static func quiet(bus: String) -> bool:
	return none and bus != "Voice"
