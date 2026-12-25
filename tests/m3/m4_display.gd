extends "res://tests/fixtures/f16_follower.gd"

## What is on screen while walking, and the activities.
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_display

const LOCATION := "boat_deck"
const VIEWS := [
	["arrival", Vector3(8.1, 18.08, -62.5), 18, -4],
]
## Activity -> its place.
const ACTIVITIES := {
	"engine_telegraph": "bridge", "lookout_bell": "crows_nest", "dummy_funnel_cutaway": "boat_deck",
	"morse_key": "marconi_room", "period_menu": "cafe_parisien", "piano": "third_class", "watertight_door": "boiler_room",
}
const VERBS := ["Open", "Go", "Climb", "Look", "Read", "Work", "Ring", "Use", "Play", "Compare"]
const SCALES := [0.9, 1.0, 1.3]
const SHAPES := [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1440), Vector2i(1440, 1080)]

var hud: Control


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	hud = main.hud
	var kept: Dictionary = state.settings.duplicate(true)
	var found: Array = state.discovered_facts.duplicate()
	state.set_setting("reduced_motion", false, false)
	await rooms.travel_to_location("boat_deck", false, true)
	await _check_clear_screen()
	await _check_cards()
	await _check_hints()
	_check_saves()
	await _check_one_at_a_time()
	await _check_recall()
	await _check_prompts()
	_check_contrast()
	await _check_activities()
	suite.root.size = SHAPES[0]
	state.settings = kept
	state.settings_changed.emit()
	state.discovered_facts.assign(found)
	state.save_state()


## Everything of the display that can be seen now.
func _on_view() -> Array[String]:
	var parts := {"ring": hud._reticle, "prompt": hud._prompt_panel, "hint": hud._hint, "keys": hud._keys_line, "news": hud._notice, "recall": hud._recall,
		"pointer": hud._pointer, "directions": hud._route_panel, "caption": hud._caption_panel, "place": main.passage.card}
	var seen: Array[String] = []
	for id: String in parts:
		if parts[id].is_visible_in_tree():
			seen.append(id)
	return seen


func _quiet() -> void:
	state.settings["hints_seen"] = HintLine.HINTS.map(func(h: Array) -> String: return h[0])
	state.clear_route()
	guide.stop()
	hud._notice.forget()
	hud._hint._left = 0.0
	main.passage.card.dismiss()
	hud._on_caption_posted("", 0.001)
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(60.0)) # The sky.


func _check_clear_screen() -> void:
	_quiet()
	await suite._physics(60)
	main.passage.card.announce("Boat Deck & Funnels", "Boat Deck")
	hud.notify("Something new")
	await suite._physics(20)
	var before := _on_view()
	await suite._physics(60 * 5)
	var after := _on_view()
	await suite._physics(60 * 4)
	suite._assert(before == ["place"] and after == ["news"] and _on_view().is_empty(), "The place is named, then the news is told, and in ten seconds the screen is empty: %s, %s, %s" % [before, after, _on_view()])


func _check_cards() -> void:
	var card: PlaceCard = main.passage.card
	state.set_night(false, false)
	main.interior_manager.travel_to_location("marconi_room", false)
	await suite._until(func() -> bool: return card.title() == "Marconi Wireless Room")
	await suite._physics(12)
	suite._assert(card.visible and card.title() == "Marconi Wireless Room" and rooms.is_transferring, "The name of the place stands on the veil while the visitor goes in (%s, %s, %s)" % [card.visible, card.title(), rooms.is_transferring])
	await suite._until(func() -> bool: return not rooms.is_transferring)
	suite._assert(card._where.text == "Boat Deck, Officers’ Quarters   ·   14 April 1912, afternoon", "With its deck and the date: %s" % card._where.text)
	state.set_night(true, false)
	suite._assert(card._where.text.ends_with("14 April 1912, night"), "At night it says so")
	state.set_night(false, false)
	await rooms.travel_to_location("boat_deck", false, true)
	card.dismiss()
	await suite._physics(40)
	state.zone_changed.emit("boat_deck")
	await suite._physics(4)
	suite._assert(not card.visible, "A place that was named a moment ago is not named again")
	# A passage between two spaces of one room names the space.
	await rooms.travel_to_location("second_class", false, true)
	for portal: Node in suite.get_nodes_in_group("door_portal"):
		if portal.is_visible_in_tree() and portal.is_room_passage and str(portal.prompt_title).contains("Stateroom"):
			main.passage.name_next(portal.prompt_title)
			await rooms.travel_within_interior(portal.target_marker, "", "", true)
	suite._assert(card.title() == "Second-Class Stateroom", "In a room with two spaces, the space is named: %s" % card.title())
	await rooms.travel_to_location("boat_deck", false, true)


