extends InteractionOverlay

## Orders for the Bridge Engine Order Telegraph.

const SHORT_NAMES := ["FULL\nASTERN", "HALF\nASTERN", "SLOW\nASTERN", "STOP", "SLOW\nAHEAD", "HALF\nAHEAD", "FULL\nAHEAD"]

var _reply_label: Label
## In the order of the telegraph's ORDERS, from full astern to full ahead.
var _order_buttons: Array[Button] = []


func get_title() -> String:
	return "Engine order telegraph"


func first_focus() -> Control:
	return _order_buttons[interaction.get_current_order_index()]


func _build_controls(area: VBoxContainer) -> void:
	_reply_label = add_label(area, "", 23, Kit.ON_PICTURE["text"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	area.add_child(row)
	# The inspection camera faces the starboard dial, with AHEAD on the left.
	for i in range(SHORT_NAMES.size() - 1, -1, -1):
		var button := add_button(row, SHORT_NAMES[i], interaction.set_order_index.bind(i), i == 3)
		button.style = KitType.LABEL
		_order_buttons.push_front(button)
	interaction.order_sent.connect(func(_order: String, reply: String) -> void: 
		_reply_label.text = reply
		_mark())


func _refresh() -> void:
	_reply_label.text = "Drag the lever, press the arrow keys or choose an order to ring the Engine Room, and watch the red reply pointer respond."
	_mark()


func _mark() -> void:
	for i in _order_buttons.size():
		_order_buttons[i].text = ("● " if i == interaction.get_current_order_index() else "") + SHORT_NAMES[i]
