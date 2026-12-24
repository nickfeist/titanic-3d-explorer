extends SceneTree

## Review of the everyday props: a labelled contact sheet of every one, then a selection in
## finished places by day and night, at arm's length and about 3 m.
## Run with: godot --script res://tests/capture_life_props.gd
## Part of it: add "-- --only=sheet", or a place in tests/fixtures/f19_props.gd.
## Only some props on the sheet: "--props=mop,teapot". Another folder: "--out=res://...".

const Fixture := preload("res://tests/fixtures/f19_props.gd")
const CELL := Vector2i(480, 440)
const COLUMNS := 5

var main: Node
var state: Node
var out := "res://build/visual-review/life_props"
var only := ""
var wanted := PackedStringArray()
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
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--props="):
			wanted = arg.trim_prefix("--props=").split(",")
	if only not in ["", "sheet"] and not Fixture.PLACES.has(only):
		push_error("Unknown place '%s'. Use sheet or one of %s" % [only, Fixture.PLACES.keys()])
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	state = root.get_node("GameState")
	state.save_path = out.path_join("review-save.json")
	if only in ["", "sheet"]:
		await _sheet()
	if only != "sheet":
		await _places()
	quit(1 if failed else 0)


## Each prop alone on a plain table by a window, at a distance that fills the frame.
func _sheet() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color(0.30, 0.31, 0.32)
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color(0.86, 0.92, 1.0)
	sky.environment.ambient_light_energy = 0.30
	sky.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	stage.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, 215, 0)
	sun.light_energy = 0.75
	sun.light_angular_distance = 3.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 8.0
	stage.add_child(sun)
	for side in [Vector3(-3, 2.5, -2), Vector3(2, 3.5, 3)]:
		var glint := OmniLight3D.new()
		glint.position = side
		glint.light_energy = 0.5
		glint.omni_range = 9.0
		stage.add_child(glint)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(12, 12)
	ground.mesh.material = StandardMaterial3D.new()
	ground.mesh.material.albedo_color = Color(0.36, 0.34, 0.31)
	ground.mesh.material.roughness = 0.8
	stage.add_child(ground)
	var camera := Camera3D.new()
	camera.fov = 30
	stage.add_child(camera)
	camera.make_current()
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.position = Vector2(20, 14)
	var layer := CanvasLayer.new()
	layer.add_child(label)
	stage.add_child(layer)
	var list := Fixture.catalogue()
	var keys: Array = list.keys().filter(func(id: String) -> bool: return wanted.is_empty() or id in wanted)
	if wanted.is_empty():
		keys.append("hand_lantern_lit")
	var page := 0
	var sheet: Image = null
	for i in keys.size():
		var key: String = keys[i]
		var spec: Dictionary = list[key.trim_suffix("_lit")]
		var thing: Node3D = (load(Fixture.SCENES + key + ".tscn") as PackedScene).instantiate()
		stage.add_child(thing)
		MaterialEnhancer.enhance_interior_or_prop(thing)
		var low := Vector3(spec["low"][0], spec["low"][1], spec["low"][2])
		var high := Vector3(spec["high"][0], spec["high"][1], spec["high"][2])
		var middle := (low + high) * 0.5
		ground.rotation = Vector3(-PI / 2, 0, 0) if spec["hung"] else Vector3.ZERO
		var way := Vector3(0.45, 0.25, -1.0) if spec["hung"] else Vector3(0.42, 0.62, -0.88)
		if key in ["letter", "postcards", "playing_cards", "card_pack", "newspaper_open", "newspaper_folded", "book_open", "letters_tied", "spanner"]:
			way = Vector3(0.0, 1.0, 0.75) # Papers face a reader at +Z
		camera.position = middle + way.normalized() * maxf(0.24, (high - low).length() * 2.05)
		camera.look_at(middle)
		label.text = "%s\n%d x %d x %d mm" % [key, roundi(spec["size"][0] * 1000), roundi(spec["size"][1] * 1000), roundi(spec["size"][2] * 1000)]
		await _settle(5 if i else 40)
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		var wide := int(frame.get_height() * float(CELL.x) / CELL.y)
		frame = frame.get_region(Rect2i(0, 0, frame.get_width(), frame.get_height()))
		var left := (frame.get_width() - wide) / 2
		label.position.x = left * float(root.get_visible_rect().size.x) / frame.get_width() + 20
		frame = frame.get_region(Rect2i(left, 0, wide, frame.get_height()))
		frame.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		frame.convert(Image.FORMAT_RGB8)
		if sheet == null:
			sheet = Image.create(CELL.x * COLUMNS, CELL.y * COLUMNS, false, Image.FORMAT_RGB8)
		var slot := i % (COLUMNS * COLUMNS)
		sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, CELL), Vector2i(slot % COLUMNS, slot / COLUMNS) * CELL)
		thing.free()
		if slot == COLUMNS * COLUMNS - 1 or i == keys.size() - 1:
			page += 1
			_save(sheet.get_region(Rect2i(0, 0, CELL.x * mini(COLUMNS, i + 1), CELL.y * (slot / COLUMNS + 1))), "contact_sheet_%d" % page)
			sheet = null
	stage.free()


func _places() -> void:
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
	for _i in 3:
		await physics_frame
	for place: String in Fixture.PLACES:
		if only not in ["", place]:
			continue
		var spec: Dictionary = Fixture.PLACES[place]
		var there: bool = await main.interior_manager.travel_to_location(spec["location"], false, true)
		if there and spec.has("arrival"):
			there = await main.interior_manager.travel_within_interior(StringName(spec["arrival"]), "", "", true)
		if not there:
			failed = true
			push_error("Could not reach " + place)
			continue
		var home: Node3D = main.interior_manager.active_space if main.interior_manager.is_indoors else main.get_node("ShipRoot")
		var holder := Node3D.new()
		home.add_child(holder)
		for thing in Fixture.set_out(home, holder, place):
			if not thing.get_meta("rested"):
				failed = true
				push_error("Nothing under %s in %s" % [thing.get_meta("prop"), place])
		MaterialEnhancer.enhance_interior_or_prop(holder)
		if main.interior_manager.is_indoors:
			main.interior_manager._apply_render_layer_recursive(holder, 2)
			home.get_node("RoomLighting").collect() # As if they had come with the room
		for night in [false, true]:
			state.set_night(night, false)
			for view: Array in spec["views"]:
				var player: Node3D = main.player
				player.set_look_angles(0, 0)
				player.global_position += home.global_transform * (view[1] as Vector3) - player.camera.global_position
				var way := home.global_basis * ((view[2] as Vector3) - (view[1] as Vector3))
				player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
				player.camera.fov = view[3] if view.size() > 3 else 75.0
				await _settle(24)
				await RenderingServer.frame_post_draw
				var frame := root.get_texture().get_image()
				frame.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
				_save(frame, "%s_%s_%s" % [place, view[0], "night" if night else "day"])
		Fixture.clear_meshes()
		holder.queue_free()
	main.queue_free()
	for audio in root.get_node("AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await create_timer(0.2).timeout


func _settle(frames: int) -> void:
	for _i in frames:
		await process_frame


func _save(frame: Image, label: String) -> void:
	if frame == null or frame.save_jpg(out.path_join(label + ".jpg"), 0.92) != OK:
		failed = true
		push_error("Unable to save " + label)
	else:
		print("[life_props] Saved ", label)
