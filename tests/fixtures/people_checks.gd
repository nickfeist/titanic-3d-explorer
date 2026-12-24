extends RefCounted

## Proves that the people of one life scene are never in a visitor's way.
##
##   const People := preload("res://tests/fixtures/people_checks.gd")
##   await People.check_people(suite, main, main.ship_root.get_node("Life/BoatDeck"))
##   await People.check_people(suite, main, space.get_node("Life"))       # in a room, once inside
##
## It looks by day and by night. Solid people do not move, so one look at each time is enough.
## Walkers are checked at every place on their round, which covers every moment.
##
## ROUTES in every file of tests/m2c/ and tests/m3/ for the same place are used without being
## named, and so are the walks of data/walkways.json and the lists in
## keep_clear.gd. Doors, arrival points, story markers and cameras are found in the game. Options, all of them lists to add to those:
##   "routes": in the form of ROUTES
##   "keep_clear": [name, lowest corner, highest corner, who asked]
##   "arrivals": [name, position]
##   "walkers_may_pass": names of keep-clear places that walkers, but nobody else, may cross
##   "most": people allowed at one time of day, if not 12 on deck and 8 in a room
## Positions are ship coordinates on deck and the space's own in rooms, as everywhere in tests/.
## find_problems() gives the same answers as lists, for a report or a test of the check.

const Keep := preload("res://tests/fixtures/keep_clear.gd")
const SUBJECTS := {
	"figure": "everyone has a figure, a clip and the right layer",
	"time": "the right people are there, by day and by night",
	"number": "no more people than the frame time allows",
	"floor": "everyone's feet are on a floor",
	"room": "nobody stands in a wall, a thing or another person",
	"walkers": "walkers have no solid body and a free round",
	"routes": "every walking route is free",
	"doors": "every door is free and in sight",
	"arrivals": "every arrival point is free",
	"markers": "every story marker is free and in sight, and so is its camera",
	"activities": "every activity's camera is free",
	"keep_clear": "every place that must stay clear is",
	"ways": "nobody closes a way or shuts a visitor in",
}
const CELL := 0.15
## How far round each person the ways are followed.
const NEARBY := 6.0
const STEP_UP := 0.24
## A corner cut off by a person matters if it is this large, or if someone in it could be so
## far away that the person would still appear (Person.ROOM_TO_ARRIVE).
const POCKET := 1.0
const BODY := 0.25
## Share of the places from which a marker or door may be hidden by people.
const MAY_HIDE := 0.25

var suite: SceneTree
var main: Node
var life: Node
var options: Dictionary
var space: Node3D # Null on deck
var layer := 1
var location := ""
var world: PhysicsDirectSpaceState3D
var problems := {}
var everyone: Array[Person] = [] # In the whole game, for what rays must ignore
var people: Array[Person] = []
var now := "" # "By day" or "By night"
var _bodies: Array[RID] = []
var _cells := {}


static func check_people(suite_: SceneTree, main_: Node, life_: Node, options_ := {}) -> void:
	var found: Dictionary = await find_problems(suite_, main_, life_, options_)
	for subject: String in SUBJECTS:
		var bad: Array = found[subject]
		suite_._assert(bad.is_empty(), "%s: %s%s" % [life_.name, SUBJECTS[subject], "".join(bad.map(func(p: String) -> String: return "\n         - " + p))])


## Subject -> what is wrong, in words. Empty lists if all is well.
static func find_problems(suite_: SceneTree, main_: Node, life_: Node, options_ := {}) -> Dictionary:
	var me := new()
	me.suite = suite_
	me.main = main_
	me.life = life_
	me.options = options_
	await me._look()
	return me.problems


