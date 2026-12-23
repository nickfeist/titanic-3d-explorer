extends RefCounted

## Checks and review cameras for the "fourth_funnel" content set. Positions are ship coordinates.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const LOCATION := "boat_deck"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(11.4, 17.88, 46.7), 90, 38],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := []


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). `space` is null on deck.
## For each new story, call Story.check_story() and Story.check_marker().
func check(_suite: SceneTree, _main: Node, _space: Node3D) -> void:
	pass
