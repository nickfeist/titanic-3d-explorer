extends RefCounted

## The photograph archive and the dossier gallery. There is no LOCATION, so only check() runs.
## Run alone:  godot --headless --script res://tests/run.gd -- --part=m3 --only=photographs
## Add --milestone-complete to fail on pictures linked to stories that do not exist.

const STORY := "cafe_parisien_pavement"
const MAX_SIDE := 2048
const MAX_TOTAL_MB := 40.0


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	_check_data(suite)
	await _check_gallery(suite, main)
	await _check_viewer(suite, main)
	await _check_text_fits(suite, main)


func _check_data(suite: SceneTree) -> void:
	var report := PhotoLibrary.check()
	suite._assert(report["errors"].is_empty(), "Every photograph has its file, fields, zone and stories %s" % [report["errors"]])
	var pending: Array = report["pending"]
	if not pending.is_empty():
		print("  [NOTE] %d links to stories not written yet: %s" % [pending.size(), ", ".join(pending)])
	if "--milestone-complete" in OS.get_cmdline_user_args():
		suite._assert(pending.is_empty(), "Every story linked to a photograph exists %s" % [pending])

	var bad: Array[String] = []
	var silent_sister: Array[String] = []
	var listed: Array[String] = []
	var total := 0
	for photo in PhotoLibrary.all():
		var path := PhotoLibrary.path_of(photo)
		listed.append(str(photo["file"]))
		var texture := load(path) as Texture2D
		if texture == null or maxi(texture.get_width(), texture.get_height()) > MAX_SIDE:
			bad.append(photo["id"])
		total += FileAccess.get_file_as_bytes(path).size()
		if photo["ship"] in ["olympic", "both"] and not str(photo["caption"]).contains("Olympic"):
			silent_sister.append(photo["id"])
	suite._assert(bad.is_empty(), "Every photograph loads and is at most %d pixels long %s" % [MAX_SIDE, bad])
	suite._assert(total > 0 and total < MAX_TOTAL_MB * 1048576.0, "The photographs take %.1f MB" % (total / 1048576.0))
	suite._assert(silent_sister.is_empty(), "Captions say when a photograph shows Olympic %s" % [silent_sister])
	var stray: Array = Array(DirAccess.get_files_at(PhotoLibrary.FOLDER)).filter(func(f: String) -> bool: return not f.ends_with(".import") and f not in listed)
	suite._assert(stray.is_empty(), "No picture in the folder is missing from the list %s" % [stray])


func _check_gallery(suite: SceneTree, main: Node) -> void:
	var db: Node = suite.root.get_node("FactDatabase")
	var panel: Control = main.dossier_panel
	var problems: Array[String] = []
	for fact: Dictionary in db.get_all_facts():
		var id: String = fact["id"]
		main._open_dossier_for_fact(id, null)
		await suite.process_frame
		var photos := PhotoLibrary.for_fact(id).size()
		var count: int = panel._items.size()
		if count != photos + int(fact["archival_image"] != "") + int(fact["blueprint_diagram"] != ""):
			problems.append("%s shows %d pictures" % [id, count])
		if not panel.get_viewport().gui_get_focus_owner() in [panel._next_btn, panel._cont_btn]:
			problems.append("%s has no first focus" % id)
		for i in count:
			var item: Dictionary = panel._items[i]
			await suite._until(func() -> bool: return panel._media_rect.texture != null)
			if (item["kind"] == "photo") != (i < photos):
				problems.append("%s: photographs do not come first" % id)
			var badge: String = PhotoLibrary.DRAWING_BADGE if i >= photos else PhotoLibrary.BADGES[PhotoLibrary.for_fact(id)[i]["ship"]]
			if panel._media_rect.texture == null or panel._media_rect.texture.resource_path != item["path"] or panel._media_badge.text != badge or not panel._media_badge.is_visible_in_tree():
				problems.append("%s: picture %d has the wrong image or badge" % [id, i + 1])
			if not panel._media_count.text.ends_with("%d of %d" % [i + 1, count]) or panel._media_caption.text.is_empty():
				problems.append("%s: picture %d has the wrong count or no caption" % [id, i + 1])
			panel._next_btn.pressed.emit()
		if panel._index != 0:
			problems.append("%s does not come back to its first picture" % id)

		# More from this place holds every other photograph of the zone, and leads back.
		var others := PhotoLibrary.for_zone(fact["zone"]).filter(func(p: Dictionary) -> bool: return id not in p["fact_ids"])
		var own_paths: Array = panel._items.map(func(i: Dictionary) -> String: return i["path"])
		if panel._place_btn.visible:
			panel._place_btn.pressed.emit()
			var shown: Array = panel._items.map(func(i: Dictionary) -> String: return i["path"])
			if not others.all(func(p: Dictionary) -> bool: return PhotoLibrary.path_of(p) in shown) or shown.any(func(p: String) -> bool: return p in own_paths):
				problems.append("%s: More from this place is incomplete" % id)
			panel._place_btn.pressed.emit()
			if panel._items.size() != count:
				problems.append("%s: cannot return from More from this place" % id)
		elif not others.is_empty():
			problems.append("%s hides %d pictures of its place" % [id, others.size()])
		panel._toggle_media_view()
		if panel._items[panel._index]["kind"] != "diagram":
			problems.append("%s: no way to the diagram" % id)
		panel.close_dossier()
		if panel._media_rect.texture != null:
			problems.append("%s keeps its picture loaded" % id)
	suite._assert(problems.is_empty(), "Every story's gallery is complete, in order and labelled %s" % [problems])


