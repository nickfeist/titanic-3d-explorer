class_name Guide
extends Node

## Finds the way on foot to any place or story, as written steps and a point to walk to.
## Its goal is the place or story chosen on the map, or else the next stop of the route.
##
## data/walkways.json holds the ways through the ship. New stories need nothing there: a
## story is found by its marker, and until its room is loaded, by the room's door.

signal changed()

const DATA := "res://data/walkways.json"
const SHIP := "ship"
## How often the visitor's position is checked, in seconds.
const INTERVAL := 0.1
const REACHED := 0.9
## Near enough to a door for its plate, and not a marker beside it, to answer to E.
const AT_DOOR := 0.6
## Used at stairs, which have posts at their ends, and at corners.
const REACHED_EXACTLY := 0.35
## Off the way by this much, on stairs and elsewhere, and it is planned again from the feet.
const STRAYED := 3.0
const BESIDE := 0.5
## How far ahead the path meets a walk that the visitor is beside. People walk along a wide deck
## next to the line of a walk and never on it, so a path to the nearest point of it, abreast of
## them, would at their next step lie behind.
const JOIN_AHEAD := 8.0
## A path across open deck, where no one drew a walk, keeps this far from posts and rails.
const ROOM := 0.45
const LEVEL := 1.2
## A walk shorter than this is part of the step before or after it.
const SHORT := 2.5
const DOOR_COST := 4.0
## Added to a way that something seems to block, so it is used only if there is no other. It is
## longer than any walk on the ship: from one Bridge wing round to the other is over 70 m.
const BLOCKED_COST := 1000.0
const EYE := 1.6
## How far the path on the floor goes on from the end of the way, towards a door or marker.
const LAST_STEPS := 2.5

## The main scene. Set before this node enters the tree.
var main: Node
## "place", "story" or "" for none. A goal chosen on the map comes before the route.
var chosen_kind := ""
var chosen_id := ""

var _nodes: Dictionary = {}
var _stairs: Dictionary = {}
var _walks: Array = []
var _doors: Array = []
var _story_nodes: Dictionary = {}
var _portals: Dictionary = {}

## Points still to pass: {"place", "at", "name", "stair", "door"}. "at" is in the place's own metres.
var _path: Array[Dictionary] = []
var _planned_for := ""
## Goes up whenever `_path` changes.
var way_version := 0
var _origin := Vector3.ZERO
var _marker: Node3D = null
var _last_step := ""
var _wait := 0.0


func _ready() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not data is Dictionary:
		push_error("Guide: cannot read " + DATA)
		return
	_stairs = data["stairs"]
	_doors = data["doors"]
	_story_nodes = data["stories"]
	for id: String in data["nodes"]:
		var node: Dictionary = data["nodes"][id]
		_nodes[id] = {"place": node["place"], "at": FactDatabase.vec3_from_array(node["at"]), "name": node["name"]}
	for walk: Array in data["walks"]:
		_walks.append({"a": str(walk[0]), "b": str(walk[1]), "stair": str(walk[2]) if walk.size() > 2 else ""})
	GameState.route_changed.connect(func(_id: String, _stop: int) -> void: refresh())
	GameState.discovery_added.connect(_on_story_opened)
	GameState.progress_reset.connect(stop)
	if main != null:
		main.get_node("InputRouter").interact_requested.connect(_on_interact)
		main.get_node("InteriorManager").transfer_finished.connect(func(_zone: String, _ok: bool) -> void: refresh())


# --- Choosing where to go ---

func to_place(zone_id: String) -> bool:
	return _choose("place", zone_id) if FactDatabase.has_location(zone_id) else false


func to_story(fact_id: String) -> bool:
	return _choose("story", fact_id) if FactDatabase.has_fact(fact_id) else false


## Forgets the place or story chosen on the map. A route in progress takes over again.
func stop() -> void:
	chosen_kind = ""
	chosen_id = ""
	refresh()


func _choose(kind: String, id: String) -> bool:
	chosen_kind = kind
	chosen_id = id
	refresh()
	return true


## {"kind", "id", "zone"} of the present goal, or empty.
func goal() -> Dictionary:
	if chosen_kind == "place":
		return {"kind": "place", "id": chosen_id, "zone": chosen_id}
	var fact_id := chosen_id
	if chosen_kind == "":
		var stop_now := GameState.get_current_route_stop()
		fact_id = str(stop_now.get("fact_id", ""))
		if fact_id == "":
			return {}
		if not FactDatabase.has_fact(fact_id):
			return {"kind": "place", "id": str(stop_now.get("zone", "")), "zone": str(stop_now.get("zone", ""))}
	return {"kind": "story", "id": fact_id, "zone": str(FactDatabase.get_fact(fact_id).get("zone", ""))}