func _check_hints() -> void:
	_quiet()
	await suite._physics(60 * 4)
	state.settings["hints_seen"] = []
	hud._hint._walked = 0.0
	hud._hint._rest = 0.0
	var shown := []
	var last := ""
	for i in 60 * 150:
		await suite.physics_frame
		if hud._hint.visible and hud._hint.now != last:
			last = hud._hint.now
			shown.append(last)
		if i == 60 * 4:
			await _tap(KEY_W) # Learned by doing: the hint leaves.
			await suite._physics(50)
			suite._assert(not hud._hint.visible and shown == ["walk"], "The first hint is how to walk, and leaves when the key is used %s" % [shown])
	suite._assert(shown == ["walk", "look", "recall", "sprint", "chart", "orbit", "night"], "Each hint appears once, when it is useful %s" % [shown])
	await suite._physics(60 * 20)
	suite._assert(not hud._hint.visible, "And then no more")
	state.settings["hints_seen"] = []
	hud._hint._rest = 100.0
	var log_key := InputEventKey.new()
	log_key.physical_keycode = KEY_M
	log_key.pressed = true
	hud._hint.used(log_key)
	suite._assert("chart" in HintLine.seen(), "A key found without help is never taught")
	hud._hint._rest = 0.0
	hud._hint._walked = 0.0
	_quiet()
	state.settings["hints_always"] = true
	await suite._physics(60 * 8)
	suite._assert(_on_view() == ["keys"], "The setting keeps the keys in view %s" % [_on_view()])
	state.settings["hints_always"] = false


func _check_saves() -> void:
	var path := "user://m4_display_test.json"
	state.settings["hints_seen"] = ["walk", "look"]
	state.save_state(path)
	state.settings["hints_seen"] = []
	state.load_state(path)
	suite._assert(HintLine.seen() == ["walk", "look"], "The save remembers which hints have been shown")
	var kept: Dictionary = state.settings.duplicate(true)
	var old: Dictionary = state.to_save_dict()
	old["settings"] = {"text_scale": 1.15, "captions": false}
	state._apply_loaded_dict(old)
	suite._assert(HintLine.seen().is_empty() and state.get_setting("text_scale") == 1.15 and not state.get_setting("captions") and state.get_setting("hints_always") == false,
		"A save from before the hints loads, and keeps its settings")
	state.settings = kept
	state.settings["hints_seen"] = []
	state.settings_changed.emit()
	for end: String in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + end))


func _check_one_at_a_time() -> void:
	_quiet()
	await suite._physics(60)
	var words: Array[String] = ["First", "Second", "Third"]
	for word in words:
		hud.notify(word)
	hud.notify("Night", "time")
	hud.notify("Afternoon", "time")
	hud.update_target_prompt(main._find_hotspot_by_fact("welin_davits_lifeboats"))
	var told := []
	var over := []
	for i in 60 * 18:
		await suite.process_frame
		hud._prompt_panel.visible = true
		if hud._notice.visible and (told.is_empty() or told[-1] != hud._notice.words_now()):
			told.append(hud._notice.words_now())
		if hud._notice.visible and hud._notice.get_global_rect().grow(40).intersects(hud._prompt_panel.get_global_rect()):
			over.append(i)
		if hud._hint.visible:
			over.append("hint")
	suite._assert(told == ["First", "Second", "Third", "Afternoon"] and over.is_empty(), "News comes one at a time, never over a prompt, and only the last change of light counts %s %s" % [told, over])
	hud.update_target_prompt(null)
	suite._assert(not hud._prompt_panel.visible and not hud._reticle.visible, "The ring and the prompt go together")
	# N by key tells it in the same way.
	await _tap(KEY_N)
	await suite._physics(20)
	suite._assert(state.is_night and hud._notice.words_now() == "Night, 14 April 1912", "N says that it is night")
	await _tap(KEY_N)
	# News waits while an activity runs.
	_quiet()
	state.discovered_facts.erase("bridge_engine_telegraphs")
	await rooms.travel_to_location("bridge", false, true)
	main.passage.card.dismiss() # The news would wait for the bridge's name.
	main._start_interaction_by_id("engine_telegraph", main._find_hotspot_by_fact("bridge_engine_telegraphs"))
	await suite._physics(60)
	var during: bool = hud._notice.visible or main.passage.card.visible
	await _tap(KEY_ESCAPE)
	await suite._physics(60)
	suite._assert(not during and hud._notice.visible and hud._notice.words_now() == "Engine Order Telegraphs", "A story found in an activity is told afterwards")


