extends Control

## In-world HUD: minimal reticle, zone/atmosphere/discovery status, single-target Notice
## prompt pill, written directions with a pointer, audio captions, and first-visit welcome card.

signal welcome_choice_made(start_guided_route: bool)
signal post_discovery_open_log()

const WALK_HINTS := "WASD   Walk     ·     Arrows   Look     ·     E   Inspect\nM   Map and guide     ·     J   Log     ·     V   Orbit\nN   Day / Night     ·     Esc   Menu"
const ORBIT_HINTS := "Drag or arrows   Orbit     ·     Scroll or + / −   Zoom\nN   Day / Night     ·     V   Return"
## Switches the pointer, or answers the offer when a route is complete.
const GUIDE_KEY := KEY_G

var guide: Guide
var _pointer: GuidePointer
var _serif := SystemFont.new()
var _status_card: PanelContainer
var _controls: VBoxContainer
var _orbiting := false
var _reticle: ColorRect
var _zone_label: Label
var _atmo_label: Label
var _progress_label: Label
var _hints_card: PanelContainer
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
	GameState.settings_changed.connect(_refresh_fonts)
	GameState.caption_posted.connect(_on_caption_posted)

	guide = Guide.new()
	guide.name = "Guide"
	guide.main = owner
	guide.changed.connect(_refresh_route)
	add_child(guide)

	_refresh_status()
	_refresh_route()
	_refresh_fonts()


