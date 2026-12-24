extends "res://tests/fixtures/f23_orders.gd"

## All 28 stories in a shuffled order. See tests/fixtures/f23_orders.gd.


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	await _run(tests, main_scene, 37, "three_classes", 6, 13)