func _check_recall() -> void:
	_quiet()
	await rooms.travel_to_location("boat_deck", false, true)
	await suite._physics(60 * 6)
	_key(KEY_H, true)
	await suite._physics(60)
	var card: PlaceCard = main.passage.card
	suite._assert(hud._recall.visible and card.visible and card.title() == "Boat Deck & Funnels" and card.found.text.contains("stories found here"), "Holding H shows the place, the count and the keys")
	_key(KEY_H, false)
	await suite._physics(60)
	suite._assert(_on_view().is_empty(), "Letting go puts them away %s" % [_on_view()])
	await _tap(KEY_H)
	await suite._physics(60)
	var stays: bool = hud._recall.visible
	await _tap(KEY_H)
	await suite._physics(60)
	suite._assert(stays and not hud._recall.visible, "Pressed once, they stay until H again")
	var keys := {}
	for row: Array in RecallSheet.WALKING + RecallSheet.ORBITING:
		for key: Variant in row[0]:
			keys[key] = true
	var missing := InputMap.get_actions().filter(func(a: StringName) -> bool: return not a.begins_with("ui_") and not a.begins_with("spatial") and not a.begins_with("chart_") and not keys.has(String(a)))
	suite._assert(missing.is_empty(), "The list has every key of the walk %s" % [missing])


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _check_prompts() -> void:
	var said := {}
	var wrong := []
	for place in db.get_all_locations():
		await rooms.travel_to_location(place["id"], false, true)
		for group: String in ["door_portal", "fact_hotspot"]:
			for target: Node in suite.get_nodes_in_group(group):
				if not target.is_visible_in_tree():
					continue
				hud.update_target_prompt(target)
				var words: String = hud._prompt_panel.label.text
				said[words] = true
				if words.get_slice(" ", 0) not in VERBS or words.contains("Inspect") or words.contains("'") or not hud._prompt_panel.visible or hud._prompt_panel.keys != ["interact"]:
					wrong.append(words)
				if group == "door_portal":
					var to: Dictionary = db.get_location(target.destination_zone)
					var outside: bool = target.is_exit_door or target.is_exterior_shortcut or target.is_room_passage
					# The name of where it goes, or of the deck, is in the words.
					var names: Array = Array(str(target.prompt_title).replace(",", "").split(" ")) + Array(str(to.get("name", "")).split(" "))
					if not names.any(func(n: String) -> bool: return n.length() > 3 and words.to_lower().contains(n.to_lower().replace("'", "’"))) and not (outside and words in ["Go out above the bow", "Climb down to the well deck"]):
						wrong.append("%s leads to %s" % [words, target.prompt_title])
				else:
					var wanted: String = PromptWords.of({"action": db.get_fact(target.fact_id)["prompt_action"]})
					if words != wanted or hud._found.visible != state.is_fact_discovered(target.fact_id):
						wrong.append("%s for %s" % [words, target.fact_id])
	hud.update_target_prompt(null)
	suite._assert(wrong.is_empty() and said.size() > 30, "All %d prompts say what E does, and to what %s" % [said.size(), wrong])
	await rooms.travel_to_location("boat_deck", false, true)


func _check_contrast() -> void:
	var least := 99.0
	for seen: Color in [Color.WHITE, Color(1.0, 0.9, 0.6), Color(0.6, 0.8, 1.0), Color(0.5, 0.5, 0.5), Color.BLACK]:
		for role: String in ["text", "quiet", "brass"]:
			for kind: int in [SoftShade.CLOUD, SoftShade.FOOT]:
				least = minf(least, Kit.contrast(Kit.ON_PICTURE[role], SoftShade.ground(seen, kind)))
	suite._assert(least >= 4.5, "On white paint and at night every ink has a contrast of at least 4.5 (%.2f)" % least)


# --- The activities ---

func _focus() -> Control:
	return suite.root.gui_get_focus_owner()


