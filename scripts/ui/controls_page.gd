class_name ControlsPage
extends Control

## Every action with its key and its controller button. Choose one and press its new key.

signal closed()

const COLUMN := 500.0

var page := KitPage.new()
var rows := {}
var listening := ""  ## The action that waits for its new key.
var _explained := KitText.new("", KitType.READING, "quiet")
var _back: KitItem
var _reset: KitItem


class Row extends Button:
	var action: String
	var hint := ""
	var words: String
	var _caps := HBoxContainer.new()

	func _init(for_action_: String, name_: String) -> void:
		action = for_action_
		words = name_
		focus_mode = Control.FOCUS_ALL
		for state: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		_caps.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_caps.alignment = BoxContainer.ALIGNMENT_END
		_caps.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_caps.add_theme_constant_override("separation", 14)
		for device: int in [KitDevice.KEYS, KitDevice.PAD]:
			var cap := KitKey.for_action(action)
			cap.device = device
			var box := CenterContainer.new()
			box.custom_minimum_size.x = 84.0
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(cap)
			_caps.add_child(box)
		add_child(_caps)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		GameState.settings_changed.connect(fit)

	func _ready() -> void:
		fit()

	func fit() -> void:
		custom_minimum_size = Vector2(COLUMN, maxf(56.0, KitType.height(KitType.ITEM) + 20.0))
		queue_redraw()

	func rule_rect() -> Rect2:
		return get_global_rect()

	func _draw() -> void:
		var ink := Kit.color(self, "text" if has_focus() else "quiet")
		KitType.draw(self, KitType.ITEM, words, Kit.NUDGE if has_focus() else 0.0, size.y / 2.0, ink)
		Kit.hairline(self, 0, size.x, size.y - 1, Kit.color(self, "hair"))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_child(page)
	page.back_requested.connect(close_page)
	page.chosen.connect(_explain)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	page.content.add_child(column)
	column.add_child(KitText.new("Controls", KitType.HEADING))
	var groups := HBoxContainer.new()
	groups.add_theme_constant_override("separation", 72)
	column.add_child(groups)
	var last: VBoxContainer
	for group: Array in KeyBindings.GROUPS:
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 0)
		list.add_child(KitText.new(group[0], KitType.LABEL, "brass"))
		for a: Array in group[1]:
			var row := Row.new(a[0], a[1])
			row.pressed.connect(_listen.bind(row))
			rows[a[0]] = row
			list.add_child(row)
		groups.add_child(list)
		last = list
	column.add_child(_explained)
	# Under the shortest column, so that large text still fits.
	var gap := Control.new()
	gap.custom_minimum_size.y = 30.0
	last.add_child(gap)
	var menu := KitMenu.new()
	last.add_child(menu)
	_back = menu.add("Back", "Back to Settings.", close_page)
	_reset = menu.add("Use the usual keys", "Every key as it was when you first came aboard.", func() -> void:
		KeyBindings.reset()
		say("Every key is as it was."))
	# Added after the page, so that it hears a key before the page and the router do.
	var ear := Ear.new()
	ear.page = self
	add_child(ear)


class Ear extends Node:
	var page: ControlsPage

	func _input(event: InputEvent) -> void:
		page.hear(event)


func open_page() -> void:
	listening = ""
	visible = true
	page.open(rows["move_forward"], true)


func close_page() -> void:
	if not visible:
		return
	listening = ""
	page.leave()
	visible = false
	closed.emit()


func say(words: String) -> void:
	_explained.text = words
	KitMotion.arrive(_explained)


func _explain(item: Control) -> void:
	var holder := KitFocusRule.holder(item)
	if holder is Row:
		say("Esc and the Menu button always open the menu. They cannot be changed." if holder.action == "pause_cancel" else "Select, then press the new key.")
	else:
		say(str(holder.get("hint")))
	page.footer.show_hints([[["ui_up", "ui_down", "ui_left", "ui_right"], "Choose"], [["ui_accept"], "Change"], [["pause_cancel"], "Back"]])


func _listen(row: Row) -> void:
	if row.action == "pause_cancel":
		say("Esc always opens the menu. It cannot be changed.")
		return
	listening = row.action
	say("Press the new key for “%s”. Esc leaves it as it was." % row.words)


func hear(event: InputEvent) -> void:
	if not is_visible_in_tree() or page.is_asking():
		return
	var back := event.is_action_pressed("pause_cancel") or event is InputEventJoypadButton and event.is_action_pressed("ui_cancel")
	if listening == "":
		if back:
			get_viewport().set_input_as_handled()
			close_page()
		return
	var typed := event as InputEventKey
	if back:
		listening = ""
		say("Left as it was.")
	elif typed != null and typed.pressed and not typed.echo:
		take(typed.physical_keycode if typed.physical_keycode != KEY_NONE else typed.keycode)
	elif not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()


## The new key for the action that is listening.
func take(code: Key) -> void:
	var action := listening
	listening = ""
	var key := OS.get_keycode_string(code)
	var other := KeyBindings.holder(action, code)
	if other == "":
		KeyBindings.set_key(action, code)
		say("“%s” is now %s." % [KeyBindings.name_of(action), key])
		return
	page.ask("Swap the two keys?", "%s is already the key for “%s”. Swap, and each takes the other’s key." % [key, KeyBindings.name_of(other)],
		"Swap them", "Leave both", func() -> void:
			say("Swapped." if KeyBindings.swap(action, code) else "Those two cannot be swapped. Nothing has changed."))
