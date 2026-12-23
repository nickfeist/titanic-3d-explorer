extends SceneTree

## Day and night views of the F02 sample sheet, into build/ (not committed).
## godot --script res://tests/fixtures/f02_capture.gd [-- --only=name,name]

const OUT := "res://build/visual-review/f02"
const VIEWS := [
	["swatches", Vector3(-0.8, 1.62, 1.55), 0, -22],
	["library", Vector3(-0.9, 1.6, -0.75), 0, -3],
	["general_room", Vector3(2.6, 1.6, -0.5), -48, -6],
	["cabin", Vector3(2.7, 1.6, 0.6), 207, -10],
	["stateroom", Vector3(-1.1, 1.6, 0.6), 187, -10],
	["boiler_room", Vector3(-3.0, 1.6, 2.2), 42, -10],
	["port_close", Vector3(5.1, 1.55, -2.6), -90, 2],
	["door_close", Vector3(0.7, 1.4, -2.6), 0, -4],
	["washstand_close", Vector3(-2.15, 1.55, 2.0), 190, -14],
	["berth_close", Vector3(4.1, 1.3, 2.1), 195, -12],
	["pipe_close", Vector3(-4.6, 1.7, 0.9), 75, 14],
	["mirror_close", Vector3(2.8, 1.05, 2.3), 188, 12],
	["floors", Vector3(5.6, 2.3, 3.0), 62, -28],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The sample sheet needs a rendered viewport")
		quit(1)
		return
	var only: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1600, 900)
	var sheet: Node3D = load("res://tests/fixtures/f02_sample_sheet.tscn").instantiate()
	root.add_child(sheet)
	var camera: Camera3D = sheet.get_node("Camera")
	camera.make_current()
	for night in [false, true]:
		sheet.set_night(night)
		for view in VIEWS:
			if not only.is_empty() and view[0] not in only:
				continue
			camera.position = view[1]
			camera.rotation_degrees = Vector3(view[3], view[2], 0)
			for _i in 16:
				await process_frame
			await RenderingServer.frame_post_draw
			var path := OUT.path_join("%s_%s.jpg" % [view[0], "night" if night else "day"])
			root.get_texture().get_image().save_jpg(path, 0.9)
			print("[f02_capture] ", path)
	quit(0)
