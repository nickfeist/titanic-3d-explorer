extends RefCounted

## Checks and review cameras for the stateroom in second class
## (scenes/life/second_class_stateroom.tscn). Positions are metres from this space's own origin.

const Props := preload("res://tests/fixtures/f19_props.gd")
const LOCATION := "second_class"
const SPACE := "Stateroom"
const ARRIVAL := &"StateroomArrival"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["from_door", Vector3(-0.55, 0.05, -1.1), 213, -22],
	["settee", Vector3(0.3, 0.05, -0.2), 70, -28],
	["floor", Vector3(0.0, 0.05, -0.3), 200, -42],
]


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var life: Node3D = space.get_node("Life")
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, life)
	Props.clear_meshes()
	for thing: Node3D in life.get_children():
		# Hung things are held by their hook; people and paths are checked above.
		if not thing.scene_file_path.begins_with("res://scenes/props/") or thing.name == &"Coat":
			continue
		var under := Props.rest(space, thing.position + Vector3.UP * 0.04, 0.2, [life])
		suite._assert(under != Vector3.INF and absf(under.y - thing.position.y) < 0.012, "%s rests on something (%.3f, surface %.3f)" % [thing.name, thing.position.y, under.y])
