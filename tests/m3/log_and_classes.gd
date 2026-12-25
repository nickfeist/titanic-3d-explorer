extends RefCounted

## The Log's filters, the comparison of the classes, and the dossier's links to both.
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=log_and_classes
## Stories that do not exist yet are replaced by made-up ones, in memory only.

const Milestone := preload("res://tests/m3/milestone.gd")
const LOCATION := "boat_deck"
const VIEWS := [
	["arrival", Vector3(8.1, 18.08, -62.5), 18, -4],
]
const ROUTES := []
const SIZES := [0.9, 1.0, 1.15, 1.3]
const TELEGRAPH := "bridge_engine_telegraphs"
## [saved, aboard] from "Numbers Saved" in the British inquiry's report, page botRepSaved.
## The report gives boys and girls separately: 5 + 1, 11 + 13, and 13 of 48 + 14 of 31.
const SAVED := {
	"Men": {"first": [57, 175], "second": [14, 168], "third": [75, 462]},
	"Women": {"first": [140, 144], "second": [80, 93], "third": [76, 165]},
	"Children": {"first": [6, 6], "second": [24, 24], "third": [27, 79]},
	"Everyone": {"first": [203, 325], "second": [118, 285], "third": [178, 706]},
}

var suite: SceneTree
var main: Node
var state: Node
var db: Node


func check(suite_: SceneTree, main_: Node, _space: Node3D) -> void:
	_set_up(suite_, main_)
	var known: Array = state.discovered_facts.duplicate()
	var size: Variant = state.get_setting("text_scale", 1.0)
	_check_categories()
	_check_classes_data()
	await _check_try_or_locate()
	_add_missing_stories()
	await _check_filters()
	await _check_log_fits()
	await _check_links()
	await _check_ledger_keys()
	await _check_ledger_fits()
	state.set_setting("text_scale", size, false)
	db.reload_all()
	state.discovered_facts.assign(known)


func _set_up(suite_: SceneTree, main_: Node) -> void:
	suite = suite_
	main = main_
	state = suite.root.get_node("GameState")
	db = suite.root.get_node("FactDatabase")


func _check_categories() -> void:
	var allowed: Array = main.captains_log.CATEGORIES
	var wrong: Array = db.get_all_facts().filter(func(f: Dictionary) -> bool: return f.get("category", "") not in allowed).map(func(f: Dictionary) -> String: return "%s: '%s'" % [f["id"], f.get("category", "")])
	suite._assert(allowed.size() == 6 and wrong.is_empty(), "Every story has one of the six categories %s" % [wrong])


func _check_classes_data() -> void:
	var errors := ClassComparison.check()
	suite._assert(errors.is_empty(), "The class comparison is complete and every entry has sources %s" % [errors])
	var topics := ClassComparison.topics().map(func(t: Dictionary) -> String: return t["id"])
	suite._assert(topics == ["fares", "cabins", "meals", "public_rooms", "deck_space", "survival"], "The comparison has its six topics")
	var planned: Array = []
	for ids: Array in Milestone.STORIES.values():
		planned.append_array(ids)
	var stray: Array = ClassComparison.story_links().keys().filter(func(id: String) -> bool: return id not in planned)
	suite._assert(stray.is_empty(), "Links to the comparison are on planned stories %s" % [stray])
	var doubled: Array = ClassComparison.own_sources().map(func(s: Dictionary) -> String: return s["id"]).filter(func(id: String) -> bool: return not db.get_source(id).is_empty())
	if not doubled.is_empty():
		print("  [NOTE] Now in data/sources too, so they can leave data/classes.json: %s" % [doubled])

	var wrong := []
	var rows := {}
	for row: Dictionary in ClassComparison.topics()[5]["rows"]:
		rows[row["title"]] = row["entries"]
	for class_id: String in ClassComparison.CLASSES:
		for i in 2:
			if SAVED["Men"][class_id][i] + SAVED["Women"][class_id][i] + SAVED["Children"][class_id][i] != SAVED["Everyone"][class_id][i]:
				wrong.append("%s does not add up" % class_id)
		for group: String in SAVED:
			var figures: Array = SAVED[group][class_id]
			var entry: Dictionary = rows.get(group, {}).get(class_id, {})
			var text := "%d of %d saved • %d%%" % [figures[0], figures[1], roundi(100.0 * figures[0] / figures[1])]
			var died: String = "%d " % (figures[1] - figures[0])
			if entry.get("value", "") != text or [int(entry.get("saved", -1)), int(entry.get("aboard", -1))] != figures or "bot_inq_numbers_saved" not in entry["source_ids"]:
				wrong.append("%s, %s" % [group, class_id])
			if figures[0] != figures[1] and not entry["detail"].contains(died):
				wrong.append("%s, %s: number who died" % [group, class_id])
	suite._assert(wrong.is_empty() and rows.size() == 4, "Survival figures match the inquiry's table and add up %s" % [wrong])

	# The same figures as the story about survival, once it is there.
	var story: Dictionary = db.get_fact("second_class_survival")
	if story.is_empty():
		print("  [NOTE] second_class_survival is not written yet, so its figures were not compared")
	else:
		var body: String = story["body"] + story["headline_stat"] + story["summary"]
		var differs := []
		for class_id: String in SAVED["Everyone"]:
			if not body.contains("%d of %d" % SAVED["Everyone"][class_id]):
				differs.append(class_id)
		suite._assert(differs.is_empty(), "The survival story gives the same totals %s" % [differs])


