class_name KitFooter
extends HBoxContainer

## The line of key pictures at the foot of a page. `show_hints([[["ui_left", "ui_right"], "Adjust"], ...])`

var hints: Array = []


func _ready() -> void:
	add_theme_constant_override("separation", 40)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_hints(wanted: Array) -> void:
	if wanted == hints:
		return
	hints = wanted
	for old in get_children():
		remove_child(old)
		old.queue_free()
	for hint: Array in hints:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 8)
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for action: String in hint[0]:
			pair.add_child(KitKey.for_action(action))
		var words := KitText.new(hint[1], KitType.LABEL, "quiet")
		pair.add_child(words)
		add_child(pair)