func _open_activity(id: String) -> InteractionOverlay:
	if state.current_zone_id != ACTIVITIES[id]:
		await rooms.travel_to_location(ACTIVITIES[id], false, true)
	var activity: MiniInteraction = main._find_interaction(id)
	main._start_interaction_by_id(id, main._find_hotspot_by_fact(activity.fact_id))
	await suite.process_frame
	await suite.process_frame
	await suite.process_frame
	return main._overlays[activity]


func _check_activities() -> void:
	var wrong := []
	for id: String in ACTIVITIES:
		await rooms.travel_to_location(ACTIVITIES[id], false, true)
		_quiet()
		await suite._physics(60)
		for shape: Vector2i in SHAPES:
			suite.root.size = shape
			for size: float in SCALES:
				state.set_setting("text_scale", size, false)
				var overlay: InteractionOverlay = await _open_activity(id)
				hud._on_caption_posted("", 0.001)
				hud._on_caption_posted("[Engine Room Reply] Engine Room replies STOP — throttle valves shut; red STOP lamps lit in boiler rooms.", 9.0)
				await suite.process_frame
				await suite.process_frame
				var where := "%s at %.1f in %s: " % [id, size, shape]
				var screen := overlay.get_viewport_rect()
				if not overlay.is_visible_in_tree() or not overlay.is_ancestor_of(_focus()):
					wrong.append(where + "no focus")
				if not screen.encloses(overlay.get_global_rect()):
					wrong.append(where + "leaves the screen %s" % overlay.get_global_rect())
				if overlay.get_global_rect().intersects(hud._caption_panel.get_global_rect()):
					wrong.append(where + "caption %s %s" % [hud._caption_panel.get_global_rect(), overlay.get_global_rect()])
				if _on_view() != ["caption"]:
					wrong.append(where + "also on view %s" % [_on_view()])
				var boxes := _boxes(overlay)
				for i in boxes.size():
					if boxes[i][2]:
						wrong.append(where + "cut " + boxes[i][0])
					for j in i:
						if boxes[i][1].grow(-1.5).intersects(boxes[j][1]) and not (id == "piano" and boxes[i][3] and boxes[j][3]):
							wrong.append(where + "%s over %s" % [boxes[i][0], boxes[j][0]])
				await _tap(KEY_ESCAPE)
				await suite.process_frame
				if overlay.visible or main.input_router.has_active_interaction():
					wrong.append(where + "Esc")
		suite.root.size = SHAPES[0]
	state.set_setting("text_scale", 1.0, false)
	suite._assert(wrong.is_empty(), "Every activity fits, with its keyboard focus and its way out, at %d sizes of text in %d windows %s" % [SCALES.size(), SHAPES.size(), wrong.slice(0, 12)])


## [words, rectangle, cut off, is a piano key] of all that can be read.
func _boxes(overlay: Control) -> Array:
	var all := []
	for control: Control in overlay.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or not (control is Label or control is Button) or control.text == "":
			continue
		var rect := control.get_global_rect()
		var in_list: bool = overlay.get("_scroll") != null and overlay._scroll.is_ancestor_of(control)
		if in_list:
			continue # A page that scrolls: cafe_parisien.gd checks it.
		var cut := false
		if control is Label:
			cut = control.get_line_count() > control.get_visible_line_count() or control.size.x + 1.0 < control.get_minimum_size().x
		elif control is PlayButton:
			cut = control.size.x + 1.0 < control.custom_minimum_size.x
		all.append([control.text.left(30), rect, cut, control is Button and not control is PlayButton])
	return all


# --- Pictures ---

## The lowest contrast of the quiet ink in the picture where `part` stands, without its words.
func _measure(tool: SceneTree, part: Control, name_: String) -> void:
	var before := part.modulate.a
	# The letters go and their halo stays.
	var labels := part.find_children("*", "DisplayText", true, false)
	for label: DisplayText in labels:
		label.label_settings.font_color.a = 0.0
	await tool.process_frame
	await RenderingServer.frame_post_draw
	var picture := tool.root.get_texture().get_image()
	var zoom := Vector2(picture.get_size()) / tool.root.get_visible_rect().size
	var least := 99.0
	for label: DisplayText in labels:
		# The middle of the first line, where there are letters all the way.
		var wide := KitType.width(label.style, label.text.get_slice("\n", 0))
		if not label.is_visible_in_tree() or wide < 20.0:
			continue
		var rect := Rect2(label.global_position, Vector2(minf(wide, label.size.x), KitType.height(label.style)))
		if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			rect.position.x += (label.size.x - rect.size.x) * 0.5
		for i in 600:
			var at := (rect.position + rect.size * Vector2(0.02 + (i % 60) / 62.0, 0.3 + (i / 60) * 0.045)) * zoom
			least = minf(least, Kit.contrast(Kit.color(label, label.role), picture.get_pixelv(Vector2i(at))))
	for label: DisplayText in labels:
		label.label_settings.font_color.a = 1.0
	part.modulate.a = before
	print("contrast %s: %.2f" % [name_, least])


