class_name HintLine
extends HBoxContainer

## Teaches a key when it first becomes useful, once. The hint leaves when the key is used, or
## after a while. A key that the visitor finds alone is never taught. What has been taught is
## kept with the settings, under "hints_seen".

const HOLD := 9.0
const PAUSE := 3.0
## [id, keys, words, seconds of walking before it is useful]. "ship:" ones are for the ship view.
const HINTS := [
	["walk", ["move_forward", "move_left", "move_back", "move_right"], "Walk", 1.0],
	["look", ["look_left", "look_right"], "Look around, or move the mouse", 3.0],
	["recall", ["where_am_i"], "See where you are, and every key", 12.0],
	["sprint", ["sprint"], "Hold to walk faster", 24.0],
	["pointer", ["pointer"], "Hide or show the pointer", 0.0],
	["chart", ["toggle_map"], "Open the chart, or be guided", 45.0],
	["orbit", ["toggle_orbit"], "See the whole ship", 80.0],
	["night", ["toggle_night"], "Change day to night", 120.0],
	["ship_turn", ["look_left", "look_right", "look_up", "look_down"], "Turn the ship, or drag it", 0.0],
	["ship_leave", ["toggle_orbit"], "Go back on board", 0.0],
]

## Every hint is made at the start, so that walking about makes nothing new.
var _lines := {}
var now := ""
var hud: Control
var _left := 0.0
var _rest := 0.0
var _walked := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(SoftShade.new())
	for hint: Array in HINTS:
		_lines[hint[0]] = KeyLine.new(hint[1], hint[2])
		add_child(_lines[hint[0]])
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	visible = false
	modulate.a = 0.0


static func seen() -> Array:
	var kept: Variant = GameState.get_setting("hints_seen", [])
	return kept if kept is Array else []


func _learn(id: String) -> void:
	if id not in seen():
		GameState.settings["hints_seen"] = seen() + [id] # No signal: nothing on screen depends on it.
		GameState.save_state()


## The visitor has used a key.
func used(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		if event is InputEventMouseMotion and now == "look" and _left < HOLD - 1.5:
			_left = 0.0
		return
	for hint: Array in HINTS:
		if hint[0] in seen() and hint[0] != now or (hint[0] as String).begins_with("ship_") != hud.is_orbiting():
			continue
		for key: Variant in hint[1]:
			if key is String and event.is_action(key) or key is int and event is InputEventKey and event.physical_keycode == key:
				_learn(hint[0])
				if now == hint[0]:
					_left = minf(_left, 0.4)


func step(delta: float, may: bool) -> void:
	var orbiting: bool = hud.is_orbiting()
	if may and not orbiting:
		_walked += delta
	if may:
		_left = maxf(0.0, _left - delta)
		_rest = maxf(0.0, _rest - delta)
	if now.begins_with("ship_") != orbiting:
		_left = 0.0
	PlaceCard.fade_step(self, may and _left > 0.0, delta)
	if now != "" and _left <= 0.0 and not visible:
		now = ""
		_rest = PAUSE
	if not may or now != "" or _rest > 0.0 or bool(GameState.get_setting("hints_always", false)):
		return
	for hint: Array in HINTS:
		if hint[0] in seen() or (hint[0] as String).begins_with("ship_") != orbiting or not orbiting and _walked < hint[3] or not _is_useful(hint[0]):
			continue
		if (_lines[hint[0]] as KeyLine).has_keys():
			for id: String in _lines:
				_lines[id].visible = id == hint[0]
			now = hint[0]
			_left = HOLD
			_learn(now)
			return


func _is_useful(id: String) -> bool:
	match id:
		"pointer":
			return hud._pointer.visible
		"orbit", "night":
			return not hud.owner.interior_manager.is_indoors
	return true
