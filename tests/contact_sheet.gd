extends SceneTree

## Joins the pictures from tests/capture_m3.gd into one sheet, day beside night.
##   godot --headless --script res://tests/contact_sheet.gd -- m4_hero
## Only some views: add "--views=bow_prow,crows_nest". Another folder: "--from=<folder>".
## Prints the sheet's full path. Views are in order of name, two to a row if over four.

const TILE := Vector2i(640, 360)


func _initialize() -> void:
	var id := ""
	var from := "res://build/visual-review/m3"
	var wanted: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--views="):
			wanted = arg.trim_prefix("--views=").split(",")
		elif arg.begins_with("--from="):
			from = arg.trim_prefix("--from=")
		else:
			id = arg
	var views: Array[String] = []
	for file in DirAccess.get_files_at(from):
		var label := file.get_basename()
		if id and file.ends_with(".jpg") and label.begins_with(id + "_"):
			var view := label.trim_prefix(id + "_").trim_suffix("_day").trim_suffix("_night")
			if view not in views and (wanted.is_empty() or view in wanted):
				views.append(view)
	if views.is_empty():
		printerr("No pictures of '%s' in %s" % [id, from])
		quit(1)
		return
	# With pictures of only one time, they fill the whole width.
	var endings: Array[Array] = []
	for time: Array in [["_day", ""], ["_night"]]:
		if views.any(func(view: String) -> bool: return time.any(func(ending: String) -> bool:
				return FileAccess.file_exists(from.path_join("%s_%s%s.jpg" % [id, view, ending])))):
			endings.append(time)
	var times := endings.size()
	var across := (2 if views.size() > 4 else 1) * (3 - times)
	var sheet := Image.create(across * times * TILE.x, ceili(views.size() / float(across)) * TILE.y, false, Image.FORMAT_RGB8)
	for i in views.size():
		for night in times:
			# A picture with no time of day in its name goes on the left.
			for ending: String in endings[night]:
				var path := from.path_join("%s_%s%s.jpg" % [id, views[i], ending])
				if FileAccess.file_exists(path):
					var picture := Image.load_from_file(path)
					picture.convert(Image.FORMAT_RGB8)
					picture.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
					sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, TILE), Vector2i(i % across * times + night, i / across) * TILE)
					break
	DirAccess.make_dir_recursive_absolute("res://build/visual-review/sheets")
	var out := "res://build/visual-review/sheets/%s.jpg" % id
	var error := sheet.save_jpg(out, 0.9)
	print(ProjectSettings.globalize_path(out) if error == OK else "Could not save " + out)
	quit(0 if error == OK else 1)
