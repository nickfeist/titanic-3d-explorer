class_name SaveList
extends KitMenu

## The visitor's saved games, one to a line: the place, then when it was saved. Used by the
## title to load, and by the ship's menu to save and to load.

signal chosen(slot: int)

const WIDE := 700.0
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]


## Fills the list again. Returns the item to start on: the first empty slot to save in, or
## the newest game to load. Only games that can be read can be loaded.
func refresh(saving: bool) -> KitItem:
	for old in get_children():
		remove_child(old)
		old.queue_free()
	var start: KitItem = null
	var newest := -1.0
	for slot in range(1, GameState.SLOTS + 1):
		var game := GameState.read_slot(slot)
		var item := add("%d.  Empty" % slot, "Save your game here." if saving else "Nothing has been saved here.", func() -> void:
			if saving or not game.is_empty():
				chosen.emit(slot))
		item.name = "slot_%d" % slot
		item.custom_minimum_size.x = WIDE
		if not game.is_empty():
			var saved_at := float(game.get("saved_at", 0))
			item.note = _day(saved_at, false)
			item.text = _fitted("%d.  %s" % [slot, place_of(game)], WIDE - item.note_width() - 50.0)
			item.hint = _describe(game, saved_at)
			if not saving and saved_at > newest:
				newest = saved_at
				start = item
		elif GameState.is_slot_used(slot):
			item.text = "%d.  Damaged" % slot
			item.hint = "This saved game cannot be read." + (" You can save over it." if saving else "")
		elif saving and start == null:
			start = item
	return start if start != null else get_child(0) as KitItem


## The hint holds the whole name.
static func _fitted(words: String, room: float) -> String:
	if KitType.width(KitType.ITEM, words) <= room:
		return words
	while words.length() > 1 and KitType.width(KitType.ITEM, words + "…") > room:
		words = words.left(-1).strip_edges()
	return words + "…"


static func place_of(game: Dictionary) -> String:
	return str(FactDatabase.get_location(str(game.get("last_safe_waypoint", ""))).get("name", "Boat Deck"))


static func _describe(game: Dictionary, saved_at: float) -> String:
	var stories: Variant = game.get("discovered_facts", [])
	var found: int = stories.filter(func(id: Variant) -> bool: return FactDatabase.has_fact(str(id))).size() if stories is Array else 0
	return "%s. %s, %d of %d stories found. Saved on %s." % [place_of(game), "Night" if game.get("is_night", false) else "Afternoon", found, FactDatabase.get_all_facts().size(), _day(saved_at, true)]


## In the visitor's own time zone.
static func _day(unix: float, whole: bool) -> String:
	var at := Time.get_datetime_dict_from_unix_time(int(unix) + int(Time.get_time_zone_from_system()["bias"]) * 60)
	var month: String = MONTHS[at["month"] - 1]
	if whole:
		return "%d %s %d at %d:%02d" % [at["day"], month, at["year"], at["hour"], at["minute"]]
	return "%d %s, %d:%02d" % [at["day"], month.left(3), at["hour"], at["minute"]]
