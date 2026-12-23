class_name InteractionOverlay
extends PanelContainer

## Panel shown while an activity runs: title, status line, the activity's own controls and
## the four buttons every activity has. An activity extends this and fills in
## _build_controls(), and get_title() or first_focus() if the defaults do not suit it.

const HALF_WIDTH := 430.0
## Leaves the HUD's caption bar in view below the panel.
const BOTTOM := -76.0

var interaction: MiniInteraction

var _title_label: Label
var _status_label: Label
var _controls: VBoxContainer
var _replay_button: Button
## Font sizes before the visitor's text size is applied: Control -> int.
var _font_sizes: Dictionary = {}


# --- What an activity fills in ---

## Adds the activity's controls. Use add_button() and add_label() so they follow the text size.
func _build_controls(_area: VBoxContainer) -> void:
	pass


## Shows the activity's current state. Called each time the panel opens.
func _refresh() -> void:
	pass


func get_title() -> String:
	var title := str(FactDatabase.get_fact(interaction.fact_id).get("title", ""))
	return title if title != "" else interaction.interaction_id.capitalize()


## The control that has the keyboard when the panel opens.
func first_focus() -> Control:
	var own := PanelFocus.first_in(_controls)
	return own if own != null else _replay_button


# --- What main.gd calls ---

func setup(activity: MiniInteraction) -> void:
	interaction = activity
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 18))
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = -HALF_WIDTH
	offset_right = HALF_WIDTH
	offset_top = BOTTOM
	offset_bottom = BOTTOM
	visible = false

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	_title_label = add_label(column, get_title().to_upper(), 15, EdwardianTheme.COL_BRASS)
	_status_label = add_label(column, interaction.status, 18, EdwardianTheme.COL_PARCHMENT)
	_controls = VBoxContainer.new()
	_controls.add_theme_constant_override("separation", 10)
	column.add_child(_controls)
	_build_controls(_controls)
	_controls.visible = _controls.get_child_count() > 0

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	_replay_button = add_button(actions, "Replay", interaction.replay)
	add_button(actions, "Watch demonstration", interaction.play_captioned_demo)
	add_button(actions, "Read more", interaction.end_interaction.bind(true), true)
	add_button(actions, "Step back [Esc]", interaction.end_interaction.bind(false))

	interaction.status_changed.connect(_show_status)
	GameState.settings_changed.connect(_refresh_fonts)
	_show_status(interaction.status)


func open_overlay() -> void:
	_refresh()
	visible = true


func close_overlay() -> void:
	visible = false


# --- Tools for activities ---

func add_label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	_follow_text_size(label, font_size)
	parent.add_child(label)
	return label


func add_button(parent: Control, text: String, pressed: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = text
	EdwardianTheme.style_button(button, primary)
	button.pressed.connect(pressed)
	_follow_text_size(button, 16)
	parent.add_child(button)
	return button


func _show_status(text: String) -> void:
	_status_label.text = text
	_status_label.visible = text != ""


func _follow_text_size(control: Control, font_size: int) -> void:
	_font_sizes[control] = font_size
	control.tree_exited.connect(func() -> void: _font_sizes.erase(control))
	control.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(font_size))


func _refresh_fonts() -> void:
	for control: Control in _font_sizes:
		control.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(_font_sizes[control]))
