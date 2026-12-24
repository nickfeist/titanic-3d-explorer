class_name Stroll
extends RefCounted

## The round that people walk along a Path3D, shared by everyone on that path.
## An open path is walked there and back, keeping to the right, with a small half circle at
## each end. A closed path is walked round and round. Corners are rounded, and heights come
## from the floor, because the decks slope. Positions are in the path's own coordinates.

const STEP := 0.1
## Half the distance between the way out and the way back.
const LANE := 0.35
const SHORTEST := 1.2
## Steps on each side that a corner is rounded over. The line is rounded first, or the inside
## of a sharp corner would fold back on itself.
const ROUND_LINE := 6
const ROUND_RING := 3
## The floor is looked for this far above and below the drawn path.
const REACH := 1.0
## Heights found sooner than this are not kept: the decks may not be built yet, and the ray
## then finds the ship's structure under them.
const SETTLED := 10
const KEPT := &"stroll"

var points := PackedVector3Array()
var length := 0.0
var walkers: Array[Person] = []
var _track: Path3D
var _floor := PackedFloat32Array()
var _made := Engine.get_physics_frames()


## The round for this path, or null if the path is too short to walk.
static func along(track: Path3D) -> Stroll:
	if track == null or track.curve == null:
		return null
	var known: Variant = track.get_meta(KEPT) if track.has_meta(KEPT) else null
	if known is Stroll:
		return known
	if track.curve.get_baked_length() < SHORTEST:
		return null
	var made := Stroll.new()
	made._track = track
	made._lay(track.curve)
	track.set_meta(KEPT, made)
	return made


func _lay(curve: Curve3D) -> void:
	var total := curve.get_baked_length()
	var ends := curve.sample_baked(0.0).distance_to(curve.sample_baked(total))
	var ring := PackedVector3Array()
	if curve.closed or ends < 0.3:
		for i in int(total / STEP):
			ring.append(curve.sample_baked(i * STEP, true))
	else:
		# The half circles stay inside the drawn ends.
		var line := PackedVector3Array()
		var count := maxi(int((total - 2.0 * LANE) / STEP), 1)
		for i in count + 1:
			line.append(curve.sample_baked(lerpf(LANE, total - LANE, float(i) / count), true))
		line = _smooth(_smooth(line, ROUND_LINE, false), ROUND_LINE, false)
		for back in 2:
			for i in line.size():
				ring.append(line[i] + _right(line, i) * LANE)
			var side := _right(line, line.size() - 1)
			var ahead := Vector3.UP.cross(side)
			for i in range(1, 9):
				var turn := PI * i / 9.0
				ring.append(line[-1] + (side * cos(turn) + ahead * sin(turn)) * LANE)
			line.reverse()
	ring = _evenly(_smooth(_evenly(ring), ROUND_RING, true))
	points = ring
	length = ring.size() * STEP
	_floor.resize(ring.size())
	_floor.fill(NAN)


func _right(line: PackedVector3Array, i: int) -> Vector3:
	var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]) * Vector3(1, 0, 1)
	return way.normalized().cross(Vector3.UP)


## The mean of the places round each one. The ends of an open line stay where they are.
func _smooth(line: PackedVector3Array, reach: int, closed: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var count := line.size()
	for i in count:
		var near := reach if closed else mini(reach, mini(i, count - 1 - i))
		var sum := Vector3.ZERO
		for k in range(-near, near + 1):
			sum += line[posmod(i + k, count)]
		out.append(sum / (2 * near + 1))
	return out


## The same ring with its points as near STEP apart as makes a whole number of them.
func _evenly(ring: PackedVector3Array) -> PackedVector3Array:
	var total := 0.0
	for i in ring.size():
		total += ring[i].distance_to(ring[(i + 1) % ring.size()])
	var count := maxi(roundi(total / STEP), 3)
	var out := PackedVector3Array()
	var i := 0
	var passed := 0.0
	for k in count:
		var want := total * k / count
		var gap := ring[i].distance_to(ring[(i + 1) % ring.size()])
		while passed + gap < want and i < ring.size() - 1:
			passed += gap
			i += 1
			gap = ring[i].distance_to(ring[(i + 1) % ring.size()])
		out.append(ring[i].lerp(ring[(i + 1) % ring.size()], clampf((want - passed) / maxf(gap, 1e-6), 0.0, 1.0)))
	return out


## Where someone stands after walking this far, in the world, with the floor under them.
func at(distance: float) -> Vector3:
	var place := fposmod(distance, length) / STEP
	var i := int(place) % points.size()
	var next := (i + 1) % points.size()
	return _on_floor(i).lerp(_on_floor(next), place - floorf(place))


## The way they face there, level.
func way(distance: float) -> Vector3:
	return (_track.global_basis * (_drawn(distance + 0.3) - _drawn(distance - 0.3)) * Vector3(1, 0, 1)).normalized()


func _drawn(distance: float) -> Vector3:
	var place := fposmod(distance, length) / STEP
	var i := int(place) % points.size()
	return points[i].lerp(points[(i + 1) % points.size()], place - floorf(place))


## Every place on the round, in the world.
func places() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in points.size():
		out.append(_on_floor(i))
	return out


func _on_floor(i: int) -> Vector3:
	var place := _track.to_global(points[i])
	if is_nan(_floor[i]):
		var hit := Person.floor_under(_track, place, REACH, walkers[0].render_layer if walkers else 1)
		if hit == Vector3.INF:
			return place # No floor yet, as in the first frames. Look again next time.
		if Engine.get_physics_frames() - _made < SETTLED:
			return Vector3(place.x, hit.y, place.z)
		_floor[i] = hit.y
	place.y = _floor[i]
	return place


## How far ahead the next walker on this round is, and who, as [metres, Person].
func next_ahead(me: Person) -> Array:
	var nearest := [INF, null]
	for other in walkers:
		if other == me or not other.here:
			continue
		var gap := fposmod(other.travelled - me.travelled, length)
		if gap < nearest[0]:
			nearest = [gap, other]
	return nearest
