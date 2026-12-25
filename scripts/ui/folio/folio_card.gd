class_name FolioCard
extends VBoxContainer

## One story in the Log. Found: its photograph, mounted, with its title. Not found yet: four
## empty photo corners with its question. Under it stands its subject, and while the card is
## chosen, the way to it instead.

signal opened()
signal chart_asked()
signal guide_asked()

const SHARE := 0.70  ## Height of the mount for its width.

var fact_id: String
var found: bool
var mount := Mount.new()
var caption: FolioText
var question: FolioText
var subject: FolioText
var chart := FolioLink.new("Chart")
var guide := FolioLink.new("Guide me")
var _links := HBoxContainer.new()


func _init(fact: Dictionary, is_found: bool, wide: float) -> void:
	fact_id = str(fact["id"])
	found = is_found
	custom_minimum_size.x = wide
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_theme_constant_override("separation", 0)
	mount.card = self
	mount.custom_minimum_size = Vector2(wide, roundf(wide * SHARE))
	mount.pressed.connect(opened.emit)
	add_child(mount)
	var asked := FolioDates.asked(str(fact.get("prompt_question", "")))
	question = FolioText.new(asked, KitType.READING, "text")
	question.visible = not found
	question.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 30)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mount.add_child(question)
	add_child(FolioSheet.gap(10))
	# An empty place keeps the line of its title, so that a row of cards stands level.
	caption = FolioText.new(FolioDates.written(str(fact["title"])) if found else " ", KitType.READING)
	add_child(caption)
	add_child(FolioSheet.gap(10))
	mount.accessibility_name = caption.text if found else asked
	var foot := Control.new()
	foot.custom_minimum_size.y = KitType.height(KitType.LABEL) + 12.0
	foot.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(foot)
	subject = FolioText.new(str(fact.get("category", "")), KitType.LABEL, "quiet")
	subject.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	subject.offset_top = 3
	foot.add_child(subject)
	_links.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_links.add_theme_constant_override("separation", 30)
	_links.modulate.a = 0.0
	_links.add_child(chart)
	_links.add_child(guide)
	foot.add_child(_links)
	chart.pressed.connect(chart_asked.emit)
	guide.pressed.connect(guide_asked.emit)
	for part: Control in [mount, chart, guide]:
		part.focus_entered.connect(_show_links.bind(true))
		part.focus_exited.connect(_show_links.bind(false))


func show_picture(texture: Texture2D) -> void:
	mount.texture = texture
	KitMotion.arrive(mount)
	mount.queue_redraw()


func _show_links(on: bool) -> void:
	if is_inside_tree():
		KitMotion.fade(_links, 1.0 if on else 0.0)
		KitMotion.fade(subject, 0.0 if on else 1.0)


class Mount:
	extends Button

	var card: FolioCard
	var texture: Texture2D
	var _light := 0.0

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		pressed.connect(KitSound.brass)

	func _process(delta: float) -> void:
		var light := KitMotion.approach(_light, 1.0 if has_focus() else 0.0, delta)
		if light != _light:
			_light = light
			queue_redraw()

	func _draw() -> void:
		var room := Rect2(Vector2.ZERO, size).grow(-9.0)
		if not card.found:
			draw_rect(room, Color(0.30, 0.20, 0.08, lerpf(0.055, 0.02, _light)))
			FolioPrint.draw_corners(self, room, lerpf(0.72, 1.0, _light))
			return
		var shape := texture.get_size() if texture != null else Vector2(4, 3)
		var inner := room.size - Vector2(18, 18)
		var shown := (shape * minf(inner.x / shape.x, inner.y / shape.y)).floor()
		# Prints stand on the same line, as in an album, with the caption under them.
		var print_ := Rect2(Vector2(9.0, size.y - 9.0 - shown.y - 18.0), shown + Vector2(18, 18))
		FolioPrint.draw_print(self, print_)
		if texture != null:
			var tone := lerpf(0.93, 1.06, _light)
			draw_texture_rect(texture, Rect2(print_.position + Vector2(9, 9), shown), false, Color(tone, tone, tone))
		FolioPrint.draw_corners(self, print_)

	func rule_rect() -> Rect2:
		var rect := get_global_rect()
		if card.found:
			rect.end.y = card.caption.get_global_rect().end.y + 4.0
		else:
			rect.end.y += 7.0
		return rect
