extends Control

## What is on screen while walking: as a rule, nothing. A ring and a line of words when
## something can be used, a needle and the next step while being guided, news and hints that
## leave by themselves, and captions. H brings back the place, the count and every key.
## The name of a place on arriving is in display/passage.gd, above the veil between places.

signal post_discovery_open_log()

## Switches the pointer, or answers the offer when a route is complete.
const GUIDE_KEY := KEY_G
## Held, or pressed once: where the visitor is, what they have found, and the keys.
const RECALL_KEY := KEY_H
const RECALL_HOLD := 9.0
const TAP := 0.35
## How long a new direction, or the offer of another walk, stays in words.
const STEP_HOLD := 10.0
const OFFER_HOLD := 20.0
const KEYS_LINE := [[["move_forward", "move_left", "move_back", "move_right"], "Walk"], [["interact"], "Use"], [["toggle_map"], "Chart"],
	[["toggle_log"], "Log"], [["toggle_orbit"], "Ship"], [["toggle_night"], "Day or night"], [["pause_cancel"], "Menu"]]
const WIDE := 860.0

var guide: Guide
var _mode := "first_person"

var _reticle := Reticle.new()
var _prompt_panel := KeyLine.new(["interact"], "", KitType.ITEM, "text", WIDE)
var _found := DisplayText.new("In the Log", KitType.LABEL, "quiet")
var _hint := HintLine.new()
var _keys_line := KitFooter.new()
var _notice := NoticeLine.new()
var _recall := RecallSheet.new()

var _pointer := GuidePointer.new()
var _route_panel := VBoxContainer.new()
var _route_head := DisplayText.new("", KitType.LABEL, "brass")
var _route_label := DisplayText.new("", KitType.READING, "text", 700.0)
var _route_keys := HBoxContainer.new()
var _route_left := 0.0

var _caption_panel := MarginContainer.new()
var _caption_label := DisplayText.new("", KitType.READING, "text", 1200.0)
var _caption_timer := 0.0

var _low := VBoxContainer.new()
var _recall_left := 0.0
var _recall_down := -1.0  # seconds the key has been down, or -1


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	KitDevice.watch()
	DisplayText.warm_up(self)
	_build_ui()

	GameState.discovery_added.connect(_on_discovery_added)
	GameState.progress_reset.connect(_notice.forget)
	GameState.settings_changed.connect(_refresh_route)
	GameState.caption_posted.connect(_on_caption_posted)

	guide = Guide.new()
	guide.name = "Guide"
	guide.main = owner
	guide.changed.connect(_refresh_route)
	add_child(guide)
	_refresh_route()


func _build_ui() -> void:
	add_child(_reticle)

	# Low in the middle: what can be done here, or else a hint. Captions lie below.
	_low.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_low.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_low)
	_prompt_panel.add_theme_constant_override("separation", 16)
	_prompt_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_prompt_panel.add_child(SoftShade.new())
	_found.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_prompt_panel.add_child(_found)
	_prompt_panel.visible = false
	_low.add_child(_prompt_panel)
	_hint.hud = self
	_low.add_child(_hint)

	_caption_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_caption_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_caption_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_panel.visible = false
	_caption_panel.z_index = 1 # Clear of the shade under an activity.
	_caption_panel.add_child(SoftShade.new())
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_panel.add_child(_caption_label)
	add_child(_caption_panel)

	_keys_line.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_keys_line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_keys_line.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_keys_line.offset_top = -26.0
	_keys_line.offset_bottom = -26.0
	_keys_line.visible = false
	add_child(_keys_line)
	_keys_line.show_hints(KEYS_LINE)
	_keys_line.add_child(SoftShade.new())

	# At the top: the way, while the visitor is being guided.
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.offset_top = 44.0
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 26)
	add_child(top)
	_pointer.visible = false
	top.add_child(_pointer)
	_route_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_route_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_route_panel.add_theme_constant_override("separation", 8)
	_route_panel.add_child(SoftShade.new())
	for line: DisplayText in [_route_head, _route_label]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_route_panel.add_child(line)
	_route_keys.alignment = BoxContainer.ALIGNMENT_CENTER
	_route_keys.add_theme_constant_override("separation", 36)
	_route_panel.add_child(_route_keys)
	_route_panel.visible = false
	top.add_child(_route_panel)

	add_child(_notice)
	add_child(_recall)


