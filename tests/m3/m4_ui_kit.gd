extends RefCounted

## The menu kit, proved on the Settings page.
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_ui_kit

const LOCATION := "boat_deck"
const VIEWS := []
const ROUTES := []

var suite: SceneTree
var main: Node
var state: Node
var menu: Control


func check(suite_: SceneTree, main_: Node, _space: Node3D) -> void:
	pass


func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	main = main_
	menu = main.pause_menu
	state = tool.root.get_node("GameState")
	var kept: Dictionary = state.settings.duplicate()
	main.player.set_look_angles(deg_to_rad(18), deg_to_rad(-4))
	tool.root.size = Vector2i(1920, 1080)
	await tool._settle(10)
	menu.open_menu()
	await tool._settle(60)
	await _shoot(tool, "ui_open_" + time)
	menu._key_look_slider.grab_focus()
	await tool._settle(40)
	await _shoot(tool, "ui_slider_" + time)
	menu._tabs.select(3)
	menu._bob_cb.grab_focus()
	await tool._settle(40)
	await _shoot(tool, "ui_switch_" + time)
	menu._tabs.select(2)
	menu._marker_opt.grab_focus()
	await tool._settle(40)
	await _shoot(tool, "ui_choice_" + time)
	menu._reset_btn.grab_focus()
	menu._reset_btn.pressed.emit()
	await tool._settle(40)
	await _shoot(tool, "ui_confirm_" + time)
	menu._page.step_back()
	state.set_setting("text_scale", 1.3, false)
	menu._tabs.select(1)
	menu._master_slider.grab_focus()
	tool.root.size = Vector2i(1280, 720)
	await tool._settle(40)
	await _shoot(tool, "ui_720_large_" + time)
	state.set_setting("text_scale", 1.0, false)
	tool.root.size = Vector2i(2560, 1440)
	await tool._settle(40)
	await _shoot(tool, "ui_1440_" + time)
	menu.close_menu()
	tool.root.size = Vector2i(1920, 1080)
	await _capture_paper(tool, time)
	state.settings = kept
	state.settings_changed.emit()


## A specimen of the paper page: every type style and control, for U2 to U5.
func _capture_paper(tool: SceneTree, time: String) -> void:
	var page := KitPage.new(KitPage.Kind.PAPER)
	main.get_node("UILayer").add_child(page)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 96)
	page.content.add_child(columns)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 20)
	left.add_child(KitText.new("Boat Deck", KitType.LABEL, "brass"))
	left.add_child(KitText.new("The new lifeboats", KitType.DISPLAY))
	left.add_child(KitText.new("The page of paper carries long reading: stories, sources and the Log. The words are set in Libre Caslon Text at twenty-three pixels, in lines of about sixty-six characters, with room between them.", KitType.READING))
	left.add_child(KitRule.new(true))
	left.add_child(KitText.new("A heading inside the page", KitType.HEADING))
	left.add_child(KitText.new("20 boats, 1178 places, 14 April 1912", KitType.NUMERAL, "quiet"))
	columns.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tabs := KitTabs.new(["Story", "Sources", "Pictures"])
	right.add_child(tabs)
	var slider := KitSlider.new(0, 1, 0.05, 0.5)
	slider.custom_minimum_size.x = 240
	slider.value = 0.6
	right.add_child(KitRow.new("A scale", "", slider, func(v: float) -> String: return "%d%%" % (v * 100)))
	var closed_switch := KitSwitch.new()
	closed_switch.button_pressed = true
	right.add_child(KitRow.new("A switch", "", closed_switch))
	right.add_child(KitRow.new("A choice", "", KitChoice.new([[0, "First"], [1, "Second"], [2, "Third"]])))
	var list := KitMenu.new()
	list.add("Read the next story", "", func() -> void: pass)
	list.add("Show it on the chart", "", func() -> void: pass)
	right.add_child(list)
	right.add_child(KitAction.new("Go there"))
	columns.add_child(right)
	page.footer.show_hints([[["ui_up", "ui_down"], "Choose"], [["ui_accept"], "Select"], [["pause_cancel"], "Back"]])
	page.open(list.get_child(0))
	await tool._settle(60)
	await _shoot(tool, "ui_paper_" + time)
	page.close()
	page.queue_free()
	await tool._settle(20)


## Saves the picture at its own size. The shared capture would shrink it to 1280 x 720.
func _shoot(tool: SceneTree, label: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := tool.root.get_texture().get_image()
	if frame == null or frame.save_jpg(tool.out.path_join("m4_ui_kit_%s.jpg" % label), 0.93) != OK:
		tool.failed = true
		push_error("Unable to save " + label)
