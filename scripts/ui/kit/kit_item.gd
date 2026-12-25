class_name KitItem
extends Button

## One line of a menu. `hint` is the plain sentence shown while it is chosen.

const COLORS := ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]

var hint: String
var note := "":  ## Quiet words at the right end of the line, for example a count. Give the item a width.
	set(words):
		note = words
		queue_redraw()
var _nudge := KitNudge.new()


func _init(words: String = "", explained: String = "") -> void:
	text = words
	hint = explained
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_nudge.content_margin_top = 11
	_nudge.content_margin_bottom = 13
	_nudge.content_margin_right = Kit.NUDGE
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, _nudge)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	pressed.connect(KitSound.brass)


func _ready() -> void:
	GameState.settings_changed.connect(_restyle)
	_restyle()


func _restyle() -> void:
	KitType.apply(self, KitType.ITEM)


func _process(delta: float) -> void:
	_nudge.step(self, has_focus(), delta, COLORS)


func _draw() -> void:
	if note != "":
		KitType.draw(self, KitType.LABEL, note, size.x - note_width(), size.y / 2.0, Kit.color(self, "text" if has_focus() else "quiet"))


func note_width() -> float:
	return KitType.width(KitType.LABEL, note)


func rule_rect() -> Rect2:
	return get_global_rect()
