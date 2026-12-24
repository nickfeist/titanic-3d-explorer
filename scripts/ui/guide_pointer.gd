class_name GuidePointer
extends HBoxContainer

## Points the way at the top of the view: a compass needle in a graduated ring, the same
## direction in words, and the distance. The needle is pale with a dark edge, so nothing
## depends on colour. With reduced motion it turns only in eighths, and stays put until the
## way really changes.

const WORDS: Array[String] = ["Ahead", "Ahead, to the right", "To the right", "Behind, to the right",
	"Behind you", "Behind, to the left", "To the left", "Ahead, to the left"]
const STEP := TAU / 8.0
## How far past the edge of its eighth the way must be before the words and still arrow change.
const HOLD := deg_to_rad(8.0)

var _arrow := Arrow.new()
var _where := DisplayText.new("", KitType.ITEM, "text")
var _what := DisplayText.new("", KitType.LABEL, "quiet")
var _eighth := 0


class Arrow extends Control:
	const SHAPE: Array[Vector2] = [Vector2(0, -0.90), Vector2(0.24, 0.10), Vector2(0, 0.60), Vector2(-0.24, 0.10)]
	## Two faces, as on an engraved compass card. Each is a triangle, which can be filled at any angle.
	const FACES := [[0, 1, 2], [0, 2, 3]]
	var angle := 0.0:
		set(value):
			if not is_equal_approx(value, angle):
				angle = value
				queue_redraw()

	func _draw() -> void:
		var middle := size * 0.5
		var ring := minf(size.x, size.y) * 0.5 - 2.0
		var brass: Color = Kit.ON_PICTURE["brass"]
		var dark := Color(0.02, 0.04, 0.08, 0.8)
		draw_arc(middle, ring, 0.0, TAU, 64, dark, 3.5, true)
		draw_arc(middle, ring, 0.0, TAU, 64, brass, 1.5, true)
		for i in 24:
			var way := Vector2.UP.rotated(i * TAU / 24.0)
			draw_line(middle + way * ring, middle + way * ring * (0.80 if i % 6 == 0 else (0.86 if i % 3 == 0 else 0.92)), brass, 1.5, true)
		var points: Array[Vector2] = []
		for p in SHAPE:
			points.append(middle + p.rotated(angle) * ring)
		draw_polyline(PackedVector2Array(points + [points[0], points[1]]), dark, 5.0, true)
		for i in FACES.size():
			draw_colored_polygon(PackedVector2Array(FACES[i].map(func(at: int) -> Vector2: return points[at])), [Color("d9b871"), Color("fff6e6")][i])
		draw_polyline(PackedVector2Array(points + [points[0]]), Color("fff6e6"), 1.0, true)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("separation", 20)
	add_child(SoftShade.new())
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arrow)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.add_child(_where)
	words.add_child(_what)
	add_child(words)


func _ready() -> void:
	GameState.settings_changed.connect(refresh_fonts)
	refresh_fonts()


func refresh_fonts() -> void:
	_arrow.custom_minimum_size = Vector2.ONE * 72.0 * Kit.text_scale()


## `to` is what Guide.pointer() gives. `metres` is the distance left in this step.
func point(head: Node3D, to: Dictionary, metres: float) -> void:
	var way := head.global_basis.orthonormalized().inverse() * ((to["at"] as Vector3) - head.global_position)
	# Straight up or down has no side to turn to.
	var angle := atan2(way.x, -way.z) if Vector2(way.x, way.z).length() > 0.3 else 0.0
	if absf(angle_difference(_eighth * STEP, angle)) > STEP * 0.5 + HOLD:
		_eighth = posmod(roundi(angle / STEP), 8)
	_arrow.angle = _eighth * STEP if GameState.is_reduced_motion() else angle
	_where.write(WORDS[_eighth])
	# The prompt shows the key, so the pointer names only the thing.
	_what.write(str(to["text"]).get_slice(":", 0) if to["aim"] else ("About %d m" % (roundi(metres / 5.0) * 5) if metres >= 7.5 else "A few steps"))
	# The block keeps its size as the visitor turns, so that the needle never jumps about.
	var widest := 0.0
	for words in WORDS:
		widest = maxf(widest, KitType.width(KitType.ITEM, words))
	_where.custom_minimum_size.x = widest + 2.0
