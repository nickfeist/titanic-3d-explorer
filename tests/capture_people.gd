extends SceneTree

## Milestone 3 people: each figure on the Boat Deck, in the library and in the Boiler
## Room, by day and night, close and at a distance.
## Run with: godot --script res://tests/capture_people.gd
## One place: add "-- --only=boat_deck", "library" or "boiler_room".
## Moving pictures: add "--fixed-fps 30" before --script and "--motion" at the end.
## Another set of figures: "--figures=own_woman,own_fireman". Fewer views: "--views=near".
## Frames for the moving pictures go into folders, for tools/blender/people/review_sheets.py.

## Feet position and heading of the figure, then where the visitor stands (feet).
## Positions are ship coordinates on deck and the space's own in rooms.
const PLACES := {
	"boat_deck": {
		"location": "", "arrival": &"",
		"stand": [Vector3(9.6, 17.9, -58.0), 200.0], "still": "stand",
		"near": Vector3(9.9, 17.9, -56.0), "far": Vector3(9.0, 17.9, -50.0),
		"walk": [Vector3(9.4, 17.9, -61.5), Vector3(9.4, 17.9, -55.0)], "watch": Vector3(7.5, 17.9, -57.2),
	},
	"library": {
		"location": "second_class", "arrival": &"",
		"stand": [Vector3(0.1, 0, -1.6), 160.0], "still": "sit",
		"near": Vector3(0.35, 0, 0.4), "far": Vector3(-0.3, 0, 4.4),
		"walk": [Vector3(0.0, 0, -3.0), Vector3(0.0, 0, 2.3)], "watch": Vector3(0.7, 0, 3.6),
	},
	"boiler_room": {
		"location": "boiler_room", "arrival": &"",
		"stand": [Vector3(-2.9, 0, -4.55), 225.0], "still": "work",
		"near": Vector3(-0.9, 0, -4.75), "far": Vector3(3.4, 0, -4.4),
		"walk": [Vector3(-5.6, 0, -4.35), Vector3(0.4, 0, -4.35)], "watch": Vector3(1.9, 0, -4.7),
	},
}
## Where the seated woman sits, and where to look at her from.
const SEATS := {"library": [Vector3(3.36, 0, 5.62), 0.0, Vector3(2.55, 0, 3.75)]}

var main: Node
var state: Node
var out := "res://build/visual-review/people"
var only := ""
var figures := PackedStringArray(["woman", "fireman"])
var views := PackedStringArray(["near", "far", "face", "clip"])
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Visual review needs a rendered viewport")
		quit(1)
		return
	var motion := false
	var times := [false, true]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--figures="):
			figures = arg.trim_prefix("--figures=").split(",")
		elif arg.begins_with("--views="):
			views = arg.trim_prefix("--views=").split(",")
		elif arg == "--motion":
			motion = true
		elif arg == "--day":
			times = [false]
	if only and not PLACES.has(only):
		push_error("Unknown place '%s'. Use one of %s" % [only, PLACES.keys()])
		quit(2)
		return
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
	for place: String in PLACES:
		if only not in ["", place]:
			continue
		var spec: Dictionary = PLACES[place]
		var home: Node3D = main.get_node("ShipRoot")
		if spec["location"]:
			if not await main.interior_manager.travel_to_location(spec["location"], false, true):
				failed = true
				push_error("Could not reach " + place)
				continue
			home = main.interior_manager.active_space
		for figure in figures:
			if motion:
				await _film(place, figure, home, spec)
			else:
				for night: bool in times:
					await _stills(place, figure, home, spec, night)
		if spec["location"]:
			await main.interior_manager.exit_current_interior(false, true)
	main.queue_free()
	for audio in root.get_node("AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await create_timer(0.2).timeout
	quit(1 if failed else 0)


# Person is not named here: this script compiles before the autoloads that it needs.
func _add(figure: String, home: Node3D, at: Vector3, heading: float, clip: String) -> Node3D:
	var person: Node3D = (load("res://scenes/people/%s.tscn" % figure) as PackedScene).instantiate()
	person.render_layer = 1 if home.name == "ShipRoot" else 2
	person.clip = clip
	person.phase = 1.0
	person.position = at if clip == "sit" else _floor(home, at) # A ray would find the seat
	person.rotation.y = deg_to_rad(heading)
	home.add_child(person)
	return person


## Firemen face the furnaces to work, and the visitor to stand.
func _heading(spec: Dictionary, clip: String) -> float:
	return 180.0 if clip == "work" and spec["location"] == "boiler_room" else float(spec["stand"][1])


## The deck slopes, so feet go to whatever floor is there.
func _floor(home: Node3D, at: Vector3) -> Vector3:
	var from := home.to_global(at + Vector3.UP * 1.2)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1 if home.name == "ShipRoot" else 2)
	ray.exclude = [main.player.get_rid()]
	var hit := home.get_world_3d().direct_space_state.intersect_ray(ray)
	return home.to_local(hit["position"]) if hit else at


