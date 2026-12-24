extends PanelContainer

## The story folio: one large picture on the left and the story as a printed page on the right.
## Up and Down read on, Left and Right choose. The mark at the top says how sure the story is
## and explains itself. Some stories also link to the comparison of the three classes.
##
## The gallery steps through one list of pictures, _items. That list is either the story's own
## (its photographs from PhotoLibrary, then its drawing and its diagram) or, after "More from
## this place", every other picture from the same zone. Pictures load on another thread.

signal closed()
signal open_log_requested()
signal try_interaction_requested(interaction_id: String)

const PhotoViewer := preload("res://scripts/ui/photo_viewer.gd")
const ClassLedger := preload("res://scripts/ui/class_ledger.gd")
const LEFT := 804.0
const BETWEEN := 56.0
const RIGHT := FolioSheet.WIDE - LEFT - BETWEEN

var _current_fact_id: String = ""
## Pictures as {path, badge, caption, credit, rights, alt, kind}. kind is "photo", "drawing"
## or "diagram".
var _items: Array[Dictionary] = []
var _index: int = 0
## True while _items holds "More from this place".
var _showing_place: bool = false
var _beneath := false  ## The ship's menu waits under the page.

var _page := FolioSheet.new()
var _pictures := FolioPictures.new()
var _print := FolioPrint.new()
var _media_rect: TextureRect = _print.picture
var _media_badge: Label = _print.badge
var _media_nav := HBoxContainer.new()
var _media_count := FolioText.new("", KitType.READING, "quiet")
var _prev_btn := FolioStep.new(-1)
var _next_btn := FolioStep.new(1)
var _zoom_btn := KitItem.new("Enlarge")
var _media_toggle_btn := KitItem.new("Diagram")
var _place_btn := KitItem.new("More from this place")
var _media_caption := FolioText.new()
var _media_credit := FolioText.new("", KitType.READING, "quiet", true)
var _words := VBoxContainer.new()  ## Holds the caption and the credit, close under the print.
var _words_room := Control.new()

var _meta_label := FolioText.new("", KitType.LABEL, "brass")
var _evidence := FolioEvidence.new()
var _story := FolioScroll.new()
var _text_scroll: ScrollContainer = _story.scroll
var _question_label := FolioText.new("", KitType.READING, "quiet")
var _title_label := FolioText.new("", KitType.HEADING)
var _stat_label := FolioText.new("", KitType.READING, "brass")
var _summary_label := FolioText.new("", KitType.ITEM)
var _body := VBoxContainer.new()
var _dyk_label := FolioText.new()
var _evidence_label := FolioText.new("", KitType.READING, "quiet")
var _sources_head := FolioText.new("Sources", KitType.LABEL, "brass")
var _sources_label := FolioText.new("", KitType.READING, "quiet", true)
var _meaning := FolioScroll.new()
var _meaning_back := KitItem.new("Back to the story")
var _actions := HFlowContainer.new()
var _try_btn := KitAction.new("Try it yourself")
var _locate_btn := KitAction.new("Show on the chart")
var _classes_btn := KitItem.new("Compare the classes")
var _log_btn := KitItem.new("Captain’s Log")
var _cont_btn := KitItem.new("Continue")
var _viewer: PhotoViewer
var _ledger: ClassLedger


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	add_child(_pictures)
	add_child(_page)
	_page.back_requested.connect(func() -> void:
		if not _leave_meaning():
			close_dossier())
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", int(BETWEEN))
	FolioSheet.fill(_page, columns)
	columns.add_child(_build_gallery())
	columns.add_child(_build_story())

	_viewer = PhotoViewer.new()
	add_child(_viewer)
	_viewer.step_requested.connect(_step_picture)
	_viewer.closed.connect(_come_back_to.bind(_zoom_btn))
	_ledger = ClassLedger.new()
	add_child(_ledger)
	_ledger.closed.connect(_come_back_to.bind(_classes_btn))
	GameState.settings_changed.connect(func() -> void:
		if visible:
			_reserve())