# --- What the visitor is doing ---

func is_orbiting() -> bool:
	return _mode == "orbit"


## On foot, with nothing open and no door between.
func is_walking() -> bool:
	return _mode == "first_person" and _is_free()


func _is_free() -> bool:
	return owner == null or not owner.input_router.has_open_panel() and not owner.input_router.has_active_interaction() and not owner.interior_manager.is_transferring


func set_camera_mode_display(mode_name: String) -> void:
	_mode = mode_name
	if _mode != "first_person":
		update_target_prompt(null)


## The one thing that E would use now, or null.
func update_target_prompt(target: Node) -> void:
	var data: Dictionary = target.get_prompt_data() if target != null and target.has_method("get_prompt_data") else {}
	_prompt_panel.visible = not data.is_empty()
	_reticle.visible = _prompt_panel.visible
	if data.is_empty():
		return
	_prompt_panel.label.write(PromptWords.of(data))
	_found.visible = bool(data.get("discovered", false))
	KitMotion.arrive(_prompt_panel, Vector2.ZERO, Kit.QUICK)


# --- News and captions ---

func notify(words: String, kind: String = "") -> void:
	_notice.tell({"words": words, "kind": kind} if kind != "" else {"words": words})


func _on_discovery_added(fact_id: String) -> void:
	_refresh_route()
	AudioManager.play_ui("ui_chime", -6.0)
	_notice.tell({"head": "New in the Captain’s Log", "words": FolioDates.written(str(FactDatabase.get_fact(fact_id).get("title", fact_id))),
		"more": count(), "in_log": true})


static func count() -> String:
	return "%d of %d stories" % [GameState.get_discovery_count(), FactDatabase.get_all_facts().size()]


func _on_caption_posted(text: String, duration: float) -> void:
	_caption_label.write(text)
	_caption_panel.visible = text != ""
	_caption_panel.reset_size()
	_caption_timer = duration


# --- The way ---

## The present step in words. The chart has the whole way.
func _refresh_route() -> void:
	var before := directions()
	var route := FactDatabase.get_route(GameState.active_route_id)
	var goal := guide.goal()
	if goal.is_empty() and route.is_empty():
		_route_head.write("")
		_route_label.write("")
		_route_panel.visible = false
		_route_left = 0.0
		return
	if goal.is_empty():
		var next := Guide.next_route()
		_route_head.write("%s: complete" % route["title"])
		_route_label.write("" if next.is_empty() else "Next walk: %s. %s" % [next["title"], next["description"]])
		_set_route_keys([[[GUIDE_KEY], "Finish"]] if next.is_empty() else [[[GUIDE_KEY], "Start it"], [["toggle_map"], "Other choices"]])
	else:
		_route_head.write("%s, %d of %d" % [route["title"], GameState.active_route_stop + 1, route["stops"].size()] if guide.chosen_kind == "" else "To %s" % guide.goal_name())
		_route_label.write(guide.current_step())
		_set_route_keys([] if _pointer_on() else [[[GUIDE_KEY], "Show the pointer"]])
	_route_label.visible = _route_label.text != ""
	if directions() != before:
		_route_left = OFFER_HOLD if goal.is_empty() else STEP_HOLD


func directions() -> String:
	return _route_head.text + "\n" + _route_label.text


func _set_route_keys(lines: Array) -> void:
	if str(lines) == str(_route_keys.get_meta(&"lines", "")):
		return
	_route_keys.set_meta(&"lines", str(lines))
	for old in _route_keys.get_children():
		_route_keys.remove_child(old)
		old.queue_free()
	for line: Array in lines:
		_route_keys.add_child(KeyLine.new(line[0], line[1], KitType.LABEL, "quiet"))
	_route_keys.visible = not lines.is_empty()


func has_directions() -> bool:
	return _route_head.text != ""


