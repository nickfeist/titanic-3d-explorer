extends RefCounted

## Checks and review cameras for the people and belongings in the swimming bath
## (scenes/life/swimming_bath.tscn). Positions are metres from this space's own origin.

const LOCATION := "swimming_bath"
const SPACE := "Swimming Bath"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["attendant", Vector3(-0.5, 0.05, 4.7), 244, -6],
	["coat_and_hat", Vector3(-1.95, 0.05, -1.38), 90, -16],
	["newspaper", Vector3(-1.95, 0.05, 2.19), 90, -22],
	["bag", Vector3(-1.95, 0.05, -4.96), 90, -22],
]


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, space.get_node("Life"))