func _build_gallery() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = LEFT
	column.add_theme_constant_override("separation", 0)
	_print.pressed.connect(_open_viewer)
	column.add_child(_print)
	_words.add_theme_constant_override("separation", 6)
	_words_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_words_room)
	_words_room.add_child(_words)
	_words.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_print.refitted.connect(func() -> void: _words.position.y = _print.frame().end.y + 16.0 - _print.size.y)
	_words.add_child(_media_caption)
	_words.add_child(_media_credit)
	column.add_child(FolioSheet.gap(8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	column.add_child(row)
	_media_nav.add_theme_constant_override("separation", 6)
	_media_nav.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_media_nav.custom_minimum_size.y = 60
	row.add_child(_media_nav)
	_media_count.autowrap_mode = TextServer.AUTOWRAP_OFF
	_media_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_media_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for part: Control in [_prev_btn, _media_count, _next_btn]:
		_media_nav.add_child(part)
	var links := HFlowContainer.new()
	links.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	links.add_theme_constant_override("h_separation", 26)
	links.add_theme_constant_override("v_separation", 0)
	row.add_child(links)
	for link: Control in [_zoom_btn, _media_toggle_btn, _place_btn]:
		links.add_child(link)
	_prev_btn.pressed.connect(_step_picture.bind(-1))
	_next_btn.pressed.connect(_step_picture.bind(1))
	_zoom_btn.pressed.connect(_open_viewer)
	_media_toggle_btn.pressed.connect(_toggle_media_view)
	_place_btn.pressed.connect(_toggle_place_view)
	return column


func _build_story() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = RIGHT
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	column.add_child(top)
	_meta_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_meta_label)
	_evidence.pressed.connect(_show_meaning)
	top.add_child(_evidence)
	column.add_child(FolioSheet.gap(6))
	column.add_child(KitRule.new())
	column.add_child(FolioSheet.gap(12))
	column.add_child(_story)
	column.add_child(_meaning)

	var text := _story.column
	text.add_theme_constant_override("separation", 0)
	_body.add_theme_constant_override("separation", 14)
	var dyk_head := FolioText.new("Did you know?", KitType.LABEL, "brass")
	var known_head := FolioText.new("How we know", KitType.LABEL, "brass")
	for part: Array in [[_question_label, 4], [_title_label, 10], [_stat_label, 22], [_summary_label, 20], [_body, 16],
			[KitRule.new(true), 10], [dyk_head, 6], [_dyk_label, 26], [known_head, 6], [_evidence_label, 26], [_sources_head, 6], [_sources_label, 8]]:
		text.add_child(part[0])
		text.add_child(FolioSheet.gap(part[1]))

	_meaning.visible = false
	_meaning.column.add_child(_meaning_back)
	_meaning_back.pressed.connect(_leave_meaning)
	_meaning.column.add_theme_constant_override("separation", 8)

	column.add_child(FolioSheet.gap(6))
	_actions.add_theme_constant_override("h_separation", 32)
	_actions.add_theme_constant_override("v_separation", 2)
	column.add_child(_actions)
	for action: Control in [_try_btn, _locate_btn, _classes_btn, _log_btn, _cont_btn]:
		_actions.add_child(action)
	_try_btn.pressed.connect(func() -> void:
		var iid := str(FactDatabase.get_fact(_current_fact_id).get("interaction_id", ""))
		if not iid.is_empty():
			_beneath = false
			close_dossier()
			try_interaction_requested.emit(iid))
	# Takes the place of the button above when the prop is out of reach.
	_locate_btn.pressed.connect(func() -> void:
		owner._open_map_panel(str(FactDatabase.get_fact(_current_fact_id).get("zone", ""))))
	_classes_btn.pressed.connect(func() -> void:
		_page.visible = false
		_ledger.open(ClassComparison.topic_for_story(_current_fact_id)))
	_log_btn.pressed.connect(func() -> void:
		close_dossier()
		open_log_requested.emit())
	_cont_btn.pressed.connect(close_dossier)
	return column


## `beneath`: the ship's menu is under the page and comes back when it closes.
func open_fact(fact_id: String, beneath: bool = false) -> void:
	var f := FactDatabase.get_fact(fact_id)
	if f.is_empty():
		return
	_beneath = beneath
	_current_fact_id = fact_id
	GameState.mark_fact_discovered(fact_id)

	var loc := FactDatabase.get_location(str(f.get("zone", "")))
	_meta_label.text = "%s, %s" % [FolioDates.written(str(loc.get("name", f.get("zone", "")))), f.get("category", "")]
	_evidence.kind = str(f.get("evidence", "documented"))
	_evidence._restyle()
	_question_label.text = FolioDates.asked(str(f.get("prompt_question", "")))
	_title_label.text = FolioDates.written(str(f.get("title", "")))
	_stat_label.text = FolioDates.written(str(f.get("headline_stat", "")))
	_summary_label.text = FolioDates.written(str(f.get("summary", "")))
	for old in _body.get_children():
		_body.remove_child(old)
		old.queue_free()
	for paragraph in str(f.get("body", "")).split("\n\n"):
		_body.add_child(FolioText.new(FolioDates.written(paragraph)))
	_dyk_label.text = FolioDates.written(str(f.get("did_you_know", "")))
	_evidence_label.text = FolioDates.written(str(f.get("evidence_note", "")))

	var src_lines: Array[String] = []
	for src in FactDatabase.get_sources_for_fact(fact_id):
		var year := "" if src.get("year") == null else " (%s)" % str(src["year"]).trim_suffix(".0")
		src_lines.append("%s%s — %s" % [FolioDates.written(str(src.get("title", ""))), year, FolioDates.written(str(src.get("reference", "")))])
	_sources_label.text = "\n".join(src_lines)

	var iid := str(f.get("interaction_id", ""))
	# The panel belongs to the main scene, which knows where the visitor and the prop are.
	var in_reach: bool = not iid.is_empty() and owner.can_start_interaction(iid)
	_try_btn.visible = in_reach
	_locate_btn.visible = not iid.is_empty() and not in_reach
	_classes_btn.visible = not ClassComparison.topic_for_story(fact_id).is_empty()

	_story.visible = true
	_meaning.visible = false
	_story.to_top()
	visible = true
	_show_story_pictures()
	_page.turn_to(_next_btn if _media_nav.visible else _cont_btn, beneath)


func close_dossier() -> void:
	if not visible:
		return
	_viewer.close()
	_ledger.close()
	if _beneath:
		_page.leave()
	else:
		_page.close()
	visible = false
	_media_rect.texture = null
	_pictures.forget()
	closed.emit()


## From the viewer or the class table, which stood in place of the page.
func _come_back_to(item: Control) -> void:
	_page.visible = true
	item.grab_focus()


# --- How sure the story is ---

func _show_meaning() -> void:
	if _leave_meaning():
		return
	for old in _meaning.column.get_children():
		if old != _meaning_back:
			_meaning.column.remove_child(old)
			old.queue_free()
	_meaning.column.add_child(FolioText.new("How sure is this story?", KitType.HEADING))
	_meaning.column.add_child(FolioSheet.gap(8))
	for kind: String in FolioEvidence.MEANINGS:
		var here := kind == _evidence.kind
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 26)
		_meaning.column.add_child(row)
		var mark := Control.new()
		mark.custom_minimum_size = Vector2(34, 0)
		mark.draw.connect(func() -> void: FolioEvidence.draw_mark(mark, kind, Vector2(17, 23), Color(Kit.ON_PAPER["brass"], 1.0 if here else 0.7)))
		row.add_child(mark)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", 2)
		row.add_child(words)
		words.add_child(FolioText.new(kind.capitalize() + (", as this story is" if here else ""), KitType.ITEM, "text" if here else "quiet"))
		words.add_child(FolioText.new(FolioEvidence.MEANINGS[kind], KitType.READING, "text" if here else "quiet"))
		words.add_child(FolioSheet.gap(10))
	_meaning.column.move_child(_meaning_back, -1)
	_story.visible = false
	_meaning.visible = true
	_meaning.to_top()
	KitMotion.arrive(_meaning)
	KitSound.paper()
	_meaning_back.grab_focus()
	_join_up()


