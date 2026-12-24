extends RefCounted

## The Captain's Log, the story folio, the photograph viewer, the class table and the credits.
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_folio

const LOCATION := "boat_deck"
const VIEWS := [
	["arrival", Vector3(8.1, 18.08, -62.5), 18, -4],
]
const ROUTES := []
const SCALES := [0.9, 1.0, 1.3]
const SHAPES := [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1440), Vector2i(1280, 800), Vector2i(1440, 1080), Vector2i(3440, 1440)]
const PHOTO_STORY := "fourth_funnel_dummy"
const DRAWN_STORY := "boat_deck_whistle"
## Licence lines that must be on the readable credits page, in these words.
const MUST_CREDIT := ["Copyright © 2026 KantLex", "Copyright © 2026 Jonathan About", "MIT License", "CC0", "Data Collection AB, Joel Palmius and Jonas Hauquier", "Greg Zaal and Jarod Guest",
	"Dario Barresi, Dimitrios Savva and Rico Cilliers", "Dorrit Hoffleit and Wayne H. Warren Jr.", "Yale Bright Star Catalogue", "NSSDC/ADC, 1991", "SIL Open Font License 1.1",
	"Copyright 2012 The Libre Caslon Display Authors", "Copyright 2020 The Libre Caslon Text Project Authors", "Copyright 2020 The Libre Franklin Project Authors", "Henry Bishop", "Godot Engine contributors"]

var suite: SceneTree
var main: Node
var state: Node
var db: Node
var log_: Control
var story: Control
var wrong: Array = []
var faint: Array = []


func _set_up(suite_: SceneTree, main_: Node) -> void:
	suite = suite_
	main = main_
	state = suite.root.get_node("GameState")
	db = suite.root.get_node("FactDatabase")
	log_ = main.captains_log
	story = main.dossier_panel


func check(suite_: SceneTree, main_: Node, _space: Node3D) -> void:
	_set_up(suite_, main_)
	var kept: Dictionary = state.settings.duplicate()
	var found: Array = state.discovered_facts.duplicate()
	var window: Vector2i = suite.root.size
	state.set_setting("reduced_motion", false, false)
	state.set_setting("text_scale", 1.0, false)
	_check_dates()
	await _check_stories()
	await _check_log_keys()
	await _check_story_keys()
	await _check_from_the_menu()
	await _check_credits()
	await _check_reduced_motion()
	await _check_layout()
	suite.root.size = window
	state.settings = kept
	state.settings_changed.emit()
	state.discovered_facts.assign(found)
	state.save_state()


func _check_dates() -> void:
	var turned := {
		"Late on April 14, 1912, Fleet": "Late on 14 April 1912, Fleet", "orders on April 14. Boxhall": "orders on 14 April. Boxhall",
		"the Arapahoe, August 11, 1909": "the Arapahoe, 11 August 1909", "He said \"on April 14, 1912\" and 'no' in the ship's log": "He said “on April 14, 1912” and ‘no’ in the ship’s log",
		"In May 1911 and on 2 April 1912": "In May 1911 and on 2 April 1912", "April 1912": "April 1912", "from March 1912 until 1914": "from March 1912 until 1914",
	}
	var bad := turned.keys().filter(func(t: String) -> bool: return FolioDates.written(t) != turned[t])
	suite._assert(bad.is_empty(), "Dates are written as 14 April 1912, and quotations are left alone %s" % [bad])
	var album: Array = db.get_all_facts().filter(func(f: Dictionary) -> bool: return not ResourceLoader.exists(log_.THUMBS % f["id"]))
	suite._assert(album.is_empty(), "Every story has its print for the album %s" % [album.map(func(f: Dictionary) -> String: return f["id"])])


