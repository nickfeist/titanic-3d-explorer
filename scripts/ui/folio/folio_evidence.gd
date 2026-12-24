class_name FolioEvidence
extends KitItem

## The small mark that says how sure a story is. Each kind has its own shape as well as its name.

const MEANINGS := {
	"documented": "The main facts come from records, photographs or testimony of the time.",
	"estimate": "Worked out from what is known. The true figure may differ.",
	"reconstruction": "No full record survives. This is our best picture from the evidence there is, such as the sister ship Olympic.",
	"disputed": "Witnesses or historians disagree, so the story says who said what.",
}
const MARK := 26.0

var kind := "documented":
	set(name_):
		kind = name_
		text = KitType.shown(KitType.LABEL, name_)
		queue_redraw()


func _restyle() -> void:
	KitType.apply(self, KitType.LABEL)
	text = KitType.shown(KitType.LABEL, kind)
	custom_minimum_size.x = KitType.width(KitType.LABEL, text) + MARK + 24.0
	alignment = HORIZONTAL_ALIGNMENT_RIGHT
	queue_redraw()


func _draw() -> void:
	draw_mark(self, kind, Vector2(MARK / 2.0 + 2.0, size.y / 2.0 - 1.0), Kit.color(self, "brass"))


static func draw_mark(on: CanvasItem, name_: String, at: Vector2, ink: Color) -> void:
	var r := MARK / 2.0 - 1.0
	match name_:
		"documented":  # A seal.
			on.draw_arc(at, r, 0, TAU, 40, ink, 1.8, true)
			on.draw_circle(at, r - 4.5, ink, true, -1.0, true)
		"estimate":  # A ring half filled.
			on.draw_arc(at, r, 0, TAU, 40, ink, 1.8, true)
			var half := PackedVector2Array()
			for i in 17:
				half.append(at + Vector2.from_angle(PI / 2.0 + PI * i / 16.0) * r)
			on.draw_colored_polygon(half, ink)
		"reconstruction":  # A ring of dashes round a point.
			for i in 8:
				on.draw_arc(at, r, TAU * i / 8.0, TAU * (i + 0.58) / 8.0, 6, ink, 2.2, true)
			on.draw_circle(at, 3.0, ink, true, -1.0, true)
		_:  # Two halves that do not meet.
			for side: float in [-1.0, 1.0]:
				on.draw_arc(at + Vector2(side * 2.5, 0), r - 1.0, -PI / 2.0 if side > 0.0 else PI / 2.0, PI / 2.0 if side > 0.0 else PI * 1.5, 20, ink, 2.0, true)
				on.draw_line(at + Vector2(side * 2.5, -r + 1.0), at + Vector2(side * 2.5, r - 1.0), ink, 1.6, true)
