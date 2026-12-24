extends SceneTree

## Makes the small prints of the Captain's Log, one for each story, in assets/ui/album/.
##   godot --headless --script res://tools/ui/build_album.gd
## Each is the story's first photograph that no story before it uses, or else its drawing.
## They are only made smaller, never cropped or altered.

const OUT := "res://assets/ui/album/%s.jpg"
const LONGEST := 760


func _initialize() -> void:
	await process_frame
	var db := root.get_node("FactDatabase")
	var used := {}
	var facts: Array = db.get_all_facts()
	# Stories with the fewest photographs choose first.
	facts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _photos(a).size() < _photos(b).size())
	for fact: Dictionary in facts:
		var from := str(fact["archival_image"])
		var photos := _photos(fact)
		for path: String in photos:
			if not used.has(path):
				from = path
				break
		used[from] = true
		var image := Image.load_from_file(ProjectSettings.globalize_path(from))
		var share := float(LONGEST) / maxi(image.get_width(), image.get_height())
		if share < 1.0:
			image.resize(roundi(image.get_width() * share), roundi(image.get_height() * share), Image.INTERPOLATE_LANCZOS)
		image.convert(Image.FORMAT_RGB8)
		image.save_jpg(ProjectSettings.globalize_path(OUT % fact["id"]), 0.9)
		print("%s: %s" % [fact["id"], from.get_file()])
	quit()


func _photos(fact: Dictionary) -> Array:
	var photos: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/photographs.json"))["photographs"]
	return photos.filter(func(p: Dictionary) -> bool: return fact["id"] in p["fact_ids"]).map(func(p: Dictionary) -> String: return "res://assets/media/photographs/" + str(p["file"]))