## Before made-up stories are added: the telegraph near by, from afar, and from orbit.
func _check_try_or_locate() -> void:
	var panel: Control = main.dossier_panel
	state.discovered_facts.assign([TELEGRAPH])
	main._open_dossier_for_fact(TELEGRAPH, null)
	suite._assert(not main.can_start_interaction("engine_telegraph") and not panel._try_btn.visible and panel._locate_btn.visible, "Far from the telegraph, its story offers Locate on Map")
	await suite.process_frame
	panel._locate_btn.grab_focus()
	await _press(KEY_ENTER)
	await suite.process_frame
	suite._assert(main.deck_map.visible and not panel.visible and main.input_router.get_top_panel() == main.deck_map and _focus() == main._travel_button("bridge"), "Locate on Map opens the map at the Bridge")
	await _press(KEY_ESCAPE)

	var hotspot: Node = main._find_hotspot_by_fact(TELEGRAPH)
	var was: Vector3 = main.player.global_position
	main.player.global_position = hotspot.get_approach_position() - Vector3(0, 1.0, 0)
	main._open_dossier_for_fact(TELEGRAPH, null)
	suite._assert(main.can_start_interaction("engine_telegraph") and panel._try_btn.visible and not panel._locate_btn.visible, "Beside the telegraph, its story offers Try Interactive Prop")
	panel._try_btn.pressed.emit()
	suite._assert(main._active_interaction != null and not panel.visible, "Try Interactive Prop starts it")
	main._on_exit_interaction()
	main.player.global_position = was
	main._open_dossier_for_fact("welin_davits_lifeboats", null)
	suite._assert(not panel._try_btn.visible and not panel._locate_btn.visible, "A story with no activity offers neither")
	panel.close_dossier()
	await suite.process_frame


## Fills the data up to the 31 planned stories, with long titles.
func _add_missing_stories() -> void:
	var zones := {}
	for content_set: Dictionary in db.content_sets:
		zones[content_set["id"]] = content_set["zone"]
	var categories: Array = main.captains_log.CATEGORIES
	for content_set: String in Milestone.STORIES:
		for id: String in Milestone.STORIES[content_set]:
			if db.has_fact(id):
				continue
			var fact: Dictionary = db.get_fact("welin_davits_lifeboats").duplicate(true)
			fact.merge({"id": id, "zone": zones[content_set], "category": categories[db.facts_order.size() % 6],
				"title": "Made-Up Record for the Check: " + id.capitalize(), "headline_stat": "A made-up line of the usual length • With two parts • And a third"}, true)
			db.facts_by_id[id] = fact
			db.facts_order.append(id)


