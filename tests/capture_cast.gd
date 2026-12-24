extends SceneTree

## The whole cast (F17): one line-up of everyone, rows of four near, at 9 m and at 20 m, and each
## face and full figure, by day and evening; then each clip, and readers in the library.
## The people are only here for the pictures. Nobody is placed in the ship.
## Run with: godot --script res://tests/capture_cast.gd
## Some of it: add "-- --only=lineup", "faces", "clips", "library" or "rail". Fewer people: "--figures=girl,steward".

const CAST := ["first_class_man", "woman", "second_class_man", "second_class_woman", "third_class_man", "third_class_woman", "girl", "steward", "officer", "fireman"]
const ROW := 4
const LIBRARY_SEAT := [Vector3(3.36, 0, 5.62), 0.0, Vector3(2.45, 0, 3.85)]
## .40 m inside the middle of the starboard handrail of the Poop Deck.
const RAIL_AT := Vector3(10.16, 13.2, 112.09)
const RAIL_HEADING := -78.0
const RAIL_FROM := Vector3(-1.3, 0, 2.0)
## An open deck wide enough for ten people, and where to look at them from.
const OPEN_DECK := Vector3(0, 13.2, 114.0)
const LAMPLIT := Vector3(8.6, 17.9, -55.5)
const OPEN_FROM := Vector3(0, 0, 6.2)
const DECK := Vector3(9.0, 17.9, -58.0)

var main: Node
var state: Node
var out := "res://build/visual-review/cast"
var only := ""
var figures := PackedStringArray(CAST)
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
		elif arg.begins_with("--figures="):
			figures = arg.trim_prefix("--figures=").split(",")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	state = root.get_node("GameState")
	state.save_path = out.path_join("review-save.json")
	state.has_completed_welcome = true
	state.set_setting("reduced_motion", false, false)
	state.set_setting("marker_mode", "subtle", false)
	state.set_night(false, false)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main.input_router.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.get_node("UILayer").hide()
	main.player.set_physics_process(false)
	var ship: Node3D = main.get_node("ShipRoot")
	for night: bool in [false, true]:
		state.set_night(night, false)
		await create_timer(1.3).timeout
		var time := "night" if night else "day"
		if only in ["", "everyone"]:
			await _everyone(ship, time)
		if only in ["", "lineup"]:
			for from in range(0, figures.size(), ROW):
				await _lineup(ship, figures.slice(from, from + ROW), from / ROW + 1, time)
		if only in ["", "faces"]:
			for figure in figures:
				await _face(ship, figure, time)
		if only in ["", "clips"] and not night:
			for figure in figures:
				await _clips(ship, figure)
		if only in ["", "rail"] and not night:
			await _rail(ship)
	if only in ["", "library"]:
		state.set_night(false, false)
		if await main.interior_manager.travel_to_location("second_class", false, true):
			for night: bool in [false, true]:
				state.set_night(night, false)
				await create_timer(1.3).timeout
				await _library(main.interior_manager.active_space, "night" if night else "day")
			await main.interior_manager.exit_current_interior(false, true)
		else:
			failed = true
			push_error("Could not reach the library")
	main.queue_free()
	for audio in root.get_node("AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await create_timer(0.2).timeout
	quit(1 if failed else 0)


# Person is not named here: this script compiles before the autoloads that it needs.
func _add(figure: String, home: Node3D, at: Vector3, heading: float, clip: String, phase := 1.0) -> Node3D:
	var person: Node3D = (load("res://scenes/people/%s.tscn" % figure) as PackedScene).instantiate()
	person.render_layer = 1 if home.name == "ShipRoot" else 2
	person.clip = clip
	person.phase = phase
	person.position = at if clip.begins_with("sit") else _floor(home, at)
	person.rotation.y = deg_to_rad(heading)
	home.add_child(person)
	return person


func _floor(home: Node3D, at: Vector3) -> Vector3:
	var from := home.to_global(at + Vector3.UP * 1.2)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1 if home.name == "ShipRoot" else 2)
	ray.exclude = [main.player.get_rid()]
	var hit := home.get_world_3d().direct_space_state.intersect_ray(ray)
	return home.to_local(hit["position"]) if hit else at


