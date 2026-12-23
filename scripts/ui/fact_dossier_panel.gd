extends PanelContainer

## Edwardian Archival Fact Dossier panel showing historical story, evidence badge,
## archival plate / blueprint diagram toggle (with graceful missing-image fallback),
## primary sources, and Try Interaction / Open Log actions.

signal closed()
signal open_log_requested()
signal try_interaction_requested(interaction_id: String)

var _current_fact_id: String = ""
var _showing_blueprint: bool = false

var _meta_label: Label
var _title_label: Label
var _stat_label: Label
var _summary_label: Label
var _body_label: Label
var _dyk_label: Label
var _evidence_label: Label
var _sources_label: Label
var _media_rect: TextureRect
var _media_caption: Label
var _media_toggle_btn: Button
var _try_btn: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 24))
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -560
	offset_right = 560
	offset_top = -390
	offset_bottom = 390
	visible = false
	_build_ui()
	GameState.settings_changed.connect(_refresh_fonts)
	_refresh_fonts()


func _build_ui() -> void:
	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	add_child(root_vb)

	# Header bar
	var hdr := HBoxContainer.new()
	root_vb.add_child(hdr)
	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title_vb)

	_meta_label = Label.new()
	_meta_label.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	title_vb.add_child(_meta_label)

	_title_label = Label.new()
	_title_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	title_vb.add_child(_title_label)

	_stat_label = Label.new()
	_stat_label.add_theme_color_override("font_color", Color(0.95, 0.84, 0.56))
	title_vb.add_child(_stat_label)

	var close_btn := Button.new()
	close_btn.text = "Close [Esc]"
	EdwardianTheme.style_button(close_btn, false)
	close_btn.pressed.connect(close_dossier)
	hdr.add_child(close_btn)

	# Content split: left scrollable text, right archival media & blueprint viewer
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 18)
	root_vb.add_child(split)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)

	var text_vb := VBoxContainer.new()
	text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vb.add_theme_constant_override("separation", 10)
	scroll.add_child(text_vb)

	_summary_label = Label.new()
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	text_vb.add_child(_summary_label)

	_body_label = Label.new()
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_color_override("font_color", Color(0.86, 0.88, 0.92))
	text_vb.add_child(_body_label)

	var dyk_card := PanelContainer.new()
	dyk_card.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(Color(0.11, 0.16, 0.25, 0.95), EdwardianTheme.COL_BRASS_DIM, 6, 1, 10))
	text_vb.add_child(dyk_card)
	_dyk_label = Label.new()
	_dyk_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dyk_label.add_theme_color_override("font_color", Color(0.96, 0.88, 0.68))
	dyk_card.add_child(_dyk_label)

	_evidence_label = Label.new()
	_evidence_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_evidence_label.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
	text_vb.add_child(_evidence_label)

	_sources_label = Label.new()
	_sources_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sources_label.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82))
	text_vb.add_child(_sources_label)

	# Right Media Column
	var media_vb := VBoxContainer.new()
	media_vb.custom_minimum_size = Vector2(400, 0)
	media_vb.add_theme_constant_override("separation", 10)
	split.add_child(media_vb)

	var img_frame := PanelContainer.new()
	img_frame.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(Color(0.03, 0.05, 0.09, 1.0), EdwardianTheme.COL_BRASS, 6, 2, 6))
	media_vb.add_child(img_frame)

	_media_rect = TextureRect.new()
	_media_rect.custom_minimum_size = Vector2(380, 235)
	_media_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_media_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img_frame.add_child(_media_rect)

	_media_caption = Label.new()
	_media_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_media_caption.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
	media_vb.add_child(_media_caption)

	_media_toggle_btn = Button.new()
	_media_toggle_btn.text = "View Blueprint Schematic"
	EdwardianTheme.style_button(_media_toggle_btn, false)
	_media_toggle_btn.pressed.connect(_toggle_media_view)
	media_vb.add_child(_media_toggle_btn)

	# Footer Buttons
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 12)
	root_vb.add_child(foot)

	_try_btn = Button.new()
	_try_btn.text = "Try Interactive Prop"
	EdwardianTheme.style_button(_try_btn, true)
	_try_btn.visible = false
	_try_btn.pressed.connect(func() -> void:
		var f := FactDatabase.get_fact(_current_fact_id)
		var iid := str(f.get("interaction_id", ""))
		if not iid.is_empty():
			close_dossier()
			try_interaction_requested.emit(iid)
	)
	foot.add_child(_try_btn)

	var log_btn := Button.new()
	log_btn.text = "Captain's Log [J]"
	EdwardianTheme.style_button(log_btn, false)
	log_btn.pressed.connect(func() -> void:
		close_dossier()
		open_log_requested.emit()
	)
	foot.add_child(log_btn)

	var cont_btn := Button.new()
	cont_btn.text = "Continue Exploring"
	EdwardianTheme.style_button(cont_btn, true)
	cont_btn.pressed.connect(close_dossier)
	foot.add_child(cont_btn)