## What the goal is called. A story not yet found shows its question, not its title.
func goal_name() -> String:
	var to := goal()
	if to.is_empty():
		return ""
	return story_name(to["id"]) if to["kind"] == "story" else str(FactDatabase.get_location(to["id"]).get("name", to["id"]))


static func story_name(fact_id: String) -> String:
	var fact := FactDatabase.get_fact(fact_id)
	return str(fact.get("title", fact_id)) if GameState.is_fact_discovered(fact_id) else "“%s”" % fact.get("prompt_question", "")


## A route that still has something to find, other than the one that has just ended.
static func next_route() -> Dictionary:
	for id: String in FactDatabase.routes_by_id:
		if id != GameState.active_route_id and found_on(id) < FactDatabase.get_route(id)["stops"].size():
			return FactDatabase.get_route(id)
	return {}


static func found_on(route_id: String) -> int:
	return FactDatabase.get_route(route_id).get("stops", []).filter(
		func(s: Dictionary) -> bool: return GameState.is_fact_discovered(str(s["fact_id"]))).size()


# --- Following the visitor ---

## Plans again from where the visitor stands.
func refresh() -> void:
	_plan()
	changed.emit()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = INTERVAL
	if main == null or main.interior_manager.is_transferring:
		return
	if chosen_kind == "place" and _is_at_place(chosen_id):
		var reached := goal_name()
		stop()
		GameState.post_caption("You have reached %s." % reached, 4.0)
		return
	if goal().is_empty():
		return
	if _goal_key() != _planned_for or _has_strayed():
		_plan()
	_pass_points()
	var now := "%s|%s" % [_planned_for, current_step()]
	if now != _last_step:
		_last_step = now
		changed.emit()


func _is_at_place(zone_id: String) -> bool:
	return GameState.current_zone_id == zone_id and main.interior_manager.is_indoors == (FactDatabase.get_location(zone_id)["zone_type"] == "interior")


func _goal_key() -> String:
	var to := goal()
	return "%s %s %s" % [to.get("kind", ""), to.get("id", ""), _here()]


## The visitor's place: "ship", or the room, with its space if it has more than one.
func _here() -> String:
	var rooms: Node = main.interior_manager
	if not rooms.is_indoors:
		return SHIP
	return _place_of(rooms.active_space)


func _place_of(space: Node3D) -> String:
	var room: String = main.interior_manager.active_interior_id
	return "%s/%s" % [room, space.name] if is_instance_valid(space) and space.is_in_group("room_space") else room


## The space the visitor is in, or null on deck, where positions are the ship's own.
func _space() -> Node3D:
	return main.interior_manager.active_space if main.interior_manager.is_indoors else null


func _position() -> Vector3:
	var space := _space()
	var at: Vector3 = main.player.global_position
	return space.to_local(at) if space != null else at


func _has_strayed() -> bool:
	if _path.is_empty():
		return false
	var here := _position()
	var nearest := Geometry3D.get_closest_point_to_segment(here, _origin, _path[0]["at"])
	var aside := _flat(nearest, here)
	# At a stair's post, the straight way on runs into its handrail.
	return absf(nearest.y - here.y) > 2.0 or aside > (BESIDE if _path[0]["stair"] == "" else STRAYED) \
		or (_path[0]["stair"] != "" and aside > REACHED_EXACTLY and not _is_clear(here, _path[0]["at"]))


func _pass_points() -> void:
	var here := _position()
	while _path.size() > 1 and _path[1]["door"] == "":
		var at: Vector3 = _path[0]["at"]
		var onward := Geometry3D.get_closest_point_to_segment(here, at, _path[1]["at"])
		var open_way: bool = _path[0]["stair"] + _path[1]["stair"] == "" and _flat(at, here) < 4.0 and _is_clear(here, _path[1]["at"])
		var close := REACHED if open_way else REACHED_EXACTLY
		var reached := _flat(at, here) < close or (_flat(onward, here) < close and _flat(onward, at) > close)
		if not reached or absf(onward.y - here.y) > LEVEL:
			return
		_origin = at
		_path.remove_at(0)
		way_version += 1


func _on_interact() -> void:
	var target: Node = main.player.get_selected_target()
	if target != null and target.is_in_group("fact_hotspot"):
		_on_story_opened(target.fact_id)