func _look() -> void:
	for subject: String in SUBJECTS:
		problems[subject] = []
	var imgr: Node = main.interior_manager
	var on_deck: bool = main.ship_root.is_ancestor_of(life)
	if not on_deck:
		location = imgr.active_interior_id
		for found in RoomLighting.spaces_in(imgr.active_interior_instance):
			if found == life or found.is_ancestor_of(life):
				space = found
	layer = 1 if on_deck else 2
	world = main.player.get_world_3d().direct_space_state
	for person: Person in life.find_children("*", "Person", true, false):
		people.append(person)
	var state: Node = suite.root.get_node("GameState")
	var was_night: bool = state.is_night
	# Physics needs a step to notice people who have just been put in place.
	await suite._physics(3)
	_gather()
	_check_figures()
	_map_ways()
	for night: bool in [false, true]:
		now = "By night" if night else "By day"
		state.set_night(night, false)
		for person in everyone:
			person._show_for_time()
			person._settle()
		await suite._physics(3)
		_check_time(night)
		var present := people.filter(func(p: Person) -> bool: return p.here)
		var solid := present.filter(func(p: Person) -> bool: return p.body != null)
		var walkers := present.filter(func(p: Person) -> bool: return p.get_stroll() != null)
		for person: Person in solid:
			_check_floor(person)
			_check_room(person, present)
		for person: Person in walkers:
			_check_walker(person, present)
		_check_routes()
		_check_doors(solid, walkers)
		_check_arrivals(solid, walkers)
		_check_markers(solid, walkers)
		_check_activities(solid, walkers)
		_check_keep_clear(solid, walkers)
		_check_ways(solid)
	state.set_night(was_night, false)
	for person in everyone:
		person._show_for_time()
	await suite._physics(2)


func _gather() -> void:
	everyone.clear()
	_bodies.assign([main.player.get_rid()])
	for person: Person in suite.get_nodes_in_group(&"person"):
		everyone.append(person)
		if person.body:
			_bodies.append(person.body.get_rid())


func _say(subject: String, what: String) -> void:
	# Someone there both by day and by night is reported once.
	for i in problems[subject].size():
		if (problems[subject][i] as String).get_slice(": ", 0) != now and problems[subject][i].ends_with(": " + what):
			problems[subject][i] = "Always: " + what
			return
	problems[subject].append(now + ": " + what if now else what)


## 'Name' (fireman, work) at (x, y, z), in the coordinates that scenes use. A walker has a
## path instead of a place.
func _who(person: Person) -> String:
	if person.get_stroll():
		return "'%s' (%s, walk, on '%s')" % [person.name, person.figure, person._track.name]
	return "'%s' (%s, %s) at %s" % [person.name, person.figure, person.clip, _at(person.global_position)]


func _at(place: Vector3) -> String:
	var here := space.to_local(place) if space else main.ship_root.to_local(place) as Vector3
	return "(%.2f, %.2f, %.2f)" % [here.x, here.y, here.z]


func _world(place: Vector3) -> Vector3:
	return space.to_global(place) if space else main.ship_root.to_global(place)


# --- The people themselves ---


func _check_figures() -> void:
	for person in people:
		if Person.info(person.figure).is_empty():
			_say("figure", "%s is not in people.json" % _who(person))
		if not person.player.has_animation(person.clip):
			_say("figure", "%s has no clip '%s'" % [_who(person), person.clip])
		if person.render_layer != layer:
			_say("figure", "%s is on layer %d, not %d" % [_who(person), person.render_layer, layer])
		if person.is_walker():
			if person.get_stroll() == null:
				_say("walkers", "%s has no path of at least %.1f m" % [_who(person), Stroll.SHORTEST])
			if not person.find_children("*", "CollisionObject3D", true, false).is_empty():
				_say("walkers", "%s is solid, and could trap a visitor" % _who(person))
		elif person.body == null:
			_say("figure", "%s is not solid" % _who(person))
		elif person.body.collision_layer != layer:
			_say("figure", "%s is solid on layer %d, not %d" % [_who(person), person.body.collision_layer, layer])


func _check_time(night: bool) -> void:
	var present := 0
	for person in people:
		var due := person.time_of_day == "both" or (person.time_of_day == "night") == night
		if due and person.playable(person.clip) == &"":
			due = false # Already reported as a missing clip
		present += int(due)
		if person.visible != due:
			_say("time", "%s is %s" % [_who(person), "missing" if due else "still there"])
		if person.body and person.body.get_children().any(func(s: CollisionShape3D) -> bool: return s.disabled == due):
			_say("time", "%s is %s" % [_who(person), "not solid" if due else "away, but still solid"])
	var most: int = options.get("most", 12 if layer == 1 else 8)
	if present > most:
		_say("number", "%d people, but the limit is %d" % [present, most])