func open_fact(fact_id: String) -> void:
	var f := FactDatabase.get_fact(fact_id)
	if f.is_empty():
		return
	_current_fact_id = fact_id
	_showing_blueprint = false
	GameState.mark_fact_discovered(fact_id)

	var loc := FactDatabase.get_location(str(f.get("zone", "")))
	var zname := str(loc.get("name", f.get("zone", "")))
	var cat := str(f.get("category", "")).to_upper()
	var ev := str(f.get("evidence", "documented")).to_upper()
	_meta_label.text = "%s  •  %s  •  EVIDENCE: %s" % [zname.to_upper(), cat, ev]
	_title_label.text = str(f.get("title", ""))
	_stat_label.text = str(f.get("headline_stat", ""))
	_summary_label.text = str(f.get("summary", ""))
	_body_label.text = str(f.get("body", ""))
	_dyk_label.text = "Did You Know?  %s" % str(f.get("did_you_know", ""))
	_evidence_label.text = "Historical Note: %s" % str(f.get("evidence_note", ""))

	var src_lines: Array[String] = ["Sources:"]
	for src in FactDatabase.get_sources_for_fact(fact_id):
		src_lines.append("• %s (%s) — %s" % [
			str(src.get("title", "")),
			str(src.get("year", "1912")).trim_suffix(".0"),
			str(src.get("reference", ""))
		])
	_sources_label.text = "\n".join(src_lines)

	var iid := str(f.get("interaction_id", ""))
	_try_btn.visible = not iid.is_empty()

	_update_media_display(f)
	_refresh_fonts()
	visible = true


func close_dossier() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _toggle_media_view() -> void:
	_showing_blueprint = not _showing_blueprint
	AudioManager.play_ui("ui_click")
	_update_media_display(FactDatabase.get_fact(_current_fact_id))


func _update_media_display(f: Dictionary) -> void:
	var path := str(f.get("blueprint_diagram" if _showing_blueprint else "archival_image", ""))
	var caption := str(f.get("blueprint_alt" if _showing_blueprint else "archival_caption", ""))
	_media_toggle_btn.text = "View Archival Plate" if _showing_blueprint else "View Blueprint Schematic"

	if not path.is_empty() and ResourceLoader.exists(path):
		var tex := ResourceLoader.load(path) as Texture2D
		_media_rect.texture = tex
		_media_rect.visible = (tex != null)
	else:
		_media_rect.texture = null
		_media_rect.visible = false
	_media_caption.text = caption if not caption.is_empty() else "Archival illustration unavailable; full historical text remains readable."


func _refresh_fonts() -> void:
	_meta_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
	_title_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(30))
	_stat_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(18))
	_summary_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(20))
	_body_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(18))
	_dyk_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(17))
	_evidence_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
	_sources_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))
	_media_caption.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
