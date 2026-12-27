extends Node

## Central persistent state for RMS Titanic 3D Explorer.
## Handles versioned atomic saves (write .tmp -> validate -> backup .bak -> rename),
## corrupt save recovery, retired ID filtering, discovery deduplication, and settings.

const SAVE_VERSION: int = 1
## Games the visitor saves by hand. Continue uses `save_path`, which is written all the time.
const SLOTS: int = 5
const DEFAULT_SAVE_PATH: String = "user://titanic_explorer_save.json"

signal discovery_added(fact_id: String)
signal progress_reset() ## Also when a saved game takes the place of the present one.
signal lighting_changed(is_night: bool)
signal zone_changed(zone_id: String)
signal route_changed(route_id: String, stop_index: int)
signal settings_changed()
signal caption_posted(text: String, duration: float)

var save_path: String = _starting_save_path()

# Progress state
var discovered_facts: Array[String] = []
var completed_interactions: Array[String] = []
var active_route_id: String = ""
var active_route_stop: int = 0
var current_zone_id: String = "boat_deck"
var last_safe_waypoint: String = "boat_deck"
var is_night: bool = false
var has_completed_welcome: bool = false

# Comfort, accessibility & audio preferences (preserved across progress resets!)
var settings: Dictionary = {}


## Test and capture scripts, and any game run from a linked git worktree, get their own
## file, named after the project folder. Packaged games and the main checkout keep the default.
static func _starting_save_path() -> String:
	var args := OS.get_cmdline_args()
	var in_worktree := FileAccess.file_exists("res://.git") # A folder in the main checkout.
	if OS.has_feature("template") or not (in_worktree or "--script" in args or "-s" in args):
		return DEFAULT_SAVE_PATH
	var folder := ProjectSettings.globalize_path("res://").md5_text().left(8)
	return DEFAULT_SAVE_PATH.trim_suffix(".json") + "_%s.json" % folder


func _ready() -> void:
	settings = _default_settings()
	load_state()


func _default_settings() -> Dictionary:
	return {
		"mouse_sensitivity": 0.0024,
		"keyboard_look_speed": 90.0, # degrees a second
		"invert_y": false,
		"head_bob": true,
		"reduced_motion": false,
		"captions": true,
		"guide_path": true,
		"hints_always": false,
		"hints_seen": [], # Keys already taught, by the IDs in hint_line.gd
		"marker_mode": "subtle", # "subtle" | "high_contrast" | "hidden"
		"text_scale": 1.0,       # 0.9 | 1.0 | 1.15 | 1.3
		"master_volume": 0.85,
		"ambient_volume": 0.75,
		"sfx_volume": 0.85,
		"ui_volume": 0.70,
		"graphics_quality": 2,   # GraphicsQuality.HIGH, the level it is designed for
		"resolution": 0.0,       # GraphicsQuality.RESOLUTION; 0 is the level's own
		"output_height": 0,      # GraphicsQuality.OUTPUT; 0 is automatic (caps very large screens)
		"screen_shape": "",      # GraphicsQuality.SHAPE; "" is the whole window
		"upscaling": "metalfx",  # "plain" | "metalfx"
		"full_screen": null,     # Not chosen yet
		"keys": {},              # KeyBindings: only the changed ones
	}


func get_setting(key: String, fallback: Variant = null) -> Variant:
	return settings.get(key, fallback)


func set_setting(key: String, value: Variant, persist: bool = true) -> void:
	settings[key] = value
	if key == "reduced_motion" and bool(value):
		settings["head_bob"] = false
	settings_changed.emit()
	if persist:
		save_state()


func is_head_bob_enabled() -> bool:
	return bool(settings.get("head_bob", true)) and not bool(settings.get("reduced_motion", false))


func is_reduced_motion() -> bool:
	return bool(settings.get("reduced_motion", false))


func set_night(night: bool, persist: bool = true) -> void:
	if is_night == night:
		return
	is_night = night
	lighting_changed.emit(is_night)
	if persist:
		save_state()


func toggle_night() -> void:
	set_night(not is_night)


func set_zone(zone_id: String) -> void:
	if zone_id.is_empty():
		return
	current_zone_id = zone_id
	if FactDatabase.has_location(zone_id):
		last_safe_waypoint = zone_id
	zone_changed.emit(zone_id)


func mark_fact_discovered(fact_id: String) -> bool:
	if fact_id.is_empty():
		return false
	if not FactDatabase.has_fact(fact_id):
		return false
	if fact_id in discovered_facts:
		return false
	discovered_facts.append(fact_id)
	_advance_route_if_matching(fact_id)
	discovery_added.emit(fact_id)
	save_state()
	return true