func _check_floor(person: Person) -> void:
	var at := person.global_position
	if person.clip in Person.SEATED:
		at -= person.global_basis.z * 0.5 # Under the feet, clear of the seat
	var floor_at := Person.floor_under(person, at, 0.3, layer)
	if floor_at == Vector3.INF:
		_say("floor", "%s has no floor within 0.3 m" % _who(person))
	elif absf(floor_at.y - at.y) > (0.12 if person.clip in Person.SEATED else 0.03):
		_say("floor", "%s has feet %.2f m from the floor" % [_who(person), at.y - floor_at.y])


## A slim body, so that leaning close to something is allowed. Seats are meant to touch.
func _check_room(person: Person, present: Array) -> void:
	if person.clip not in Person.SEATED:
		var hit := _things_in(person.global_position, 0.12)
		if hit:
			_say("room", "%s stands in %s" % [_who(person), hit])
	for other: Person in present:
		if other.body and other.get_index() > person.get_index() and _apart(person.global_position, other.global_position) < 0.42:
			_say("room", "%s is inside %s" % [_who(person), _who(other)])


func _things_in(feet: Vector3, radius: float) -> String:
	var slim := CapsuleShape3D.new()
	slim.radius = radius
	slim.height = 1.15
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = slim
	query.transform.origin = feet + Vector3.UP * 1.05
	query.collision_mask = layer
	query.exclude = _bodies
	var hits := world.intersect_shape(query, 1)
	return "" if hits.is_empty() else "'%s'" % (hits[0]["collider"] as Node).name


func _check_walker(person: Person, present: Array) -> void:
	var stroll := person.get_stroll()
	var round_ := stroll.places()
	var told := {}
	for i in round_.size():
		var place := round_[i]
		var before := round_[posmod(i - 1, round_.size())]
		if Person.floor_under(person, place, 0.3, layer) == Vector3.INF:
			told.get_or_add("floor", "%s walks where there is no floor, at %s" % [_who(person), _at(place)])
		elif absf(place.y - before.y) > 0.12:
			told.get_or_add("floor", "%s steps %.2f m up or down at %s" % [_who(person), absf(place.y - before.y), _at(place)])
		if i % 2 == 0:
			var hit := _things_in(place, 0.2)
			if hit:
				told.get_or_add("room", "%s walks into %s at %s" % [_who(person), hit, _at(place)])
		for other: Person in present:
			if other.body and _to_body(other, place) < 0.42:
				told.get_or_add(other, "%s walks into %s" % [_who(person), _who(other)])
			elif other.get_stroll() and other.get_stroll() != stroll and other.get_index() > person.get_index() and not told.has(other):
				for theirs in other.get_stroll().places():
					if _apart(place, theirs) < 0.4:
						told[other] = "%s crosses the round of %s at %s" % [_who(person), _who(other), _at(place)]
						break
	for key: Variant in told:
		_say("floor" if key is String and key == "floor" else "walkers", told[key])
	if stroll.walkers.filter(func(p: Person) -> bool: return p.here).size() * 2.0 > stroll.length:
		_say("walkers", "%s shares a round of only %.1f m with too many others" % [_who(person), stroll.length])
	# Where they really are, at four moments of the round.
	var was := person.travelled
	for quarter in 4:
		person.travelled = was + stroll.length * quarter / 4.0
		person._place()
		var off := Array(round_).reduce(func(least: float, p: Vector3) -> float: return minf(least, p.distance_to(person.global_position)), INF) as float
		if off > 0.15:
			_say("walkers", "%s is %.2f m off the path" % [_who(person), off])
	person.travelled = was
	person._place()


# --- What visitors need ---


