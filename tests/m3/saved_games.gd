extends RefCounted

## New game, Save game and Load game, from the title and the ship's menu, beside Continue.
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=saved_games

const LOCATION := "boat_deck"
const VIEWS := [["arrival", Vector3(8.1, 18.08, -62.5), 18, -4]]
const TitleTest := preload("res://tests/m3/m4_title.gd")
const SAVE := "user://saved_games_test.json"
const STORY := "welin_davits_lifeboats"

var suite: SceneTree
var main: Node
var state: Node
var title: TitleScreen
var hub: ShipMenu
var rooms: Node
var keys := TitleTest.new()  ## Lends its keys and its way of choosing.


func check(suite_: SceneTree, main_: Node, _space: Node3D) -> void:
	suite = suite_
	main = main_
	keys._meet(suite, main)
	state = keys.state
	title = keys.title
	hub = keys.hub
	rooms = keys.rooms
	var kept: Dictionary = state.settings.duplicate(true)
	var found: Array = state.discovered_facts.duplicate()
	var path: String = state.save_path
	state.save_path = SAVE
	_clean()
	await _check_save_and_load()
	await _check_second_space()
	await _check_from_title()
	await _check_new_game()
	await _check_damaged()
	_clean()
	state.save_path = path
	state.settings = kept
	state.settings_changed.emit()
	state.discovered_facts.assign(found)
	await rooms.travel_to_location("boat_deck", false, true)


func _clean() -> void:
	var files: Array = [SAVE]
	for slot in range(1, state.SLOTS + 1):
		files.append(state.slot_path(slot))
	for file: String in files:
		for end: String in ["", ".bak", ".tmp"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file + end))


func _open_hub(item: String) -> void:
	await keys._press(KEY_ESCAPE)
	await keys._choose(hub._items[item])


func _slot(list: SaveList, slot: int) -> KitItem:
	return list.get_child(slot - 1) as KitItem


## Chooses the slot, and "yes" if there is a question.
func _choose_slot(list: SaveList, slot: int, page: KitPage) -> void:
	await keys._choose(_slot(list, slot))
	if page.is_asking():
		await _yes()


func _yes() -> void:
	await keys._press(KEY_DOWN)
	await keys._press(KEY_ENTER)


func _entered() -> bool:
	return keys._is_free() and not main._is_entering


func _back_to_deck() -> void:
	while main.input_router.has_open_panel():
		await keys._press(KEY_ESCAPE)


