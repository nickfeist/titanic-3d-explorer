extends InteractionOverlay

## Stands at the left, so that both funnels can be seen from top to bottom. The path on view
## is marked with an arrow and "on" as well as by the colour of its button.

const Funnel := preload("res://scripts/interactions/mini_interactions/fourth_funnel.gd")
const LEFT := 36.0
const WIDTH := 440.0
## Above the notice that a story was logged, and below the place card.
const LOWEST := -158.0

var _open_button: Button
var _path_buttons: Array[Button] = []


func get_title() -> String:
	return "Inside the fourth funnel"


func first_focus() -> Control:
	return _open_button


func setup(activity: MiniInteraction) -> void:
	super(activity)
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_horizontal = Control.GROW_DIRECTION_END
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = LEFT
	offset_right = LEFT + WIDTH
	offset_top = LOWEST
	offset_bottom = LOWEST
	# The four standard buttons in two rows, because the panel is narrow.
	var row := _replay_button.get_parent()
	var pairs := GridContainer.new()
	pairs.columns = 2
	pairs.add_theme_constant_override("h_separation", 10)
	pairs.add_theme_constant_override("v_separation", 10)
	row.add_sibling(pairs)
	for button: Button in row.get_children():
		button.reparent(pairs)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.queue_free()


func _build_controls(area: VBoxContainer) -> void:
	_open_button = add_button(area, "", interaction.toggle_section, true)
	for i in Funnel.PATHS.size():
		var button := add_button(area, "", interaction.choose.bind(i))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_path_buttons.append(button)
	interaction.section_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	_open_button.text = "%s the section [O]" % ("Close" if interaction.section_open else "Open")
	for i in _path_buttons.size():
		var on: bool = interaction.traced == i
		var button := _path_buttons[i]
		button.text = "%s%s [%d]%s" % ["▶ " if on else "", Funnel.PATHS[i]["label"], i + 1, "  on" if on else ""]
		EdwardianTheme.style_button(button, on)
