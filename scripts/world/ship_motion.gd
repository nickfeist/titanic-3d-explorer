class_name ShipMotion
extends RefCounted

## The slow roll and pitch of a very large ship on a calm sea, as a small turn of the
## visitor's view. The ship itself never moves. Two swells for each, so it never quite repeats.

const ROLL := 0.20      ## Degrees either way, together at most ROLL * 1.35.
const PITCH := 0.07
const INDOORS := 0.45
const COME := 6.0       ## Seconds.
const GO := 1.5

## Off in anything started with --script: tests, captures and benchmarks turn it on by asking.
var enabled := false
var _time := 0.0
var _share := 0.0


func tilt(delta: float, wanted: bool, indoors: bool) -> Basis:
	delta = minf(delta, 0.1)
	var goal := (INDOORS if indoors else 1.0) if wanted and enabled else 0.0
	_share = move_toward(_share, goal, delta / (COME if goal > _share else GO))
	if _share == 0.0:
		return Basis.IDENTITY
	_time += delta
	var share := deg_to_rad(smoothstep(0.0, 1.0, _share))
	var roll := ROLL * (sin(_time * TAU / 14.6) + 0.35 * sin(_time * TAU / 19.3))
	var pitch := PITCH * (sin(_time * TAU / 11.2 + 1.0) + 0.35 * sin(_time * TAU / 17.1))
	return Basis(Vector3.BACK, roll * share) * Basis(Vector3.RIGHT, pitch * share)