func _check_save_and_load() -> void:
	keys._fresh()
	state.has_completed_welcome = true
	await rooms.travel_to_location("stern", false, true)
	state.set_night(true)
	state.discovered_facts.assign([STORY])
	state.mark_interaction_completed("piano")
	state.start_route("follow_a_message")
	# Not the arrival point, but a few steps from it.
	Input.action_press("move_forward")
	await keys._wait(0.7)
	Input.action_release("move_forward")
	await keys._wait(0.4)
	var at: Vector3 = main.player.global_position
	var yaw: float = main.player.rotation.y
	var stop: int = state.active_route_stop
	await _open_hub("save")
	suite._assert(hub._games.visible and keys._focus() == _slot(hub._saves, 1), "Save game starts on the first empty place")
	await keys._press(KEY_ENTER)
	suite._assert(state.is_slot_used(1) and _slot(hub._saves, 1).text.contains("Stern") and hub._hint.text == "Your game is saved.", "The game is saved, and the page says so: %s" % _slot(hub._saves, 1).text)
	suite._assert(not state.read_slot(1).has("settings"), "A saved game holds no settings")
	await keys._press(KEY_ESCAPE)
	suite._assert(hub.visible and keys._focus() == hub._items["save"], "Esc goes back to the ship's menu")
	await _back_to_deck()

	# Then the visit goes on: elsewhere, by day, with more stories, and with other settings.
	await rooms.travel_to_location("bow", false, true)
	state.set_night(false)
	state.mark_fact_discovered("third_class_piano")
	state.clear_route()
	state.set_setting("text_scale", 1.15)
	main.hud.guide.to_place("bridge")
	await _open_hub("load")
	suite._assert(keys._focus() == _slot(hub._saves, 1), "Load game starts on the newest game")
	await keys._choose(_slot(hub._saves, 2))
	suite._assert(hub._games.visible and not hub._page.is_asking(), "An empty place does nothing")
	await keys._choose(_slot(hub._saves, 1))
	suite._assert(hub._page.is_asking() and keys._focus().text == "Cancel", "Loading asks first, and starts on the safe answer")
	await keys._press(KEY_ESCAPE)
	suite._assert(state.current_zone_id == "bow" and state.discovered_facts.size() == 2, "Which can be refused")
	await _choose_slot(hub._saves, 1, hub._page)
	await suite._until(_entered)
	await keys._wait(1.0)
	suite._assert(state.current_zone_id == "stern" and at.distance_to(main.player.global_position) < 0.2 and absf(angle_difference(yaw, main.player.rotation.y)) < 0.01, "Loading goes back to the very spot (%.2f m off)" % at.distance_to(main.player.global_position))
	suite._assert(state.discovered_facts.size() == 1 and state.is_fact_discovered(STORY) and state.is_night and "piano" in state.completed_interactions, "With the stories, the activities and the time of day")
	suite._assert(state.active_route_id == "follow_a_message" and state.active_route_stop == stop and main.hud.guide.chosen_id == "", "And the walk, without a goal chosen since")
	suite._assert(state.get_setting("text_scale") == 1.15, "Settings stay as they are now")
	suite._assert(not title._black.visible and main.hud.modulate.a == 1.0, "The black lifts, and the walking display is back")
	var auto: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	suite._assert(auto["last_safe_waypoint"] == "stern" and auto["discovered_facts"] == [STORY], "Continue now goes on from the loaded game")

	# Saving over a game asks.
	state.mark_fact_discovered("third_class_piano")
	await _open_hub("save")
	suite._assert(keys._focus() == _slot(hub._saves, 2), "The next empty place comes first")
	await keys._choose(_slot(hub._saves, 1))
	suite._assert(hub._page.is_asking(), "Saving over a game asks first")
	await keys._press(KEY_ESCAPE)
	suite._assert(state.read_slot(1)["discovered_facts"].size() == 1, "Esc leaves the old game alone")
	await _choose_slot(hub._saves, 1, hub._page)
	suite._assert(state.read_slot(1)["discovered_facts"].size() == 2 and keys._focus() == _slot(hub._saves, 1), "Yes replaces it")
	await _back_to_deck()


## The far cabin of a room with two spaces.
func _check_second_space() -> void:
	await rooms.travel_to_location("third_class", false, true)
	var portal: Node = suite.get_nodes_in_group("door_portal").filter(func(p: Node) -> bool: return bool(p.get("is_room_passage")) and rooms.active_space.is_ancestor_of(p))[0]
	await rooms.travel_within_interior(portal.get("target_marker"), "", "", true)
	await keys._wait(0.3)
	var at: Vector3 = main.player.global_position
	var space: String = rooms.active_space.name
	await _open_hub("save")
	await _choose_slot(hub._saves, 2, hub._page)
	await _back_to_deck()
	await rooms.travel_to_location("boat_deck", false, true)
	await _open_hub("load")
	await _choose_slot(hub._saves, 2, hub._page)
	await suite._until(_entered)
	await keys._wait(0.3)
	suite._assert(rooms.is_indoors and not main.ship_root.visible and rooms.active_space.name == space and rooms.active_space.visible and at.distance_to(main.player.global_position) < 0.2, "A game saved in the second space of a room (%s) goes back there" % space)


func _check_from_title() -> void:
	await _open_hub("title")
	await suite._until(func() -> bool: return title.is_open and not main._is_entering)
	suite._assert(title._items["continue"].visible and title._items["load"].visible and title._items["new"].visible and not title._items["begin"].visible and keys._focus() == title._items["continue"],
		"The title offers Continue first, then Load game and New game")
	await keys._choose(title._items["load"])
	suite._assert(title.step == TitleScreen.Step.LOAD and title._saves.is_ancestor_of(keys._focus()), "Load game lists the saved games")
	await keys._press(KEY_ESCAPE)
	suite._assert(keys._focus() == title._items["load"], "Esc: from there to the title")
	var seen := {}
	title._items["continue"].grab_focus()
	for i in 7:
		seen[keys._focus()] = true
		await keys._press(KEY_DOWN)
	suite._assert(seen.size() == 7, "The down key alone reaches every line of the title's menu")
	title._items["load"].grab_focus()
	await keys._press(KEY_ENTER)
	await _choose_slot(title._saves, 1, title._page)
	await suite._until(_entered)
	suite._assert(state.current_zone_id == "stern" and not rooms.is_indoors and main.ship_root.visible and state.discovered_facts.size() == 2, "A game loaded from the title, with the visitor in a room before, starts on deck")


