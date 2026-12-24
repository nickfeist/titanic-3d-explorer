class_name GuidePointer
extends PanelContainer

## Points the way at the top of the view: an arrow, the same direction in words, and the
## distance. The arrow is pale with a dark edge on a dark plate, so nothing depends on colour.
## With reduced motion it turns only in eighths, and stays put until the way really changes.

const WORDS: Array[String] = ["Ahead", "Ahead, to the right", "To the right", "Behind, to the right",
	"Behind you", "Behind, to the left", "To the left", "Ahead, to the left"]
const STEP := TAU / 8.0
## How far past the edge of its eighth the way must be before the words and still arrow change.
const HOLD := deg_to_rad(8.0)

var _arrow: Arrow
var _where: Label
var _what: Label
var _eighth := 0


class Arrow extends Control:
	const SHAPE: Array[Vector2] = [Vector2(0, -0.92), Vector2(0.62, 0.0), Vector2(0.24, 0.0), Vector2(0.24, 0.86), Vector2(-0.24, 0.86), Vector2(-0.24, 0.0), Vector2(-0.62, 0.0)]
	var angle := 0.0:
		set(value):
			if not is_equal_approx(value, angle):
				angle = value
				queue_redraw()

	func _draw() -> void:
		var points := PackedVector2Array()
		for p in SHAPE:
			points.append(size * 0.5 + p.rotated(angle) * minf(size.x, size.y) * 0.5)
		# Head and shaft apart: at some angles the whole outline cannot be filled, and it vanished.
		draw_colored_polygon(PackedVector2Array([points[0], points[1], points[6]]), Color("fff6e6"))
		draw_colored_polygon(points.slice(2, 6), Color("fff6e6"))
		points.append(points[0])
		draw_polyline(points, Color("04111d"), 2.0, true)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(Color("071527e6"), Color("d6b473"), 2, 1, 10))
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = 36
	offset_bottom = 36
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	_arrow = Arrow.new()
	row.add_child(_arrow)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	_where = Label.new()
	_where.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	words.add_child(_where)
	_what = Label.new()
	_what.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
	words.add_child(_what)
	refresh_fonts()


func refresh_fonts() -> void:
	_where.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(18))
	_what.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))
	# Wide enough for the longest words, so the plate keeps its size as the visitor turns.
	var font := _where.get_theme_font("font")
	for words in WORDS:
		_where.custom_minimum_size.x = maxf(font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, EdwardianTheme.scaled_font(18)).x, 0.0 if words == WORDS[0] else _where.custom_minimum_size.x)
	_arrow.custom_minimum_size = Vector2.ONE * EdwardianTheme.scaled_font(18) * 2.6


## `to` is what Guide.pointer() gives. `metres` is the distance left in this step.
func point(head: Node3D, to: Dictionary, metres: float) -> void:
	var way := head.global_basis.orthonormalized().inverse() * ((to["at"] as Vector3) - head.global_position)
	# Straight up or down has no side to turn to.
	var angle := atan2(way.x, -way.z) if Vector2(way.x, way.z).length() > 0.3 else 0.0
	if absf(angle_difference(_eighth * STEP, angle)) > STEP * 0.5 + HOLD:
		_eighth = posmod(roundi(angle / STEP), 8)
	_arrow.angle = _eighth * STEP if GameState.is_reduced_motion() else angle
	_where.text = WORDS[_eighth]
	_what.text = to["text"] if to["aim"] else ("About %d m" % (roundi(metres / 5.0) * 5) if metres >= 7.5 else "A few steps")
