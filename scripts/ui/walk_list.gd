class_name WalkList
extends KitMenu

## The guided walks of data/routes.json, one to a line: the title, then its length and how far
## the visitor has come. The description is each item's hint. Used by the title and the ship's menu.

signal chosen(route_id: String)

const WIDE := 700.0


## Fills the list again and returns the first item. Walks nobody has finished come first.
func refresh() -> KitItem:
	for old in get_children():
		remove_child(old)
		old.queue_free()
	for id: String in FactDatabase.routes_by_id:
		var route := FactDatabase.get_route(id)
		var found := Guide.found_on(id)
		var total: int = route["stops"].size()
		var words := str(route["description"])
		if found == total:
			words = "You have found every story on this walk. They are in the Captain’s Log."
		var item := add(route["title"], words, func() -> void:
			if found < total:
				chosen.emit(id))
		item.name = id
		item.custom_minimum_size.x = WIDE
		item.note = "%d stories" % total if found == 0 else "Complete" if found == total else "%d of %d stories" % [found, total]
		if id == GameState.active_route_id and found < total:
			item.note += " · now"
	return get_child(0) as KitItem


## Starts a walk, or carries on with the one in progress.
static func start(route_id: String, guide: Guide) -> void:
	guide.stop()
	if route_id != GameState.active_route_id:
		GameState.start_route(route_id)
