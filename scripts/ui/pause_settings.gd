extends PanelContainer

## The Settings page, opened from the ship's menu or the title screen. Esc goes back there.
## Left: Back, and Reset discovery progress (with a confirm step).
## Right: every setting under four tabs, and one line that explains the setting in focus.

signal closed()

const TABS := ["Looking", "Sound", "Reading", "Picture"]
const LEFT_WIDTH := 460.0
const RIGHT_WIDTH := 1040.0

var _page := KitPage.new()
var _tabs := KitTabs.new(TABS)
var _groups: Array[VBoxContainer] = []
var _explained := KitText.new("", KitType.READING, "quiet")
var _back: KitItem
var _over_page := false
var _reset_btn: KitItem

var _sens_slider: KitSlider
var _key_look_slider: KitSlider
var _invert_cb: KitSwitch
var _bob_cb: KitSwitch
var _reduced_cb: KitSwitch
var _captions_cb: KitSwitch
var _keys_cb: KitSwitch
var _marker_opt: KitChoice
var _text_opt: KitChoice
var _quality_opt: KitChoice
var _master_slider: KitSlider
var _ambient_slider: KitSlider
var _sfx_slider: KitSlider
var _ui_slider: KitSlider
var _res_slider: KitSlider
var _output_opt: KitChoice
var _shape_opt: KitChoice
var _upscale_opt: KitChoice
var _res_row: KitRow
var _full_cb: KitSwitch
var _quality_row: KitRow
var _controls := ControlsPage.new()
var _controls_item: KitItem


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	KeyBindings.apply()
	add_child(_page)
	_page.back_requested.connect(close_menu)
	_page.chosen.connect(_explain)
	_page.set_window(Vector2(0.90, 1.04), Vector2(0.26, 0.20))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 0)
	_page.content.add_child(columns)
	columns.add_child(_build_menu())
	var between := Control.new()
	between.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(between)
	columns.add_child(_build_settings())
	_tabs.changed.connect(_show_group)
	_show_group(0)
	GameState.settings_changed.connect(_sync_from_state)
	add_child(_controls)
	_controls.closed.connect(func() -> void:
		_page.open(_controls_item, true))


func _build_menu() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = LEFT_WIDTH
	column.add_theme_constant_override("separation", 0)
	column.add_child(KitText.new("Settings", KitType.DISPLAY))
	column.add_child(_space(40))
	var menu := KitMenu.new()
	column.add_child(menu)
	_back = menu.add("Back", "Your settings are saved as you change them.", close_menu)
	_controls_item = menu.add("Controls", "Every key and controller button, and how to change them.", open_controls)
	_reset_btn = menu.add("Reset discovery progress", "Empty the Captain’s Log and begin again. Your settings are kept.", _on_reset_pressed)
	return column