func _on_story_opened(fact_id: String) -> void:
	if chosen_kind == "story" and chosen_id == fact_id:
		stop()


# --- What the HUD and the map show ---

## Where to walk or look next, in the world. {} if there is nothing to point at.
## "at" is the point, "text" what it is, and "aim" is true for a door or marker in reach.
func pointer() -> Dictionary:
	if _path.is_empty():
		return {}
	var first := _path[0]
	var left := _flat(first["at"], _position())
	if left < AT_DOOR and _path.size() > 1 and _path[1]["door"] != "":
		var portal := _portal(_path[1]["door"])
		if portal != null and _is_in_reach(portal):
			return {"at": portal.get_approach_position(), "text": "Door: press E", "aim": true}
	if _path.size() == 1 and is_instance_valid(_marker) and _marker.is_visible_in_tree():
		# At the edge of its reach, a marker loses the visitor's eye to a neighbour with a longer one.
		var well_within: bool = main.player.head.global_position.distance_to(_marker.get_approach_position()) < _marker.get_interaction_radius() * 0.75
		if left < (REACHED if well_within else REACHED_EXACTLY) and _is_in_reach(_marker):
			return {"at": _marker.get_approach_position(), "text": "Brass marker: press E", "aim": true}
	var space := _space()
	return {"at": space.to_global(first["at"]) if space != null else first["at"], "text": "", "aim": false}


## True if there is somewhere to walk to.
func has_way() -> bool:
	return not _path.is_empty()


## The goal and place that the present way was planned for.
func planned_for() -> String:
	return _planned_for


## The way to the next door, or to the goal, as points in the world: {"points", "stairs"}.
## "stairs" holds for each point whether a stair leads to it.
func trail() -> Dictionary:
	var points := PackedVector3Array([_origin])
	var stairs := [false]
	var target: Node3D = _marker
	for point in _path:
		if point["door"] != "":
			target = _portal(point["door"])
			break
		if points[-1].distance_to(point["at"]) > 0.05:
			points.append(point["at"])
			stairs.append(point["stair"] != "")
	if is_instance_valid(target):
		var on := _last_steps(points[-1], target)
		if on != points[-1]:
			points.append(on)
			stairs.append(false)
	var space := _space()
	if space != null:
		points = space.global_transform * points
	return {"points": points, "stairs": stairs}


## From the end of the way towards a door or marker, as far as the floor is open.
func _last_steps(from: Vector3, target: Node3D) -> Vector3:
	var at: Vector3 = target.get_approach_position()
	var space := _space()
	if space != null:
		at = space.to_local(at)
	var on := from.move_toward(Vector3(at.x, from.y, at.z), minf(LAST_STEPS, maxf(_flat(from, at) - 0.2, 0.0)))
	on = from.lerp(on, _clear_share(from, on))
	return on if _flat(from, on) > 0.4 and _has_floor(on) else from


func _has_floor(at: Vector3) -> bool:
	var space := _space()
	if space != null:
		at = space.to_global(at)
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.3, 1 if space == null else 2, [main.player.get_rid()])
	return not main.player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## True if E would work from here, once the visitor looks at the door or marker.
func _is_in_reach(target: Node3D) -> bool:
	var eye: Vector3 = main.player.head.global_position
	var at: Vector3 = target.get_approach_position()
	return eye.distance_to(at) < target.get_interaction_radius() and _sees(null, eye, at, 2 if main.interior_manager.is_indoors else 1)


func current_step() -> String:
	var all := steps()
	return all[0] if not all.is_empty() else ""


## The rest of the way in words, one string for each step.
func steps(with_distance := false) -> Array[String]:
	var out: Array[String] = []
	for leg in _legs():
		var far := ", about %d m" % (maxi(roundi(leg["length"] / 5.0), 1) * 5) if with_distance and leg["length"] > SHORT else ""
		out.append("%s%s%s" % [leg["text"], far, "" if str(leg["text"]).ends_with("”") else "."])
	return out


