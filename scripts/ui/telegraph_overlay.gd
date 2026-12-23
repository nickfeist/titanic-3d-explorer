extends InteractionOverlay

## Orders for the Bridge Engine Order Telegraph.

const SHORT_NAMES := ["FULL\nASTERN", "HALF\nASTERN", "SLOW\nASTERN", "STOP", "SLOW\nAHEAD", "HALF\nAHEAD", "FULL\nAHEAD"]

var _reply_label: Label
## In the order of the telegraph's ORDERS, from full astern to full ahead.
var _order_buttons: Array[Button] = []


func get_title() -> String:
	return "Bridge Engine Order Telegraph  —  drag, arrow keys, or select order"


func first_focus() -> Control:
	return _order_buttons[interaction.get_current_order_index()]


func _build_controls(area: VBoxContainer) -> void:
	_reply_label = add_label(area, "", 14, Color(0.95, 0.78, 0.65))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	area.add_child(row)
	# The inspection camera faces the starboard dial, with AHEAD on the left.
	for i in range(SHORT_NAMES.size() - 1, -1, -1):
		var button := add_button(row, SHORT_NAMES[i], interaction.set_order_index.bind(i), i == 3)
		button.custom_minimum_size = Vector2(96, 46)
		_order_buttons.push_front(button)
	interaction.order_sent.connect(func(_order: String, reply: String) -> void: _reply_label.text = reply)


func _refresh() -> void:
	_reply_label.text = "Select any order to ring the Engine Room six decks below and watch the red reply pointer respond."
