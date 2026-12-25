class_name KeyLine
extends HBoxContainer

## Key pictures and what they do. `keys` holds input actions (String) or fixed keys (int).

var keys: Array = []
var label: DisplayText


func _init(wanted: Array = [], words: String = "", style: int = KitType.READING, role: String = "text", most: float = 0.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)
	label = DisplayText.new(words, style, role, most)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(label)
	show_keys(wanted)
	sort_children.connect(queue_redraw)


## The keys have the same halo as the words.
func _draw() -> void:
	if Kit.color(self, "text") == Kit.ON_PAPER["text"]:
		return
	for key in get_children():
		if key is KitKey and key.visible:
			var halo := StyleBoxFlat.new()
			halo.bg_color = Color(DisplayText.HALO, 0.5)
			halo.set_corner_radius_all(6)
			halo.shadow_color = Color(DisplayText.HALO, 0.35)
			halo.shadow_size = 16
			draw_style_box(halo, key.get_rect())


func show_keys(wanted: Array) -> void:
	if wanted == keys:
		return
	keys = wanted
	for old in get_children():
		if old is KitKey:
			remove_child(old)
			old.queue_free()
	for i in keys.size():
		var picture := KitKey.for_key(keys[i]) if keys[i] is int else KitKey.for_action(keys[i])
		add_child(picture)
		move_child(picture, i)


func write(wanted: Array, words: String) -> void:
	show_keys(wanted)
	label.write(words)


## False if the device in use has none of these keys.
func has_keys() -> bool:
	return get_children().any(func(c: Node) -> bool: return c is KitKey and c.visible)
