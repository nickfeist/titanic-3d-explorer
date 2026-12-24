extends PanelContainer

## Edwardian Archival Fact Dossier panel showing historical story, evidence badge, a gallery,
## primary sources, and Try Interaction / Open Log actions. Some stories also link to the
## comparison of the three classes.
##
## The gallery steps through one list of pictures, _items. That list is either the story's own
## (its photographs from PhotoLibrary, then its drawing and its diagram) or, after "More from
## this place", every other picture from the same zone. Pictures load only when shown.

signal closed()
signal open_log_requested()
signal try_interaction_requested(interaction_id: String)

const PhotoViewer := preload("res://scripts/ui/photo_viewer.gd")
const ClassLedger := preload("res://scripts/ui/class_ledger.gd")

var _current_fact_id: String = ""
## Pictures as {path, badge, caption, credit, rights, alt, kind}. kind is "photo", "drawing"
## or "diagram".
var _items: Array[Dictionary] = []
var _index: int = 0
## True while _items holds "More from this place".
var _showing_place: bool = false

var _meta_label: Label
var _title_label: Label
var _stat_label: Label
var _summary_label: Label
var _body_label: Label
var _dyk_label: Label
var _evidence_label: Label
var _sources_label: Label
var _text_scroll: ScrollContainer
var _media_rect: TextureRect
var _media_badge: Label
var _media_caption: Label
var _media_credit: Label
var _media_count: Label
var _media_nav: HBoxContainer
var _media_toggle_btn: Button
var _prev_btn: Button
var _next_btn: Button
var _place_btn: Button
var _zoom_btn: Button
var _cont_btn: Button
var _viewer: PhotoViewer
var _try_btn: Button
var _locate_btn: Button
var _classes_btn: Button
var _ledger: ClassLedger


func _ready() -> void:
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 24))
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -680
	offset_right = 680
	offset_top = -450
	offset_bottom = 450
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
	_text_scroll = scroll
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

	_build_gallery(split)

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

	# Takes the place of the button above when the prop is out of reach.
	_locate_btn = Button.new()
	_locate_btn.text = "Locate on Map"
	EdwardianTheme.style_button(_locate_btn, true)
	_locate_btn.pressed.connect(func() -> void:
		owner._open_map_panel(str(FactDatabase.get_fact(_current_fact_id).get("zone", "")))
	)
	foot.add_child(_locate_btn)

	_classes_btn = Button.new()
	_classes_btn.text = "Compare the Classes"
	EdwardianTheme.style_button(_classes_btn, false)
	_classes_btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_click")
		_ledger.open(ClassComparison.topic_for_story(_current_fact_id))
	)
	foot.add_child(_classes_btn)

	var log_btn := Button.new()
	log_btn.text = "Captain's Log [J]"
	EdwardianTheme.style_button(log_btn, false)
	log_btn.pressed.connect(func() -> void:
		close_dossier()
		open_log_requested.emit()
	)
	foot.add_child(log_btn)

	_cont_btn = Button.new()
	_cont_btn.text = "Continue Exploring"
	EdwardianTheme.style_button(_cont_btn, true)
	_cont_btn.pressed.connect(close_dossier)
	foot.add_child(_cont_btn)

	# Tab goes round inside the dossier.
	_cont_btn.focus_next = _cont_btn.get_path_to(close_btn)
	close_btn.focus_previous = close_btn.get_path_to(_cont_btn)

	_viewer = PhotoViewer.new()
	add_child(_viewer)
	_viewer.step_requested.connect(_step_picture)
	_viewer.closed.connect(func() -> void: _zoom_btn.grab_focus())

	_ledger = ClassLedger.new()
	add_child(_ledger)
	_ledger.closed.connect(func() -> void: _classes_btn.grab_focus())


