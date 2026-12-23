extends Node3D

## Hands of the staircase clock. They show late afternoon by day and 10:20 pm on
## the night setting, in step with the lighting.

@export var hour_hand: NodePath
@export var minute_hand: NodePath


func _ready() -> void:
	GameState.lighting_changed.connect(_show_time)
	_show_time(GameState.is_night)


func _show_time(night: bool) -> void:
	var minutes := 22 * 60 + 20 if night else 16 * 60 + 50
	(get_node(hour_hand) as Node3D).rotation.z = -TAU * fmod(minutes / 720.0, 1.0)
	(get_node(minute_hand) as Node3D).rotation.z = -TAU * fmod(minutes / 60.0, 1.0)