func is_fact_discovered(fact_id: String) -> bool:
	return fact_id in discovered_facts


func mark_interaction_completed(interaction_id: String) -> void:
	if interaction_id.is_empty():
		return
	if not (interaction_id in completed_interactions):
		completed_interactions.append(interaction_id)
		save_state()


func get_known_discovered_ids() -> Array[String]:
	var known: Array[String] = []
	for fid in discovered_facts:
		if FactDatabase.has_fact(fid) and not (fid in known):
			known.append(fid)
	return known


func get_discovery_count() -> int:
	return get_known_discovered_ids().size()


func get_zone_discovery_counts(zone_id: String) -> Vector2i:
	var zone_facts := FactDatabase.get_facts_by_zone(zone_id)
	var found := 0
	for f in zone_facts:
		if is_fact_discovered(str(f.get("id", ""))):
			found += 1
	return Vector2i(found, zone_facts.size())


func start_route(route_id: String) -> void:
	var route := FactDatabase.get_route(route_id)
	if route.is_empty():
		return
	active_route_id = route_id
	active_route_stop = 0
	var stops: Array = route.get("stops", [])
	while active_route_stop < stops.size():
		var fid := str(stops[active_route_stop].get("fact_id", ""))
		if not is_fact_discovered(fid):
			break
		active_route_stop += 1
	route_changed.emit(active_route_id, active_route_stop)
	save_state()


func clear_route() -> void:
	active_route_id = ""
	active_route_stop = 0
	route_changed.emit("", 0)
	save_state()


func get_current_route_stop() -> Dictionary:
	if active_route_id.is_empty():
		return {}
	var route := FactDatabase.get_route(active_route_id)
	var stops: Array = route.get("stops", [])
	if active_route_stop >= 0 and active_route_stop < stops.size():
		return stops[active_route_stop]
	return {}


func _advance_route_if_matching(fact_id: String) -> void:
	if active_route_id.is_empty():
		return
	var route := FactDatabase.get_route(active_route_id)
	var stops: Array = route.get("stops", [])
	while active_route_stop < stops.size():
		var stop_fid := str(stops[active_route_stop].get("fact_id", ""))
		if stop_fid == fact_id or is_fact_discovered(stop_fid):
			active_route_stop += 1
		else:
			break
	route_changed.emit(active_route_id, active_route_stop)


func post_caption(text: String, duration: float = 3.5) -> void:
	if not bool(settings.get("captions", true)):
		return
	caption_posted.emit(text, duration)


func reset_progress() -> void:
	## Clears discovery & route progress while preserving accessibility/audio preferences.
	discovered_facts.clear()
	completed_interactions.clear()
	active_route_id = ""
	active_route_stop = 0
	last_safe_waypoint = "boat_deck"
	progress_reset.emit()
	route_changed.emit("", 0)
	save_state()


## Back to the first afternoon on the Boat Deck. Settings and saved games are kept.
func start_new_game() -> void:
	has_completed_welcome = false
	set_night(false, false)
	reset_progress()


# --- Saved games ---

func slot_path(slot: int) -> String:
	return save_path.trim_suffix(".json") + "_slot_%d.json" % slot


func is_slot_used(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot)) or FileAccess.file_exists(slot_path(slot) + ".bak")


## What the slot holds, or empty if there is nothing in it that can be read.
func read_slot(slot: int) -> Dictionary:
	return _read_save(slot_path(slot))


func has_saved_games() -> bool:
	return range(1, SLOTS + 1).any(is_slot_used)


## `spot` is where the visitor stands, from InteriorManager.current_spot(). Settings belong to
## the visitor and not to one game, so they stay out of the slot.
func save_to_slot(slot: int, spot: Dictionary) -> bool:
	var data := to_save_dict()
	data.erase("settings")
	data["saved_at"] = int(Time.get_unix_time_from_system())
	data["spot"] = spot
	return _write_save(slot_path(slot), data)


## Puts the slot's progress in place of the present one. False, with nothing changed, if it
## cannot be read. The caller takes the visitor there.
func load_from_slot(slot: int) -> bool:
	var data := read_slot(slot)
	if data.is_empty():
		return false
	data["settings"] = settings.duplicate(true)
	_apply_loaded_dict(data)
	progress_reset.emit()
	return save_state()


func to_save_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"discovered_facts": get_known_discovered_ids(),
		"completed_interactions": completed_interactions.duplicate(),
		"active_route_id": active_route_id,
		"active_route_stop": active_route_stop,
		"last_safe_waypoint": last_safe_waypoint,
		"is_night": is_night,
		"has_completed_welcome": has_completed_welcome,
		"settings": settings.duplicate(true),
	}


