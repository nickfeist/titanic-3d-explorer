class_name GuideCue
extends HBoxContainer

## Says where the path on the floor is while the visitor looks away from it: "The path is
## behind you". While the path, or the door or marker at its end, is in view, it stays away.

const WORDS: Array[String] = ["is ahead, on the floor", "is ahead, to the right", "is to the right", "is behind you, to the right",
	"is behind you", "is behind you, to the left", "is to the left", "is ahead, to the left"]
const AT_END := "is right in front of you"
const STEP := TAU / 8.0
## How far past the edge of its eighth the way must be before the words change.
const HOLD := deg_to_rad(8.0)
## A glance aside needs no words.
const PATIENCE := 0.8

var _label := DisplayText.new("", KitType.ITEM, "text")
var _eighth := 0
var _away := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	set_meta(&"paper", true)
	add_child(PaperSlip.new(Vector2(26, 12)))
	add_child(_label)
	visible = false


## `path` may be hidden. `to` is what Guide.pointer() gives.
func step(delta: float, path: GuidePath, to: Dictionary, player: Node) -> void:
	if not path.visible or to.is_empty():
		_away = 0.0
		visible = false
		return
	# At the end of the path, the door or marker itself is what to look for.
	var at: Vector3 = to["at"] if to["aim"] else path.ahead()
	var seen: bool = player.camera.is_position_in_frustum(at) if to["aim"] else path.is_in_view(player.camera)
	_away = 0.0 if seen else _away + delta
	visible = _away > PATIENCE
	if visible:
		_point(player.head, at, str(to["text"]).get_slice(":", 0).to_lower() if to["aim"] else "path", to["aim"])


func _point(head: Node3D, at: Vector3, what: String, is_end: bool) -> void:
	var way := head.global_basis.orthonormalized().inverse() * (at - head.global_position)
	# Straight up or down has no side to turn to.
	var angle := atan2(way.x, -way.z) if Vector2(way.x, way.z).length() > 0.3 else 0.0
	if absf(angle_difference(_eighth * STEP, angle)) > STEP * 0.5 + HOLD:
		_eighth = posmod(roundi(angle / STEP), 8)
	_label.write("The %s %s" % [what, AT_END if is_end and _eighth == 0 else WORDS[_eighth]])