func _build_settings() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = RIGHT_WIDTH
	column.add_theme_constant_override("separation", 0)
	column.add_child(_space(14))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 26)
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_tabs)
	for key: Key in [KEY_Q, KEY_E]:
		var picture := KitKey.for_key(key, "ui_page_up" if key == KEY_Q else "ui_page_down")
		line.add_child(picture)
		if key == KEY_Q:
			line.move_child(picture, 0)
	column.add_child(line)
	column.add_child(_space(18))

	var percent := func(v: float) -> String: return "%d%%" % roundi(v * 100.0)
	_sens_slider = KitSlider.new(0.0008, 0.006, 0.0002, 0.0024)
	_key_look_slider = KitSlider.new(30.0, 180.0, 10.0, 90.0)
	_invert_cb = KitSwitch.new()
	_bob_cb = KitSwitch.new()
	_reduced_cb = KitSwitch.new()
	_add_group(column, [
		KitRow.new("Mouse sensitivity", "How far the view turns when you move the mouse.", _sens_slider, func(v: float) -> String: return "%d%%" % roundi(v / 0.0024 * 100.0)),
		KitRow.new("Arrow key turning speed", "How many degrees the arrow keys turn you in a second.", _key_look_slider, func(v: float) -> String: return "%d°" % roundi(v)),
		KitRow.new("Invert vertical look", "Move the mouse forward to look down, as in an aeroplane.", _invert_cb),
		KitRow.new("Walking motion", "The view rises and falls a little with each step.", _bob_cb),
		KitRow.new("Reduced motion", "Stills camera flights, the walking motion and moving menus.", _reduced_cb),
	])
	_master_slider = KitSlider.new(0.0, 1.0, 0.05, 0.85)
	_ambient_slider = KitSlider.new(0.0, 1.0, 0.05, 0.75)
	_sfx_slider = KitSlider.new(0.0, 1.0, 0.05, 0.85)
	_ui_slider = KitSlider.new(0.0, 1.0, 0.05, 0.70)
	_add_group(column, [
		KitRow.new("Master volume", "The loudness of everything together.", _master_slider, percent),
		KitRow.new("Ocean and rooms", "Wind and sea on deck, and the hum of the rooms below.", _ambient_slider, percent),
		KitRow.new("Sound effects", "Footsteps, bells, doors and the things you work by hand.", _sfx_slider, percent),
		KitRow.new("Menu sounds", "The paper and brass you hear in these pages.", _ui_slider, percent),
	])
	_text_opt = KitChoice.new([[0.9, "Small"], [1.0, "Standard"], [1.15, "Large"], [1.3, "Extra large"]])
	_captions_cb = KitSwitch.new()
	_marker_opt = KitChoice.new([["subtle", "Subtle brass"], ["high_contrast", "High contrast"], ["hidden", "Hidden"]])
	_keys_cb = KitSwitch.new()
	_add_group(column, [
		KitRow.new("Text size", "The size of the words on every page and on deck.", _text_opt),
		KitRow.new("Captions", "Write out sounds and messages at the foot of the screen.", _captions_cb),
		KitRow.new("Story markers", "How stories are marked, or found only by looking.", _marker_opt),
		KitRow.new("Keys on screen", "Keep the keys in view as you walk, not just once.", _keys_cb),
	])
	_quality_opt = KitChoice.new([[GraphicsQuality.LOW, "Low"], [GraphicsQuality.MEDIUM, "Medium"], [GraphicsQuality.HIGH, "High"], [GraphicsQuality.ULTRA, "Ultra"]])
	_output_opt = KitChoice.new([[0, ""]])
	_shape_opt = KitChoice.new([["", ""]])
	_upscale_opt = KitChoice.new([["plain", "Plain"]])
	_res_slider = KitSlider.new(0.5, 1.0, 0.05, 1.0)
	_full_cb = KitSwitch.new()
	_quality_row = KitRow.new("Picture quality", "", _quality_opt)
	_res_row = KitRow.new("Drawing resolution", "", _res_slider, percent)
	_add_group(column, [
		_quality_row,
		KitRow.new("Full screen", "Fill the whole screen, or stay in a window.", _full_cb),
		KitRow.new("Screen shape", "A narrower picture has black at the sides, and runs more smoothly.", _shape_opt),
		KitRow.new("Resolution", "How finely the ship is drawn. The words on the pages stay sharp.", _output_opt),
		_res_row,
		KitRow.new("Upscaling", "MetalFX keeps edges crisp when the ship is drawn below full size.", _upscale_opt),
	])

	_sens_slider.value_changed.connect(_save.bind("mouse_sensitivity"))
	_key_look_slider.value_changed.connect(_save.bind("keyboard_look_speed"))
	_invert_cb.toggled.connect(_save.bind("invert_y"))
	_bob_cb.toggled.connect(_save.bind("head_bob"))
	_reduced_cb.toggled.connect(_save.bind("reduced_motion"))
	_captions_cb.toggled.connect(_save.bind("captions"))
	_keys_cb.toggled.connect(_save.bind("hints_always"))
	_marker_opt.changed.connect(_save.bind("marker_mode"))
	_text_opt.changed.connect(_save.bind("text_scale"))
	_quality_opt.changed.connect(_on_quality)
	_res_slider.value_changed.connect(_save.bind(GraphicsQuality.RESOLUTION))
	_output_opt.changed.connect(_save.bind(GraphicsQuality.OUTPUT))
	_shape_opt.changed.connect(_save.bind(GraphicsQuality.SHAPE))
	_upscale_opt.changed.connect(_save.bind(GraphicsQuality.UPSCALING))
	get_tree().root.size_changed.connect(_sync_screen)
	_full_cb.toggled.connect(_save.bind(GraphicsQuality.FULL_SCREEN))
	_master_slider.value_changed.connect(_save.bind("master_volume"))
	_ambient_slider.value_changed.connect(_save.bind("ambient_volume"))
	_sfx_slider.value_changed.connect(_save.bind("sfx_volume"))
	_ui_slider.value_changed.connect(_save.bind("ui_volume"))

	column.add_child(_space(22))
	column.add_child(_explained)
	return column