func _pointer_on() -> bool:
	return bool(GameState.get_setting("guide_pointer", true))


func _step_route(delta: float) -> void:
	var walking := is_walking() and owner != null
	var to := guide.pointer() if walking and _pointer_on() else {}
	_pointer.visible = not to.is_empty()
	if _pointer.visible:
		_pointer.point(owner.player.head, to, guide.step_length())
	if walking:
		_route_left = maxf(0.0, _route_left - delta)
	# Without the needle the words are all there is, so they stay.
	var words_only := not _pointer_on() and not guide.goal().is_empty()
	PlaceCard.fade_step(_route_panel, walking and has_directions() and (_route_left > 0.0 or words_only or is_recalling()), delta)


# --- Recall, and the keys the display answers itself ---

func is_recalling() -> bool:
	return _recall_left > 0.0 or _recall_down >= 0.0


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if RECALL_KEY in [key.physical_keycode, key.keycode] and not key.echo:
		_on_recall_key(key.pressed)
		return
	if not key.pressed or key.echo or GUIDE_KEY not in [key.physical_keycode, key.keycode] or not is_walking() or owner == null or not has_directions():
		return
	get_viewport().set_input_as_handled()
	if not guide.goal().is_empty():
		GameState.set_setting("guide_pointer", not _pointer_on())
	elif Guide.next_route().is_empty():
		GameState.clear_route()
	else:
		GameState.start_route(Guide.next_route()["id"])


## Held, it shows for as long as it is down. Tapped, it stays a while, or until tapped again.
func _on_recall_key(pressed: bool) -> void:
	if not pressed:
		if _recall_down > TAP:
			_recall_left = 0.0
		_recall_down = -1.0
	elif (is_walking() or is_orbiting() and _is_free()) and owner != null:
		get_viewport().set_input_as_handled()
		_recall_left = 0.0 if _recall_left > 0.0 else RECALL_HOLD
		_recall_down = 0.0 if _recall_left > 0.0 else -1.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_recall_down = -1.0


func _input(event: InputEvent) -> void:
	if owner != null and _is_free() and _mode != "inspect":
		_hint.used(event)


func _step_recall(delta: float) -> void:
	_recall_left = maxf(0.0, _recall_left - delta)
	if _recall_down >= 0.0:
		_recall_down += delta
	if not _is_free() or _mode == "inspect":
		_recall_left = 0.0
		_recall_down = -1.0
	_recall.step(delta, is_recalling(), is_orbiting())
	if owner == null or owner.passage == null:
		return
	var card: PlaceCard = owner.passage.card
	if is_recalling() and not card.held:
		var here := GameState.get_zone_discovery_counts(GameState.current_zone_id)
		card.found.write("%s in the Log" % count() if here.y == 0 or is_orbiting() else "%d of %d stories found here   ·   %s in the Log" % [here.x, here.y, count()])
	if card.held != is_recalling():
		card.held = is_recalling()


func _process(delta: float) -> void:
	var out: bool = _is_free() and _mode != "inspect"
	_reticle.visible = _prompt_panel.visible and is_walking()
	_step_route(delta)
	_step_recall(delta)
	_notice.step(delta, out and not is_recalling(), owner == null or owner.passage == null or not owner.passage.card.is_on())
	_hint.step(delta, out and not _prompt_panel.visible and not is_recalling())
	_keys_line.visible = is_walking() and not is_recalling() and bool(GameState.get_setting("hints_always", false))
	if _caption_timer > 0.0:
		_caption_timer -= delta
		if _caption_timer <= 0.0:
			_caption_panel.visible = false
	# Each keeps clear of what lies below it.
	var foot := 20.0 + (_keys_line.size.y + 30.0 if _keys_line.visible else 0.0)
	_set_bottom(_caption_panel, foot)
	_set_bottom(_low, maxf(150.0, foot + (_caption_panel.size.y + 40.0 if _caption_panel.visible else 0.0)))


func _set_bottom(item: Control, up: float) -> void:
	PlaceCard.hug(item)
	if item.offset_bottom != -up:
		item.offset_top = -up
		item.offset_bottom = -up
