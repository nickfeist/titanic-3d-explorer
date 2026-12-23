extends Node

## Loads and validates historical facts, locations, optional routes, and primary sources.
## Facts and sources are split into sets, one file each: facts/<set>.json and
## sources/<set>.json. facts/sets.json lists the sets in display order.

## Where the data is read from. Only tests change this.
var data_root := "res://data"

var facts_by_id: Dictionary = {}
var facts_order: Array[String] = []
## {"id", "zone"} of every set, in display order.
var content_sets: Array[Dictionary] = []
var locations_by_id: Dictionary = {}
var locations_order: Array[String] = []
var routes_by_id: Dictionary = {}
var sources_by_id: Dictionary = {}
var load_errors: Array[String] = []
## The file that each fact or source came from, for error messages.
var _files: Dictionary = {}


## Not _ready(): GameState gets that first, and would drop every saved discovery as unknown.
func _init() -> void:
	reload_all()


func reload_all() -> void:
	facts_by_id.clear()
	facts_order.clear()
	content_sets.clear()
	_files.clear()
	locations_by_id.clear()
	locations_order.clear()
	routes_by_id.clear()
	sources_by_id.clear()
	load_errors.clear()

	_load_sets()
	_load_sources()
	_load_locations()
	_load_facts()
	_load_routes()


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		load_errors.append("Missing data file: %s" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		load_errors.append("Invalid JSON object in %s" % path)
		return {}
	return parsed


func _load_sets() -> void:
	for entry: Variant in _read_json(data_root + "/facts/sets.json").get("sets", []):
		if entry is Dictionary and str(entry.get("id", "")) != "":
			content_sets.append(entry)
	if content_sets.is_empty():
		load_errors.append("No content sets listed in %s/facts/sets.json" % data_root)


## Adds one file's entries to `by_id`, and returns the IDs added.
func _load_entries(path: String, key: String, label: String, by_id: Dictionary) -> Array[String]:
	var added: Array[String] = []
	var entries: Variant = _read_json(path).get(key, [])
	if not (entries is Array):
		load_errors.append("'%s' must be a list in %s" % [key, path])
		return added
	for entry: Variant in entries:
		if not (entry is Dictionary) or str(entry.get("id", "")).is_empty():
			load_errors.append("%s entry missing id in %s" % [label, path])
			continue
		var id := str(entry["id"])
		if by_id.has(id):
			load_errors.append("Duplicate %s id: %s, in %s and %s" % [label.to_lower(), id, _files[label + id], path])
			continue
		by_id[id] = entry
		_files[label + id] = path
		added.append(id)
	return added


func _load_sources() -> void:
	for content_set in content_sets:
		_load_entries("%s/sources/%s.json" % [data_root, content_set["id"]], "sources", "Source", sources_by_id)


func _load_locations() -> void:
	var doc := _read_json(data_root + "/locations.json")
	for entry in doc.get("locations", []):
		if not (entry is Dictionary):
			continue
		var lid := str(entry.get("id", ""))
		if lid.is_empty():
			load_errors.append("Location entry missing id")
			continue
		if locations_by_id.has(lid):
			load_errors.append("Duplicate location id: %s" % lid)
			continue
		locations_by_id[lid] = entry
		locations_order.append(lid)


func _load_facts() -> void:
	for content_set in content_sets:
		var path := "%s/facts/%s.json" % [data_root, content_set["id"]]
		for fid in _load_entries(path, "facts", "Fact", facts_by_id):
			facts_order.append(fid)
			var zone := str(facts_by_id[fid].get("zone", ""))
			if zone != str(content_set.get("zone", "")):
				load_errors.append("Fact '%s' is in zone '%s', but %s is for zone '%s'" % [fid, zone, path, content_set.get("zone", "")])


func _load_routes() -> void:
	var doc := _read_json(data_root + "/routes.json")
	for entry in doc.get("routes", []):
		if not (entry is Dictionary):
			continue
		var rid := str(entry.get("id", ""))
		if rid.is_empty():
			load_errors.append("Route entry missing id")
			continue
		if routes_by_id.has(rid):
			load_errors.append("Duplicate route id: %s" % rid)
			continue
		routes_by_id[rid] = entry


func has_fact(fact_id: String) -> bool:
	return facts_by_id.has(fact_id)


func get_fact(fact_id: String) -> Dictionary:
	return facts_by_id.get(fact_id, {})


func get_all_facts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fid in facts_order:
		out.append(facts_by_id[fid])
	return out


func get_facts_by_zone(zone_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fid in facts_order:
		var f: Dictionary = facts_by_id[fid]
		if str(f.get("zone", "")) == zone_id:
			out.append(f)
	return out


func has_location(loc_id: String) -> bool:
	return locations_by_id.has(loc_id)


func get_location(loc_id: String) -> Dictionary:
	return locations_by_id.get(loc_id, {})


func get_all_locations() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lid in locations_order:
		out.append(locations_by_id[lid])
	return out


func get_route(route_id: String) -> Dictionary:
	return routes_by_id.get(route_id, {})


func get_source(source_id: String) -> Dictionary:
	return sources_by_id.get(source_id, {})


func get_sources_for_fact(fact_id: String) -> Array[Dictionary]:
	var f := get_fact(fact_id)
	var out: Array[Dictionary] = []
	for sid in f.get("source_ids", []):
		var src := get_source(str(sid))
		if not src.is_empty():
			out.append(src)
	return out


func vec3_from_array(arr: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if arr is Array and arr.size() >= 3:
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return fallback


## Extra arrival positions for a location, tried in order when its own is blocked.
func get_fallback_spawns(loc: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var listed: Variant = loc.get("fallback_spawns", [])
	if listed is Array:
		for entry in listed:
			if _is_position(entry):
				out.append(vec3_from_array(entry))
	return out


func _is_position(value: Variant) -> bool:
	return value is Array and value.size() == 3 and value.all(func(n: Variant) -> bool: return n is float or n is int)


func validate_all() -> Array[String]:
	var errors: Array[String] = load_errors.duplicate()
	var valid_evidence := ["documented", "estimate", "reconstruction", "disputed"]

	for fid in facts_order:
		var f: Dictionary = facts_by_id[fid]
		var zone := str(f.get("zone", ""))
		if not locations_by_id.has(zone):
			errors.append("Fact '%s' references unknown zone '%s'" % [fid, zone])
		if str(f.get("anchor_id", "")).is_empty():
			errors.append("Fact '%s' missing anchor_id" % fid)
		var ev := str(f.get("evidence", ""))
		if not (ev in valid_evidence):
			errors.append("Fact '%s' has invalid evidence tag '%s'" % [fid, ev])
		var sids: Array = f.get("source_ids", [])
		if sids.is_empty():
			errors.append("Fact '%s' has no source_ids" % fid)
		for sid in sids:
			if not sources_by_id.has(str(sid)):
				errors.append("Fact '%s' references unknown source '%s'" % [fid, str(sid)])
		for media_key in ["archival_image", "blueprint_diagram"]:
			var mpath := str(f.get(media_key, ""))
			if not mpath.is_empty() and not ResourceLoader.exists(mpath):
				errors.append("Fact '%s' missing media file '%s'" % [fid, mpath])

	for lid in locations_order:
		var loc: Dictionary = locations_by_id[lid]
		if str(loc.get("zone_type", "")) == "interior":
			var sp := str(loc.get("scene_path", ""))
			if sp.is_empty() or not ResourceLoader.exists(sp):
				errors.append("Interior location '%s' has missing scene_path '%s'" % [lid, sp])
			var back := str(loc.get("exit_return_zone", ""))
			if str(get_location(back).get("zone_type", "")) != "exterior":
				errors.append("Interior location '%s' needs an exterior exit_return_zone, got '%s'" % [lid, back])
		var spare: Variant = loc.get("fallback_spawns", [])
		if not (spare is Array and spare.all(_is_position)):
			errors.append("Location '%s' fallback_spawns must be a list of [x, y, z] positions" % lid)
		if str(loc.get("map_label", "")).is_empty():
			errors.append("Location '%s' has no map_label" % lid)

	for rid in routes_by_id.keys():
		var route: Dictionary = routes_by_id[rid]
		var stops: Array = route.get("stops", [])
		if stops.is_empty():
			errors.append("Route '%s' has no stops" % rid)
		for s in stops:
			var sfid := str(s.get("fact_id", ""))
			var sz := str(s.get("zone", ""))
			if not facts_by_id.has(sfid):
				errors.append("Route '%s' references unknown fact '%s'" % [rid, sfid])
			if not locations_by_id.has(sz):
				errors.append("Route '%s' references unknown zone '%s'" % [rid, sz])

	return errors
