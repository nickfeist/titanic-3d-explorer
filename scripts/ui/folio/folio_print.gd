class_name FolioPrint
extends Control

## One picture as a print on the page: cream border, soft shadow, photo corners. The words
## that say what it is stand on the lower border.

signal pressed()
signal refitted()  ## The print has another size, so its caption belongs elsewhere.

const BORDER := 14.0
const PRINT := Color(0.985, 0.968, 0.925)
const CORNER := Color(0.165, 0.150, 0.150)

var picture := TextureRect.new()
var badge: FolioText
var _corners := Control.new()
var _shape := Vector2(4, 3)
var _frame := Rect2()


func _init() -> void:
	badge = FolioText.new("", KitType.LABEL, "text")
	badge.autowrap_mode = TextServer.AUTOWRAP_OFF
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corners.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corners.draw.connect(func() -> void: draw_corners(_corners, _frame))
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(picture)
	add_child(badge)
	add_child(_corners)
	resized.connect(refit)


func _ready() -> void:
	GameState.settings_changed.connect(refit)


## The print itself, without the room around it.
func frame() -> Rect2:
	return _frame


func show_picture(texture: Texture2D, words: String) -> void:
	badge.text = words
	picture.texture = texture
	if texture != null:
		_shape = texture.get_size()
		KitMotion.arrive(picture)
	refit()


func refit() -> void:
	var foot := KitType.height(KitType.LABEL) + 18.0
	var room := size - Vector2(BORDER * 2.0 + 16.0, BORDER + foot + 22.0)
	if room.x < 10.0 or room.y < 10.0:
		return
	var shown := (_shape * minf(room.x / _shape.x, room.y / _shape.y)).floor()
	# A narrow picture still has a border wide enough for its words.
	var wide := maxf(shown.x + BORDER * 2.0, KitType.width(KitType.LABEL, badge.text) + 40.0)
	_frame = Rect2(((size.x - wide) / 2.0), 6.0, wide, shown.y + BORDER + foot)
	picture.position = Vector2(_frame.get_center().x - shown.x / 2.0, _frame.position.y + BORDER).floor()
	picture.size = shown
	badge.position = Vector2(_frame.position.x, _frame.end.y - foot)
	badge.size = Vector2(wide, foot)
	_corners.size = size
	queue_redraw()
	_corners.queue_redraw()
	refitted.emit()


func _draw() -> void:
	draw_print(self, _frame)
	draw_rect(Rect2(picture.position, picture.size), Color(0.78, 0.74, 0.66))
	if picture.texture == null:
		var wide := minf(384.0, picture.size.x * 0.7)
		draw_texture_rect(Kit.art("ornament"), Rect2(picture.position + (picture.size - Vector2(wide, wide / 9.6)) / 2.0, Vector2(wide, wide / 9.6)), false, Color(Kit.ON_PAPER["brass"], 0.8))


static func draw_print(on: Control, at: Rect2) -> void:
	for i in 8:
		on.draw_rect(at.grow_individual(i * 1.1 - 2.0, -4.0, i * 1.1 - 2.0, i * 1.1), Color(0.16, 0.10, 0.04, 0.045))
	on.draw_rect(at, PRINT)
	on.draw_rect(at.grow(-0.5), Color(0.45, 0.38, 0.28, 0.55), false, 1.0)


## Four slips of dark paper that hold a print, or wait for one.
static func draw_corners(on: Control, at: Rect2, faint: float = 1.0) -> void:
	var long := clampf(at.size.x * 0.095, 30.0, 52.0)
	for corner in 4:
		var side := Vector2(1 if corner % 2 == 0 else -1, 1 if corner < 2 else -1)
		var tip := at.get_center() - (at.size / 2.0 + Vector2(5, 5)) * side
		var across := tip + Vector2(long * side.x, 0)
		var down := tip + Vector2(0, long * side.y)
		on.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, 2), across + Vector2(0, 3), down + Vector2(1, 3)]), Color(0.1, 0.06, 0.02, 0.22 * faint))
		on.draw_colored_polygon(PackedVector2Array([tip, across, down]), Color(CORNER, faint))
		on.draw_polyline(PackedVector2Array([across, down]), Color(0.62, 0.55, 0.45, 0.8 * faint), 1.2, true)
		on.draw_polyline(PackedVector2Array([across - Vector2(9 * side.x, 0) + Vector2(0, 3 * side.y), down - Vector2(0, 9 * side.y) + Vector2(3 * side.x, 0)]), Color(0.62, 0.55, 0.45, 0.35 * faint), 1.0, true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _frame.has_point(event.position):
		pressed.emit()
