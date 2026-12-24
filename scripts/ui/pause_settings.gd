extends PanelContainer

## Pause & Comfort/Accessibility Settings menu (Esc).
## Includes sensitivity, invert Y, head-bob, Reduced Motion, captions, marker style,
## text size, audio sliders, Return to Safe Spot, and confirmed progress reset.

signal closed()
signal return_safe_spot_requested()

var _sens_slider: HSlider
var _key_look_slider: HSlider
var _invert_cb: CheckButton
var _bob_cb: CheckButton
var _reduced_cb: CheckButton
var _captions_cb: CheckButton
var _marker_opt: OptionButton
var _text_opt: OptionButton
var _master_slider: HSlider
var _ambient_slider: HSlider
var _sfx_slider: HSlider
var _reset_btn: Button
var _reset_armed: bool = false


func _ready() -> void:
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 24))
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -360
	offset_right = 360
	offset_top = -320
	offset_bottom = 320
	visible = false
	_build_ui()


func _build_ui() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var t := Label.new()
	t.text = "PAUSE & COMFORT SETTINGS"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	t.add_theme_font_size_override("font_size", 20)
	hdr.add_child(t)

	var b_resume := Button.new()
	b_resume.text = "Resume [Esc]"
	EdwardianTheme.style_button(b_resume, true)
	b_resume.pressed.connect(close_menu)
	hdr.add_child(b_resume)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	_sens_slider = _add_slider(body, "Mouse Sensitivity", 0.0008, 0.006, 0.0002, func(v: float) -> void: GameState.set_setting("mouse_sensitivity", v))
	_key_look_slider = _add_slider(body, "Arrow Key Turning Speed", 30.0, 180.0, 10.0, func(v: float) -> void: GameState.set_setting("keyboard_look_speed", v))
	_invert_cb = _add_toggle(body, "Invert Y Look", func(v: bool) -> void: GameState.set_setting("invert_y", v))
	_bob_cb = _add_toggle(body, "Walking Head-Bob", func(v: bool) -> void: GameState.set_setting("head_bob", v))
	_reduced_cb = _add_toggle(body, "Reduced Motion (disables bob & camera flights)", func(v: bool) -> void:
		GameState.set_setting("reduced_motion", v)
		_sync_from_state()
	)
	_captions_cb = _add_toggle(body, "Audio & Interaction Captions", func(v: bool) -> void: GameState.set_setting("captions", v))

	# Marker Style selector
	var m_row := HBoxContainer.new()
	body.add_child(m_row)
	var m_lbl := Label.new()
	m_lbl.text = "Hotspot Marker Style"
	m_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_lbl.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	m_row.add_child(m_lbl)
	_marker_opt = OptionButton.new()
	_marker_opt.add_item("Subtle Brass", 0)
	_marker_opt.add_item("High Contrast", 1)
	_marker_opt.add_item("Hidden (Aim Prompt Only)", 2)
	_marker_opt.item_selected.connect(func(i: int) -> void:
		var modes := ["subtle", "high_contrast", "hidden"]
		GameState.set_setting("marker_mode", modes[clampi(i, 0, 2)])
	)
	m_row.add_child(_marker_opt)

	# Text Scale selector
	var ts_row := HBoxContainer.new()
	body.add_child(ts_row)
	var ts_lbl := Label.new()
	ts_lbl.text = "Text Size"
	ts_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ts_lbl.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	ts_row.add_child(ts_lbl)
	_text_opt = OptionButton.new()
	_text_opt.add_item("90%", 0)
	_text_opt.add_item("100% (Default)", 1)
	_text_opt.add_item("115% (Large)", 2)
	_text_opt.add_item("130% (Extra Large)", 3)
	_text_opt.item_selected.connect(func(i: int) -> void:
		var scales := [0.9, 1.0, 1.15, 1.3]
		GameState.set_setting("text_scale", scales[clampi(i, 0, 3)])
	)
	ts_row.add_child(_text_opt)

	_master_slider = _add_slider(body, "Master Volume", 0.0, 1.0, 0.05, func(v: float) -> void: GameState.set_setting("master_volume", v))
	_ambient_slider = _add_slider(body, "Ocean & Room Tone Volume", 0.0, 1.0, 0.05, func(v: float) -> void: GameState.set_setting("ambient_volume", v))
	_sfx_slider = _add_slider(body, "Sound Effects Volume", 0.0, 1.0, 0.05, func(v: float) -> void: GameState.set_setting("sfx_volume", v))

	# Utility buttons
	var util := HBoxContainer.new()
	util.alignment = BoxContainer.ALIGNMENT_CENTER
	util.add_theme_constant_override("separation", 10)
	vb.add_child(util)

	var b_safe := Button.new()
	b_safe.text = "Return to Safe Spot"
	EdwardianTheme.style_button(b_safe, false)
	b_safe.pressed.connect(func() -> void:
		close_menu()
		return_safe_spot_requested.emit()
	)
	util.add_child(b_safe)

	_reset_btn = Button.new()
	_reset_btn.text = "Reset Discovery Progress"
	EdwardianTheme.style_button(_reset_btn, false)
	_reset_btn.pressed.connect(_on_reset_pressed)
	util.add_child(_reset_btn)

	var b_quit := Button.new()
	b_quit.text = "Quit Explorer"
	EdwardianTheme.style_button(b_quit, false)
	b_quit.pressed.connect(func() -> void:
		GameState.save_state()
		get_tree().quit()
	)
	util.add_child(b_quit)


