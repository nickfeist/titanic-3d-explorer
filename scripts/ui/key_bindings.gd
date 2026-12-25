class_name KeyBindings
extends RefCounted

## The keys the visitor has changed, kept in the settings as {action: physical key}.
## project.godot holds the usual keys and every controller button. A changed action has the
## one new key, and keeps its controller button. Esc is never given away.

const SETTING := "keys"
## [group, [[action, name], ...]]. The groups are the columns of the Controls page.
const GROUPS := [
	["Moving", [["move_forward", "Walk forward"], ["move_back", "Walk back"], ["move_left", "Step left"], ["move_right", "Step right"],
		["sprint", "Walk faster"], ["look_up", "Look up"], ["look_down", "Look down"], ["look_left", "Look left"], ["look_right", "Look right"]]],
	["On board", [["interact", "Use"], ["toggle_map", "Chart"], ["toggle_log", "Captain’s Log"], ["toggle_orbit", "Whole ship"],
		["toggle_night", "Day or night"], ["pointer", "Path on the floor"], ["where_am_i", "Where you are"], ["pause_cancel", "Menu"]]],
	["Chart and pictures", [["chart_in", "Nearer"], ["chart_out", "Farther"], ["chart_up", "Move up"], ["chart_down", "Move down"],
		["chart_left", "Move left"], ["chart_right", "Move right"]]],
]
## These work on the chart as well as on deck.
const EVERYWHERE := ["toggle_map", "toggle_log", "pause_cancel"]


static func actions() -> Array:
	var all := []
	for group: Array in GROUPS:
		all.append_array(group[1].map(func(a: Array) -> String: return a[0]))
	return all


static func name_of(action: String) -> String:
	for group: Array in GROUPS:
		for a: Array in group[1]:
			if a[0] == action:
				return a[1]
	return action


## The saved changes, without anything that cannot be used.
static func changed() -> Dictionary:
	var saved: Variant = GameState.get_setting(SETTING, {})
	var good := {}
	if saved is Dictionary:
		for action: String in actions():
			var code: Variant = saved.get(action)
			if action != "pause_cancel" and (code is int or code is float) and int(code) != KEY_ESCAPE and int(code) > 0:
				good[action] = int(code)
	return good


## Puts the saved keys into the InputMap.
static func apply() -> void:
	var mine := changed()
	for action: String in actions():
		var usual: Array = ProjectSettings.get_setting("input/" + action)["events"]
		InputMap.action_erase_events(action)
		if mine.has(action):
			var press := InputEventKey.new()
			press.physical_keycode = mine[action]
			InputMap.action_add_event(action, press)
		for event: InputEvent in usual:
			if not (mine.has(action) and event is InputEventKey):
				InputMap.action_add_event(action, event)


static func keys_of(action: String) -> Array:
	return InputMap.action_get_events(action).filter(func(e: InputEvent) -> bool: return e is InputEventKey).map(
		func(e: InputEventKey) -> int: return e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode)


static func _is_chart(action: String) -> bool:
	return action.begins_with("chart_")


## Another action, used at the same time as `action`, that has this key. Or "".
static func holder(action: String, code: int) -> String:
	for other: String in actions():
		var together := _is_chart(other) == _is_chart(action) or other in EVERYWHERE or action in EVERYWHERE
		if other != action and together and code in keys_of(other):
			return other
	return ""


static func set_key(action: String, code: int) -> void:
	if action == "pause_cancel" or code == KEY_ESCAPE:
		return
	var mine := changed()
	mine[action] = code
	_keep(mine)


## `action` takes the key, and the one that had it takes the old key of `action`.
## False, and nothing changes, if that old key is in use by a third.
static func swap(action: String, code: int) -> bool:
	var other := holder(action, code)
	var old: int = keys_of(action)[0]
	if other == "pause_cancel" or other == "" or holder(other, old) not in ["", action]:
		return false
	var mine := changed()
	mine[action] = code
	mine[other] = old
	_keep(mine)
	return true


static func reset() -> void:
	_keep({})


static func _keep(mine: Dictionary) -> void:
	GameState.settings[SETTING] = mine
	apply()
	GameState.set_setting(SETTING, mine) # Key pictures redraw on this.