func _check_filters() -> void:
	var log_panel: Control = main.captains_log
	var facts: Array = db.get_all_facts()
	# Every other story has been found.
	state.discovered_facts.assign(range(0, facts.size(), 2).map(func(i: int) -> String: return facts[i]["id"]))
	main._open_log_panel()
	await suite.process_frame
	await suite.process_frame
	suite._assert(facts.size() == 31 and _cards().size() == 31 and _focus() is FolioCard.Mount and _focus().card.found, "The Log lists 31 stories and opens on one to read (%d)" % _cards().size())
	var wrong := []
	for zone: String in log_panel._zone_buttons:
		log_panel._zone_buttons[zone].pressed.emit()
		var here: Array = facts.filter(func(f: Dictionary) -> bool: return zone in ["all", f["zone"]])
		var progress := "%d of %d" % [here.filter(func(f: Dictionary) -> bool: return state.is_fact_discovered(f["id"])).size(), here.size()]
		if log_panel._zone_buttons[zone].note != progress or not log_panel._zone_buttons[zone].chosen:
			wrong.append("%s shows %s, not %s" % [zone, log_panel._zone_buttons[zone].note, progress])
		for category: String in ["all"] + log_panel.CATEGORIES:
			log_panel.choose_category(category)
			var expected: Array = here.filter(func(f: Dictionary) -> bool: return category in ["all", f["category"]])
			# The album is arranged by place, in the order of the ship.
			var in_place := []
			for loc: Dictionary in db.get_all_locations():
				in_place.append_array(expected.filter(func(f: Dictionary) -> bool: return f["zone"] == loc["id"]))
			var titles: Array = in_place.map(func(f: Dictionary) -> String: return FolioDates.written(f["title"]) if state.is_fact_discovered(f["id"]) else FolioDates.asked(f["prompt_question"]))
			var listed: Array = _cards().map(func(c: FolioCard) -> String: return c.caption.text if c.found else c.question.text)
			if listed != titles or log_panel._subject.options[log_panel._subject.selected][0] != category:
				wrong.append("%s and %s" % [zone, category])
			if expected.is_empty() == log_panel._list_vb.get_children().filter(func(n: Node) -> bool: return n is FolioText and not n.is_queued_for_deletion()).is_empty():
				wrong.append("%s and %s: message for an empty list" % [zone, category])
		log_panel.choose_category("all")
	suite._assert(wrong.is_empty() and log_panel._zone_buttons.size() == 14 and log_panel._subject.options.size() == 7, "Zone and category filter together, with progress for each zone %s" % [wrong])

	# From the keyboard: a filter keeps the keyboard when it is used.
	log_panel._zone_buttons["all"].grab_focus()
	await _press(KEY_TAB)
	await _press(KEY_ENTER)
	var zone_button: Button = log_panel._zone_buttons["bow"]
	suite._assert(log_panel._zone_filter == "bow" and _focus() == zone_button and _cards().size() == 3, "Tab and Enter choose a zone, and the button keeps the keyboard")
	log_panel._subject.grab_focus()
	var chosen: String = db.get_fact("bow_cargo_and_mail")["category"]
	for i in log_panel.CATEGORIES.find(chosen) + 1:
		await _press(KEY_RIGHT)
	suite._assert(log_panel._category_filter == chosen and log_panel._zone_filter == "bow" and _focus() == log_panel._subject and _cards().size() > 0, "The arrows add a category to it")
	log_panel._zone_filter = "all"
	log_panel._category_filter = "all"
	log_panel.close_log()


func _check_log_fits() -> void:
	var log_panel: Control = main.captains_log
	var cut := []
	for size: float in SIZES:
		state.set_setting("text_scale", size, false)
		main._open_log_panel()
		for i in 3:
			await suite.process_frame
		var frame: Rect2 = log_panel.get_global_rect()
		var list: Rect2 = log_panel._scroll.get_global_rect()
		if not suite.root.get_visible_rect().encloses(frame) or list.size.y < log_panel._page.content.get_child(0).size.y * 0.5:
			cut.append("%.2f: panel %s, list %s" % [size, frame, list])
		for button: Control in PanelFocus.controls_in(log_panel):
			var rect := button.get_global_rect()
			if rect.position.x < frame.position.x or rect.end.x > frame.end.x:
				cut.append("%.2f: %s" % [size, button.text])
		# The list can be read to its end with Page Down, and by Tab.
		for i in 20:
			await _press(KEY_PAGEDOWN)
		await _turned(log_panel._album)
		var last: Control = _cards()[-1]
		if last.get_global_rect().end.y > list.end.y + 1.0:
			cut.append("%.2f: Page Down stops early" % size)
		for i in 20:
			await _press(KEY_PAGEUP)
		await _turned(log_panel._album)
		var buttons := PanelFocus.controls_in(last)
		buttons[-1].grab_focus()
		await suite.process_frame
		await suite.process_frame
		if not list.grow(1.0).encloses(buttons[-1].get_global_rect()):
			cut.append("%.2f: the last button is out of view" % size)
		log_panel.close_log()
	suite._assert(cut.is_empty(), "The Log with 31 stories fits at every text size %s" % [cut])