## Every word, source, badge and credit of every story is on its page.
func _check_stories() -> void:
	var missing := []
	var american := RegEx.create_from_string("\\b(%s) \\d{1,2}\\b(?! ?\\d{3})" % FolioDates.MONTHS)
	var quoted := RegEx.create_from_string("“[^”]*”")
	for fact: Dictionary in db.get_all_facts():
		main._open_dossier_for_fact(fact["id"], null)
		await suite.process_frame
		var told := "\n".join(_labels(story._page))
		for key: String in ["title", "headline_stat", "summary", "did_you_know", "evidence_note", "prompt_question"]:
			if not (FolioDates.written(fact[key]) if key != "prompt_question" else FolioDates.asked(fact[key])) in told:
				missing.append("%s: %s" % [fact["id"], key])
		for paragraph: String in fact["body"].split("\n\n"):
			if not FolioDates.written(paragraph) in told:
				missing.append("%s: %s" % [fact["id"], paragraph.left(30)])
		if story._evidence.text != fact["evidence"].to_upper() or not FolioDates.written(db.get_location(fact["zone"])["name"]) in told or not fact["category"] in told:
			missing.append("%s: evidence, place or subject" % fact["id"])
		for source: Dictionary in db.get_sources_for_fact(fact["id"]):
			for key: String in ["title", "reference"]:
				if not FolioDates.written(source[key]) in told:
					missing.append("%s: source %s" % [fact["id"], source["id"]])
		var photos := PhotoLibrary.for_fact(fact["id"])
		for i in story._items.size():
			var words := "\n".join(_labels(story._page))
			var wanted: Array = [story._items[i]["badge"], story._items[i]["caption"]]
			if i < photos.size():
				wanted += [photos[i]["photographer"], FolioDates.written(photos[i]["date"]), FolioDates.written(photos[i]["archive"]), FolioDates.written(photos[i]["caption"]), PhotoLibrary.BADGES[photos[i]["ship"]]]
			for part: String in wanted:
				if part == "" or not part in words:
					missing.append("%s, picture %d: %s" % [fact["id"], i + 1, part])
			if american.search(quoted.sub(words, "", true)) != null:
				missing.append("%s: a date in another style" % fact["id"])
			story._step_picture(1)
		story.close_dossier()
	suite._assert(missing.is_empty(), "Every story shows all its words, sources, badges and credits %s" % [missing.slice(0, 8)])


func _check_log_keys() -> void:
	state.discovered_facts.assign([PHOTO_STORY])
	await _press(KEY_J)
	await suite.process_frame
	suite._assert(log_.visible and _focus() is FolioCard.Mount and _focus().card.fact_id == PHOTO_STORY and log_._summary_label.text == "1 of 28 stories found", "J opens the Log at a story that has been found")
	# The arrows reach every card, the index and the subject.
	log_._cards[0].mount.grab_focus()
	var seen := {}
	for row in 40:
		for way: Key in [KEY_RIGHT, KEY_RIGHT, KEY_LEFT, KEY_LEFT]:
			if _focus() is FolioCard.Mount:
				seen[_focus().card.fact_id] = true
			if way == KEY_LEFT and log_._card_beside(_focus().card, Vector2.LEFT) == null:
				continue
			await _press(way)
		if log_._card_beside(_focus().card, Vector2.DOWN) == null:
			break
		await _press(KEY_DOWN)
	suite._assert(seen.size() == 28, "The arrow keys reach all 28 places in the album (%d)" % seen.size())
	log_._cards[0].mount.grab_focus()
	await _press(KEY_LEFT)
	var at_index: bool = _focus() == log_._zone_buttons["all"]
	await _press(KEY_UP)
	var at_subject: bool = _focus() == log_._subject
	await _press(KEY_DOWN)
	suite._assert(at_index and at_subject and _focus() is FolioCard.Mount, "Left goes to the index, Up to the subject, Down back to the album")
	# A story not found yet: its question, the chart and the way.
	var empty: FolioCard = log_._cards.filter(func(c: FolioCard) -> bool: return not c.found)[0]
	suite._assert(empty.question.visible and empty.question.text.ends_with("?”") and empty.caption.text.strip_edges() == "", "An empty place shows its question and no title")
	empty.mount.grab_focus()
	await _press(KEY_TAB)
	var tabbed: bool = _focus() == empty.chart
	await _press(KEY_TAB)
	suite._assert(tabbed and _focus() == empty.guide, "Tab goes on to its chart and its way")
	var id := empty.fact_id
	await _press(KEY_ENTER)
	await suite.process_frame
	suite._assert(not main.input_router.has_open_panel() and main.hud.guide.chosen_id == id and main.hud.modulate.a > 0.0, "Guide me closes the Log and leads the way")
	main.hud.guide.stop()
	await _press(KEY_J)
	await suite.process_frame
	log_._classes.grab_focus()
	await _press(KEY_ENTER)
	var table: bool = log_._ledger.visible and _focus() == log_._ledger._tabs
	await _press(KEY_ESCAPE)
	suite._assert(table and log_.visible and not log_._ledger.visible and _focus() == log_._classes, "The class table opens from the Log, and Esc goes back to it")
	log_._last_id = ""
	log_.first_control().grab_focus()
	await _press(KEY_ENTER)
	await suite.process_frame
	suite._assert(story.visible and story._current_fact_id == PHOTO_STORY, "Enter reads a story")
	await _press(KEY_ESCAPE)
	await suite.process_frame
	suite._assert(log_.visible and _focus() is FolioCard.Mount and _focus().card.fact_id == PHOTO_STORY, "Esc goes back to its place in the album")
	await _press(KEY_ESCAPE)
	suite._assert(not main.input_router.has_open_panel(), "Esc closes the Log")