## [name, points, file], in world coordinates.
func _all_routes() -> Array:
	var out := []
	var db: Node = suite.root.get_node("FactDatabase")
	for folder: String in ["res://tests/m2c/", "res://tests/m3/"]:
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".gd"):
				continue
			var consts: Dictionary = (load(folder + file) as GDScript).get_script_constant_map()
			var place: String = consts.get("LOCATION", "")
			var same: bool = place == location and String(consts.get("SPACE", space.name)) == String(space.name) if space \
				else db.get_location(place).get("zone_type", "") == "exterior"
			if same:
				for route: Array in consts.get("ROUTES", []):
					if not _is_listed(route[1], out): # One file may borrow another's list
						out.append([route[0], route[1], folder.trim_prefix("res://") + file])
	# The ways that the directions send visitors along.
	var ways: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/walkways.json"))
	for walk: Array in ways["walks"]:
		var ends := [ways["nodes"][walk[0]], ways["nodes"][walk[1]]]
		if ends[0]["place"] in (["ship"] if space == null else [location, location + "/" + space.name]):
			out.append(["%s to %s" % [walk[0], walk[1]], [_vector(ends[0]["at"]), _vector(ends[1]["at"])], "data/walkways.json"])
	for route: Array in options.get("routes", []):
		out.append([route[0], route[1], "options"])
	return out


func _is_listed(points: Array, routes: Array) -> bool:
	return routes.any(func(r: Array) -> bool: return r[1] == points)


## A visitor's body, 2 cm wider than it is, taken along every route.
func _check_routes() -> void:
	var visitor := CapsuleShape3D.new()
	visitor.radius = 0.36
	visitor.height = 1.72
	for route: Array in _all_routes():
		var told := []
		for i in maxi(route[1].size() - 1, 1):
			var a := _world(route[1][i])
			var b := _world(route[1][mini(i + 1, route[1].size() - 1)])
			var steps := maxi(ceili(a.distance_to(b) / 0.15), 1)
			for k in steps + 1:
				var feet := a.lerp(b, float(k) / steps)
				for person in _people_in(visitor, feet + Vector3.UP * 0.9):
					if person not in told and person in people:
						told.append(person)
						_say("routes", "%s blocks '%s' (%s) near %s" % [_who(person), route[0], route[2], _at(feet)])


func _people_in(shape: Shape3D, middle: Vector3) -> Array[Person]:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = middle
	query.collision_mask = layer
	var out: Array[Person] = []
	for hit in world.intersect_shape(query, 64):
		var owner_of := (hit["collider"] as Node).get_parent() as Person
		if owner_of and owner_of not in out:
			out.append(owner_of)
	return out


func _check_doors(solid: Array, walkers: Array) -> void:
	for door: Node3D in _targets("door_portal"):
		var title := "door '%s'" % door.name
		var front := door.global_basis.z.normalized()
		for person: Person in solid:
			for part in _parts(person):
				var to := part - door.global_position
				var out := to.dot(front)
				var aside := absf(to.dot(front.cross(Vector3.UP)))
				if absf(to.y) < 1.6 and out > -0.3 and out < 1.6 + BODY and aside < 0.6 + BODY:
					_say("doors", "%s stands in front of the %s, %.2f m out" % [_who(person), title, out])
					break
		for person: Person in walkers:
			var near := _nearest(person, door.global_position)
			if near[0] < 0.8:
				_say("doors", "%s passes %.2f m from the %s, at %s" % [_who(person), near[0], title, _at(near[1])])
		var stands := PackedVector3Array()
		for out: float in [0.9, 1.4, 2.0]:
			for aside: float in [-0.6, 0.0, 0.6]:
				stands.append(door.global_position + front * out + front.cross(Vector3.UP) * aside)
		_check_sight("doors", title, door, stands)


## Portals and hotspots that a visitor here can choose.
func _targets(group: StringName) -> Array:
	return suite.get_nodes_in_group(group).filter(func(n: Node3D) -> bool:
		return n.interior_target == (layer == 2) and (space.is_ancestor_of(n) if space else main.ship_root.is_ancestor_of(n)))


## Compares what a visitor sees with and without the people.
func _check_sight(subject: String, title: String, target: Node3D, stands: PackedVector3Array) -> void:
	var seen := 0
	var hidden := {}
	var places := {}
	for place in stands:
		var feet := _stand(place)
		if feet == Vector3.INF:
			continue
		var eye := feet + Vector3.UP * 1.6
		if not _sees(eye, target, true):
			continue
		seen += 1
		var by := _blocker(eye, target)
		if by:
			hidden[by] = int(hidden.get(by, 0)) + 1
			places[by] = feet
	for person: Person in hidden:
		if person in people and hidden[person] > seen * MAY_HIDE:
			_say(subject, "%s hides the %s from %d of %d places where a visitor can stand, such as %s" % [_who(person), title, hidden[person], seen, _at(places[person])])