func _check_links() -> void:
	var panel: Control = main.dossier_panel
	var wrong := []
	for fact: Dictionary in db.get_all_facts():
		main._open_dossier_for_fact(fact["id"], null)
		var topic := str(ClassComparison.story_links().get(fact["id"], ""))
		if panel._classes_btn.visible != (topic != ""):
			wrong.append(fact["id"])
		elif topic != "":
			panel._classes_btn.pressed.emit()
			if not panel._ledger.is_visible_in_tree() or panel._ledger._topic["id"] != topic:
				wrong.append("%s does not open %s" % [fact["id"], topic])
		panel.close_dossier()
		if panel._ledger.visible:
			wrong.append("%s leaves the comparison open" % fact["id"])
	suite._assert(wrong.is_empty() and ClassComparison.story_links().size() == 6, "The six class stories, and no others, link to the comparison %s" % [wrong])
	suite._assert(ClassComparison.topic_for_story("no_such_story") == "", "A story that does not exist has no link")


func _check_ledger_keys() -> void:
	var panel: Control = main.dossier_panel
	var ledger: Control = panel._ledger
	main._open_dossier_for_fact("second_class_library_sunday", null)
	await suite.process_frame
	panel._classes_btn.grab_focus()
	await _press(KEY_ENTER)
	suite._assert(ledger.is_visible_in_tree() and ledger._topic["id"] == "cabins" and _focus() == ledger._tabs, "Enter on Compare the Classes opens it on cabins")
	await _press(KEY_RIGHT)
	suite._assert(ledger._topic["id"] == "meals" and _focus() == ledger._tabs, "Right changes the topic")
	var seen := {}
	for i in 7:
		await _press(KEY_TAB)
		seen[_focus()] = true
	suite._assert(seen.size() == 2 and seen.keys().all(func(c: Control) -> bool: return c != null and ledger.is_ancestor_of(c)), "Tab reaches the topics and Back, and stays inside")
	await _press(KEY_DOWN)
	suite._assert(ledger._scroll.scroll_vertical > 0 and panel._text_scroll.scroll_vertical == 0, "Down scrolls the comparison, not the story behind it")
	await _press(KEY_ESCAPE)
	suite._assert(not ledger.visible and panel.visible and _focus() == panel._classes_btn, "Esc goes back to the story and its button")
	await _press(KEY_ENTER)
	await _press(KEY_J)
	suite._assert(not ledger.visible and not panel.visible and main.captains_log.visible, "J leaves for the Log")
	await _press(KEY_J)
	suite._assert(not main.input_router.has_open_panel(), "Nothing is left open")


