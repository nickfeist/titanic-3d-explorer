extends Control

## In-world HUD: minimal reticle, zone/atmosphere/discovery status, single-target Notice
## prompt pill, optional guided route strip, audio captions, and first-visit welcome card.

signal welcome_choice_made(start_guided_route: bool)
signal post_discovery_open_log()

var _reticle: ColorRect
var _zone_label: Label
var _atmo_label: Label
var _progress_label: Label
var _hints_label: Label
var _route_panel: PanelContainer
var _route_label: Label

var _prompt_panel: PanelContainer
var _prompt_title: Label
var _prompt_question: Label
var _prompt_action: Label

var _caption_panel: PanelContainer
var _caption_label: Label
var _caption_timer: float = 0.0

var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_log_btn: Button
var _toast_timer: float = 0.0

var _welcome_panel: PanelContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()

	GameState.zone_changed.connect(_refresh_status)
	GameState.lighting_changed.connect(func(_n: bool) -> void: _refresh_status())
	GameState.discovery_added.connect(_on_discovery_added)
	GameState.progress_reset.connect(_refresh_status)
	GameState.route_changed.connect(func(_r: String, _s: int) -> void: _refresh_route())
	GameState.settings_changed.connect(_refresh_fonts)
	GameState.caption_posted.connect(_on_caption_posted)

	_refresh_status()
	_refresh_route()
	_refresh_fonts()


func _build_ui() -> void:
	# Center subtle brass reticle dot
	_reticle = ColorRect.new()
	_reticle.size = Vector2(6, 6)
	_reticle.color = Color(0.96, 0.90, 0.72, 0.85)
	_reticle.set_anchors_preset(Control.PRESET_CENTER)
	_reticle.offset_left = -3
	_reticle.offset_right = 3
	_reticle.offset_top = -3
	_reticle.offset_bottom = 3
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_reticle)

	# Top-left Status Card
	var tl := PanelContainer.new()
	tl.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY, EdwardianTheme.COL_BRASS, 8, 2, 12))
	tl.position = Vector2(20, 20)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tl)
	var tlv := VBoxContainer.new()
	tlv.add_theme_constant_override("separation", 3)
	tl.add_child(tlv)

	_zone_label = Label.new()
	_zone_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	tlv.add_child(_zone_label)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 14)
	tlv.add_child(sub_row)

	_atmo_label = Label.new()
	_atmo_label.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	sub_row.add_child(_atmo_label)

	_progress_label = Label.new()
	_progress_label.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
	sub_row.add_child(_progress_label)

	# Top-right Controls & Route Strip
	var tr_vbox := VBoxContainer.new()
	tr_vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_vbox.offset_left = -450
	tr_vbox.offset_right = -20
	tr_vbox.offset_top = 20
	tr_vbox.offset_bottom = 200
	tr_vbox.add_theme_constant_override("separation", 8)
	tr_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr_vbox)

	var hints_card := PanelContainer.new()
	hints_card.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(Color(0.055, 0.09, 0.15, 0.78), EdwardianTheme.COL_BRASS_DIM, 6, 1, 9))
	hints_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_vbox.add_child(hints_card)

	_hints_label = Label.new()
	_hints_label.text = "[WASD] Walk  •  [E / Click] Inspect  •  [V] Orbit  •  [N] Day/Night  •  [M] Map  •  [J] Log  •  [Esc] Menu"
	_hints_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hints_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hints_label.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
	hints_card.add_child(_hints_label)

	_route_panel = PanelContainer.new()
	_route_panel.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY, EdwardianTheme.COL_BRASS, 8, 2, 11))
	_route_panel.visible = false
	_route_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_vbox.add_child(_route_panel)
	_route_label = Label.new()
	_route_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_route_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	_route_panel.add_child(_route_label)

	# Bottom-center Notice Prompt Pill (one target at a time)
	_prompt_panel = PanelContainer.new()
	_prompt_panel.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 10, 2, 14))
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -260
	_prompt_panel.offset_right = 260
	_prompt_panel.offset_top = -175
	_prompt_panel.offset_bottom = -78
	_prompt_panel.visible = false
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prompt_panel)

	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 4)
	_prompt_panel.add_child(pv)

	_prompt_title = Label.new()
	_prompt_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_title.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	pv.add_child(_prompt_title)

	_prompt_question = Label.new()
	_prompt_question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt_question.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	pv.add_child(_prompt_question)

	_prompt_action = Label.new()
	_prompt_action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_action.add_theme_color_override("font_color", Color(0.98, 0.88, 0.54))
	pv.add_child(_prompt_action)

	# Bottom Captions Bar
	_caption_panel = PanelContainer.new()
	_caption_panel.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(Color(0.03, 0.05, 0.09, 0.88), EdwardianTheme.COL_BRASS_DIM, 6, 1, 10))
	_caption_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_caption_panel.offset_left = -360
	_caption_panel.offset_right = 360
	_caption_panel.offset_top = -62
	_caption_panel.offset_bottom = -18
	_caption_panel.visible = false
	_caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption_panel)

	_caption_label = Label.new()
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	_caption_panel.add_child(_caption_label)

	# Discovery Toast (bottom-left)
	_toast_panel = PanelContainer.new()
	_toast_panel.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 8, 2, 12))
	_toast_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_toast_panel.offset_left = 20
	_toast_panel.offset_right = 380
	_toast_panel.offset_top = -146
	_toast_panel.offset_bottom = -20
	_toast_panel.visible = false
	add_child(_toast_panel)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	_toast_panel.add_child(tv)
	_toast_label = Label.new()
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	tv.add_child(_toast_label)
	_toast_log_btn = Button.new()
	_toast_log_btn.text = "Open Captain's Log [J]"
	EdwardianTheme.style_button(_toast_log_btn, false)
	_toast_log_btn.pressed.connect(func() -> void: post_discovery_open_log.emit())
	tv.add_child(_toast_log_btn)

	# First-visit Welcome Card (Explore freely vs. Follow a message)
	_welcome_panel = PanelContainer.new()
	_welcome_panel.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 26))
	_welcome_panel.set_anchors_preset(Control.PRESET_CENTER)
	_welcome_panel.offset_left = -310
	_welcome_panel.offset_right = 310
	_welcome_panel.offset_top = -180
	_welcome_panel.offset_bottom = 180
	_welcome_panel.visible = false
	add_child(_welcome_panel)

	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 12)
	_welcome_panel.add_child(wv)

	var wt := Label.new()
	wt.text = "WELCOME ABOARD RMS TITANIC"
	wt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wt.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	wt.add_theme_font_size_override("font_size", 24)
	wv.add_child(wt)

	var ws := Label.new()
	ws.text = "Sunday Afternoon, April 14, 1912 — Boat Deck.\nAhead stands the Navigating Bridge; aft past Officers' Quarters lies the Marconi Wireless Room."
	ws.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ws.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ws.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	ws.add_theme_font_size_override("font_size", 16)
	wv.add_child(ws)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	wv.add_child(btn_row)

	var b_tour := Button.new()
	b_tour.text = "Follow a Message (Guided Walk)"
	EdwardianTheme.style_button(b_tour, true)
	b_tour.pressed.connect(func() -> void:
		_welcome_panel.visible = false
		welcome_choice_made.emit(true)
	)
	btn_row.add_child(b_tour)

	var b_free := Button.new()
	b_free.text = "Explore Freely"
	EdwardianTheme.style_button(b_free, false)
	b_free.pressed.connect(func() -> void:
		_welcome_panel.visible = false
		welcome_choice_made.emit(false)
	)
	btn_row.add_child(b_free)