func _build_gallery(parent: Control) -> void:
	var media_vb := VBoxContainer.new()
	media_vb.custom_minimum_size = Vector2(560, 0)
	media_vb.add_theme_constant_override("separation", 10)
	parent.add_child(media_vb)

	var img_frame := PanelContainer.new()
	img_frame.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(Color(0.03, 0.05, 0.09, 1.0), EdwardianTheme.COL_BRASS, 6, 2, 6))
	img_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	img_frame.size_flags_stretch_ratio = 2.6
	media_vb.add_child(img_frame)

	_media_rect = TextureRect.new()
	_media_rect.custom_minimum_size = Vector2(380, 235)
	_media_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_media_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_media_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_media_rect.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_media_rect.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_open_viewer()
	)
	img_frame.add_child(_media_rect)

	# The badge lies on the picture, in words, so that it does not rely on colour.
	_media_badge = Label.new()
	_media_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_media_badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_media_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_media_badge.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	_media_badge.add_theme_stylebox_override("normal", EdwardianTheme.make_panel_style(Color(0.03, 0.05, 0.09, 0.92), EdwardianTheme.COL_BRASS, 4, 1, 6))
	img_frame.add_child(_media_badge)

	_media_nav = HBoxContainer.new()
	_media_nav.add_theme_constant_override("separation", 10)
	media_vb.add_child(_media_nav)
	_prev_btn = _gallery_button(_media_nav, "◀ Previous", _step_picture.bind(-1))
	_media_count = Label.new()
	_media_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_media_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_media_count.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	_media_nav.add_child(_media_count)
	_next_btn = _gallery_button(_media_nav, "Next ▶", _step_picture.bind(1))

	var caption_scroll := ScrollContainer.new()
	caption_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	caption_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	media_vb.add_child(caption_scroll)
	var caption_vb := VBoxContainer.new()
	caption_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption_scroll.add_child(caption_vb)
	_media_caption = Label.new()
	_media_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_media_caption.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	caption_vb.add_child(_media_caption)
	_media_credit = Label.new()
	_media_credit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_media_credit.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
	caption_vb.add_child(_media_credit)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	media_vb.add_child(row)
	_zoom_btn = _gallery_button(row, "Full Screen", _open_viewer)
	_media_toggle_btn = _gallery_button(row, "View Diagram", _toggle_media_view)
	_place_btn = _gallery_button(row, "More from This Place", _toggle_place_view)


func _gallery_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	EdwardianTheme.style_button(button, false)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func open_fact(fact_id: String) -> void:
	var f := FactDatabase.get_fact(fact_id)
	if f.is_empty():
		return
	_current_fact_id = fact_id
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
		var year := "" if src.get("year") == null else " (%s)" % str(src["year"]).trim_suffix(".0")
		src_lines.append("• %s%s — %s" % [str(src.get("title", "")), year, str(src.get("reference", ""))])
	_sources_label.text = "\n".join(src_lines)

	var iid := str(f.get("interaction_id", ""))
	# The panel belongs to the main scene, which knows where the visitor and the prop are.
	var in_reach: bool = not iid.is_empty() and owner.can_start_interaction(iid)
	_try_btn.visible = in_reach
	_locate_btn.visible = not iid.is_empty() and not in_reach
	_classes_btn.visible = not ClassComparison.topic_for_story(fact_id).is_empty()

	_text_scroll.scroll_vertical = 0
	_show_story_pictures()
	_refresh_fonts()
	visible = true
	PanelFocus.give(self, _next_btn if _media_nav.visible else _cont_btn)


func close_dossier() -> void:
	if not visible:
		return
	_viewer.close()
	_ledger.close()
	visible = false
	_media_rect.texture = null
	closed.emit()