func _add_slider(parent: Control, label_txt: String, min_v: float, max_v: float, step_v: float, cb: Callable) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.custom_minimum_size = Vector2(200, 20)
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value_changed.connect(cb)
	row.add_child(sl)
	return sl


func _add_toggle(parent: Control, label_txt: String, cb: Callable) -> CheckButton:
	var cb_btn := CheckButton.new()
	cb_btn.text = label_txt
	cb_btn.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	cb_btn.toggled.connect(cb)
	parent.add_child(cb_btn)
	return cb_btn


func open_menu() -> void:
	_reset_armed = false
	_reset_btn.text = "Reset Discovery Progress"
	_sync_from_state()
	visible = true


func close_menu() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _sync_from_state() -> void:
	_sens_slider.set_value_no_signal(float(GameState.get_setting("mouse_sensitivity", 0.0024)))
	_key_look_slider.set_value_no_signal(float(GameState.get_setting("keyboard_look_speed", 90.0)))
	_invert_cb.set_pressed_no_signal(bool(GameState.get_setting("invert_y", false)))
	_bob_cb.set_pressed_no_signal(bool(GameState.get_setting("head_bob", true)))
	_reduced_cb.set_pressed_no_signal(bool(GameState.get_setting("reduced_motion", false)))
	_captions_cb.set_pressed_no_signal(bool(GameState.get_setting("captions", true)))
	_master_slider.set_value_no_signal(float(GameState.get_setting("master_volume", 0.85)))
	_ambient_slider.set_value_no_signal(float(GameState.get_setting("ambient_volume", 0.75)))
	_sfx_slider.set_value_no_signal(float(GameState.get_setting("sfx_volume", 0.85)))

	var modes := ["subtle", "high_contrast", "hidden"]
	var m_idx := modes.find(str(GameState.get_setting("marker_mode", "subtle")))
	_marker_opt.select(maxi(m_idx, 0))

	var sc := float(GameState.get_setting("text_scale", 1.0))
	var ts_idx := 1
	if sc <= 0.95:
		ts_idx = 0
	elif sc >= 1.25:
		ts_idx = 3
	elif sc >= 1.1:
		ts_idx = 2
	_text_opt.select(ts_idx)


func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset_btn.text = "Confirm Reset (Preferences Kept)"
		return
	_reset_armed = false
	_reset_btn.text = "Progress Cleared"
	GameState.reset_progress()
	GameState.post_caption("Captain's Log progress cleared. Comfort & audio settings preserved.", 3.5)