func _add_group(column: Control, rows: Array) -> void:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 0)
	for row: KitRow in rows:
		group.add_child(row)
	column.add_child(group)
	_groups.append(group)


func _space(high: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = high
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


func _show_group(index: int) -> void:
	var inside := _groups.any(func(g: Control) -> bool: return PanelFocus.is_in(g))
	for i in _groups.size():
		_groups[i].visible = i == index
	KitMotion.arrive(_groups[index])
	if inside:
		PanelFocus.first_in(_groups[index]).grab_focus()
	# The arrow keys go from the menu to the tabs, down the rows, and back.
	var rows := _groups[index].get_children().map(func(r: Node) -> Control: return (r as KitRow).control)
	_tabs.focus_neighbor_bottom = rows[0].get_path()
	_tabs.focus_neighbor_left = _back.get_path()
	for i in rows.size():
		rows[i].focus_neighbor_top = (_tabs if i == 0 else rows[i - 1]).get_path()
		rows[i].focus_neighbor_bottom = rows[mini(i + 1, rows.size() - 1)].get_path()
	for item in PanelFocus.controls_in(_back.get_parent()):
		item.focus_neighbor_right = _tabs.get_path()


func _explain(item: Control) -> void:
	var holder := KitFocusRule.holder(item)
	var words: Variant = holder.get("hint")
	if words is String and words != "" and words != _explained.text:
		_explained.text = words
		KitMotion.arrive(_explained)
	var hints := [[["ui_up", "ui_down"], "Choose"]]
	if item is KitSlider or item is KitChoice or item is KitSwitch:
		hints.append([["ui_left", "ui_right"], "Change"])
	elif item is KitTabs:
		hints.append([["ui_left", "ui_right"], "Turn"])
	else:
		hints.append([["ui_accept"], "Select"])
	hints.append([["pause_cancel"], "Back"])
	_page.footer.show_hints(hints)


## `over_page`: another kit page was here a moment ago and will come back.
func open_menu(over_page: bool = false) -> void:
	_over_page = over_page
	_tabs.select(0, true)
	_sync_from_state()
	visible = true
	_page.open(_tabs, over_page)


## Closes the whole page. Esc in the confirm step is dealt with by the page itself.
func close_menu() -> void:
	if not visible:
		return
	_controls.close_page()
	if _over_page:
		_page.leave()
	else:
		_page.close()
	visible = false
	closed.emit()


const QUALITY_SAYS := [
	"Low: no reflections and coarser shadows, for an older computer.",
	"Medium: lighter shadows and reflections, a little softer.",
	"High: the ship as she was designed to be seen.",
	"Ultra: the finest shadows and edges, for a powerful computer.",
]


func _on_quality(level: int) -> void:
	GameState.settings[GraphicsQuality.RESOLUTION] = 0.0 # The level's own.
	GameState.set_setting(GraphicsQuality.SETTING, level)
	_explain(_quality_opt)


func open_controls() -> void:
	_page.leave()
	_controls.open_page()


func _save(value: Variant, key: String) -> void:
	GameState.set_setting(key, value)


func _sync_from_state() -> void:
	_sens_slider.set_value_no_signal(float(GameState.get_setting("mouse_sensitivity", 0.0024)))
	_key_look_slider.set_value_no_signal(float(GameState.get_setting("keyboard_look_speed", 90.0)))
	_invert_cb.set_pressed_no_signal(bool(GameState.get_setting("invert_y", false)))
	_bob_cb.set_pressed_no_signal(bool(GameState.get_setting("head_bob", true)))
	_reduced_cb.set_pressed_no_signal(bool(GameState.get_setting("reduced_motion", false)))
	_captions_cb.set_pressed_no_signal(bool(GameState.get_setting("captions", true)))
	_keys_cb.set_pressed_no_signal(bool(GameState.get_setting("hints_always", false)))
	_master_slider.set_value_no_signal(float(GameState.get_setting("master_volume", 0.85)))
	_ambient_slider.set_value_no_signal(float(GameState.get_setting("ambient_volume", 0.75)))
	_sfx_slider.set_value_no_signal(float(GameState.get_setting("sfx_volume", 0.85)))
	_ui_slider.set_value_no_signal(float(GameState.get_setting("ui_volume", 0.70)))
	_marker_opt.set_value(str(GameState.get_setting("marker_mode", "subtle")))
	_quality_opt.set_value(int(GameState.get_setting(GraphicsQuality.SETTING, GraphicsQuality.HIGH)))
	_quality_row.hint = QUALITY_SAYS[_quality_opt.options[_quality_opt.selected][0]]
	_res_slider.set_value_no_signal(GraphicsQuality.resolution())
	_full_cb.set_pressed_no_signal(GraphicsQuality.is_full_screen())
	_sync_screen()
	var size_now := float(GameState.get_setting("text_scale", 1.0))
	var sizes := _text_opt.options.map(func(o: Array) -> float: return o[0])
	sizes.sort_custom(func(a: float, b: float) -> bool: return absf(a - size_now) < absf(b - size_now))
	_text_opt.set_value(sizes[0])


## The sizes and shapes to choose from are those of the window as it is now.
func _sync_screen() -> void:
	var sizes := GraphicsQuality.outputs()
	var own: Vector2i = sizes[0]
	var auto_capped: bool = float(own.x) * float(own.y) > GraphicsQuality.AUTO_PIXELS
	var named: Array = []
	if auto_capped:
		var auto_sz: Vector2i = GraphicsQuality.auto_drawn_size()
		named.append([0, "Auto (%d × %d)" % [auto_sz.x, auto_sz.y]])
		for at: Vector2i in sizes:
			named.append([at.y, "%d × %d" % [at.x, at.y]])
	else:
		named = sizes.map(func(at: Vector2i) -> Array: return [at.y, "%d × %d" % [at.x, at.y]])
		named[0][0] = 0
	var high := int(GameState.get_setting(GraphicsQuality.OUTPUT, 0))
	var valid := high if (high > 0 and (high < own.y or (auto_capped and high == own.y))) else 0
	_output_opt.set_options(named, valid)
	var shapes := [["", "Whole window" if not GraphicsQuality.is_full_screen() else "Whole screen"]]
	for key: String in GraphicsQuality.shapes():
		shapes.append([key, key])
	var shape := str(GameState.get_setting(GraphicsQuality.SHAPE, ""))
	_shape_opt.set_options(shapes, shape if shape in GraphicsQuality.shapes() else "")
	var ways := [["plain", "Plain"]]
	if GraphicsQuality.has_metalfx():
		ways.append(["metalfx", "MetalFX"])
	var upscale := str(GameState.get_setting(GraphicsQuality.UPSCALING, "metalfx"))
	_upscale_opt.set_options(ways, upscale if ways.size() > 1 and upscale in ["plain", "metalfx"] else "plain")
	var drawn := GraphicsQuality.drawn_size()
	_res_row.hint = "Lower is softer and runs more smoothly. Now drawing %d × %d." % [drawn.x, drawn.y]
	if _res_slider.has_focus():
		_explained.text = _res_row.hint


func _on_reset_pressed() -> void:
	_page.ask("Empty the Captain’s Log?", "Every story you have found will be hidden again, and any walk you are following will end. Your settings stay as they are.",
		"Empty the Log", "Keep my Log", func() -> void:
			GameState.reset_progress()
			_explained.text = "The Captain’s Log is empty. Your settings are as you left them."
			KitMotion.arrive(_explained)
			GameState.post_caption("Captain's Log progress cleared. Comfort & audio settings preserved.", 3.5))
