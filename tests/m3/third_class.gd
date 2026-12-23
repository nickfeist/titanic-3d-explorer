extends RefCounted

## Checks and review cameras for the "third_class" content set. Positions are metres from this space's own origin.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const LOCATION := "third_class"
const SPACE := "General Room"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(-4.3, 0.05, -4.3), 180, -4],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := []


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). `space` is null on deck.
## For each new story, call Story.check_story() and Story.check_marker().
func check(_suite: SceneTree, _main: Node, _space: Node3D) -> void:
	pass