func _look(home: Node3D, from: Vector3, to: Vector3, fov := 0.0) -> void:
	var player: Node3D = main.player
	player.global_position = home.to_global(_floor(home, from))
	player.set_look_angles(0, 0)
	var eye: Vector3 = player.camera.global_position
	var way := home.to_global(to) - eye
	player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	player.camera.fov = fov if fov else float(root.get_meta("fov", player.camera.fov))


func _stills(place: String, figure: String, home: Node3D, spec: Dictionary, night: bool) -> void:
	state.set_night(night, false)
	if not root.has_meta("fov"):
		root.set_meta("fov", main.player.camera.fov)
	var time := "night" if night else "day"
	var lady := "woman" in figure
	var at: Vector3 = spec["stand"][0]
	var person := _add(figure, home, at, spec["stand"][1], "stand")
	at = person.position
	var chest := at + Vector3(0, 0.95, 0)
	await create_timer(1.3).timeout
	for view in ["near", "far"]:
		if view in views:
			_look(home, spec[view], chest)
			await _settle(20)
			await _capture("%s_%s_%s_%s" % [place, figure, view, time])
	if "face" in views:
		# What a visitor sees when they step up to a metre away.
		var from: Vector3 = at + ((spec["near"] as Vector3) - at) * Vector3(1, 0, 1) * 0.55
		_look(home, from, at + Vector3(0, 1.56, 0))
		await _settle(20)
		await _capture("%s_%s_face_%s" % [place, figure, time])
	person.queue_free()
	var clip := "sit" if lady else "work"
	if "clip" in views and (not lady or SEATS.has(place)):
		var from: Vector3 = spec["near"]
		if lady:
			person = _add(figure, home, SEATS[place][0], SEATS[place][1], clip)
			from = SEATS[place][2]
		else:
			person = _add(figure, home, at, _heading(spec, clip), clip)
			from = at + (from - at) * 1.25
		await _settle(5)
		_look(home, from, person.position + Vector3(0, 0.75, 0))
		await _settle(20)
		await _capture("%s_%s_%s_%s" % [place, figure, clip, time])
		person.queue_free()
	await _settle(2)


## Every second frame of a fixed 30 fps run: a walk past the visitor, then the other clip.
func _film(place: String, figure: String, home: Node3D, spec: Dictionary) -> void:
	state.set_night(false, false)
	var folder := out.path_join("%s_%s" % [place, figure])
	DirAccess.make_dir_recursive_absolute(folder)
	for old in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(old))
	var lady := "woman" in figure
	var a := _floor(home, spec["walk"][0])
	var b := _floor(home, spec["walk"][1])
	var track := Path3D.new()
	track.curve = Curve3D.new()
	track.curve.add_point(a)
	track.curve.add_point(b)
	home.add_child(track)
	var person := _add(figure, home, a, 0, "walk")
	person.path = person.get_path_to(track)
	person._track = track
	person.travelled = 0.05
	await _settle(40)
	person.travelled = 0.05
	var shot := 0
	var seconds := minf((a.distance_to(b) - 0.4) / float(person._clip_info(&"walk")["speed"]), 5.5)
	for i in int(seconds * 30):
		_look(home, spec["watch"], person.position + Vector3(0, 0.95, 0))
		await process_frame
		if i % 2 == 0:
			shot = await _frame(folder, shot)
	person.queue_free()
	track.queue_free()
	var clip: String = spec["still"] if lady == (spec["still"] == "sit") or spec["still"] == "work" and not lady else "stand"
	var spot: Vector3 = spec["stand"][0]
	var heading := _heading(spec, clip)
	var from: Vector3 = spec["near"]
	if clip == "sit":
		spot = SEATS[place][0]
		heading = SEATS[place][1]
		from = SEATS[place][2]
	person = _add(figure, home, spot, heading, clip)
	_look(home, person.position + (from - person.position) * Vector3(1, 0, 1) * (1.3 if clip == "work" else 1.05), person.position + Vector3(0, 0.75 if clip == "sit" else 0.95, 0))
	await _settle(10)
	for i in 150:
		await process_frame
		if i % 2 == 0:
			shot = await _frame(folder, shot)
	person.queue_free()
	await _settle(2)
	print("[capture_people] Filmed %s %s: %d frames at 15 fps" % [place, figure, shot])


func _frame(folder: String, shot: int) -> int:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	frame.save_jpg(folder.path_join("%04d.jpg" % (shot + 1)), 0.92)
	return shot + 1


func _settle(frames: int) -> void:
	for _i in frames:
		await process_frame


func _capture(label: String) -> void:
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
		print("[capture_people] Saved ", label)