## The same rule as the player's own aim.
func _sees(eye: Vector3, target: Node3D, through_people: bool) -> bool:
	var to: Vector3 = target.get_approach_position()
	var hit := _ray(eye, to, through_people)
	return hit.is_empty() or target.is_ancestor_of(hit["collider"]) or eye.distance_to(hit["position"]) >= eye.distance_to(to) - 0.35


func _blocker(eye: Vector3, target: Node3D) -> Person:
	if _sees(eye, target, false):
		return null
	var hit := _ray(eye, target.get_approach_position())
	return (hit["collider"] as Node).get_parent() as Person


func _ray(from: Vector3, to: Vector3, through_people := false) -> Dictionary:
	var skip: Array[RID] = [main.player.get_rid()]
	return world.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, layer, _bodies if through_people else skip))


func _check_arrivals(solid: Array, walkers: Array) -> void:
	var points := [] # [name, world position]
	for loc: Dictionary in suite.root.get_node("FactDatabase").get_all_locations():
		var inside: bool = loc.get("zone_type", "") == "interior"
		if inside == (space != null) and (space == null or loc["id"] == location):
			points.append(["arrival at %s" % loc["id"], _vector(loc["spawn_position"])])
			for spare in loc.get("fallback_spawns", []):
				points.append(["spare arrival at %s" % loc["id"], _vector(spare)])
		if inside and space == null:
			points.append(["way out of %s" % loc["id"], _vector(loc["exit_return_position"])])
	if space:
		var markers := {}
		for door in main.interior_manager.active_interior_instance.find_children("*", "Node3D", true, false):
			if door.is_in_group("door_portal") and door.is_room_passage:
				markers[door.target_marker] = true
		for id: StringName in markers:
			var marker := space.find_child(String(id), true, false) as Node3D
			if marker:
				points.append(["arrival point %s" % id, marker.global_position])
	else:
		for door in _targets("door_portal"):
			if door.is_exterior_shortcut:
				points.append(["arrival by %s" % door.name, door.target_position])
	for extra: Array in options.get("arrivals", []):
		points.append([extra[0], _world(extra[1])])
	for point: Array in points:
		for person: Person in solid:
			var away := _to_body(person, point[1])
			if away < 0.9:
				_say("arrivals", "%s is %.2f m from '%s'" % [_who(person), away, point[0]])
		for person: Person in walkers:
			var near := _nearest(person, point[1])
			if near[0] < 0.8:
				_say("arrivals", "%s passes %.2f m from '%s', at %s" % [_who(person), near[0], point[0], _at(near[1])])


func _vector(from: Array) -> Vector3:
	return Vector3(from[0], from[1], from[2])


func _check_markers(solid: Array, walkers: Array) -> void:
	for marker: Node3D in _targets("fact_hotspot"):
		var title := "marker '%s'" % marker.name
		var beacon: Vector3 = marker.get_approach_position() + Vector3.UP * 0.24
		for person: Person in solid:
			if beacon.y < person.global_position.y + 2.1 and _to_body(person, beacon) < 0.6:
				_say("markers", "%s is %.2f m from the %s" % [_who(person), _to_body(person, beacon), title])
		for person: Person in walkers:
			var near := _nearest(person, beacon)
			if near[0] < 0.6:
				_say("markers", "%s passes %.2f m from the %s, at %s" % [_who(person), near[0], title, _at(near[1])])
		var stands := PackedVector3Array()
		for reach: float in [1.2, 2.0, 3.0]:
			for i in 16:
				stands.append(marker.get_approach_position() + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16) * reach)
		_check_sight("markers", title, marker, stands)
		_check_camera("markers", title, marker.get_camera_pose_position(), marker.get_focus_target_position(), solid, walkers)


