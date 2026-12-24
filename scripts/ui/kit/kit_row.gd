class_name KitRow
extends HBoxContainer

## One setting: its name, its control, and the figure a slider stands at, over a hairline.
##   KitRow.new("Master volume", "How loud everything is.", KitSlider.new(0, 1, 0.05), func(v): return "%d%%" % (v * 100))

const CONTROL_WIDTH := 400.0
const FIGURE_WIDTH := 112.0

var hint: String
var control: Control
var _name: KitText
var _figure: KitText
var _say: Callable
var _nudge := KitNudge.new()


func _init(words: String = "", explained: String = "", field: Control = null, say: Callable = Callable()) -> void:
	hint = explained
	control = field
	_say = say
	custom_minimum_size.y = 92
	add_theme_constant_override("separation", 12)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_name = KitText.new(words, KitType.ITEM)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_nudge.content_margin_right = Kit.NUDGE
	_name.add_theme_stylebox_override("normal", _nudge)
	add_child(_name)
	field.custom_minimum_size.x = maxf(field.custom_minimum_size.x, CONTROL_WIDTH)
	add_child(field)
	_figure = KitText.new("", KitType.NUMERAL)
	_figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_figure.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_figure)


func _process(delta: float) -> void:
	_nudge.step(_name, control.has_focus(), delta, ["font_color"])
	_figure.custom_minimum_size.x = FIGURE_WIDTH * maxf(1.0, Kit.text_scale())
	if _say.is_valid():
		_figure.text = _say.call((control as Range).value)


func _gui_input(event: InputEvent) -> void:
	# The whole line of a switch works, as a visitor would expect.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		control.grab_focus()
		if control is KitSwitch and not control.get_global_rect().has_point(event.global_position):
			(control as KitSwitch).button_pressed = not (control as KitSwitch).button_pressed


func rule_rect() -> Rect2:
	return get_global_rect()


func _draw() -> void:
	Kit.hairline(self, 0, size.x, size.y - 1, Kit.color(self, "hair"))