## Real key presses, through the same input path as the game.
func _check_viewer(suite: SceneTree, main: Node) -> void:
	var panel: Control = main.dossier_panel
	main._open_dossier_for_fact(STORY, null)
	await suite.process_frame
	var viewer: Control = panel._viewer
	await suite._until(func() -> bool: return panel._media_rect.texture != null)
	panel._zoom_btn.grab_focus()
	await _press(suite, KEY_ENTER)
	suite._assert(viewer.is_visible_in_tree() and viewer._picture.texture == panel._media_rect.texture and viewer.get_global_rect().encloses(suite.root.get_visible_rect())
		and viewer._badge.text == panel._media_badge.text and viewer._credit.text != "", "Enter on Full Screen fills the screen with the picture, its badge and its credit")
	await _press(suite, KEY_RIGHT)
	await suite._until(func() -> bool: return panel._media_rect.texture != null)
	suite._assert(panel._index == 1 and viewer._picture.texture == panel._media_rect.texture and viewer._count.text.ends_with("2 of %d" % panel._items.size()), "Right shows the next picture")
	await _press(suite, KEY_LEFT)
	await _press(suite, KEY_EQUAL)
	await _press(suite, KEY_EQUAL)
	await _press(suite, KEY_RIGHT)
	suite._assert(panel._index == 0 and viewer._zoom > 2.0 and viewer._pan.x < 0.0, "Zoomed in, Right moves the picture instead")
	for i in 40:
		await _press(suite, KEY_RIGHT)
	var edge: float = viewer._picture.position.x + viewer._picture.size.x
	suite._assert(edge >= viewer._stage.size.x - 1.0, "The picture cannot be moved off the screen")
	await _press(suite, KEY_0)
	suite._assert(is_equal_approx(viewer._zoom, 1.0) and viewer._pan == Vector2.ZERO, "0 fits the picture again")

	var outside := false
	for i in 12:
		await _press(suite, KEY_TAB)
		var owner: Control = suite.root.gui_get_focus_owner()
		outside = outside or owner == null or not viewer.is_ancestor_of(owner)
	suite._assert(not outside, "Tab stays among the viewer's buttons")
	await _press(suite, KEY_ESCAPE)
	suite._assert(not viewer.visible and panel.visible and suite.root.gui_get_focus_owner() == panel._zoom_btn, "Esc goes back to the dossier and its Full Screen button")
	for i in 16:
		await _press(suite, KEY_TAB)
		var owner: Control = suite.root.gui_get_focus_owner()
		outside = outside or owner == null or not panel.is_ancestor_of(owner)
	suite._assert(not outside, "Tab stays inside the dossier")
	panel._open_viewer()
	panel.close_dossier()
	suite._assert(not viewer.visible and not panel.visible and not main.input_router.has_open_panel(), "Closing the dossier closes the picture too")
	main._open_dossier_for_fact(STORY, null)
	await _press(suite, KEY_ESCAPE)
	suite._assert(not panel.visible, "Esc closes the dossier")


func _press(suite: SceneTree, key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		suite.root.push_input(event)
	await suite.process_frame


## Captions and credits must be readable without scrolling at every text size.
func _check_text_fits(suite: SceneTree, main: Node) -> void:
	var state: Node = suite.root.get_node("GameState")
	var panel: Control = main.dossier_panel
	var was: Variant = state.get_setting("text_scale", 1.0)
	var cut: Array[String] = []
	for size: float in [0.9, 1.3]:
		state.set_setting("text_scale", size, false)
		for fact: Dictionary in suite.root.get_node("FactDatabase").get_all_facts():
			main._open_dossier_for_fact(fact["id"], null)
			# One story also stands in for those not written yet, by showing every photograph.
			for photo in PhotoLibrary.all() if fact["id"] == STORY else []:
				if not panel._items.any(func(i: Dictionary) -> bool: return i["path"] == PhotoLibrary.path_of(photo)):
					panel._items.append(panel._photo_item(photo))
			for i in panel._items.size():
				panel._index = i
				panel._update_media_display()
				await suite.process_frame
				await suite.process_frame
				# Nothing scrolls here now: the words must end above the row of links and leave the picture room.
				if panel._media_credit.visible and panel._media_credit.get_global_rect().end.y > panel._media_nav.get_global_rect().position.y or panel._media_caption.get_line_count() > panel._media_caption.get_visible_line_count() \
						or panel._media_caption.get_global_rect().end.y > panel._media_nav.get_global_rect().position.y or panel._print.size.y < 300.0 or not suite.root.get_visible_rect().encloses(panel.get_global_rect()):
					cut.append("%s at %.1f: %s" % [fact["id"], size, panel._items[i]["path"].get_file()])
			await suite._until(func() -> bool: return panel._media_rect.texture != null)
			panel._open_viewer()
			await suite.process_frame
			await suite.process_frame
			if panel._viewer._stage.size.y < 600.0 or not suite.root.get_visible_rect().encloses(panel._viewer._credit.get_global_rect()):
				cut.append("%s full screen at %.1f" % [fact["id"], size])
			panel.close_dossier()
	suite._assert(cut.is_empty(), "Captions fit at the smallest and largest text size %s" % [cut])
	state.set_setting("text_scale", was, false)