func _check_new_game() -> void:
	state.set_night(true)
	var saved := FileAccess.get_file_as_string(state.slot_path(1))
	await rooms.travel_to_location("marconi_room", false, true)
	await _open_hub("title")
	await suite._until(func() -> bool: return title.is_open and not main._is_entering)
	await keys._choose(title._items["new"])
	suite._assert(title._page.is_asking() and keys._focus().text == "Cancel", "New game asks first")
	await _yes()
	suite._assert(title.step == TitleScreen.Step.BEGIN and title._begin_walks.get_child(0).note.ends_with("stories") and state.discovered_facts.size() == 2, "Then the welcome, with every walk still to do. Nothing is lost yet")
	await keys._press(KEY_ESCAPE)
	suite._assert(keys._focus() == title._items["new"] and not title._is_new_game, "Esc goes back to the title")
	await keys._press(KEY_ENTER)
	await _yes()
	await keys._choose(title._items["free"])
	await suite._until(_entered)
	await keys._wait(0.3)
	var spawn := Vector3(8.1, 18.08, -62.5)
	suite._assert(state.current_zone_id == "boat_deck" and not rooms.is_indoors and spawn.distance_to(main.player.global_position) < 0.5, "A new game starts on the Boat Deck")
	suite._assert(state.discovered_facts.is_empty() and state.completed_interactions.is_empty() and not state.is_night and state.active_route_id == "", "By day, with nothing found")
	suite._assert(state.get_setting("text_scale") == 1.15 and FileAccess.get_file_as_string(state.slot_path(1)) == saved, "Settings and saved games are kept")
	suite._assert(TitleScreen.has_save() and state.load_state() and state.discovered_facts.is_empty(), "Continue goes on with the new game")
	main.open_title()
	await keys._choose(title._items["new"])
	await _yes()
	await keys._choose(title._begin_walks.get_node("three_classes"))
	await suite._until(_entered)
	suite._assert(state.active_route_id == "three_classes" and state.active_route_stop == 0, "A new game can start with a guided walk")
	state.clear_route()


func _check_damaged() -> void:
	for end: String in ["", ".bak"]:
		var file := FileAccess.open(state.slot_path(3) + end, FileAccess.WRITE)
		file.store_string("{ broken")
		file.close()
	suite._assert(not state.load_from_slot(3) and not state.load_from_slot(4), "A damaged or empty slot changes nothing")
	await _open_hub("load")
	suite._assert(_slot(hub._saves, 3).text.contains("Damaged"), "The list says which game is damaged")
	await keys._choose(_slot(hub._saves, 3))
	suite._assert(not hub._page.is_asking(), "It cannot be loaded")
	await _back_to_deck()
	# The room or the spot may have changed since the game was saved.
	await rooms.travel_to_location("boat_deck", false, true)
	var at: Vector3 = main.player.global_position
	for spot: Dictionary in [{}, {"room": "", "position": [0, 500, 0]}, {"room": "marconi_room", "position": [0, 0, 0]}, {"room": "", "position": "?"}]:
		suite._assert(not rooms.return_to_spot(spot) and at.is_equal_approx(main.player.global_position), "A spot where nobody can stand is not used: %s" % spot)


func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	suite = tool
	main = main_
	keys._meet(tool, main)
	state = keys.state
	title = keys.title
	hub = keys.hub
	var path: String = state.save_path
	state.save_path = SAVE
	_clean()
	tool.root.size = Vector2i(1920, 1080)
	state.save_to_slot(1, {})
	state.last_safe_waypoint = "third_class"
	state.save_to_slot(2, {})
	for size: Array in [["", 1.0, Vector2i(1920, 1080)], ["large_", 1.3, Vector2i(1280, 720)]]:
		state.set_setting("text_scale", size[1], false)
		tool.root.size = size[2]
		main._on_toggle_pause()
		await tool._settle(40)
		await keys._shoot(tool, "saves_hub_" + size[0] + time)
		hub._show_games("save")
		await tool._settle(40)
		await keys._shoot(tool, "saves_save_" + size[0] + time)
		main._close_all_panels()
		main.open_title()
		await tool._settle(40)
		await keys._shoot(tool, "saves_title_" + size[0] + time)
		title.show_step(TitleScreen.Step.LOAD)
		await tool._settle(40)
		await keys._shoot(tool, "saves_load_" + size[0] + time)
		main._close_all_panels()
	state.set_setting("text_scale", 1.0, false)
	tool.root.size = Vector2i(1920, 1080)
	_clean()
	state.save_path = path