func _check_story_keys() -> void:
	main._open_dossier_for_fact(PHOTO_STORY, null)
	await suite.process_frame
	await _press(KEY_DOWN)
	await suite._until(func() -> bool: return story._story._goal < 0.0)
	suite._assert(story._text_scroll.scroll_vertical == 110, "Down reads on")
	for i in 30:
		await _press(KEY_DOWN)
	await suite._until(func() -> bool: return story._story._goal < 0.0)
	suite._assert(story._text_scroll.scroll_vertical >= int(story._story.furthest()), "The story can be read to its end by key")
	var all := PanelFocus.controls_in(story._page.content)
	var seen := {}
	story._prev_btn.grab_focus()
	for i in all.size():
		seen[_focus()] = true
		await _press(KEY_RIGHT)
	suite._assert(seen.size() == all.size(), "Left and Right reach all %d things on the page (%d)" % [all.size(), seen.size()])
	story._evidence.grab_focus()
	await _press(KEY_ENTER)
	var told := "\n".join(_labels(story._page))
	suite._assert(story._meaning.visible and FolioEvidence.MEANINGS.values().all(func(m: String) -> bool: return m in told) and "Documented, as this story is" in told, "The mark of evidence explains itself")
	await _press(KEY_ESCAPE)
	suite._assert(story.visible and not story._meaning.visible and _focus() == story._evidence, "Esc: from the meaning to the story")
	await suite._until(func() -> bool: return story._media_rect.texture != null)
	story._zoom_btn.grab_focus()
	await _press(KEY_ENTER)
	var viewer: Control = story._viewer
	var rights: String = PhotoLibrary.for_fact(PHOTO_STORY)[0]["rights"]
	suite._assert(viewer.visible and rights in viewer._credit.text, "The viewer gives the credit with its rights")
	await _press(KEY_E)
	var larger: float = viewer._zoom
	await _press(KEY_Q)
	suite._assert(larger > 1.4 and is_equal_approx(viewer._zoom, 1.0), "E and Q enlarge and make smaller")
	await _press(KEY_PAGEDOWN)
	suite._assert(story._index == 1, "Page Down turns to the next picture")
	await _press(KEY_ESCAPE)
	await _press(KEY_ESCAPE)
	suite._assert(not story.visible and not main.input_router.has_open_panel(), "Two steps back from the viewer to the walk")
	await _wait(0.4)
	suite._assert(is_equal_approx(main.hud.modulate.a, 1.0), "The walking display is back")


func _check_from_the_menu() -> void:
	await _press(KEY_ESCAPE)
	main.ship_menu._items["log"].pressed.emit()
	await suite.process_frame
	await suite.process_frame
	log_.first_control().pressed.emit()
	for i in 3:
		await suite.process_frame
	var steps := [story.visible]
	for panel: Control in [log_, main.ship_menu]:
		await _press(KEY_ESCAPE)
		for i in 3:
			await suite.process_frame
		steps.append(panel.visible and _focus() != null)
	await _press(KEY_ESCAPE)
	suite._assert(steps == [true, true, true] and not main.input_router.has_open_panel(), "Esc: story, Log, ship's menu, walk %s" % [steps])