func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	_set_up(tool, main_)
	hud = main.hud
	var sizes := [1.3] if "--large" in OS.get_cmdline_user_args() else [1.0]
	for size: float in sizes:
		if size > 1.0:
			tool.root.size = Vector2i(1280, 720)
		state.set_setting("text_scale", size, false)
		await _capture_deck(tool, "%s_%d" % [time, roundi(size * 100)])
		await _capture_activities(tool, "%s_%d" % [time, roundi(size * 100)])
	tool.root.size = SHAPES[0]
	state.set_setting("text_scale", 1.0, false)
	await rooms.travel_to_location("boat_deck", false, true)


func _capture_deck(tool: SceneTree, tag: String) -> void:
	await rooms.travel_to_location("boat_deck", false, true)
	_quiet()
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-2.0))
	await tool._settle(40)
	await tool._capture("display_1_clear_" + tag)
	main.passage.card.announce("Navigating Bridge & Wheelhouse", "Boat Deck, Forward")
	await tool._settle(45)
	await _measure(tool, main.passage.card, "card " + tag)
	await tool._capture("display_2_card_" + tag)
	_quiet()
	await tool._settle(60)
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-2.0))
	hud._on_discovery_added("welin_davits_lifeboats")
	await tool._settle(45)
	await _measure(tool, hud._notice, "news " + tag)
	await tool._capture("display_2_news_" + tag)
	_quiet()
	# White paint: the deckhouse at the wireless room's door.
	player.global_position = Vector3(6.0, 17.85, -52.0)
	player.set_look_angles(deg_to_rad(90.0), deg_to_rad(-4.0))
	guide.to_place("marconi_room")
	hud._on_caption_posted("Lookout: “Iceberg right ahead.” The bridge answers “Thank you.”", 60.0)
	await tool._settle(45)
	hud.update_target_prompt(player.get_selected_target() if player.get_selected_target() != null else main._find_hotspot_by_fact("welin_davits_lifeboats"))
	await tool._settle(20)
	await _measure(tool, hud._prompt_panel, "prompt " + tag)
	await _measure(tool, hud._pointer, "pointer " + tag)
	await tool._capture("display_3_prompt_" + tag)
	_quiet()
	player.global_position = Vector3(8.1, 18.08, -62.5)
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-2.0))
	state.settings["hints_seen"] = []
	hud._hint._rest = 0.0
	await tool._settle(80)
	hud._on_recall_key(true)
	hud._on_recall_key(false)
	await tool._settle(60)
	await _measure(tool, hud._recall, "recall " + tag)
	await tool._capture("display_5_recall_" + tag)
	hud._on_recall_key(true)
	hud._on_recall_key(false)
	hud._hint._left = 9.0
	await tool._settle(40)
	await tool._capture("display_4_hint_" + tag)
	_quiet()
	# Half way through a door.
	main.interior_manager.travel_to_location("grand_staircase", false)
	while main.get_node("UILayer/FadeRect").color.a < 0.97:
		await tool.process_frame
	await tool._capture("display_6_veil_" + tag)
	while rooms.is_transferring:
		await tool.process_frame
	await tool._settle(12)
	await tool._capture("display_6_arrived_" + tag)
	await tool.create_timer(1.0).timeout


func _capture_activities(tool: SceneTree, tag: String) -> void:
	suite = tool
	for id: String in ACTIVITIES:
		var overlay := await _open_activity(id)
		if id == "period_menu":
			main._active_interaction.open_page(1)
		await tool.create_timer(1.4).timeout
		await _measure(tool, overlay._telling, id + " " + tag)
		await tool._capture("display_7_%s_%s" % [id, tag])
		main._on_exit_interaction()
		await tool.create_timer(0.8).timeout
