class_name Services
extends Node
## (P2) What the loading screen loads besides the game's own files: the
## multiplayer service (the message boards the rooms are on), PlayFab (your
## save, and signing in) and the leaderboard service. If one of them fails you
## don't get into the game but onto the FATAL_ERR_SCREEN (FatalScreen).

## each one has this long (seconds)
const LIMIT := 15.0
const AGAIN := 2.0
const ORDER := ["mp", "pf", "lb"]
const NAMES := {"mp": "Multiplayer service", "pf": "PlayFab", "lb": "Leaderboard service"}

var main
## "" not yet, "busy", "ok", "fail", "later" (no name yet: no account, so no
## leaderboard), "off" (this copy doesn't use it)
var state := {"mp": "", "pf": "", "lb": ""}
var why := {"mp": "", "pf": "", "lb": ""}
## the one the loading screen's on
var on := ""
var running := false
## (self-test) shorter, and running in it at all
var limit := LIMIT
var test_run := false


func setup(p_main) -> void:
	main = p_main


func uses(k: String) -> bool:
	if (("--selftest" in main.args or main._is_shot()) and not test_run) or main.web or "--noservices" in main.args:
		return false
	return k == "mp" or not main.nonsaver


func failed() -> Array:
	return ORDER.filter(func(k: String) -> bool: return state[k] == "fail")


## All of them at once; the loading screen says which one it's waiting for.
func run() -> void:
	running = true
	for k in ORDER:
		state[k] = "busy" if uses(k) else "off"
		why[k] = ""
	if state["mp"] == "busy":
		_mp()
	if state["pf"] == "busy":
		_pf()
	for k in ORDER:
		on = k
		if state[k] == "busy" and main.start_title:
			main.start_title.say(NAMES[k])
		while state[k] == "busy":
			main.clock += main.get_process_delta_time()
			main.net.pump(main.clock)
			await get_tree().process_frame
		if main.start_title:
			main.start_title.goal = maxf(main.start_title.goal, {"mp": 0.98, "pf": 0.99, "lb": 1.0}[k])
	on = ""
	running = false
	print("Services: " + ", ".join(ORDER.map(func(k: String) -> String: return "%s %s%s" % [NAMES[k], state[k], " (" + why[k] + ")" if why[k] != "" else ""])))


func _over(t0: int) -> bool:
	return Time.get_ticks_msec() - t0 > limit * 1000.0


func _fail(k: String, reason: String) -> void:
	why[k] = reason if reason != "" else "no answer after %d seconds" % int(limit)
	state[k] = "fail"


func _mp() -> void:
	var t0 := Time.get_ticks_msec()
	while not main.net.online_ok():
		if _over(t0):
			_fail("mp", "")
			return
		await get_tree().process_frame
	state["mp"] = "ok"


## Your save (asked for since the start), then signing in, then the leaderboard.
func _pf() -> void:
	if not await main.online.wait(limit):
		_fail("pf", main.online.why_not)
		_fail("lb", tr("it needs PlayFab"))
		return
	if not main.has_saved_name:
		state["pf"] = "ok"
		state["lb"] = "later"
		return
	var pf: PlayFab = main.playfab
	var t0 := Time.get_ticks_msec()
	while pf.state != "in" and pf.state != "banned":
		if not pf.busy:
			await pf.sign_in()
		if pf.state == "in" or pf.state == "banned":
			break
		if _over(t0):
			_fail("pf", tr(pf.problem))
			_fail("lb", tr("it needs PlayFab"))
			return
		await get_tree().create_timer(AGAIN).timeout
	state["pf"] = "ok"
	if pf.state == "banned":
		state["lb"] = "later"
		return
	t0 = Time.get_ticks_msec()
	while true:
		if pf.worker != "":
			await pf.update_leaderboard()
			if pf.lb_state == "ok":
				state["lb"] = "ok"
				return
		if _over(t0):
			_fail("lb", pf.lb_problem)
			return
		await get_tree().create_timer(AGAIN).timeout