func _check_credits() -> void:
	main.open_title()
	var title: Control = main.title_screen
	await suite._until(func() -> bool: return title._opening < 0.0)
	title._items["credits"].pressed.emit()
	await suite.process_frame
	var page: CreditsPage = title._paper
	var told := "\n".join(_labels(page))
	var missing := MUST_CREDIT.filter(func(m: String) -> bool: return not m in told)
	for photo in PhotoLibrary.all():
		if not photo["photographer"] in told or not CreditsPage.photo_line(photo) in told or not photo["rights"] in told or not photo["archive"] in told:
			missing.append(photo["id"])
	suite._assert(missing.is_empty(), "The credits name everyone, with every licence %s" % [missing])
	await _press(KEY_LEFT)
	await _press(KEY_ENTER)
	told = "\n".join(_labels(page))
	missing = CreditsPage.read_credits(FileAccess.get_file_as_string(CreditsPage.LIST)).filter(func(e: Array) -> bool: return not e[1] in told).map(func(e: Array) -> String: return e[1].left(40))
	suite._assert(page._full.visible and missing.is_empty() and "Permission is hereby granted, free of charge" in told, "One step further stands the full list %s" % [missing])
	await _press(KEY_ESCAPE)
	var back: bool = page.visible and not page._full.visible and _focus() == page.full
	await _press(KEY_ESCAPE)
	suite._assert(back and not page.visible and title.is_open, "Esc: full list, credits, title")
	for size: float in SCALES:
		state.set_setting("text_scale", size, false)
		title._items["credits"].pressed.emit()
		for i in 4:
			await suite.process_frame
		await _measure(page, "credits at %s" % size)
		await _press(KEY_ESCAPE)
	state.set_setting("text_scale", 1.0, false)
	title.close()
	main.input_router.clear_panels()
	_report("The credits")


func _check_reduced_motion() -> void:
	state.set_setting("reduced_motion", true, false)
	state.discovered_facts.assign([PHOTO_STORY])
	main._open_dossier_for_fact(PHOTO_STORY, null)
	await suite.process_frame
	var home: Vector2 = story._page.content.position
	await _press(KEY_DOWN)
	var at_once: bool = story._text_scroll.scroll_vertical == 110
	await suite._until(func() -> bool: return story._media_rect.texture != null)
	story._open_viewer()
	story._viewer.zoom_by(2.0)
	suite._assert(at_once and home == Vector2.ZERO and is_equal_approx(story._viewer._shown_zoom, 2.0), "With reduced motion nothing travels: pages turn and pictures enlarge at once")
	story.close_dossier()
	state.set_setting("reduced_motion", false, false)


# --- Fit and contrast ---

func _check_layout() -> void:
	var facts: Array = db.get_all_facts()
	for shape: Vector2i in SHAPES:
		suite.root.size = shape
		for size: float in SCALES:
			state.set_setting("text_scale", size, false)
			var where := "%s at %s" % [size, shape]
			state.discovered_facts.assign(range(0, facts.size(), 2).map(func(i: int) -> String: return facts[i]["id"]))
			main._open_log_panel()
			for place: String in ["all", "bow", "crows_nest", "promenade"]:
				log_.choose_place(place)
				await _settled(log_._page)
				for card: FolioCard in log_._cards:
					if card.question.visible and card.question.get_minimum_size().y > card.mount.size.y - 40.0 or not card.found and card.question.size.y > card.mount.size.y - 40.0:
						wrong.append("question out of its corners: %s, %s" % [card.fact_id, where])
				await _measure(log_._page, "log, %s, %s" % [place, where])
			log_._zone_filter = "all"
			log_.close_log()
			# Every story at the usual size of window, and the fullest ones at the others.
			for fact: Dictionary in facts:
				if shape != SHAPES[0] and fact["id"] not in [DRAWN_STORY, "cafe_parisien_menus", "welin_davits_lifeboats", "third_class_gates"]:
					continue
				main._open_dossier_for_fact(fact["id"], null)
				await _settled(story._page)
				await _measure(story._page, "%s, %s" % [fact["id"], where])
				if story._print.size.y < 330.0 or story._text_scroll.size.y < 330.0:
					wrong.append("little room: print %d, text %d, %s, %s" % [story._print.size.y, story._text_scroll.size.y, fact["id"], where])
				if fact["id"] == DRAWN_STORY:
					story._show_meaning()
					await _settled(story._page)
					await _measure(story._page, "meaning, " + where)
				if fact["id"] == "welin_davits_lifeboats":
					await suite._until(func() -> bool: return story._media_rect.texture != null)
					story._open_viewer()
					await _settled(story._viewer._page)
					await _measure(story._viewer._page, "viewer, " + where, KitPage.Kind.PICTURE)
				story.close_dossier()
			main._open_dossier_for_fact("second_class_survival", null)
			story._classes_btn.pressed.emit()
			for topic: Dictionary in ClassComparison.topics():
				story._ledger.show_topic(topic["id"])
				await _settled(story._ledger._page)
				await _measure(story._ledger._page, "table of %s, %s" % [topic["id"], where])
			story.close_dossier()
	state.set_setting("text_scale", 1.0, false)
	suite.root.size = SHAPES[0]
	_report("The Log, stories, viewer and class table")