func _check_ledger_fits() -> void:
	var panel: Control = main.dossier_panel
	var ledger: Control = panel._ledger
	var cut := []
	var missing := 0
	main._open_dossier_for_fact("second_class_library_sunday", null)
	panel._classes_btn.pressed.emit()
	for size: float in SIZES:
		# With the ledger open, as the menu would change it.
		state.set_setting("text_scale", size, false)
		state.settings_changed.emit()
		for topic: Dictionary in ClassComparison.topics():
			ledger._tabs.select(ledger._tabs.names.find(topic["title"]))
			for i in 3:
				await suite.process_frame
			var where := "%s at %.2f" % [topic["id"], size]
			var frame: Rect2 = ledger._panel.get_global_rect()
			var view: Rect2 = ledger._scroll.get_global_rect()
			if not suite.root.get_visible_rect().encloses(frame) or view.size.y < frame.size.y * 0.5:
				cut.append("%s: %s, rows %s" % [where, frame, view])
			var texts: Array = []
			for label: Label in ledger._panel.find_children("*", "Label", true, false):
				texts.append(label.text)
				var rect := label.get_global_rect()
				if rect.position.x < frame.position.x or rect.end.x > frame.end.x or label.get_line_count() > label.get_visible_line_count():
					cut.append("%s: %s" % [where, label.text.left(30)])
			for row: Dictionary in topic["rows"]:
				if FolioDates.written(row["title"]) not in texts or FolioDates.written(row["basis"]) not in texts:
					cut.append("%s: %s" % [where, row["title"]])
				for entry: Dictionary in row["entries"].values():
					missing += int(entry["status"] == "not_found")
					if FolioDates.written(entry["detail"]) not in texts:
						cut.append("%s: an entry of %s" % [where, row["title"]])
			var gaps: int = topic["rows"].reduce(func(n: int, r: Dictionary) -> int: return n + r["entries"].values().filter(func(e: Dictionary) -> bool: return e["status"] == "not_found").size(), 0)
			if texts.count("Not found") != gaps:
				cut.append("%s: shows %d of %d gaps" % [where, texts.count("Not found"), gaps])
			# Each class's name stands above its own column.
			var cells: Array = ledger._rows.get_children().filter(func(n: Node) -> bool: return n is HBoxContainer)[0].get_children().slice(-3)
			for i in 3:
				if absf(cells[i].get_global_rect().get_center().x - ledger._heads[i].get_global_rect().get_center().x) > 3.0:
					cut.append("%s: heading %d is out of line" % [where, i + 1])
			for i in 12:
				await _press(KEY_PAGEDOWN)
			await _turned(ledger._table)
			var end: Control = ledger._rows.get_child(-1)
			if end.get_global_rect().end.y > view.end.y + 1.0:
				cut.append("%s: Page Down stops early" % where)
	suite._assert(cut.is_empty() and missing > 0, "Every topic fits and can be read to its end at every text size %s" % [cut])
	panel.close_dossier()


func _cards() -> Array:
	return main.captains_log._cards


## A page turned by key is eased, so give it time to arrive.
func _turned(what: FolioScroll) -> void:
	await suite._until(func() -> bool: return what._goal < 0.0)


func _focus() -> Control:
	return suite.root.gui_get_focus_owner()


## Real key presses, through the same input path as the game.
func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		suite.root.push_input(event)
	await suite.process_frame


## Panels for tests/capture_m3.gd, with the made-up stories in the Log.
func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	_set_up(tool, main_)
	_add_missing_stories()
	var facts: Array = db.get_all_facts()
	state.discovered_facts.assign(range(0, facts.size(), 2).map(func(i: int) -> String: return facts[i]["id"]))
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		var tag := "%s_%d" % [time, roundi(size * 100.0)]
		main._open_log_panel()
		await tool._settle(24)
		await tool._capture("log_" + tag)
		main.captains_log._zone_buttons["bow"].pressed.emit()
		main.captains_log.choose_category("safety")
		await tool._settle(12)
		await tool._capture("log_filtered_" + tag)
		main.captains_log._zone_filter = "all"
		main.captains_log._category_filter = "all"
		main.captains_log.close_log()
		for id: String in [TELEGRAPH, "second_class_library_sunday"]:
			main._open_dossier_for_fact(id, null)
			await tool._settle(12)
			await tool._capture("dossier_%s_%s" % [id, tag])
		var ledger: Control = main.dossier_panel._ledger
		for topic: Dictionary in ClassComparison.topics() if time == "day" else ClassComparison.topics().slice(5):
			ledger.open(topic["id"])
			await tool._settle(12)
			await tool._capture("ledger_%s_%s" % [topic["id"], tag])
			ledger._scroll.scroll_vertical = 100000
			await tool._settle(6)
			await tool._capture("ledger_%s_end_%s" % [topic["id"], tag])
		main.dossier_panel.close_dossier()
	state.set_setting("text_scale", 1.0, false)
	db.reload_all()
	state.discovered_facts.clear()