func _look(home: Node3D, from: Vector3, to: Vector3) -> void:
	var player: Node3D = main.player
	player.global_position = home.to_global(_floor(home, from))
	player.set_look_angles(0, 0)
	var eye: Vector3 = player.camera.global_position
	var way := home.to_global(to) - eye
	player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))


func _everyone(ship: Node3D, time: String) -> void:
	var people: Array[Node3D] = []
	for i in figures.size():
		var side := (i - (figures.size() - 1) * 0.5) * 0.72
		people.append(_add(figures[i], ship, OPEN_DECK + Vector3(side, 0, absf(side) * 0.1), 180.0 - side * 5.0, "stand", 1.0 + i * 1.7))
	_look(ship, OPEN_DECK + OPEN_FROM, OPEN_DECK + Vector3(0, 0.95, 0))
	var wide: float = main.player.camera.fov
	main.player.camera.fov = 41.0
	await _capture("everyone_%s" % time)
	main.player.camera.fov = wide
	for person in people:
		person.queue_free()


func _lineup(ship: Node3D, row: PackedStringArray, number: int, time: String) -> void:
	var people: Array[Node3D] = []
	for i in row.size():
		people.append(_add(row[i], ship, DECK + Vector3((i - (row.size() - 1) * 0.5) * 0.74, 0, 0), 180.0, "stand", 1.0 + i * 1.7))
	# A deckhouse stands 20 m away, so that view looks over its roof.
	for view: Array in [["near", 2.6, 0.0], ["9m", 9.0, 0.0], ["20m", 19.6, 3.2]]:
		_look(ship, DECK + Vector3(0, view[2], view[1]), DECK + Vector3(0, 0.9, 0))
		await _capture("lineup%d_%s_%s" % [number, view[0], time])
	for person in people:
		person.queue_free()


## Portraits, taken with a longer lens than a visitor's eye.
func _face(ship: Node3D, figure: String, time: String) -> void:
	# By day on the open stern, and in the evening under the lamps of the Boat Deck.
	var spot := LAMPLIT if time == "night" else OPEN_DECK
	var person := _add(figure, ship, spot, 190.0, "stand")
	var tall := float(person.info(figure)["height"])
	var wide: float = main.player.camera.fov
	for view: Array in [["face", 2.2, 14.0, tall - 0.17], ["full", 4.2, 28.0, tall * 0.5]]:
		_look(ship, spot + Vector3(0, 0, view[1]), person.position + Vector3(0, view[3], 0))
		main.player.camera.fov = view[2]
		await _capture("%s_%s_%s" % [view[0], figure, time])
		main.player.camera.fov = wide
	person.queue_free()


func _clips(ship: Node3D, figure: String) -> void:
	for clip: String in _clip_names(figure):
		var person := _add(figure, ship, DECK, 215.0, clip, 2.4)
		_look(ship, DECK + Vector3(0, 0, 2.1), person.position + Vector3(0, 0.85, 0))
		await _capture("clip_%s_%s" % [figure, clip])
		person.queue_free()


func _clip_names(figure: String) -> Array:
	return (load("res://assets/models/people/people.json") as JSON).data[figure]["clips"].keys()


func _rail(ship: Node3D) -> void:
	for figure in figures:
		if not "lean_rail" in _clip_names(figure):
			continue
		var person := _add(figure, ship, Vector3(RAIL_AT.x, RAIL_AT.y, RAIL_AT.z), RAIL_HEADING, "lean_rail")
		_look(ship, RAIL_AT + RAIL_FROM, person.position + Vector3(0, 1.0, 0))
		await _capture("rail_%s" % figure)
		person.queue_free()


func _library(room: Node3D, time: String) -> void:
	for figure in figures:
		if not "sit_read" in _clip_names(figure):
			continue
		var person := _add(figure, room, LIBRARY_SEAT[0], LIBRARY_SEAT[1], "sit_read")
		_look(room, LIBRARY_SEAT[2], person.position + Vector3(0, 0.8, 0))
		await _capture("library_%s_%s" % [figure, time])
		person.queue_free()


func _capture(label: String) -> void:
	for _i in 14:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame == null:
		failed = true
		push_error("Unable to read viewport for " + label)
		return
	frame.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	if frame.save_jpg(out.path_join(label + ".jpg"), 0.92) != OK:
		failed = true
		push_error("Unable to save " + label)
	else:
		print("[capture_cast] Saved ", label)
