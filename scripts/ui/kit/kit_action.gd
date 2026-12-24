class_name KitAction
extends Button

## The one main action of a page: an engraved brass plate.

var hint: String
var _plate := Control.new()
var _light := 0.0


func _init(words: String = "", explained: String = "") -> void:
	text = words
	hint = explained
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var room := StyleBoxEmpty.new()
	room.content_margin_left = 44
	room.content_margin_right = 44
	room.content_margin_top = 15
	room.content_margin_bottom = 17
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, room)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for name: String in KitItem.COLORS:
		add_theme_color_override(name, Color(0.10, 0.065, 0.025))
	# Light caught on the lower lip of each cut letter.
	add_theme_color_override("font_shadow_color", Color(1.0, 0.92, 0.70, 0.45))
	add_theme_constant_override("shadow_offset_x", 0)
	add_theme_constant_override("shadow_offset_y", 1)
	pressed.connect(KitSound.brass)
	_plate.show_behind_parent = true
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_plate.draw.connect(_draw_plate)
	add_child(_plate)


func _ready() -> void:
	GameState.settings_changed.connect(_restyle)
	_restyle()
	custom_minimum_size.x = 260


func _restyle() -> void:
	KitType.apply(self, KitType.ITEM)


func _process(delta: float) -> void:
	_light = KitMotion.approach(_light, 1.0 if has_focus() else 0.0, delta)
	var tone := lerpf(0.80, 1.10, _light)
	_plate.self_modulate = Color(tone, tone, tone)


## The plate is cut in nine, so its edge and its engraved line keep their width.
func _draw_plate() -> void:
	var art := Kit.art("plate")
	var from := [0.0, 48.0, 720.0, 768.0]
	var down := [0.0, 48.0, 192.0, 240.0]
	var to := [-6.5, 9.5, size.x - 9.5, size.x + 6.5]
	var low := [-6.5, 9.5, size.y - 9.5, size.y + 6.5]
	for y in 3:
		for x in 3:
			_plate.draw_texture_rect_region(art, Rect2(to[x], low[y], to[x + 1] - to[x], low[y + 1] - low[y]),
				Rect2(from[x], down[y], from[x + 1] - from[x], down[y + 1] - down[y]))


func rule_rect() -> Rect2:
	return get_global_rect().grow_individual(0, 0, 0, 10)
