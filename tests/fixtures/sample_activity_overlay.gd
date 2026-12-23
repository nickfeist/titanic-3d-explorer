extends InteractionOverlay


func get_title() -> String:
	return "Sample bell"


func _build_controls(area: VBoxContainer) -> void:
	add_button(area, "Pull the handle [Down]", interaction.pull, true)
