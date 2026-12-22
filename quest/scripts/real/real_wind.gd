class_name RealWind
extends RefCounted
## REAL SCRAMBLE's wind: which way it blows and how hard, changing slowly,
## with gusts that travel across the map. The leaves, the grass, the ropes, the
## clouds and the sound of it all go by this one (the materials work out the
## same gusts: RealLib.WIND).

var clock := 0.0
## which way it blows (turns slowly) and how strong it is (0.12 calm to 1.3)
var angle := 0.55
var strength := 0.5
var gusty := 0.62
var rng := RandomNumberGenerator.new()
var _want := 0.5
var _next := 6.0
var _turn := 0.0


func _init() -> void:
	rng.seed = 5150


func update(dt: float) -> void:
	_next -= dt
	if _next <= 0.0:
		# calm for a while, a breeze, and now and then it really blows
		_next = rng.randf_range(9.0, 24.0)
		var r := rng.randf()
		_want = rng.randf_range(0.14, 0.30) if r < 0.25 else (rng.randf_range(0.35, 0.75) if r < 0.80 else rng.randf_range(0.95, 1.30))
		_turn = rng.randf_range(-0.035, 0.035)
	strength = lerpf(strength, _want, minf(1.0, dt * 0.22))
	angle += _turn * dt
	# (its clock runs with the wind, so the gusts cross faster when it blows)
	clock += dt * (0.72 + 0.55 * strength)


func dir() -> Vector3:
	return Vector3(cos(angle), 0, sin(angle))


## For the materials: x, z which way and how hard; y how gusty; w its clock.
func packed() -> Vector4:
	return Vector4(cos(angle) * strength, gusty, sin(angle) * strength, clock)


## How hard it blows at a spot right now (the same sum as in RealLib.WIND).
func gust(p: Vector3) -> float:
	var dx := cos(angle)
	var dz := sin(angle)
	var a := p.x * dx + p.z * dz
	var c := -p.x * dz + p.z * dx
	var g := 0.5 + 0.5 * sin(a * 0.19 - clock * 1.25 + 1.6 * sin(c * 0.11 + clock * 0.23))
	var g2 := 0.5 + 0.5 * sin(a * 0.47 - clock * 2.3 + 2.1 * sin(c * 0.27 - clock * 0.41))
	return strength * (1.0 - gusty + gusty * (g * g * 1.5 + g2 * 0.45))
