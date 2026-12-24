extends InteractionOverlay

## The menus as readable text. Every line of a card is a button, so that the mouse, or the
## arrow keys, can enlarge it. The plain transcript shows the same words without the layout.

const Menu := preload("res://scripts/interactions/mini_interactions/period_menu.gd")
const WIDTH := 1240.0
const SIDE := 474.0
## Page height at the normal text size, and at 130%, where everything around it is taller.
const PAGE_HEIGHT := Vector2(605, 565)
const SHADOW := 60.0
const INK := Color(0.11, 0.12, 0.17)
const FAINT := Color(0.32, 0.265, 0.195)

var _tabs: Array[Button] = []
var _back: Button
var _next: Button
var _sheet: Control
var _side: Control
var _scroll: ScrollContainer
var _page_box: VBoxContainer
var _items: Array[Button] = []
var _facts: VBoxContainer
var _large_head: Label
var _large: Label
var _toggle: Button
var _serif := KitType.font(KitType.READING)
## What the page on show was built from, so that enlarging does not rebuild it.
var _built := []


func get_title() -> String:
	return "Three menus for 14 April 1912: modern copies"


func first_focus() -> Control:
	return _next


func _build_controls(area: VBoxContainer) -> void:
	interaction.panel = self
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	_across.vertical = true
	_across.add_theme_constant_override("separation", 8)
	(_title_label as DisplayText).style = KitType.ITEM
	for label: DisplayText in [_title_label, _status_label]:
		label.widest = WIDTH
	var row := add_row(area)
	row.add_theme_constant_override("h_separation", 16)
	_back = add_button(row, "Back [←]", interaction.turn.bind(-1))
	for i in Menu.PAGES.size():
		_tabs.append(add_button(row, Menu.PAGE_NAMES[i], interaction.open_page.bind(i)))
	_next = add_button(row, "Next [→]", interaction.turn.bind(1))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	area.add_child(body)
	# The kit's paper, with room round it for its shadow.
	_sheet = Control.new()
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_sheet)
	var paper := ColorRect.new()
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(-SHADOW))
	var look := ShaderMaterial.new()
	look.shader = KitPage.PAPER_SHADER
	look.set_shader_parameter("grain", Kit.art("paper"))
	look.set_shader_parameter("room", SHADOW)
	paper.material = look
	paper.resized.connect(func() -> void: look.set_shader_parameter("size", paper.size))
	_sheet.add_child(paper)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 40)
	_sheet.add_child(_scroll)
	_page_box = VBoxContainer.new()
	_page_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_box.add_theme_constant_override("separation", 2)
	_scroll.add_child(_page_box)

	var side := VBoxContainer.new()
	_side = side
	side.custom_minimum_size.x = SIDE
	side.add_theme_constant_override("separation", 8)
	body.add_child(side)
	_facts = VBoxContainer.new()
	_facts.add_theme_constant_override("separation", 5)
	side.add_child(_facts)
	_large_head = _side_label(side, "", 18, Kit.ON_PICTURE["brass"])
	_large = _side_label(side, "", 34, Kit.ON_PICTURE["text"])
	_large.add_theme_font_override("font", _serif)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(gap)
	_toggle = add_button(side, "", interaction.toggle_transcript)

	interaction.menu_changed.connect(_refresh)
	GameState.settings_changed.connect(_fit)
	_fit()
	_refresh()


func scroll_page(part: float) -> void:
	_scroll.scroll_vertical += int(_scroll.size.y * part)


func _fit() -> void:
	var size_now := float(GameState.get_setting("text_scale", 1.0))
	_side.custom_minimum_size.x = SIDE * maxf(1.0, lerpf(1.0, size_now, 0.6))
	_sheet.custom_minimum_size.y = lerpf(PAGE_HEIGHT.x, PAGE_HEIGHT.y, clampf((size_now - 1.0) / 0.3, 0.0, 1.0))