func show_welcome() -> PanelContainer:
	_welcome_panel.visible = true
	return _welcome_panel


func hide_welcome() -> void:
	_welcome_panel.visible = false


func set_camera_mode_display(mode_name: String) -> void:
	_reticle.visible = (mode_name == "first_person")
	if mode_name == "orbit":
		_prompt_panel.visible = false
		_hints_label.text = "[Drag / Arrows] Orbit Ship  •  [Wheel / +/-] Zoom  •  [N] Day/Night  •  [V / Esc] Return to Deck"
	else:
		_hints_label.text = "[WASD] Walk  •  [E / Click] Inspect  •  [V] Orbit  •  [N] Day/Night  •  [M] Map  •  [J] Log  •  [Esc] Menu"


func update_target_prompt(target: Node) -> void:
	if target == null or not target.has_method("get_prompt_data"):
		_prompt_panel.visible = false
		return
	var d: Dictionary = target.get_prompt_data()
	_prompt_title.text = str(d.get("title", "")).to_upper()
	_prompt_question.text = str(d.get("question", ""))
	var act := str(d.get("action", "Inspect"))
	var suffix := "  (Logged)" if bool(d.get("discovered", false)) else ""
	_prompt_action.text = "[E] or Click — %s%s" % [act, suffix]
	_prompt_panel.visible = true


func _refresh_status(_unused: String = "") -> void:
	var loc := FactDatabase.get_location(GameState.current_zone_id)
	var zname := str(loc.get("name", GameState.current_zone_id))
	var deck := str(loc.get("deck", "Boat Deck"))
	_zone_label.text = "%s  —  %s" % [zname, deck]
	_atmo_label.text = "April 14 Night" if GameState.is_night else "North Atlantic Day"
	var total := FactDatabase.get_all_facts().size()
	_progress_label.text = "Captain's Log: %d / %d" % [GameState.get_discovery_count(), total]


func _refresh_route() -> void:
	if GameState.active_route_id.is_empty():
		_route_panel.visible = false
		return
	var route := FactDatabase.get_route(GameState.active_route_id)
	var stops: Array = route.get("stops", [])
	var stop := GameState.get_current_route_stop()
	_route_panel.visible = true
	if stop.is_empty():
		_route_label.text = "Route Complete: %s (%d/%d)\nOpen Captain's Log [J] or continue exploring." % [
			str(route.get("title", "")), stops.size(), stops.size()
		]
	else:
		_route_label.text = "%s  (%d / %d)\n%s" % [
			str(route.get("title", "")),
			GameState.active_route_stop + 1,
			stops.size(),
			str(stop.get("direction_hint", ""))
		]


func _on_discovery_added(fact_id: String) -> void:
	_refresh_status()
	_refresh_route()
	AudioManager.play_ui("ui_chime", -6.0)
	var f := FactDatabase.get_fact(fact_id)
	_toast_label.text = "Logged in Captain's Log:\n%s (%d/%d)" % [
		str(f.get("title", fact_id)),
		GameState.get_discovery_count(),
		FactDatabase.get_all_facts().size()
	]
	_toast_panel.visible = true
	_toast_timer = 5.0


func _on_caption_posted(text: String, duration: float) -> void:
	_caption_label.text = text
	_caption_panel.visible = true
	_caption_timer = duration


func _refresh_fonts() -> void:
	_zone_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(18))
	_atmo_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
	_progress_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
	_hints_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(12))
	_route_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
	_prompt_title.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))
	_prompt_question.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(17))
	_prompt_action.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
	_caption_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))


func _process(delta: float) -> void:
	if _caption_timer > 0.0:
		_caption_timer -= delta
		if _caption_timer <= 0.0:
			_caption_panel.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false