## False if the story itself is showing.
func _leave_meaning() -> bool:
	if not _meaning.visible:
		return false
	_meaning.visible = false
	_story.visible = true
	KitMotion.arrive(_story)
	KitSound.paper()
	_evidence.grab_focus()
	_join_up()
	return true


# --- The pictures ---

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
		"caption": FolioDates.written(str(photo.get("caption", ""))), "alt": str(photo.get("alt", "")), "rights": str(photo.get("rights", "")),
		"credit": "%s, %s. %s" % [photo.get("photographer", ""), FolioDates.written(str(photo.get("date", ""))), FolioDates.written(str(photo.get("archive", "")))],
	}


func _drawn_items(fact: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec: Array in [["drawing", "archival_image", "archival_caption", "archival_alt"], ["diagram", "blueprint_diagram", "blueprint_alt", "blueprint_alt"]]:
		if not str(fact.get(spec[1], "")).is_empty():
			out.append({"kind": spec[0], "path": str(fact[spec[1]]), "badge": PhotoLibrary.DRAWING_BADGE,
				"caption": FolioDates.written(str(fact.get(spec[2], ""))), "alt": str(fact.get(spec[3], "")), "credit": "", "rights": ""})
	return out


func _show_story_pictures(first: int = 0) -> void:
	var fact := FactDatabase.get_fact(_current_fact_id)
	_showing_place = false
	_items = _story_items(fact)
	_index = first
	_place_btn.visible = not _place_items(fact).is_empty()
	_place_btn.text = "More from this place"
	_reserve()
	_update_media_display()


func _toggle_place_view() -> void:
	if _showing_place:
		_show_story_pictures()
		return
	_showing_place = true
	_items = _place_items(FactDatabase.get_fact(_current_fact_id))
	_index = 0
	_place_btn.text = "Back to this story"
	_reserve()
	_update_media_display()


## Jumps to the story's diagram, and from there back to its first picture.
func _toggle_media_view() -> void:
	var at_diagram := _is_diagram_shown()
	_show_story_pictures()
	if not at_diagram:
		_index = maxi(0, _items.find_custom(func(i: Dictionary) -> bool: return i["kind"] == "diagram"))
		_update_media_display()


func _step_picture(by: int) -> void:
	if _items.size() < 2:
		return
	_index = posmod(_index + by, _items.size())
	KitSound.paper()
	_update_media_display()


func _is_diagram_shown() -> bool:
	return not _showing_place and _index < _items.size() and _items[_index]["kind"] == "diagram"


func _open_viewer() -> void:
	if _media_rect.texture == null:
		return
	_viewer.show_item(_items[_index], _media_rect.texture, _index, _items.size())
	_page.visible = false
	_viewer.open()


## Room for the longest caption of the list, so that the picture keeps its size from one to the next.
func _reserve() -> void:
	var most := 0.0
	for item in _items:
		most = maxf(most, FolioText.high(item["caption"], LEFT) + FolioText.high(item["credit"], LEFT, true) + 6.0)
	_words_room.custom_minimum_size.y = most
	_media_count.custom_minimum_size.x = KitType.width(KitType.READING, "10 of 10") + 8.0


func _update_media_display() -> void:
	var item: Dictionary = _items[_index] if _index < _items.size() else {}
	var path := str(item.get("path", ""))
	_media_caption.text = str(item.get("caption", ""))
	_media_credit.text = str(item.get("credit", ""))
	_media_credit.visible = not _media_credit.text.is_empty()
	_media_rect.accessibility_name = str(item.get("badge", ""))
	_media_rect.accessibility_description = str(item.get("alt", ""))
	_media_nav.visible = _items.size() > 1
	_media_count.text = "%d of %d" % [_index + 1, _items.size()]
	_media_toggle_btn.visible = _items.size() > 1 and str(FactDatabase.get_fact(_current_fact_id).get("blueprint_diagram", "")) != ""
	_media_toggle_btn.text = "First picture" if _is_diagram_shown() else "Diagram"
	_show_texture(null)
	_pictures.want(path, func(texture: Texture2D) -> void:
		if not visible or _index >= _items.size() or _items[_index]["path"] != path:
			return
		if texture == null:
			_media_caption.text = "Picture unavailable; full historical text remains readable."
		_show_texture(texture))
	# The pictures on either side are fetched meanwhile.
	var near := [path]
	for by: int in [1, -1]:
		if _items.size() > 1:
			near.append(_items[posmod(_index + by, _items.size())]["path"])
	_pictures.keep(near)
	_join_up()


func _show_texture(texture: Texture2D) -> void:
	_print.show_picture(texture, str(_items[_index]["badge"]) if _index < _items.size() else "")
	if _viewer.visible:
		_viewer.show_item(_items[_index], texture, _index, _items.size())


# --- Keys ---

func _join_up() -> void:
	FolioSheet.close_ring(_page.content)
	_page.footer.show_hints([[["ui_up", "ui_down"], "Read on"], [["ui_left", "ui_right"], "Choose"], [["ui_accept"], "Select"], [["pause_cancel"], "Back"]])


func _input(event: InputEvent) -> void:
	if not visible or not _page.visible:
		return
	if event.is_action_pressed("pause_cancel"):
		if _leave_meaning():
			get_viewport().set_input_as_handled()
	elif (_meaning if _meaning.visible else _story).read_on(event):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left", true) or event.is_action_pressed("ui_right", true):
		FolioSheet.step_along(_page.content, 1 if event.is_action("ui_right") else -1)
		get_viewport().set_input_as_handled()
