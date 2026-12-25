class_name KitMenu
extends VBoxContainer

## A list of KitItems. The page's focus rule slides along it.
##   menu.add("Quit", "Your progress is saved.", _on_quit)


func _init() -> void:
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add(words: String, hint: String, action: Callable) -> KitItem:
	var item := KitItem.new(words, hint)
	item.pressed.connect(action)
	add_child(item)
	return item