func _build_ui() -> void:
	_serif.font_names = PackedStringArray(["Baskerville", "Georgia", "Times New Roman", "Liberation Serif"])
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
	_status_card = PanelContainer.new()
	var plate := EdwardianTheme.make_panel_style(Color("071527d5"), Color("d6b473"), 2, 0, 16)
	plate.border_width_left = 3
	plate.shadow_size = 3
	_status_card.add_theme_stylebox_override("panel", plate)
	_status_card.position = Vector2(36, 36)
	_status_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status_card)
	var tlv := VBoxContainer.new()
	tlv.add_theme_constant_override("separation", 3)
	_status_card.add_child(tlv)

	_zone_label = Label.new()
	_zone_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	_zone_label.add_theme_font_override("font", _serif)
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

	_pointer = GuidePointer.new()
	_pointer.visible = false
	add_child(_pointer)

	# Top-right Controls & Route Strip
	_controls = VBoxContainer.new()
	_controls.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_controls.offset_left = -520
	_controls.offset_right = -36
	_controls.offset_top = 36
	_controls.offset_bottom = 200
	_controls.add_theme_constant_override("separation", 8)
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_controls)

	_hints_card = PanelContainer.new()
	_hints_card.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(Color("071527bc"), Color.TRANSPARENT, 2, 0, 13))
	_hints_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.add_child(_hints_card)

	_hints_label = Label.new()
	_hints_label.text = WALK_HINTS
	_hints_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hints_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hints_label.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
	_hints_card.add_child(_hints_label)

	_route_panel = PanelContainer.new()
	_route_panel.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY, EdwardianTheme.COL_BRASS, 8, 2, 11))
	_route_panel.visible = false
	_route_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.add_child(_route_panel)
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
	_prompt_panel.offset_top = -78
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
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
	_caption_panel.offset_top = -18
	_caption_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_caption_panel.offset_bottom = -18
	_caption_panel.visible = false
	_caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption_panel)
	# A long caption grows upwards, and lifts the prompt above it.
	for change: Signal in [_caption_panel.resized, _caption_panel.visibility_changed]:
		change.connect(func() -> void:
			var bottom := -maxf(78.0, _caption_panel.size.y + 34.0 if _caption_panel.visible else 0.0)
			_prompt_panel.offset_top = bottom
			_prompt_panel.offset_bottom = bottom)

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
	_toast_panel.offset_top = -20
	_toast_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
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

	# Live establishing shot with a soft scrim behind the type.
	_welcome_panel = PanelContainer.new()
	_welcome_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_welcome_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_welcome_panel.visible = false
	add_child(_welcome_panel)
	var shade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 0.66, 1.0])
	gradient.colors = PackedColorArray([Color("04111df9"), Color("081929d7"), Color("09192812"), Color("09192800")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 1024
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_welcome_panel.add_child(shade)

	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_left", 124)
	_welcome_panel.add_child(inset)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_theme_constant_override("separation", 22)
	inset.add_child(column)
	var date := Label.new()
	date.text = "NORTH ATLANTIC    /    14 APRIL 1912"
	var spaced := FontVariation.new()
	spaced.base_font = date.get_theme_default_font()
	spaced.spacing_glyph = 4
	date.add_theme_font_override("font", spaced)
	date.add_theme_font_size_override("font_size", 17)
	date.add_theme_color_override("font_color", Color("e1bf80"))
	column.add_child(date)
	var title := Label.new()
	title.text = "RMS Titanic"
	title.add_theme_font_override("font", _serif)
	title.add_theme_font_size_override("font_size", 96)
	title.add_theme_color_override("font_color", Color("fff6e6"))
	column.add_child(title)
	var rule := ColorRect.new()
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.custom_minimum_size = Vector2(75, 2)
	rule.color = Color("d6b473")
	column.add_child(rule)
	var intro := Label.new()
	intro.text = "Begin on the Boat Deck. Explore all 269 meters of the ship, from the Crow's Nest to Boiler Room 6 and from first class to third.\n\nTake a guided walk, or go where you like. The map (M) can guide you to any place or story."
	intro.custom_minimum_size.x = 488
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_constant_override("line_spacing", 6)
	intro.add_theme_font_size_override("font_size", 21)
	intro.add_theme_color_override("font_color", Color("edeae4"))
	column.add_child(intro)
	column.add_child(Control.new())

	var guided := Button.new()
	guided.text = "Follow a Message     ·     Guided walk"
	var classes := Button.new()
	classes.text = "Three Classes     ·     Guided walk"
	var free := Button.new()
	free.text = "Explore freely"
	for button: Button in [guided, classes, free]:
		EdwardianTheme.style_button(button, button == guided)
		button.add_theme_font_size_override("font_size", 19)
		button.custom_minimum_size.y = 58
		button.pressed.connect(func() -> void:
			hide_welcome()
			welcome_choice_made.emit(button == guided)
			if button == classes:
				GameState.start_route("three_classes")
		)
		column.add_child(button)


func show_welcome() -> PanelContainer:
	_walk_display(false)
	_welcome_panel.visible = true
	return _welcome_panel


func hide_welcome() -> void:
	if _welcome_panel.visible:
		_welcome_panel.visible = false
		_walk_display(true)


func _walk_display(enabled: bool) -> void:
	_reticle.visible = enabled
	_status_card.visible = enabled
	_controls.visible = enabled


func set_camera_mode_display(mode_name: String) -> void:
	_orbiting = mode_name == "orbit"
	_refresh_status()
	_reticle.visible = (mode_name == "first_person")
	# An activity or a story has its own controls on its panel.
	_hints_card.visible = mode_name != "inspect"
	_hints_label.text = ORBIT_HINTS if _orbiting else WALK_HINTS
	if _orbiting:
		_prompt_panel.visible = false


func update_target_prompt(target: Node) -> void:
	if target == null or not target.has_method("get_prompt_data"):
		_prompt_panel.visible = false
		return
	var d: Dictionary = target.get_prompt_data()
	_prompt_title.text = str(d.get("title", "")).to_upper()
	_prompt_question.text = str(d.get("question", ""))
	_prompt_question.visible = d.get("type") != "door"
	var act := str(d.get("action", "Inspect"))
	var suffix := "  (Logged)" if bool(d.get("discovered", false)) else ""
	_prompt_action.text = "E   /   Click     ·     %s%s" % [act, suffix]
	_prompt_panel.visible = true


func _refresh_status(_unused: String = "") -> void:
	var loc := FactDatabase.get_location(GameState.current_zone_id)
	var zname := str(loc.get("name", GameState.current_zone_id))
	_zone_label.text = "RMS Titanic" if _orbiting else zname
	_atmo_label.text = "14 APR   /   NIGHT" if GameState.is_night else "14 APR   /   AFTERNOON"
	var total := FactDatabase.get_all_facts().size()
	_progress_label.text = "Log   %d / %d" % [GameState.get_discovery_count(), total]


## The present step in words. The map has the whole way.
func _refresh_route() -> void:
	var route := FactDatabase.get_route(GameState.active_route_id)
	var goal := guide.goal()
	_route_panel.visible = not (goal.is_empty() and route.is_empty())
	if not _route_panel.visible:
		return
	if goal.is_empty():
		var next := Guide.next_route()
		_route_label.text = "%s: complete\n%s" % [route["title"], "G   Close     ·     M   Map and guide" if next.is_empty()
			else "Next walk: %s. %s\n\nG   Start it     ·     M   Other choices" % [next["title"], next["description"]]]
		return
	var lines: Array[String] = []
	if guide.chosen_kind == "":
		lines.append("%s  (%d / %d)" % [route["title"], GameState.active_route_stop + 1, route["stops"].size()])
		lines.append(str(GameState.get_current_route_stop().get("direction_hint", "")) + "\n")
	else:
		lines.append("Guiding you to %s\n" % guide.goal_name())
	lines.append(guide.current_step())
	lines.append("\nG   %s pointer     ·     M   Whole way, or stop" % ("Hide" if _pointer_on() else "Show"))
	_route_label.text = "\n".join(lines)


func _pointer_on() -> bool:
	return bool(GameState.get_setting("guide_pointer", true))


func _refresh_pointer() -> void:
	var walking: bool = _pointer_on() and _reticle.visible and owner != null and not owner.input_router.has_open_panel() \
		and not owner.input_router.has_active_interaction() and not owner.interior_manager.is_transferring
	var to := guide.pointer() if walking else {}
	_pointer.visible = not to.is_empty()
	if _pointer.visible:
		_pointer.point(owner.player.head, to, guide.step_length())


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo or GUIDE_KEY not in [key.physical_keycode, key.keycode] or not _reticle.visible or owner == null \
			or owner.input_router.has_open_panel() or owner.input_router.has_active_interaction() or not _route_panel.visible:
		return
	get_viewport().set_input_as_handled()
	if not guide.goal().is_empty():
		GameState.set_setting("guide_pointer", not _pointer_on())
	elif Guide.next_route().is_empty():
		GameState.clear_route()
	else:
		GameState.start_route(Guide.next_route()["id"])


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
	_zone_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(29))
	_atmo_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
	_progress_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
	_hints_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))
	_route_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
	_prompt_title.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))
	_prompt_question.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(17))
	_prompt_action.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
	_caption_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))
	_pointer.refresh_fonts()
	_refresh_route()


func _process(delta: float) -> void:
	_refresh_pointer()
	if _caption_timer > 0.0:
		_caption_timer -= delta
		if _caption_timer <= 0.0:
			_caption_panel.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false
