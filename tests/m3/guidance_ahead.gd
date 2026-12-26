extends "res://tests/fixtures/f16_follower.gd"

## The path on the floor leads on, and never back, for a visitor who walks beside the line of a
## walk as people do, and not on it.

const LOCATION := "boat_deck"
const VIEWS := [
	["beside", Vector3(8.1, 18.08, -62.5), 18, -4],
]
const PACE := 0.35


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	var path: GuidePath = main.hud._path
	var behind: Array[String] = []
	var looked := 0
	for id: String in guide._nodes:
		if guide._nodes[id]["place"] != Guide.SHIP:
			continue
		# Towards both ends of the ship, along every level walk that is part of the way there.
		for goal: String in ["bow", "stern"]:
			player.global_position = guide._nodes[id]["at"]
			player.velocity = Vector3.ZERO
			await suite._physics(2)
			guide.to_place(goal)
			if guide._path.is_empty() or guide._path[0]["stair"] + guide._path[0]["door"] != "":
				continue
			var from: Vector3 = guide._origin
			var on: Vector3 = guide._path[0]["at"] - from
			if Vector2(on.x, on.z).length() < 6.0:
				continue
			var way := Vector3(on.x, 0, on.z).normalized()
			var side := way.cross(Vector3.UP)
			for aside: float in [-1.8, -0.9, 0.9, 1.8]:
				var spot := from + side * aside
				if not guide._is_clear(from, spot) or not guide._is_floored(from, spot):
					continue
				guide.refresh()
				# To within 3 m of the corner, where the way may well turn back past the visitor.
				var gone := 0.0
				while gone < on.length() - 3.0:
					var at := spot + on.normalized() * gone
					var space := guide._space()
					if space != null or not guide._has_floor(at) or not guide._is_clear(at, at + way * 0.8):
						break
					player.global_position = at
					player.velocity = Vector3.ZERO
					player.set_look_angles(atan2(-way.x, -way.z), 0.0)
					player.force_update_transform()
					guide._wait = 0.0
					guide._process(0.0)
					path.step(1.0, true)
					if not path.visible:
						break
					looked += 1
					var to: Vector3 = path.ahead() - at
					if Vector2(to.x, to.z).normalized().dot(Vector2(way.x, way.z)) < -0.25:
						behind.append("%s to %s, %.1f m aside, after %.1f m: %s from %s" % [id, goal, aside, gone, path.ahead(), at])
						break
					gone += PACE
	guide.stop()
	suite._assert(looked > 2000 and behind.is_empty(), "The path leads on for a visitor beside the walk (%d places) %d %s" % [looked, behind.size(), behind.slice(0, 12)])