func _legs() -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	if _path.is_empty():
		return legs
	var from := _position()
	for point in _path:
		var at: Vector3 = point["at"]
		var last: Dictionary = legs[-1] if not legs.is_empty() else {}
		if point["door"] != "":
			legs.append({"kind": "door", "length": 0.0, "text": point["say"]})
		elif point["stair"] != "":
			if last.get("kind", "") != point["stair"]:
				last = {"kind": point["stair"], "length": 0.0, "from": from}
				legs.append(last)
			last["length"] += from.distance_to(at)
			var up: bool = at.y > last["from"].y
			var stair: Dictionary = _stairs[point["stair"]]
			last["text"] = "Go %s %s to %s" % ["up" if up else "down", stair["name"], stair["top" if up else "bottom"]]
		else:
			var length := _flat(from, at)
			if last.get("kind", "") != "walk" or (last["way"] != _way(from, at) and length > SHORT and last["length"] > SHORT):
				last = {"kind": "walk", "length": 0.0, "from": from}
				legs.append(last)
			last["length"] += length
			last["way"] = _way(last["from"], at)
			last["text"] = "Walk %s to %s" % [last["way"], point["name"]]
		from = at
	# A few paces between two stairs or doors are not worth reading.
	legs = legs.filter(func(leg: Dictionary) -> bool: return leg["kind"] != "walk" or leg["length"] > SHORT)
	var to := goal()
	if to.get("kind", "") == "story":
		var inside := "Inside, look" if not legs.is_empty() and legs[-1]["kind"] == "door" else "Look"
		legs.append({"kind": "story", "length": 0.0, "text": "%s for the brass marker, %s" % [inside, story_name(to["id"])]})
	elif legs.is_empty():
		legs.append({"kind": "place", "length": 0.0, "text": "You are there"})
	return legs


static func _way(from: Vector3, to: Vector3) -> String:
	var by := to - from
	if absf(by.z) >= absf(by.x):
		return "forward" if by.z < 0.0 else "aft"
	return "to starboard" if by.x > 0.0 else "to port"


# --- Planning ---

func _plan() -> void:
	way_version += 1
	_path = []
	_marker = null
	_planned_for = ""
	if main == null or not main.is_node_ready() or main.player == null or goal().is_empty():
		return
	_planned_for = _goal_key()
	_origin = _position()
	var ends := _goal_ends(goal())
	var left := _distances(ends)
	var start := _start(left, ends)
	if start.is_empty():
		return
	if _flat(start["at"], _origin) > REACHED_EXACTLY:
		_path.append(_point(_here(), start["at"], _name_near(start), ""))
	else:
		_origin = start["at"]
	if start["straight"]:
		_finish(ends)
		_join_ahead()
		return
	var id: String = start["to"]
	_path.append(_point(_here(), _nodes[id]["at"], _nodes[id]["name"], start["walk"]["stair"]))
	while left[id]["next"] != "":
		var step: Dictionary = left[id]
		id = step["next"]
		_path.append(_point(_nodes[id]["place"], _nodes[id]["at"], _nodes[id]["name"], step["stair"], step["door"], step["say"]))
	_finish(ends)
	_join_ahead()


## Turns the first point, on the walk beside the visitor, into one as far along it as they can
## go to in a straight line. Stairs and doors need their own points, so it stops before those.
func _join_ahead() -> void:
	if _path.size() < 2 or _flat(_path[0]["at"], _origin) <= REACHED_EXACTLY:
		return
	# Every metre along the way: [point, the first of `_path` after it]
	var spots: Array = []
	var gone := 0.0
	for i in range(1, _path.size()):
		if _path[i]["stair"] + _path[i]["door"] != "" or gone >= JOIN_AHEAD:
			break
		var a: Vector3 = _path[i - 1]["at"]
		var b: Vector3 = _path[i]["at"]
		var long := a.distance_to(b)
		var count := maxi(ceili(long), 1)
		for k in range(1, count + 1):
			if gone + long * k / count <= JOIN_AHEAD:
				spots.append([a.lerp(b, float(k) / count), i])
		gone += long
	spots.reverse()
	for spot: Array in spots:
		var at: Vector3 = spot[0]
		if absf(at.y - _origin.y) > LEVEL or _clear_share(_origin, at, ROOM, [0.55, 1.0, 1.4]) < 1.0 or not _is_floored(_origin, at):
			continue
		var next: int = spot[1]
		var name_: String = _path[next]["name"]
		var place: String = _path[next]["place"]
		_path = _path.slice(next)
		if at.distance_to(_path[0]["at"]) > 0.05:
			_path.push_front(_point(place, at, name_, ""))
		return


func _is_floored(from: Vector3, to: Vector3) -> bool:
	var count := maxi(ceili(from.distance_to(to)), 1)
	return range(1, count + 1).all(func(k: int) -> bool: return _has_floor(from.lerp(to, float(k) / count)))


