extends RefCounted

## Nobody can walk off the ship. From every place where a visitor can arrive on deck, this goes
## everywhere that their body fits, and looks for a place with no deck under it.

const LOCATION := "boat_deck"
const VIEWS := [["behind_the_raft", Vector3(7.9, 18.30, -70.0), -70, -8]]
## Metres from one place to the next, and how far a foot may go down without falling.
const STEP := 0.125
const DOWN := 0.75
## The feet are held this far up, so that the slope of a stair does not count as a wall.
const LIFT := 0.22
const RADIUS := 0.28   ## A little slim, so that no gap falls between two places.
const TALL := 1.7
const FLOOR_NORMAL := 0.669   ## 48 degrees, as in player_controller.gd.

var _space: PhysicsDirectSpaceState3D
var _body := PhysicsShapeQueryParameters3D.new()


func check(suite: SceneTree, main: Node, _room: Node3D) -> void:
	await suite.physics_frame
	_space = main.player.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = TALL - LIFT
	_body.shape = shape
	_body.collision_mask = 1
	_body.exclude = [main.player.get_rid()]

	var starts: Array[Vector3] = []
	var db := suite.root.get_node("FactDatabase")
	for id: String in db.locations_by_id:
		var place: Dictionary = db.get_location(id)
		if place["zone_type"] != "interior":
			starts.append(db.vec3_from_array(place["spawn_position"]))
	for id: String in main.hud.guide._nodes:
		if main.hud.guide._nodes[id]["place"] == "ship":
			starts.append(main.hud.guide._nodes[id]["at"])
	var falls: Array[Vector3] = []
	var reached := _walk_everywhere(starts, falls)
	suite._assert(reached.size() > 20000, "Looked at %d places on the open decks" % reached.size())
	suite._assert(falls.is_empty(), "No way off the edge of a deck: %d found %s" % [falls.size(), _groups(falls)])


func _walk_everywhere(starts: Array[Vector3], falls: Array[Vector3]) -> Dictionary:
	var reached := {}
	var open: Array[Vector3] = []
	for start in starts:
		var on := Vector3(snappedf(start.x, STEP), start.y, snappedf(start.z, STEP))
		var y := _floor(on + Vector3.UP * 0.4, 1.2)
		if y != -INF and _fits(Vector3(on.x, y, on.z)):
			on.y = y
			reached[_key(on)] = on
			open.append(on)
	var next := 0
	while next < open.size():
		var from := open[next]
		next += 1
		for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var to := from + way * STEP
			_body.transform.origin = from + Vector3.UP * (LIFT + (TALL - LIFT) / 2.0)
			_body.motion = way * STEP
			if _space.cast_motion(_body)[0] < 1.0:
				continue
			var y := _floor(to + Vector3.UP * LIFT, DOWN + LIFT)
			# A move that starts in touch with something is not stopped by it.
			if not _fits(Vector3(to.x, from.y if y == -INF else y, to.z)):
				continue
			if y == -INF:
				# On the brink the body still stands on what is behind it.
				if _floor(to + way * RADIUS + Vector3.UP * LIFT, DOWN + LIFT) == -INF:
					falls.append(to)
				continue
			to.y = y
			if not reached.has(_key(to)):
				reached[_key(to)] = from
				open.append(to)
	return reached


static func _key(at: Vector3) -> Vector3i:
	return Vector3i(roundi(at.x / STEP), roundi(at.y / 1.0), roundi(at.z / STEP))


func _fits(feet: Vector3) -> bool:
	_body.transform.origin = feet + Vector3.UP * (LIFT + (TALL - LIFT) / 2.0)
	_body.motion = Vector3.ZERO
	return _space.intersect_shape(_body, 1).is_empty()


func _floor(from: Vector3, down: float) -> float:
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * down, 1, _body.exclude))
	return hit["position"].y if not hit.is_empty() and hit["normal"].y > FLOOR_NORMAL else -INF


## The places in words, one for each stretch of 2 m.
static func _groups(falls: Array[Vector3]) -> Array:
	var out := {}
	for at in falls:
		out[at.snapped(Vector3(4, 2, 8))] = at
	return out.values().slice(0, 40)
