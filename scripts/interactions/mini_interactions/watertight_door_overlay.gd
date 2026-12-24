extends InteractionOverlay

## Two ways to close the door, and how fast to show it.

const Door := preload("res://scripts/interactions/mini_interactions/watertight_door.gd")

var _speed_button: Button


func get_title() -> String:
	return "Watertight door"


func _build_controls(area: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	area.add_child(row)
	var letter := func(code: int) -> String: return Door.Piano.key_label(code)
	add_button(row, "Pull the lever [%s]" % letter.call(Door.LEVER_KEY), interaction.pull_lever, true)
	add_button(row, "Close from the bridge [%s]" % letter.call(Door.BRIDGE_KEY), interaction.close_from_bridge)
	_speed_button = add_button(row, "", interaction.toggle_speed)
	interaction.status_changed.connect(func(_text: String) -> void: _refresh())
	_refresh()


func _refresh() -> void:
	_speed_button.text = "Speed: %s [%s]" % [interaction.speed_name(), Door.Piano.key_label(Door.SPEED_KEY)]