func _finish(ends: Dictionary) -> void:
	# The goal lies along a walk, not always at the end of one.
	if _path.is_empty() or _path[-1]["at"].distance_to(ends["at"]) > 0.5:
		_path.append(_point(ends["place"], ends["at"], ends["name"], ends["stair"]))
	else:
		_path[-1]["name"] = ends["name"]


func _point(place: String, at: Vector3, name_: String, stair: String, door := "", say := "") -> Dictionary:
	return {"place": place, "at": at, "name": name_, "stair": stair, "door": door, "say": say}


## Where the goal joins the walks: {"place", "at", "name", "stair", "from": {node: metres}}.
func _goal_ends(to: Dictionary) -> Dictionary:
	var zone: String = to["zone"]
	var place := FactDatabase.get_location(zone)
	var indoors := str(place.get("zone_type", "")) == "interior"
	if to["kind"] == "story":
		_marker = _find_marker(to["id"], indoors)
		if _marker != null:
			var space := _space_of(_marker) if indoors else null
			var at: Vector3 = _marker.get_approach_position()
			return _join(_place_of(space) if indoors else SHIP, space.to_local(at) if space else at, _marker, space)
		if _story_nodes.has(to["id"]):
			return _at_node(_story_nodes[to["id"]])
	if indoors:
		for door: Dictionary in _doors:
			if _nodes[door["from"]]["place"] == SHIP and str(_nodes[door["to"]]["place"]).get_slice("/", 0) == zone:
				return _at_node(door["to"])
	return _join(SHIP, FactDatabase.vec3_from_array(place.get("spawn_position", [])))


func _at_node(id: String) -> Dictionary:
	return {"place": _nodes[id]["place"], "at": _nodes[id]["at"], "name": _nodes[id]["name"], "stair": "", "from": {id: 0.0}}


## The place on the walks from which a marker can be used, or that is nearest to a point.
func _join(place: String, at: Vector3, marker: Node3D = null, space: Node3D = null) -> Dictionary:
	var best := {}
	var least := INF
	for walk: Dictionary in _walks:
		var a: Vector3 = _nodes[walk["a"]]["at"]
		var b: Vector3 = _nodes[walk["b"]]["at"]
		if _nodes[walk["a"]]["place"] != place or walk["stair"] != "":
			continue
		var q := _closest(at, a, b)
		var rise := at.y - q.y
		if marker != null:
			rise -= EYE - 0.6
		var cost := _flat(q, at) + absf(rise) * 4.0
		if marker != null and (q + Vector3.UP * EYE).distance_to(at) > marker.get_interaction_radius() - 0.6:
			cost += BLOCKED_COST
		elif marker != null and cost < least and not _sees(space, q + Vector3.UP * EYE, at):
			cost += BLOCKED_COST
		if cost < least:
			least = cost
			var end: String = walk["a"] if q.distance_to(a) <= q.distance_to(b) else walk["b"]
			best = {"place": place, "at": q, "name": _nodes[end]["name"], "stair": "", "from": {walk["a"]: q.distance_to(a), walk["b"]: q.distance_to(b)}}
	return best


## The way from every node to the goal: node -> {"left", "next", "stair", "door", "say"}.
func _distances(ends: Dictionary) -> Dictionary:
	var links: Dictionary = {}
	for walk: Dictionary in _walks:
		var length: float = _nodes[walk["a"]]["at"].distance_to(_nodes[walk["b"]]["at"])
		for ab: Array in [[walk["a"], walk["b"]], [walk["b"], walk["a"]]]:
			links.get_or_add(ab[1], []).append([ab[0], length, walk["stair"], "", ""])
	for door: Dictionary in _doors:
		links.get_or_add(door["to"], []).append([door["from"], DOOR_COST, "", door["portal"], door["say"]])
	var out: Dictionary = {}
	var open: Dictionary = {}
	for id: String in ends["from"]:
		open[id] = {"left": ends["from"][id], "next": "", "stair": "", "door": "", "say": ""}
	while not open.is_empty():
		var id: String = open.keys()[0]
		for other: String in open:
			if open[other]["left"] < open[id]["left"]:
				id = other
		out[id] = open[id]
		open.erase(id)
		for link: Array in links.get(id, []):
			var total: float = out[id]["left"] + link[1]
			if not out.has(link[0]) and (not open.has(link[0]) or open[link[0]]["left"] > total):
				open[link[0]] = {"left": total, "next": id, "stair": link[2], "door": link[3], "say": link[4]}
	return out


