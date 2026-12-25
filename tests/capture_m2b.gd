extends SceneTree

## Milestone 2B visual review: matched day and night views of the Grand Staircase,
## the Café Parisien, both of their deck entrances, and the deck map.
## Run with: godot --script res://tests/capture_m2b.gd
## One place only: add "-- --only=deck", "grand_staircase", "cafe_parisien" or "panels".

const DECK := [
	["entrance_house", Vector3(8.6, 17.80, -41.5), 40, 2],
	["entrance_door", Vector3(8.0, 17.80, -45.53), 90, -4],
	["dome_outside", Vector3(9.5, 17.80, -50.5), 125, 12],
	["cafe_deck_door", Vector3(11.2, 14.80, 18.26), 90, -4],
]
const ROOMS := {
	"grand_staircase": [
		["boat_deck_clock", Vector3(0.0, 2.90, 3.2), 0, -12],
		["boat_deck_port", Vector3(4.2, 2.93, 2.6), 70, -14],
		["clock_landing", Vector3(0.0, 1.90, -2.9), 180, -8],
		["clock_close", Vector3(0.5, 1.90, -2.3), 14, 8],
		["foyer", Vector3(0.0, 0.05, 6.2), 0, 6],
		["foyer_corner", Vector3(4.2, 0.05, 5.6), 38, -4],
		["rope", Vector3(4.6, 0.05, -1.4), 38, -16],
		["cherub", Vector3(-0.9, 0.05, 2.6), -22, 4],
		["clock_front", Vector3(0.35, 1.90, -2.9), 18, 6],
		["dome_below", Vector3(0.0, 1.90, -2.9), 180, 52],
		["exit_door", Vector3(3.2, 2.93, 0.0), -90, -4],
	],
	"cafe_parisien": [
		["from_door", Vector3(0.0, 0.05, -11.4), 180, -6],
		["from_far_end", Vector3(0.0, 0.05, 11.2), 0, -6],
		["window", Vector3(0.0, 0.05, -5.4), -90, -4],
		["table", Vector3(0.3, 0.05, -8.3), 215, -22],
		["wall_side", Vector3(0.5, 0.05, -3.6), 62, -8],
		["buffet", Vector3(0.2, 0.05, 2.9), 28, -16],
		["ceiling", Vector3(0.0, 0.05, -7.0), 180, 34],
		["exit_door", Vector3(0.0, 0.05, -8.6), 0, -2],
	],
}

var main: Node
var state: Node
var out := "res://build/visual-review/m2b"
var only := ""
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Visual review needs a rendered viewport")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if only not in ["", "deck", "panels"] and not ROOMS.has(only):
		push_error("Unknown view group: " + only)
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	state = root.get_node("GameState")
	state.save_path = out.path_join("review-save-%s.json" % only)
	state.has_completed_welcome = true
	state.set_setting("reduced_motion", true, false)
	state.set_setting("marker_mode", "subtle", false)
	state.set_night(false, false)

	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main.input_router.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.get_node("UILayer").hide()
	main.player.set_physics_process(false)

	if only in ["", "deck"]:
		await _views("deck", DECK)
	for room in ROOMS:
		if only in ["", room]:
			if not await main.interior_manager.travel_to_location(room, false, true):
				failed = true
				continue
			await _views(room, ROOMS[room])
	if only in ["", "panels"]:
		await _panels()

	main.queue_free()
	for audio in root.get_node("AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await create_timer(0.2).timeout
	quit(1 if failed else 0)


func _panels() -> void:
	state.set_night(false, false)
	main.get_node("UILayer").show()
	main.deck_map.open_map(18.0, "grand_staircase")
	await _settle(12)
	await _capture("deck_map")
	main.deck_map.close_map()
	var dossier: Node = main.get_node("UILayer/FactDossierPanel")
	for fact in ["staircase_clock", "cafe_parisien_pavement"]:
		dossier.open_fact(fact)
		await _settle(12)
		await _capture("dossier_" + fact)
		dossier.close_dossier()


func _views(group: String, poses: Array) -> void:
	for night in [false, true]:
		state.set_night(night, false)
		for pose in poses:
			main.player.global_position = pose[1]
			main.player.set_look_angles(deg_to_rad(pose[2]), deg_to_rad(pose[3]))
			await _settle(24)
			await _capture("%s_%s_%s" % [group, pose[0], "night" if night else "day"])


func _settle(frames: int = 24) -> void:
	for _i in frames:
		await process_frame


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame == null:
		failed = true
		push_error("Unable to read viewport for " + label)
		return
	frame.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	if frame.save_jpg(out.path_join(label + ".jpg"), 0.90) != OK:
		failed = true
		push_error("Unable to save " + label)
	else:
		print("[capture_m2b] Saved ", label)