func _refresh() -> void:
	var card: Dictionary = interaction.card()
	var plain: bool = interaction.transcript
	for i in _tabs.size():
		_tabs[i].text = ("● " if i == interaction.page else "") + Menu.PAGE_NAMES[i]
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if _built != [interaction.page, plain]:
		var lost := focused != null and _page_box.is_ancestor_of(focused)
		_built = [interaction.page, plain]
		_build_page(card, plain)
		_build_facts(card)
		_scroll.scroll_vertical = 0
		_back.disabled = interaction.page == 0
		_next.disabled = interaction.page == Menu.PAGES.size() - 1
		_toggle.visible = card != {}
		_toggle.text = "Show the page [T]" if plain else "Plain transcript [T]"
		if visible and (lost or focused != null and (not focused.is_visible_in_tree() or focused is Button and focused.disabled)):
			(_items[0] if lost and not _items.is_empty() else _tabs[interaction.page]).grab_focus()
		elif focused in _tabs:
			_tabs[interaction.page].grab_focus()
	_large_head.visible = card != {}
	_large.visible = card != {}
	_large_head.text = "ENLARGED" if interaction.item != "" else ("" if plain else "Choose a line to enlarge it")
	_large.text = interaction.item
	# The notice to third class is a paragraph, not a dish.
	_font_sizes[_large] = 34 if interaction.item.length() < 60 else 21
	_large.add_theme_font_size_override("font_size", roundi(_font_sizes[_large] * Kit.text_scale()))


# --- The page ---

func _build_page(card: Dictionary, plain: bool) -> void:
	_items.clear()
	for old in _page_box.get_children():
		_page_box.remove_child(old)
		old.queue_free()
	if card != {}:
		_page_label("MODERN COPY • NOT FROM THIS CAFÉ", 18, FAINT)
		if plain:
			_page_label(Menu.transcript_of(Menu.PAGES[interaction.page]), 19, INK, HORIZONTAL_ALIGNMENT_LEFT)
		else:
			for line: Array in card["lines"]:
				_add_line(line)
			_link_items()
		_page_label(card["left_out"], 18, FAINT)
	elif Menu.PAGES[interaction.page] == "compare":
		_build_comparison()
	else:
		for part: Array in (Menu.ABOUT if Menu.PAGES[interaction.page] == "about" else Menu.CAFE):
			var label := _page_label(part[1], 26 if part[0] == "head" else 19, INK, HORIZONTAL_ALIGNMENT_CENTER if part[0] == "head" else HORIZONTAL_ALIGNMENT_LEFT)
			if part[0] == "strong":
				label.add_theme_font_override("font", _bold())
			_space(8)


func _add_line(line: Array) -> void:
	match line[0]:
		"note":
			_page_label(line[1], 20, INK).add_theme_font_override("font", _serif)
		"head":
			_space(8)
			_page_label(line[1], 21, INK).add_theme_font_override("font", _bold())
		_:
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 40)
			_page_box.add_child(row)
			for text: String in line.slice(1):
				row.add_child(_item(text, line[0] == "fine"))


func _item(text: String, fine: bool) -> Button:
	var button := Button.new()
	button.text = text
	if text.length() > 60:
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var lit := state != "normal"
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.62, 0.42, 0.12, 0.13 if lit else 0.0)
		style.border_color = Kit.ON_PAPER["brass"]
		style.border_width_bottom = 2 if lit else 0
		style.content_margin_top = 3
		style.content_margin_bottom = 3 if lit else 5
		style.content_margin_left = 12
		style.content_margin_right = 12
		button.add_theme_stylebox_override(state, style)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(colour, INK)
	button.add_theme_font_override("font", _serif)
	_follow_text_size(button, 18 if fine else 21)
	button.focus_entered.connect(interaction.enlarge.bind(text))
	button.pressed.connect(interaction.enlarge.bind(text))
	_items.append(button)
	return button


## Up and Down follow the card's reading order. Tab leaves the card.
func _link_items() -> void:
	for i in _items.size():
		var above: Control = _items[i - 1] if i > 0 else _tabs[interaction.page]
		var below: Control = _items[i + 1] if i < _items.size() - 1 else _toggle
		_items[i].focus_neighbor_top = _items[i].get_path_to(above)
		_items[i].focus_neighbor_bottom = _items[i].get_path_to(below)
		_items[i].focus_next = _items[i].get_path_to(_toggle)
		_items[i].focus_previous = _items[i].get_path_to(_next if not _next.disabled else _back)
	for tab in _tabs + [_back, _next]:
		tab.focus_neighbor_bottom = tab.get_path_to(_items[0])
	_toggle.focus_neighbor_top = _toggle.get_path_to(_items[-1])
	_toggle.focus_previous = _toggle.get_path_to(_items[0])


