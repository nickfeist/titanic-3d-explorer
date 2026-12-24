class_name ClassComparison
extends RefCounted

## The comparison of the three classes, from data/classes.json: topics, each with rows, each
## with one entry for every class. An entry is "found", with a value, or "not_found". Both
## have a detail and source IDs. For "not_found", the sources are where we looked.
##
## Source IDs are those of FactDatabase. Sources that no story uses are listed in classes.json.

const PATH := "res://data/classes.json"
const CLASSES := {"first": "First class", "second": "Second class", "third": "Third class"}
const NOT_FOUND := "Not found"

static var _doc: Dictionary = {}


static func _data() -> Dictionary:
	if _doc.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_doc = parsed
		else:
			push_error("ClassComparison: cannot read %s" % PATH)
	return _doc


static func topics() -> Array:
	return _data().get("topics", [])


static func own_sources() -> Array:
	return _data().get("sources", [])


## Story ID -> the topic its link opens. A story may not have been written yet.
static func story_links() -> Dictionary:
	return _data().get("story_links", {})


## The topic that a story's link opens, or "" if it has no link.
static func topic_for_story(fact_id: String) -> String:
	return str(story_links().get(fact_id, "")) if FactDatabase.has_fact(fact_id) else ""


static func value_of(entry: Dictionary) -> String:
	return str(entry.get("value", "")) if entry.get("status", "") == "found" else NOT_FOUND


## A story's source comes first, so an entry here is ignored once a story lists the same ID.
static func source(id: String) -> Dictionary:
	if not FactDatabase.get_source(id).is_empty():
		return FactDatabase.get_source(id)
	for entry: Dictionary in own_sources():
		if entry.get("id", "") == id:
			return entry
	return {}


## The sources of one topic, in the order in which they are first cited.
static func source_ids(topic: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in topic.get("rows", []):
		for class_id: String in CLASSES:
			for id: Variant in row["entries"][class_id].get("source_ids", []):
				if str(id) not in out:
					out.append(str(id))
	return out


## Everything wrong with the file, for the tests.
static func check() -> Array[String]:
	var errors: Array[String] = []
	var topic_ids := []
	for topic: Dictionary in topics():
		topic_ids.append(topic.get("id", ""))
		if topic.get("title", "") == "" or topic.get("intro", "") == "" or topic.get("rows", []).is_empty():
			errors.append("%s is incomplete" % topic.get("id", "A topic"))
		for row: Dictionary in topic.get("rows", []):
			var name := "%s, %s" % [topic.get("id", ""), row.get("title", "")]
			if row.get("title", "") == "" or row.get("basis", "") == "" or row.get("entries", {}).keys() != CLASSES.keys():
				errors.append("%s needs a title, a basis and all three classes" % name)
				continue
			for class_id: String in CLASSES:
				var entry: Dictionary = row["entries"][class_id]
				var status := str(entry.get("status", ""))
				if status not in ["found", "not_found"] or (status == "found") != (str(entry.get("value", "")) != "") or entry.get("detail", "") == "":
					errors.append("%s, %s: a found entry has a value, a missing one has none, and both have a detail" % [name, class_id])
				if entry.get("source_ids", []).is_empty():
					errors.append("%s, %s has no source" % [name, class_id])
		for id in source_ids(topic):
			var cited := source(id)
			if cited.is_empty() or not str(cited.get("url", "")).begins_with("https://") or cited.get("title", "") == "" or cited.get("reference", "") == "":
				errors.append("%s cites the unknown or incomplete source '%s'" % [topic["id"], id])
	for fact_id: String in story_links():
		if story_links()[fact_id] not in topic_ids:
			errors.append("%s links to the unknown topic '%s'" % [fact_id, story_links()[fact_id]])
	for own: Dictionary in own_sources():
		var shared := FactDatabase.get_source(str(own["id"]))
		if not shared.is_empty() and shared["url"] != own["url"]:
			errors.append("Source '%s' has another address in data/sources" % own["id"])
		if not topics().any(func(t: Dictionary) -> bool: return str(own["id"]) in source_ids(t)):
			errors.append("Source '%s' is never cited" % own["id"])
	return errors