func _report(what: String) -> void:
	suite._assert(wrong.is_empty(), "%s: nothing is cut off or overlaps at %d sizes of text in %d windows (%d) %s" % [what, SCALES.size(), SHAPES.size(), wrong.size(), wrong.slice(0, 8) if wrong.size() < 9 else range(0, wrong.size(), wrong.size() / 8).map(func(i: int) -> String: return wrong[i])])
	suite._assert(faint.is_empty(), "%s: every word has a contrast of 4.5 or more %s" % [what, faint.slice(0, 8)])
	wrong.clear()
	faint.clear()


func _settled(_page: KitPage) -> void:
	for i in 4:
		await suite.process_frame


func _measure(page: KitPage, where: String, kind := KitPage.Kind.PAPER) -> void:
	var edge: Rect2 = page._sheet.get_global_rect().grow(-(KitPage.SHEET_SHADOW + 34.0)) if kind == KitPage.Kind.PAPER else page.get_global_rect()
	var all := []
	for node: Node in page.find_children("*", "", true, false):
		var control := node as Control
		if control == null or not control.is_visible_in_tree():
			continue
		var words := ""
		if control is Label or control is Button:
			words = control.text
		elif control is KitKey:
			words = "key"
		elif control is KitTabs or control is KitChoice:
			words = "choices"
		if words == "":
			continue
		var rect := control.get_global_rect()
		var cut := false
		if control is Label:
			cut = control.get_line_count() > control.get_visible_line_count() or control.size.x + 0.5 < control.get_minimum_size().x
			for word: String in words.split(" "):
				cut = cut or KitType.width(control.style, word) * (0.83 if control is FolioText and control.note else 1.0) > control.size.x + 1.0
		elif control is KitItem and control.note != "":
			cut = KitType.width(control.style if control is FolioLink else KitType.ITEM, words) + control.note_width() + 16.0 > control.size.x
		elif control is KitTabs:
			cut = control.tab_rect(control.names.size() - 1).end.x > control.size.x + 1.0
		var parent := control.get_parent_control()
		while parent != null and parent != page:
			if parent is ScrollContainer:
				# It must fit across, and can be scrolled to.
				if rect.position.x < parent.global_position.x - 1.0 or rect.end.x > parent.get_global_rect().end.x + 1.0:
					wrong.append("wider than its column: %s, %s" % [words.left(30), where])
				rect = rect.intersection(parent.get_global_rect())
			if parent.modulate.a < 0.5 and parent.get_parent() is Control and parent is HBoxContainer:
				rect = Rect2()  # The links of a card that is not chosen.
				break
			parent = parent.get_parent_control()
		if minf(rect.size.x, rect.size.y) < 5.0:
			continue
		if control is FolioText and control.modulate.a < 0.5 and control.style == KitType.LABEL:
			continue  # The subject of the chosen card, whose links stand there.
		all.append([words, rect, cut])
		if control is Label or control is KitItem:
			var ground := page.hardest_ground(Rect2()) if kind == KitPage.Kind.PAPER else story._viewer.GROUND as Color
			if control.get_parent() is FolioPrint:
				ground = FolioPrint.PRINT
			if Kit.contrast(ground.blend(control.get_theme_color("font_color")), ground) < 4.5:
				faint.append("%s: %s" % [words.left(30), where])
	for i in all.size():
		if not edge.encloses(all[i][1]) or all[i][2]:
			wrong.append("cut: %s %s, %s" % [all[i][0].left(30), all[i][1], where])
		for j in i:
			if (all[i][1] as Rect2).grow(-2.0).intersects(all[j][1]):
				wrong.append("%s over %s: %s" % [all[i][0].left(30), all[j][0].left(30), where])