## Photographs of the story first, then its drawing and its diagram.
func _story_items(fact: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for photo in PhotoLibrary.for_fact(str(fact.get("id", ""))):
		out.append(_photo_item(photo))
	out.append_array(_drawn_items(fact))
	return out


## Every other picture from the zone: photographs, then the drawings of its other stories.
func _place_items(fact: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var zone := str(fact.get("zone", ""))
	for photo in PhotoLibrary.for_zone(zone):
		if fact.get("id", "") not in photo.get("fact_ids", []):
			out.append(_photo_item(photo))
	for other in FactDatabase.get_facts_by_zone(zone):
		if other.get("id", "") != fact.get("id", ""):
			out.append_array(_drawn_items(other))
	return out


func _photo_item(photo: Dictionary) -> Dictionary:
	return {
		"kind": "photo", "path": PhotoLibrary.path_of(photo), "badge": PhotoLibrary.BADGES.get(photo.get("ship", ""), ""),
		"caption": str(photo.get("caption", "")), "alt": str(photo.get("alt", "")), "rights": str(photo.get("rights", "")),
		"credit": "%s, %s. %s" % [photo.get("photographer", ""), photo.get("date", ""), photo.get("archive", "")],
	}


func _drawn_items(fact: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec: Array in [["drawing", "archival_image", "archival_caption", "archival_alt"], ["diagram", "blueprint_diagram", "blueprint_alt", "blueprint_alt"]]:
		if not str(fact.get(spec[1], "")).is_empty():
			out.append({"kind": spec[0], "path": str(fact[spec[1]]), "badge": PhotoLibrary.DRAWING_BADGE,
				"caption": str(fact.get(spec[2], "")), "alt": str(fact.get(spec[3], "")), "credit": "", "rights": ""})
	return out


func _show_story_pictures(first: int = 0) -> void:
	var fact := FactDatabase.get_fact(_current_fact_id)
	_showing_place = false
	_items = _story_items(fact)
	_index = first
	var more := _place_items(fact).size()
	_place_btn.visible = more > 0
	_place_btn.text = "More from This Place (%d)" % more
	_update_media_display()


func _toggle_place_view() -> void:
	AudioManager.play_ui("ui_click")
	if _showing_place:
		_show_story_pictures()
		return
	_showing_place = true
	_items = _place_items(FactDatabase.get_fact(_current_fact_id))
	_index = 0
	_place_btn.text = "Back to This Story"
	_update_media_display()


## Jumps to the story's diagram, and from there back to its first picture.
func _toggle_media_view() -> void:
	AudioManager.play_ui("ui_click")
	var at_diagram := _is_diagram_shown()
	_show_story_pictures()
	if not at_diagram:
		_index = maxi(0, _items.find_custom(func(i: Dictionary) -> bool: return i["kind"] == "diagram"))
		_update_media_display()


func _step_picture(by: int) -> void:
	if _items.size() < 2:
		return
	_index = posmod(_index + by, _items.size())
	AudioManager.play_ui("ui_click")
	_update_media_display()


func _is_diagram_shown() -> bool:
	return not _showing_place and _index < _items.size() and _items[_index]["kind"] == "diagram"


func _open_viewer() -> void:
	if _media_rect.texture == null:
		return
	_viewer.show_item(_items[_index], _media_rect.texture, _index, _items.size())
	_viewer.open()


func _update_media_display() -> void:
	var item: Dictionary = _items[_index] if _index < _items.size() else {}
	var path := str(item.get("path", ""))
	var texture: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_media_rect.texture = texture
	_media_rect.accessibility_name = str(item.get("badge", ""))
	_media_rect.accessibility_description = str(item.get("alt", ""))
	_media_badge.text = str(item.get("badge", ""))
	_media_badge.visible = texture != null
	_media_caption.text = str(item.get("caption", "")) if texture != null else "Picture unavailable; full historical text remains readable."
	_media_credit.text = str(item.get("credit", ""))
	_media_credit.visible = not _media_credit.text.is_empty()
	_media_nav.visible = _items.size() > 1
	_media_count.text = "%s%d of %d" % ["More from this place: " if _showing_place else "", _index + 1, _items.size()]
	_media_toggle_btn.visible = _items.size() > 1 and str(FactDatabase.get_fact(_current_fact_id).get("blueprint_diagram", "")) != ""
	_media_toggle_btn.text = "View First Picture" if _is_diagram_shown() else "View Diagram"
	_zoom_btn.visible = texture != null
	if _viewer.visible:
		_viewer.show_item(item, texture, _index, _items.size())


## Page Up and Page Down scroll the story, so it can be read without a mouse.
func _input(event: InputEvent) -> void:
	if not visible or _viewer.visible or _ledger.visible or not (event is InputEventKey) or not event.pressed:
		return
	var way := int(event.keycode == KEY_PAGEDOWN) - int(event.keycode == KEY_PAGEUP)
	if way != 0:
		_text_scroll.scroll_vertical += int(way * _text_scroll.size.y * 0.8)
		get_viewport().set_input_as_handled()


func _refresh_fonts() -> void:
	_meta_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
	_title_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(30))
	_stat_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(18))
	_summary_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(20))
	_body_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(18))
	_dyk_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(17))
	_evidence_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
	_sources_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))
	_media_caption.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(16))
	_media_credit.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
	_media_badge.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
	_media_count.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
	_viewer.refresh_fonts()