## Activities hold their own cameras as "<name>Pose", each with "<name>Focus" or "FocusTarget".
func _check_activities(solid: Array, walkers: Array) -> void:
	var home := space if space else main.ship_root as Node3D
	for activity: Node3D in suite.get_nodes_in_group("mini_interaction"):
		if not home.is_ancestor_of(activity):
			continue
		for pose: Node3D in activity.find_children("*Pose", "Node3D", true, false):
			var kind := String(pose.name).trim_suffix("Pose")
			var focus := activity.find_child("FocusTarget" if kind == "Camera" else kind + "Focus", true, false) as Node3D
			if focus:
				_check_camera("activities", "activity '%s' (%s)" % [activity.interaction_id, pose.name], pose.global_position, focus.global_position, solid, walkers)


func _check_camera(subject: String, title: String, from: Vector3, to: Vector3, solid: Array, walkers: Array) -> void:
	for person: Person in solid:
		if _in_shot(from, to, _parts(person), _height(person)):
			_say(subject, "%s is in the camera's view of the %s" % [_who(person), title])
	for person: Person in walkers:
		var height := _height(person)
		for place in person.get_stroll().places():
			if _in_shot(from, to, PackedVector3Array([place]), height):
				_say(subject, "%s walks through the camera's view of the %s, at %s" % [_who(person), title, _at(place)])
				break


func _in_shot(from: Vector3, to: Vector3, feet: PackedVector3Array, height: float) -> bool:
	for i in feet.size():
		var top := feet[i] + Vector3.UP * (height if i == 0 else 0.6) # Then the knees of someone seated
		var near := Geometry3D.get_closest_points_between_segments(from, to, feet[i], top)
		if near[0].distance_to(near[1]) < 0.3 or Geometry3D.get_closest_point_to_segment(from, feet[i], top).distance_to(from) < 0.45:
			return true
	return false


func _check_keep_clear(solid: Array, walkers: Array) -> void:
	for place: Array in Keep.places(space, location) + (options.get("keep_clear", []) as Array):
		var low: Vector3 = place[1]
		var box := AABB(low, (place[2] as Vector3) - low)
		var title := "'%s' (%s)" % [place[0], place[3] if place.size() > 3 else "options"]
		for person: Person in solid:
			if Array(_parts(person)).any(func(p: Vector3) -> bool: return _in_box(box, p, BODY)):
				_say("keep_clear", "%s is in %s" % [_who(person), title])
		if place[0] in options.get("walkers_may_pass", []):
			continue
		for person: Person in walkers:
			for at in person.get_stroll().places():
				if _in_box(box, at, BODY):
					_say("keep_clear", "%s walks through %s at %s" % [_who(person), title, _at(at)])
					break


## Feet and head both count, because some places start above the floor.
func _in_box(box: AABB, feet: Vector3, radius: float) -> bool:
	var local := space.to_local(feet) if space else main.ship_root.to_local(feet) as Vector3
	return AABB(local + Vector3(-radius, 0.05, -radius), Vector3(radius * 2, 1.6, radius * 2)).intersects(box)


# --- Ways round people ---


## Every place near these people where a visitor could stand, as if the people were not there.
func _map_ways() -> void:
	var waiting: Array = []
	for person in people:
		if person.body:
			for i in 12:
				for reach: float in [0.7, 1.2]:
					var cell := _cell(person.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12) * reach)
					if cell and not _cells.has(cell[0]):
						_cells[cell[0]] = cell[1]
						waiting.append(cell[0])
	while waiting:
		var key: Vector3i = waiting.pop_back()
		var from: Vector3 = _cells[key]
		for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var cell := _cell(from + way * CELL)
			if cell and not _cells.has(cell[0]) and absf(cell[1].y - from.y) < STEP_UP and people.any(func(p: Person) -> bool: return p.body and _apart(p.global_position, cell[1]) < NEARBY):
				_cells[cell[0]] = cell[1]
				waiting.append(cell[0])


## [key, feet] of the grid place nearest this point, or an empty list if nobody can stand there.
func _cell(near: Vector3) -> Array:
	var feet := _stand(Vector3(snappedf(near.x, CELL), near.y, snappedf(near.z, CELL)))
	return [] if feet == Vector3.INF else [Vector3i(roundi(feet.x / CELL), roundi(feet.y / 1.2), roundi(feet.z / CELL)), feet]