# --- Hands ---

func _labels(root: Node) -> Array:
	return root.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.is_visible_in_tree()).map(func(l: Label) -> String: return l.text)


func _focus() -> Control:
	return suite.root.gui_get_focus_owner()


func _wait(seconds: float) -> void:
	await suite.create_timer(seconds).timeout


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		suite.root.push_input(event)
	await suite.process_frame


# --- Pictures ---

func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	if time != "day":
		return
	_set_up(tool, main_)
	var facts: Array = db.get_all_facts()
	main.player.set_look_angles(deg_to_rad(-35.0), 0.0)
	state.discovered_facts.assign([PHOTO_STORY])
	main._open_log_panel()
	await _shot("1_log_nearly_empty")
	log_.close_log()
	log_._last_id = ""
	state.discovered_facts.assign(range(0, facts.size(), 2).map(func(i: int) -> String: return facts[i]["id"]))
	main._open_log_panel()
	await _shot("2_log_half_full")
	log_.choose_place("crows_nest")
	log_.first_control().grab_focus()
	await _shot("2_log_one_place")
	log_._zone_filter = "all"
	log_.close_log()
	for id: String in [PHOTO_STORY, DRAWN_STORY, "cafe_parisien_menus"]:
		main._open_dossier_for_fact(id, null)
		await _shot("3_story_" + id)
	story._story.turn(100000)
	await _shot("3_story_end")
	story.close_dossier()
	main._open_dossier_for_fact("bridge_engine_telegraphs", null)
	story._show_meaning()
	await _shot("4_meaning")
	story.close_dossier()
	main._open_dossier_for_fact(PHOTO_STORY, null)
	await _shot("")
	story._open_viewer()
	await _shot("5_viewer")
	story._viewer.zoom_by(2.25)
	await _shot("5_viewer_near")
	story.close_dossier()
	main._open_dossier_for_fact("second_class_survival", null)
	for topic: String in ["fares", "survival"]:
		story._page.visible = false
		story._ledger.open(topic)
		await _shot("6_table_" + topic)
	story.close_dossier()
	var page: CreditsPage = main.title_screen._paper
	main.title_screen.visible = true
	main.title_screen._page.visible = false
	page.open_credits()
	await _shot("7_credits")
	page._show_full()
	await _shot("7_credits_full")
	page.leave()
	main.title_screen.visible = false
	var window: Vector2i = tool.root.size
	for shape: Array in [["1280", Vector2i(1280, 720), 1.3], ["2560", Vector2i(2560, 1440), 1.0]]:
		tool.root.size = shape[1]
		state.set_setting("text_scale", shape[2], false)
		await tool._settle(6)
		main._open_log_panel()
		await _shot("8_log_" + shape[0])
		log_.close_log()
		main._open_dossier_for_fact("welin_davits_lifeboats", null)
		await _shot("8_story_" + shape[0])
		story._open_viewer()
		await _shot("8_viewer_" + shape[0])
		story._viewer.close()
		story._page.visible = false
		story._ledger.open("survival")
		await _shot("8_table_" + shape[0])
		story.close_dossier()
	state.set_setting("text_scale", 1.0, false)
	tool.root.size = window
	state.discovered_facts.clear()


## Saved at its own size, since the type is what matters.
func _shot(name: String) -> void:
	await suite._settle(50)
	if name == "":
		return
	await RenderingServer.frame_post_draw
	suite.root.get_texture().get_image().save_jpg(suite.out.path_join("m4_folio_%s_day.jpg" % name), 0.92)
