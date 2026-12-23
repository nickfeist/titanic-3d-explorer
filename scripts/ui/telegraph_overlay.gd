extends PanelContainer

## Tactile overlay for operating the Bridge Engine Order Telegraph.

signal read_dossier_requested()
signal exit_requested()

var _telegraph: Node
var _status_label: Label
var _reply_label: Label
var _order_buttons: Array[Button] = []


func _ready() -> void:
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 18))
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -430
	offset_right = 430
	offset_top = -270
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -28
	visible = false
	_build_ui()


func _build_ui() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	var header := Label.new()
	header.text = "BRIDGE ENGINE ORDER TELEGRAPH  —  DRAG, ARROW KEYS, OR SELECT ORDER"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	header.add_theme_font_size_override("font_size", 15)
	vb.add_child(header)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	_status_label.add_theme_font_size_override("font_size", 18)
	vb.add_child(_status_label)

	_reply_label = Label.new()
	_reply_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reply_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reply_label.add_theme_color_override("font_color", Color(0.95, 0.78, 0.65))
	_reply_label.add_theme_font_size_override("font_size", 14)
	vb.add_child(_reply_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	vb.add_child(row)

	var short_names := ["FULL\nASTERN", "HALF\nASTERN", "SLOW\nASTERN", "STOP", "SLOW\nAHEAD", "HALF\nAHEAD", "FULL\nAHEAD"]
	for i in range(short_names.size() - 1, -1, -1):
		var b := Button.new()
		b.text = short_names[i]
		b.custom_minimum_size = Vector2(96, 46)
		EdwardianTheme.style_button(b, i == 3)
		var idx := i
		b.pressed.connect(func() -> void:
			if _telegraph != null and _telegraph.has_method("set_order_index"):
				_telegraph.set_order_index(idx)
		)
		row.add_child(b)
		_order_buttons.append(b)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	vb.add_child(actions)

	var b_demo := Button.new()
	b_demo.text = "Captioned April 14 Demo (Stop → Full Astern)"
	EdwardianTheme.style_button(b_demo, false)
	b_demo.pressed.connect(func() -> void:
		if _telegraph != null and _telegraph.has_method("play_captioned_demo"):
			_telegraph.play_captioned_demo()
	)
	actions.add_child(b_demo)

	var b_read := Button.new()
	b_read.text = "Read Full Dossier"
	EdwardianTheme.style_button(b_read, true)
	b_read.pressed.connect(func() -> void: read_dossier_requested.emit())
	actions.add_child(b_read)

	var b_exit := Button.new()
	b_exit.text = "Step Back [Esc]"
	EdwardianTheme.style_button(b_exit, false)
	b_exit.pressed.connect(func() -> void: exit_requested.emit())
	actions.add_child(b_exit)


func bind_telegraph(telegraph_node: Node) -> void:
	_telegraph = telegraph_node
	if _telegraph != null and not _telegraph.order_sent.is_connected(_on_order_sent):
		_telegraph.order_sent.connect(_on_order_sent)
	_refresh_labels()


func open_overlay() -> void:
	_refresh_labels()
	visible = true


func close_overlay() -> void:
	visible = false


func _refresh_labels() -> void:
	if _telegraph == null:
		return
	_status_label.text = "Bridge Order: %s   |   Engine Room Reply: %s" % [
		_telegraph.get_current_order_label(),
		_telegraph.get_reply_order_label()
	]
	_reply_label.text = "Select any order to ring the Engine Room six decks below and watch the red reply pointer respond."


func _on_order_sent(order_name: String, reply_text: String) -> void:
	var reply_lbl: String = str(_telegraph.get_reply_order_label()) if _telegraph != null else order_name
	_status_label.text = "Bridge Order: %s   |   Engine Room Reply: %s" % [order_name, reply_lbl]
	_reply_label.text = reply_text