func save_state(target_path: String = "") -> bool:
	return _write_save(save_path if target_path.is_empty() else target_path, to_save_dict())


func _write_save(path: String, data: Dictionary) -> bool:
	var tmp_path := path + ".tmp"
	var bak_path := path + ".bak"
	var payload := JSON.stringify(data, "\t")

	# 1. Write temporary file
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_error("GameState: Failed to open temp save file: %s" % tmp_path)
		return false
	f.store_string(payload)
	f.flush()
	f.close()

	# 2. Validate temp file round-trip before touching active save
	var check_text := FileAccess.get_file_as_string(tmp_path)
	var parsed: Variant = JSON.parse_string(check_text)
	if not (parsed is Dictionary) or int(parsed.get("version", -1)) != SAVE_VERSION:
		push_error("GameState: Temp save validation failed for %s" % tmp_path)
		return false

	# 3. Backup existing valid save if present
	if FileAccess.file_exists(path):
		var old_bytes := FileAccess.get_file_as_bytes(path)
		if old_bytes.size() > 0:
			var bf := FileAccess.open(bak_path, FileAccess.WRITE)
			if bf != null:
				bf.store_buffer(old_bytes)
				bf.flush()
				bf.close()

	# 4. Atomic rename into place
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_dst := ProjectSettings.globalize_path(path)
	var err := DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		# Fallback overwrite if cross-device rename fails
		var wf := FileAccess.open(path, FileAccess.WRITE)
		if wf == null:
			push_error("GameState: Failed atomic rename (%d) and fallback write." % err)
			return false
		wf.store_string(payload)
		wf.flush()
		wf.close()
		DirAccess.remove_absolute(abs_tmp)
	return true


func load_state(target_path: String = "") -> bool:
	var data := _read_save(save_path if target_path.is_empty() else target_path)
	if data.is_empty():
		# Fresh start or corrupt file with no usable backup
		settings = _default_settings()
		discovered_facts.clear()
		completed_interactions.clear()
		active_route_id = ""
		active_route_stop = 0
		last_safe_waypoint = "boat_deck"
		is_night = false
		has_completed_welcome = false
		return false

	_apply_loaded_dict(data)
	return true


## The save at `path`, its backup if that is damaged, or empty.
func _read_save(path: String) -> Dictionary:
	var bak_path := path + ".bak"
	var data := _try_read_save_dict(path)
	if data.is_empty() and FileAccess.file_exists(bak_path):
		push_warning("GameState: Primary save unreadable, falling back to backup %s" % bak_path)
		data = _try_read_save_dict(bak_path)
	return data


func _try_read_save_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var raw := FileAccess.get_file_as_string(path)
	if raw.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		return parsed
	return {}


func _apply_loaded_dict(data: Dictionary) -> void:
	# Migrate older save schema versions gracefully (version 0 -> version 1)
	var ver := int(data.get("version", 0))
	if ver < 1:
		# Legacy format might store facts under "facts"
		if data.has("facts") and not data.has("discovered_facts"):
			data["discovered_facts"] = data["facts"]

	# Filter retired or duplicate fact IDs against FactDatabase
	discovered_facts.clear()
	var raw_facts: Variant = data.get("discovered_facts", [])
	if raw_facts is Array:
		for item in raw_facts:
			var fid := str(item)
			if FactDatabase.has_fact(fid) and not (fid in discovered_facts):
				discovered_facts.append(fid)

	completed_interactions.clear()
	var raw_ints: Variant = data.get("completed_interactions", [])
	if raw_ints is Array:
		for item in raw_ints:
			var iid := str(item)
			if not iid.is_empty() and not (iid in completed_interactions):
				completed_interactions.append(iid)

	var rid := str(data.get("active_route_id", ""))
	if not rid.is_empty() and not FactDatabase.get_route(rid).is_empty():
		active_route_id = rid
		active_route_stop = max(0, int(data.get("active_route_stop", 0)))
		_advance_route_if_matching("") # Past any stop already found.
	else:
		active_route_id = ""
		active_route_stop = 0

	var wp := str(data.get("last_safe_waypoint", "boat_deck"))
	last_safe_waypoint = wp if FactDatabase.has_location(wp) else "boat_deck"
	is_night = bool(data.get("is_night", false))
	has_completed_welcome = bool(data.get("has_completed_welcome", false))

	settings = _default_settings()
	var loaded_settings: Variant = data.get("settings", {})
	if loaded_settings is Dictionary:
		for k in settings.keys():
			if loaded_settings.has(k):
				settings[k] = loaded_settings[k]

	settings_changed.emit()
	lighting_changed.emit(is_night)
	route_changed.emit(active_route_id, active_route_stop)
