extends "res://tests/fixtures/f23_activities.gd"

## All seven activities by day, with people present. See tests/fixtures/f23_activities.gd.


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	await _run(tests, main_scene, false)