## Where the visitor joins the walks: {"walk", "at", "to", "straight"}. "to" is the end to
## make for, and "straight" is true if the goal lies on the same walk, or in plain reach.
func _start(left: Dictionary, ends: Dictionary) -> Dictionary:
	var here := _here()
	var best := {}
	var least := INF
	if ends["place"] == here and _flat(ends["at"], _origin) < 12.0 and absf(ends["at"].y - _origin.y) < 0.5 and _is_clear(_origin, ends["at"]):
		return {"walk": _walks[0], "at": _origin, "to": "", "straight": true}
	for walk: Dictionary in _walks:
		if _nodes[walk["a"]]["place"] != here:
			continue
		var a: Vector3 = _nodes[walk["a"]]["at"]
		var b: Vector3 = _nodes[walk["b"]]["at"]
		var q := _closest(_origin, a, b)
		var rise := absf(q.y - _origin.y)
		var cost := _flat(q, _origin) * 1.3 + (rise * 20.0 if rise > LEVEL else 0.0)
		var to := ""
		var onward := INF
		for end: String in [walk["a"], walk["b"]]:
			var total: float = q.distance_to(_nodes[end]["at"]) + left[end]["left"] if left.has(end) else INF
			if total < onward:
				onward = total
				to = end
		var straight: bool = ends["from"].has(walk["a"]) and ends["from"].has(walk["b"])
		if straight:
			onward = q.distance_to(ends["at"])
		cost += onward
		if cost >= least:
			continue
		if _flat(q, _origin) > 0.4 and not _is_clear(_origin, q):
			cost += BLOCKED_COST
		if cost < least:
			least = cost
			best = {"walk": walk, "at": q, "to": to, "straight": straight}
	return best


func _name_near(start: Dictionary) -> String:
	var a: String = start["walk"]["a"]
	var b: String = start["walk"]["b"]
	return _nodes[a if start["at"].distance_to(_nodes[a]["at"]) < start["at"].distance_to(_nodes[b]["at"]) else b]["name"]


static func _closest(at: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var flat := Vector2(b.x - a.x, b.z - a.z)
	var along := clampf(Vector2(at.x - a.x, at.z - a.z).dot(flat) / maxf(flat.length_squared(), 0.0001), 0.0, 1.0)
	return a.lerp(b, along)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- The world ---

func _find_marker(fact_id: String, indoors: bool) -> Node3D:
	for node in get_tree().get_nodes_in_group("fact_hotspot"):
		if node.fact_id == fact_id and node.interior_target == indoors and not node.is_queued_for_deletion():
			return node
	return null


func _space_of(node: Node) -> Node3D:
	while node != null and node != main.interior_manager.active_interior_instance:
		if node.is_in_group("room_space"):
			return node
		node = node.get_parent()
	return main.interior_manager.active_interior_instance


func _portal(portal_id: String) -> Node3D:
	if not is_instance_valid(_portals.get(portal_id)):
		for node in get_tree().get_nodes_in_group("door_portal"):
			if node.portal_id == portal_id:
				_portals[portal_id] = node
	return _portals.get(portal_id) if is_instance_valid(_portals.get(portal_id)) else null


## True if a visitor, not just a line, can pass: a ball a little slimmer than they are is
## moved along the way at knee and head height.
func _is_clear(from: Vector3, to: Vector3) -> bool:
	return _clear_share(from, to) >= 1.0


## How much of the way such a visitor can go, from 0 to 1.
func _clear_share(from: Vector3, to: Vector3, radius := 0.3, heights: Array[float] = [0.75, 1.4]) -> float:
	var share := 1.0
	var space := _space()
	if space != null:
		from = space.to_global(from)
		to = space.to_global(to)
	var ball := SphereShape3D.new()
	ball.radius = radius
	var move := PhysicsShapeQueryParameters3D.new()
	move.shape = ball
	move.motion = to - from
	move.collision_mask = 1 if space == null else 2
	move.exclude = [main.player.get_rid()]
	for height in heights:
		move.transform.origin = from + Vector3.UP * height
		share = minf(share, main.player.get_world_3d().direct_space_state.cast_motion(move)[0])
	return share


## The same test as the visitor's own aim. Positions are in the space's metres, or the ship's if null.
func _sees(space: Node3D, from: Vector3, to: Vector3, layer := 1) -> bool:
	if space != null:
		from = space.to_global(from)
		to = space.to_global(to)
		layer = 2
	var ray := PhysicsRayQueryParameters3D.create(from, to, layer, [main.player.get_rid()])
	var hit: Dictionary = main.player.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or from.distance_to(hit["position"]) >= from.distance_to(to) - 0.35
