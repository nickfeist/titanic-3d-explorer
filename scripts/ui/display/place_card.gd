class_name PlaceCard
extends VBoxContainer

## The name of a place, as the visitor comes to it: large type, a double rule, the deck and
## the date. It stands on nothing, and leaves by itself.

const HOLD := 4.0
const FADE := 0.45

var held := false:  ## The visitor is asking for it.
	set(on):
		held = on
		found.visible = on
		if on: # The list of keys has darkened the whole picture already.
			_shade.visible = false
var found := DisplayText.new("", KitType.LABEL, "quiet")
var _name := DisplayText.new("", KitType.DISPLAY, "text", 1664.0)
var _where := DisplayText.new("", KitType.LABEL, "text")
var _left := 0.0
var _shade := SoftShade.new(SoftShade.FOOT, Vector2(0, 280), 0.82)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = Kit.MARGIN
	offset_top = -300.0
	offset_bottom = -300.0
	add_theme_constant_override("separation", 14)
	add_child(_shade)
	add_child(_name)
	var rule := KitRule.new()
	rule.custom_minimum_size.x = 420
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(rule)
	add_child(_where)
	add_child(found)
	found.visible = false
	modulate.a = 0.0
	visible = false


func announce(place: String, deck: String) -> void:
	name_place(place, deck)
	_left = HOLD
	_shade.visible = not held


func name_place(place: String, deck: String) -> void:
	_name.write(place.replace("'", "’"))
	_where.write((deck + "   ·   " if deck != "" else "") + PromptWords.date())
	reset_size()


func dismiss() -> void:
	_left = 0.0


func is_on() -> bool:
	return visible or _left > 0.0


func title() -> String:
	return _name.text


## `may`: the visitor is walking or on the way. Time stands still behind a page.
func step(delta: float, may: bool, quick := false) -> void:
	if may:
		_left = maxf(0.0, _left - delta)
	hug(self)
	fade_step(self, may and (_left > 0.0 or held), delta, FADE * 0.4 if quick else FADE)


## A container that has grown for longer words does not shrink again by itself.
static func hug(item: Control) -> void:
	if not item.size.is_equal_approx(item.get_combined_minimum_size()):
		item.reset_size()


## A plain fade that can be turned round at any moment.
static func fade_step(item: Control, wanted: bool, delta: float, seconds: float = 0.2) -> void:
	item.modulate.a = move_toward(item.modulate.a, 1.0 if wanted else 0.0, delta / seconds)
	item.visible = item.modulate.a > 0.0
