class_name RecallSheet
extends VBoxContainer

## Every key, for as long as the visitor asks. The place and the count stand on the title card.

const WALKING := [
	[["move_forward", "move_left", "move_back", "move_right"], "Walk"],
	[["sprint"], "Walk faster"],
	[["look_left", "look_right", "look_up", "look_down"], "Look, or move the mouse"],
	[["interact"], "Use what you look at"],
	[["toggle_map"], "Chart and guided walks"],
	[["toggle_log"], "Captain’s Log"],
	[["toggle_orbit"], "The whole ship"],
	[["toggle_night"], "Day or night"],
	[["pointer"], "Pointer on or off"],
	[["where_am_i"], "Where you are"],
	[["pause_cancel"], "Ship’s menu"],
]
const ORBITING := [
	[["look_left", "look_right", "look_up", "look_down"], "Turn the ship, or drag it"],
	[["chart_in", "chart_out"], "Nearer and farther"],
	[["toggle_orbit"], "Go back on board"],
	[["toggle_map"], "Chart and guided walks"],
	[["toggle_log"], "Captain’s Log"],
	[["toggle_night"], "Day or night"],
	[["pause_cancel"], "Back"],
]
const KEYS_WIDE := 178.0

var _built := []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BOTH
	offset_left = -Kit.MARGIN
	offset_right = -Kit.MARGIN
	add_theme_constant_override("separation", 10)
	visible = false
	modulate.a = 0.0


func step(delta: float, wanted: bool, orbiting: bool) -> void:
	var rows: Array = ORBITING if orbiting else WALKING
	if wanted and rows != _built:
		_built = rows
		for old in get_children():
			remove_child(old)
			old.queue_free()
		add_child(SoftShade.new(SoftShade.WHOLE, Vector2.ONE, 0.82))
		for row: Array in rows:
			var line := HBoxContainer.new()
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_theme_constant_override("separation", 20)
			var keys := HBoxContainer.new()
			keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
			keys.alignment = BoxContainer.ALIGNMENT_END
			keys.add_theme_constant_override("separation", 5)
			for key: Variant in row[0]:
				keys.add_child(KitKey.for_key(key) if key is int else KitKey.for_action(key))
			line.add_child(keys)
			line.add_child(DisplayText.new(row[1], KitType.READING))
			add_child(line)
	for line in get_children():
		if line is HBoxContainer:
			(line.get_child(0) as Control).custom_minimum_size.x = KEYS_WIDE * Kit.text_scale()
			# A controller has no picture for some of them yet.
			line.visible = line.get_child(0).get_children().any(func(k: Node) -> bool: return k.visible)
	PlaceCard.fade_step(self, wanted, delta)
