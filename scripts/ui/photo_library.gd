class_name PhotoLibrary
extends RefCounted

## The period photographs shown in the dossiers. data/photographs.json is the only file that
## links pictures to stories. A picture may name a story that has not been written yet.

const PATH := "res://data/photographs.json"
const FOLDER := "res://assets/media/photographs/"
## What each ship value says on the picture.
const BADGES := {
	"titanic": "Photograph of Titanic",
	"olympic": "Photograph of Olympic",
	"both": "Photograph of Titanic and Olympic",
	"uncertain": "Photograph, ship uncertain",
	"other": "Period photograph, not the ship",
}
const DRAWING_BADGE := "Modern drawing"
const TEXT_FIELDS := ["id", "file", "zone", "ship", "identification", "photographer", "date", "caption", "alt", "archive", "rights", "page"]

static var _photos: Array[Dictionary] = []
static var _loaded := false


static func all() -> Array[Dictionary]:
	if not _loaded:
		_loaded = true
		var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if doc is Dictionary and doc.get("photographs") is Array:
			for entry: Variant in doc["photographs"]:
				if entry is Dictionary:
					_photos.append(entry)
		else:
			push_error("PhotoLibrary: cannot read %s" % PATH)
	return _photos


## Pictures for a story, in file order.
static func for_fact(fact_id: String) -> Array[Dictionary]:
	return all().filter(func(p: Dictionary) -> bool: return fact_id in p.get("fact_ids", []))


static func for_zone(zone_id: String) -> Array[Dictionary]:
	return all().filter(func(p: Dictionary) -> bool: return p.get("zone", "") == zone_id)


static func path_of(photo: Dictionary) -> String:
	return FOLDER + str(photo.get("file", ""))


## Everything wrong with the file, as {"errors": [...], "pending": [...]}. "pending" lists
## links to stories that do not exist yet.
static func check() -> Dictionary:
	var errors: Array[String] = []
	var pending: Array[String] = []
	var seen := {}
	if all().is_empty():
		errors.append("no photographs")
	for photo in all():
		var id := str(photo.get("id", ""))
		if seen.has(id):
			errors.append("%s: duplicate id" % id)
		seen[id] = true
		for field: String in TEXT_FIELDS:
			if not (photo.get(field) is String) or str(photo[field]).strip_edges().is_empty():
				errors.append("%s: no %s" % [id, field])
		if not BADGES.has(photo.get("ship", "")):
			errors.append("%s: unknown ship" % id)
		if not FactDatabase.has_location(str(photo.get("zone", ""))):
			errors.append("%s: unknown zone" % id)
		if not str(photo.get("page", "")).begins_with("https://"):
			errors.append("%s: page is not a link" % id)
		if not ResourceLoader.exists(path_of(photo)):
			errors.append("%s: no picture at %s" % [id, path_of(photo)])
		var facts: Variant = photo.get("fact_ids")
		if not (facts is Array) or facts.is_empty():
			errors.append("%s: no stories" % id)
			continue
		for fact: Variant in facts:
			if not FactDatabase.has_fact(str(fact)):
				pending.append("%s -> %s" % [id, fact])
	return {"errors": errors, "pending": pending}