func _build_comparison() -> void:
	_page_label("Not the same meal in each class", 24, INK).add_theme_font_override("font", _bold())
	_page_label("The cards we could read are a luncheon, a dinner, and a third-class day. Third-class dinner was, we think, the midday meal, because tea and supper follow it. We grouped the dishes. The words are the cards'. None was for this café.", 18, INK, HORIZONTAL_ALIGNMENT_LEFT)
	_space(6)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	_page_box.add_child(columns)
	for text: String in Menu.COMPARE_COLUMNS:
		_cell(columns, text, 18, _bold())
	for row: Array in Menu.COMPARE:
		_space(5)
		var line := ColorRect.new()
		line.color = Color(FAINT, 0.5)
		line.custom_minimum_size.y = 1
		_page_box.add_child(line)
		_page_label(row[0], 18, FAINT, HORIZONTAL_ALIGNMENT_LEFT).add_theme_font_override("font", _bold())
		var cells := HBoxContainer.new()
		cells.add_theme_constant_override("separation", 14)
		_page_box.add_child(cells)
		for dishes: Array in row.slice(1):
			_cell(cells, "\n".join(dishes) if not dishes.is_empty() else "None printed", 18, _serif, INK if not dishes.is_empty() else FAINT)


func _cell(row: HBoxContainer, text: String, font_size: int, font: Font, colour := INK) -> void:
	var label := add_label(row, text, font_size, colour)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_FILL
	label.custom_minimum_size.x = 100
	label.add_theme_font_override("font", font)


func _page_label(text: String, font_size: int, colour: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := add_label(_page_box, text, font_size, colour)
	label.horizontal_alignment = align
	return label


func _space(height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	_page_box.add_child(gap)


func _bold() -> Font:
	var font := FontVariation.new()
	font.base_font = _serif
	font.variation_embolden = 0.7
	return font


# --- Beside the page ---

func _build_facts(card: Dictionary) -> void:
	for old in _facts.get_children():
		_facts.remove_child(old)
		old.queue_free()
	if card != {}:
		var pairs := GridContainer.new()
		pairs.columns = 2
		pairs.add_theme_constant_override("h_separation", 18)
		_facts.add_child(pairs)
		for pair: Array in [["DATE", "Sunday, 14 April 1912"], ["CLASS", card["class"]], ["MEAL", card["meal"]], ["DINING ROOM", card["room"]]]:
			var head := _side_label(pairs, pair[0], 16, Kit.ON_PICTURE["brass"])
			head.autowrap_mode = TextServer.AUTOWRAP_OFF
			_side_label(pairs, pair[1], 20, Kit.ON_PICTURE["text"]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_side_label(_facts, Menu.NOT_CAFE + " " + Menu.ROOM_NOTE, 18, Kit.ON_PICTURE["quiet"])
	else:
		for id: String in Menu.CARDS:
			_fact(Menu.CARDS[id]["title"].to_upper(), Menu.CARDS[id]["room"])
		_side_label(_facts, "14 April 1912. " + Menu.ROOM_NOTE.replace("The card names", "The cards name").replace("it to its", "each to its"), 18, Kit.ON_PICTURE["quiet"])
		_side_label(_facts, "← → turn pages\n↑ ↓ scroll, or choose a line of a menu", 18, Kit.ON_PICTURE["quiet"])


func _fact(head: String, text: String) -> void:
	_side_label(_facts, head, 16, Kit.ON_PICTURE["brass"])
	_side_label(_facts, text, 20, Kit.ON_PICTURE["text"])


func _side_label(parent: Control, text: String, font_size: int, colour: Color) -> Label:
	var label := add_label(parent, text, font_size, colour)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label
