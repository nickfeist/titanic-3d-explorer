class_name InteractionOverlay
extends PanelContainer

## What is on screen while an activity runs: a band along the foot of the picture, with no
## box. The name and the status line stand at the left, the activity's own controls at the
## right, and under a hair rule the four choices that every activity has. An activity extends
## this and fills in _build_controls(), and get_title() or first_focus() if the defaults do
## not suit it.

const HALF_WIDTH := 832.0
## Leaves two lines of captions in view below the band.
const BOTTOM := -104.0
## The column with the name and the status line.
const TELLING := 600.0

var interaction: MiniInteraction

var _title_label: Label
var _status_label: Label
var _controls: VBoxContainer
var _replay_button: Button
## The name and the controls: side by side, or one above the other if `vertical`.
var _across: BoxContainer
var _telling: VBoxContainer
var _column: VBoxContainer
## Font sizes before the visitor's text size is applied: Control -> int.
var _font_sizes: Dictionary = {}


# --- What an activity fills in ---

## Adds the activity's controls. Use add_row(), add_button() and add_label().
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


func _make_shade() -> SoftShade:
	return SoftShade.new(SoftShade.FOOT, Vector2(0, 170))


# --- What main.gd calls ---

func setup(activity: MiniInteraction) -> void:
	interaction = activity
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = -HALF_WIDTH
	offset_right = HALF_WIDTH
	offset_top = BOTTOM
	offset_bottom = BOTTOM
	visible = false
	add_child(_make_shade())

	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 12)
	add_child(_column)
	_across = BoxContainer.new()
	_across.add_theme_constant_override("separation", 64)
	_column.add_child(_across)
	_telling = VBoxContainer.new()
	_telling.custom_minimum_size.x = TELLING
	_telling.alignment = BoxContainer.ALIGNMENT_END
	_telling.add_theme_constant_override("separation", 6)
	_across.add_child(_telling)
	_title_label = DisplayText.new(get_title().replace("'", "’"), KitType.HEADING, "text", TELLING)
	_telling.add_child(_title_label)
	_status_label = DisplayText.new(interaction.status, KitType.READING, "text", TELLING)
	_telling.add_child(_status_label)
	_controls = VBoxContainer.new()
	_controls.alignment = BoxContainer.ALIGNMENT_END
	_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controls.add_theme_constant_override("separation", 10)
	_across.add_child(_controls)
	_build_controls(_controls)
	_controls.visible = _controls.get_child_count() > 0

	var line := Control.new()
	line.custom_minimum_size.y = 2
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.draw.connect(func() -> void: Kit.hairline(line, 0, line.size.x, 0, Color(Kit.ON_PICTURE["text"], 0.35)))
	_column.add_child(line)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 44)
	actions.add_theme_constant_override("v_separation", 4)
	_column.add_child(actions)
	_replay_button = _add_action(actions, "Replay", interaction.replay)
	_add_action(actions, "Watch demonstration", interaction.play_captioned_demo)
	_add_action(actions, "Read more", interaction.end_interaction.bind(true))
	_add_action(actions, "Step back [Esc]", interaction.end_interaction.bind(false))

	interaction.status_changed.connect(_show_status)
	GameState.settings_changed.connect(_refresh_fonts)
	_show_status(interaction.status)


func open_overlay() -> void:
	_refresh()
	visible = true
	KitMotion.arrive(_column, Vector2.ZERO, Kit.PAGE)


func close_overlay() -> void:
	visible = false


# --- Tools for activities ---

## Buttons side by side, which go on to a second line if the text is large.
func add_row(parent: Control) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 34)
	row.add_theme_constant_override("v_separation", 4)
	parent.add_child(row)
	return row


func add_label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", KitType.font(KitType.READING))
	_follow_text_size(label, font_size)
	parent.add_child(label)
	return label


## "Words [K]" shows K as a key. The last argument is kept for activities that name a main choice.
func add_button(parent: Control, text: String, pressed: Callable, _primary := false) -> Button:
	var button := PlayButton.new(text)
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button


func _add_action(parent: Control, text: String, pressed: Callable) -> Button:
	var button := PlayButton.new(text, KitType.LABEL)
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button


func _show_status(text: String) -> void:
	(_status_label as DisplayText).write(text)
	_status_label.visible = text != ""


func _follow_text_size(control: Control, font_size: int) -> void:
	_font_sizes[control] = font_size
	control.tree_exited.connect(func() -> void: _font_sizes.erase(control))
	_fit_font(control)


func _fit_font(control: Control) -> void:
	control.add_theme_font_size_override("font_size", roundi(_font_sizes[control] * Kit.text_scale()))


func _refresh_fonts() -> void:
	for control: Control in _font_sizes:
		_fit_font(control)