## The floor there, if a visitor has room to stand on it.
func _stand(place: Vector3) -> Vector3:
	var hit := _ray(place + Vector3.UP * 0.7, place + Vector3.DOWN * 0.7, true)
	if hit.is_empty() or hit["normal"].angle_to(Vector3.UP) > main.player.floor_max_angle:
		return Vector3.INF
	var shape: CapsuleShape3D = main.player.get_node("CollisionShape3D").shape
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	# On a slope a capsule rests on its side, so its middle is higher.
	query.transform.origin = hit["position"] + Vector3.UP * (shape.height * 0.5 + 0.04 + shape.radius * (1.0 / hit["normal"].y - 1.0))
	query.collision_mask = layer
	query.exclude = _bodies
	return hit["position"] if world.intersect_shape(query, 1).is_empty() else Vector3.INF


func _check_ways(solid: Array) -> void:
	if solid.is_empty():
		return
	var whole := _split(_cells.keys())
	var taken := {}
	for key: Vector3i in _cells:
		if solid.any(func(p: Person) -> bool: return _touches(p, _cells[key])):
			taken[key] = true
	for area: Array in whole:
		var left := _split(area.filter(func(k: Vector3i) -> bool: return not taken.has(k)))
		left.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
		for pocket: Array in left.slice(1):
			var farthest := 0.0
			var by: Person = null
			var closest := INF
			for key: Vector3i in pocket:
				var least := INF
				for person: Person in solid:
					var away := _apart(person.global_position, _cells[key])
					least = minf(least, away)
					if away < closest:
						closest = away
						by = person
				farthest = maxf(farthest, least)
			var size: float = pocket.size() * CELL * CELL
			if by in people and (size >= POCKET or farthest > Person.ROOM_TO_ARRIVE):
				_say("ways", "%s closes the way between %s and %s, and cuts off %.1f m²" % [_who(by), _at(_cells[pocket[pocket.size() / 2]]), _at(_cells[left[0][left[0].size() / 2]]), size])


## Would a visitor standing here touch this person?
func _touches(person: Person, feet: Vector3) -> bool:
	if absf(feet.y - person.global_position.y) > 1.7:
		return false
	var radius: float = main.player.get_node("CollisionShape3D").shape.radius
	if person.clip in Person.SEATED:
		var local := person.to_local(feet)
		var size := _height(person) / 1.4
		var legs := Rect2(-0.21, -0.50 * size, 0.42, 0.50 * size)
		var near := Vector2(local.x, local.z).clamp(legs.position, legs.end)
		return near.distance_to(Vector2(local.x, local.z)) < radius or Vector2(local.x, local.z).length() < radius + 0.2
	return _apart(feet, person.global_position) < radius + (person.body.get_child(0) as CollisionShape3D).shape.radius


## Groups of places that a visitor can walk between.
func _split(keys: Array) -> Array:
	var left := {}
	for key: Vector3i in keys:
		left[key] = true
	var out := []
	while left:
		var start: Vector3i = left.keys()[0]
		left.erase(start)
		var group := [start]
		var at := 0
		while at < group.size():
			var key: Vector3i = group[at]
			at += 1
			for way: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
				for level in [0, 1, -1]:
					var next := key + way + Vector3i(0, level, 0)
					if left.has(next) and absf((_cells[next] as Vector3).y - (_cells[key] as Vector3).y) < STEP_UP:
						left.erase(next)
						group.append(next)
		out.append(group)
	return out


# --- Distances ---


func _apart(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() if absf(a.y - b.y) < 2.2 else INF


func _height(person: Person) -> float:
	var tall := float(Person.info(person.figure).get("height", 1.75))
	return 0.455 + 0.5 * tall if person.clip in Person.SEATED else tall


## The middle of a person at floor level, and for someone seated also their knees and feet.
func _parts(person: Person) -> PackedVector3Array:
	var out := PackedVector3Array([person.global_position])
	if person.clip in Person.SEATED:
		out.append(person.global_position - person.global_basis.z * 0.45)
	return out


func _to_body(person: Person, place: Vector3) -> float:
	var least := INF
	for part in _parts(person):
		least = minf(least, _apart(part, place))
	return least


## [metres, place] of a walker's nearest approach.
func _nearest(person: Person, to: Vector3) -> Array:
	var out := [INF, Vector3.ZERO]
	for place in person.get_stroll().places():
		var away := _apart(place, to)
		if away < out[0]:
			out = [away, place]
	return out
