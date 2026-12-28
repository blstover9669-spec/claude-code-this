class_name Patch2
extends RefCounted
## (P2-V1.0) Everyone starts over: the first time this version opens, the old
## save's deleted (name, Shrooms, hats, role, settings, and the stamp the ID's
## made from, so there's a new ID too). Only the owner, PICKLES and FIN keep
## their IDs, if their stamp's still here.

const MARK := "user://patch2"
const KEY := "user://id_key.pem"
const OLD := ["user://profile.cfg", "user://profile_before.cfg", "user://online.cfg", "user://save_back.dat", "user://id_web.txt", KEY]


## Before anything reads the save. True: there was one, and it's gone.
static func start_over() -> bool:
	if FileAccess.file_exists(MARK):
		return false
	var gone := false
	var keep := _keeps_id()
	for f in OLD:
		if FileAccess.file_exists(f) and not (f == KEY and keep):
			gone = DirAccess.remove_absolute(f) == OK or gone
	var m := FileAccess.open(MARK, FileAccess.WRITE)
	if m:
		m.store_string(UpdateLock.VERSION)
		m.close()
	if gone:
		print("Patch 2: the old save's deleted" + (", the ID stays" if keep else ""))
	return gone


static func _keeps_id() -> bool:
	if not FileAccess.file_exists(KEY):
		return false
	var k := CryptoKey.new()
	return k.load(KEY, false) == OK and Roles.is_owner_id(Identity.id_of(k.save_to_string(true)))
