extends "res://tests/benchmark_m15.gd"

## Checks that a packaged build holds everything it needs: each room scene, fact and
## picture, then a visit to every enclosed space with its sound playing.
##   python3 tests/export_benchmark.py --driver benchmark_contents.gd


func _run() -> void:
	_setup()
	await get_tree().create_timer(1.0).timeout
	var db := get_node("/root/FactDatabase")
	var problems: Array[String] = db.validate_all()
	_check(problems.is_empty(), "Data problems: %s" % [problems])
	print("Data: %d locations, %d facts" % [db.get_all_locations().size(), db.get_all_facts().size()])
	for fact: Dictionary in db.get_all_facts():
		for key: String in fact:
			if fact[key] is String and (fact[key] as String).begins_with("res://"):
				var picture := load(fact[key]) as Texture2D
				_check(picture != null, "%s cannot load %s" % [fact["id"], fact[key]])
				if picture != null:
					print("Fact %s: %s, %d x %d" % [fact["id"], fact[key], picture.get_width(), picture.get_height()])
	var photographs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/photographs.json"))["photographs"]
	for photograph: Dictionary in photographs:
		var print_: Texture2D = load("res://assets/media/photographs/" + photograph["file"])
		_check(print_ != null and print_.get_width() > 300, "Cannot load photograph " + photograph["id"])
	_check(photographs.size() == 28, "%d photographs, not 28" % photographs.size())
	print("Photographs: %d loaded" % photographs.size())
	var imgr: Node = main.interior_manager
	var audio := get_node("/root/AudioManager")
	for location: Dictionary in db.get_all_locations():
		if location.get("zone_type", "") != "interior":
			continue
		var id: String = location["id"]
		_check(await imgr.travel_to_location(id, true), "Could not travel to " + id)
		var passages: Array = []
		if imgr.active_interior_instance != null:
			passages = imgr.active_interior_instance.find_children("*", "Node3D", true, false).filter(
				func(n: Node) -> bool: return n.is_in_group("door_portal") and n.get("is_room_passage"))
		for at in 2:
			if at == 1:
				if passages.is_empty():
					break
				var ways := passages.filter(func(n: Node) -> bool: return imgr.active_space.is_ancestor_of(n))
				_check(await imgr.travel_within_interior(ways[0].target_marker), "Could not use the passage in " + id)
			await get_tree().create_timer(2.5).timeout
			var playing: Array[String] = []
			for child in audio.get_children():
				if child is AudioStreamPlayer and child.playing and child.stream != null and child.volume_db > -60.0:
					playing.append("%s on %s at %.0f dB" % [child.stream.resource_path.get_file(), child.bus, child.volume_db])
			_check(imgr.active_interior_id == id and player.is_on_floor(), "Not standing in " + id)
			_check(not playing.is_empty(), "No sound in " + id)
			print("Visited %s, %s: %s" % [id, imgr.active_space.name if imgr.active_space else "", ", ".join(playing)])
	_check(await imgr.exit_current_interior(), "Could not leave")
	await _finish("Contents")
