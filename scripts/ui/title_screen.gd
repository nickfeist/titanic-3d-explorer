class_name TitleScreen
extends Control

## The first thing anyone sees: the live ship, the title and the main menu. A slow camera
## drifts through FRAMINGS with cross-fades between them.
##
## It shows only when scenes/main.tscn is itself the running scene, in a window. Tests,
## captures and benchmarks load main.tscn into a scene of their own, so they never meet it;
## `-- --no-title` also skips it. They can call main.open_title() to have it.
##
## One camera is ever active on the screen: CameraRig's inspection camera, lent to this page.
## The picture that fades out in a cross-fade comes from a SubViewport, which has its own.

signal entered(route_id: String)  ## Into the ship, with a guided walk or "".
signal settings_requested()
signal quit_requested()

enum Step { HOME, BEGIN, WALKS, CREDITS }

## The camera goes from `from` to `to` while it looks at `at`. The type is on the left, so
## each keeps the ship to the right of it.
const FRAMINGS := [
	{"name": "bow", "from": Vector3(30, 3.4, -194), "to": Vector3(24, 4.6, -183), "at": Vector3(39, 19, -90), "at_to": Vector3(34, 20, -90), "fov": 46.0},
	{"name": "boat_deck", "from": Vector3(17.4, 22.6, -68), "to": Vector3(17.6, 23.6, -56), "at": Vector3(14.0, 20.8, -18), "at_to": Vector3(13.6, 20.4, -6), "fov": 46.0},
	{"name": "stern", "from": Vector3(74, 8, 190), "to": Vector3(62, 7, 196), "at": Vector3(-64, 20, 86), "at_to": Vector3(-64, 20, 92), "fov": 40.0},
]
const HOLD := 17.0       ## Seconds of each framing, with the cross-fade that ends it.
const CROSS := 2.4
const STEP_IN := 1.1     ## From the title to the visitor's own eyes.
const DARKEN := 0.35
## The opening, in seconds: [starts, ends].
const PICTURE_IN := [0.7, 2.3]
const TITLE_IN := [1.7, 2.8]
const MENU_IN := [3.0, 3.8]
const HURRY := 14.0      ## How much faster the opening runs once a key is pressed.
const WARM_FRAMES := 3   ## Each framing is drawn this often behind the black, so its shaders are ready.
const WARM_LIMIT := 2.5  ## The black never waits longer than this for a steady picture.
## How wide the type of a step is, for the shade behind it, and how many lines its hint may take.
const TYPE_WIDTH := {Step.HOME: 600.0, Step.BEGIN: 780.0, Step.WALKS: 780.0, Step.CREDITS: 600.0}
const HINT_LINES := {Step.HOME: 1, Step.BEGIN: 3, Step.WALKS: 3, Step.CREDITS: 1}

const INTRO := "Begin on the Boat Deck. Explore all 269 meters of the ship, from the Crow's Nest to Boiler Room 6 and from first class to third.\n\nTake a guided walk, or go where you like. The map (M) can guide you to any place or story."

var is_open := false
var step: Step = Step.HOME
var framing := 0
## Where Continue goes, for the menu's line. Empty: where the visitor stands now.
var place_id := ""

var _rig: Node
var _camera: Camera3D
var _page := KitPage.new()
var _paper := KitPage.new(KitPage.Kind.PAPER)
var _black := ColorRect.new()
var _dissolve := TextureRect.new()
var _dissolve_view: SubViewport
var _dissolve_camera: Camera3D
var _dissolve_from := 0
var _dissolve_left := 0.0
var _dissolve_long := CROSS
var _lockup := VBoxContainer.new()
var _steps: Dictionary = {}  ## Step -> its column.
var _home := KitMenu.new()
var _items: Dictionary = {}  ## Name -> KitItem.
var _walks := WalkList.new()
var _begin_walks := WalkList.new()
var _hint := KitText.new("", KitType.READING, "quiet")
var _credits := ScrollContainer.new()
var _credits_back: KitItem
var _clock := 0.0            ## Seconds into the present framing.
var _opening := -1.0         ## Seconds into the opening, or -1 when it is over.
var _hurry := false
var _waited := 0.0
var _drawn := 0
var _is_leaving := false     ## On the way into the ship, behind the black.


## True if the game was started by a visitor. See the top of this file.
static func wanted(main: Node) -> bool:
	return DisplayServer.get_name() != "headless" and main.get_tree().current_scene == main and "--no-title" not in OS.get_cmdline_user_args()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dissolve.name = "TitleDissolve"
	_dissolve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dissolve.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dissolve.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dissolve.visible = false
	_behind_everything.call_deferred()
	add_child(_page)
	add_child(_paper)
	_page.visible = false
	_paper.visible = false
	_page.back_requested.connect(step_back)
	_paper.back_requested.connect(step_back)
	_page.chosen.connect(_explain)
	_black.color = Color(0.004, 0.006, 0.012, 1.0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.visible = false
	add_child(_black)
	_build_page()
	_build_credits()
	GameState.settings_changed.connect(_fit)
	_fit()


func _behind_everything() -> void:
	get_parent().add_child(_dissolve)
	get_parent().move_child(_dissolve, 0)


func _exit_tree() -> void:
	_set_sea(1.0)


func _build_page() -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 0)
	_page.content.add_child(column)

	_lockup.add_theme_constant_override("separation", 0)
	var name_ := KitText.new("Titanic", KitType.TITLE)
	_lockup.add_child(name_)
	_lockup.add_child(KitText.new("Southampton to New York, April 1912", KitType.STRAP))
	_lockup.add_child(_space(18))
	_lockup.add_child(KitRule.new(true))
	column.add_child(_lockup)
	column.add_child(_space(20))

	_steps[Step.HOME] = _home
	column.add_child(_home)
	_items["continue"] = _home.add("Continue", "", func() -> void: entered.emit(""))
	_items["begin"] = _home.add("Begin", "Step aboard for the first time.", show_step.bind(Step.BEGIN))
	_items["walks"] = _home.add("Guided walks", "Follow a story from place to place.", show_step.bind(Step.WALKS))
	_items["settings"] = _home.add("Settings", "Looking, sound, reading and picture.", func() -> void: settings_requested.emit())
	_items["credits"] = _home.add("Credits", "Whose work this ship is built on.", show_step.bind(Step.CREDITS))
	_items["quit"] = _home.add("Quit", "Close the game. Your progress is saved.", func() -> void: quit_requested.emit())

	var begin := _add_step(column, Step.BEGIN, "Welcome aboard")
	begin.add_child(KitText.new(INTRO, KitType.READING, "text"))
	begin.add_child(_space(24))
	begin.add_child(_begin_walks)
	var more := KitMenu.new()
	begin.add_child(_space(4))
	begin.add_child(more)
	_items["free"] = more.add("Explore freely", "Start on the Boat Deck and go where you like.", func() -> void: entered.emit(""))
	_items["begin_back"] = more.add("Back", "Return to the title.", step_back)

	var walks := _add_step(column, Step.WALKS, "Guided walks")
	walks.add_child(_walks)
	var end := KitMenu.new()
	walks.add_child(_space(20))
	walks.add_child(end)
	_items["walks_back"] = end.add("Back", "Return to the title.", step_back)
	for list: WalkList in [_walks, _begin_walks]:
		list.chosen.connect(func(id: String) -> void: entered.emit(id))

	column.add_child(_space(24))
	column.add_child(_hint)


func _add_step(column: Control, which: Step, heading: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(KitText.new(heading, KitType.HEADING))
	box.add_child(_space(22))
	box.visible = false
	column.add_child(box)
	_steps[which] = box
	return box


func _space(high: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = high
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## Large text makes the column wider, and the shade behind it with it.
func _fit() -> void:
	_hint.custom_minimum_size.y = HINT_LINES[step] * (KitType.height(KitType.READING) + 6.0)
	var goal: float = Kit.MARGIN + minf(TYPE_WIDTH[step] * maxf(1.0, Kit.text_scale()), 880.0) - 40.0
	if _widening != null:
		_widening.kill()
	if not _page.visible or _shade == 0.0:
		_widen(goal)
	else:
		_widening = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_widening.tween_method(_widen, _shade, goal, Kit.PAGE)


func _widen(to: float) -> void:
	_shade = to
	_page.set_clear(to, 600.0)

var _shade := 0.0
var _widening: Tween


# --- Opening, steps and leaving ---

## `opening`: from black, with the sound of the sea first. Otherwise the menu is there at once.
func open(rig: Node, first: Step = Step.HOME, opening := false) -> void:
	_rig = rig
	is_open = true
	_is_leaving = false
	_camera = _rig.begin_title_view()
	_end_dissolve()
	framing = 0
	_clock = 0.0
	_place_camera(_camera, framing, 0.0)
	_opening = 0.0 if opening else -1.0
	_hurry = false
	_waited = 0.0
	_drawn = 0
	_refresh_home()
	step = first
	_show_only(first)
	_page.open(_first_item(first), true)
	_show_hints()
	if opening:
		_black.visible = true
		_play_opening(0.0)
	else:
		_set_parts(1.0, 1.0)


## Comes back from Settings.
func return_to(item_name: String) -> void:
	_refresh_home()
	_page.open(_items[item_name], true)
	_show_hints()


## Hides the type while Settings is open. The picture stays.
func step_aside() -> void:
	_finish_opening()
	_page.leave()


## One step back: to the home menu, or out of a question. At home it asks before it quits.
func step_back() -> void:
	if not is_open or _is_leaving:
		return
	if _page.step_back():
		return
	match step:
		Step.HOME:
			_page.ask("Leave the ship?", "Your progress is saved.", "Quit", "Stay", func() -> void: quit_requested.emit())
		_:
			var from := {Step.BEGIN: "begin", Step.WALKS: "walks", Step.CREDITS: "credits"}[step] as String
			show_step(Step.HOME)
			(_items[from] if _items[from].visible else _items["continue"]).grab_focus()


func show_step(to: Step) -> void:
	var was := step
	step = to
	if to == Step.CREDITS:
		_page.leave()
		_credits.scroll_vertical = 0
		_paper.open(_credits_back, true)
		_paper.footer.show_hints([[["ui_up", "ui_down"], "Read on"], [["pause_cancel"], "Back"]])
		return
	KitSound.paper()
	_show_only(to)
	if was == Step.CREDITS:
		_paper.leave()
		_page.open(_first_item(to), true)
	else:
		KitMotion.arrive(_steps[to])
		_first_item(to).grab_focus()
	_show_hints()


func _show_only(which: Step) -> void:
	for id: Step in _steps:
		_steps[id].visible = id == which
	_lockup.visible = which == Step.HOME
	_fit()
	if which == Step.WALKS:
		_walks.refresh()
	elif which == Step.BEGIN:
		_begin_walks.refresh()


func _first_item(which: Step) -> KitItem:
	match which:
		Step.BEGIN: return _begin_walks.get_child(0)
		Step.WALKS: return _walks.get_child(0)
		_: return _items["continue"] if _items["continue"].visible else _items["begin"]


func _show_hints() -> void:
	var hints := [[["ui_up", "ui_down"], "Choose"], [["ui_accept"], "Select"]]
	hints.append([["toggle_night"], "Day or night"] if step == Step.HOME else [["pause_cancel"], "Back"])
	_page.footer.show_hints(hints)


## Someone has been here before. Saves from before the welcome was recorded may hold only stories.
static func has_save() -> bool:
	return GameState.has_completed_welcome or not GameState.discovered_facts.is_empty()


func _refresh_home() -> void:
	_items["continue"].visible = has_save()
	_items["begin"].visible = not has_save()
	var place := FactDatabase.get_location(place_id if place_id != "" else GameState.current_zone_id)
	_items["continue"].hint = "%s. %d of %d stories found." % [place.get("name", "Boat Deck"), GameState.get_discovery_count(), FactDatabase.get_all_facts().size()]


func _explain(item: Control) -> void:
	var words: Variant = item.get("hint")
	if words is String and words != _hint.text:
		_hint.text = words
		KitMotion.arrive(_hint)


## Fades everything to black, for journeys that change the whole scene.
func darken() -> void:
	_finish_opening()
	_is_leaving = true
	_black.visible = true
	_black.modulate.a = 0.0
	KitMotion.fade(_black, 1.0, DARKEN)
	await get_tree().create_timer(DARKEN).timeout


## Lifts the black again.
func lighten(seconds := 0.8) -> void:
	_black.visible = true
	_black.modulate.a = 1.0
	var tween := KitMotion.fade(_black, 0.0, seconds)
	tween.finished.connect(func() -> void: _black.visible = false)


## Hands the view to the visitor's own eyes, which are live from this moment. On deck the
## ship as the title showed it dissolves into what they see.
func close() -> void:
	if not is_open:
		return
	_finish_opening()
	is_open = false
	if _is_leaving:
		_is_leaving = false
		_page.leave()
		_page._show_hud(1.0)
		_end_dissolve()
		lighten()
	else:
		_page.close()
		_start_dissolve(STEP_IN)
	_paper.leave()
	_rig.end_title_view()


# --- The picture ---

func _process(delta: float) -> void:
	if _opening >= 0.0:
		_run_opening(delta)
	if _dissolve_left > 0.0:
		_dissolve_left -= delta
		var share := clampf(_dissolve_left / _dissolve_long, 0.0, 1.0)
		_dissolve.modulate.a = smoothstep(0.0, 1.0, share)
		_place_camera(_dissolve_camera, _dissolve_from, 1.0 - _dissolve_left / HOLD if is_open else _clock / HOLD)
		if _dissolve_left <= 0.0:
			_end_dissolve()
	if not is_open:
		_clock += delta
		return
	if _opening < 0.0 or _opening >= PICTURE_IN[0]:
		_clock += delta
	if _clock >= HOLD - CROSS and _dissolve_left <= 0.0:
		_start_dissolve(CROSS)
		framing = (framing + 1) % FRAMINGS.size()
		_clock = 0.0
	if _opening < 0.0 or _opening >= PICTURE_IN[0]:
		_place_camera(_camera, framing, _clock / HOLD)


## `share` is how far along its drift the camera is. With reduced motion it stands in the middle.
func _place_camera(camera: Camera3D, index: int, share: float) -> void:
	var view: Dictionary = FRAMINGS[index]
	if GameState.is_reduced_motion():
		share = 0.5
	camera.fov = view["fov"]
	camera.look_at_from_position((view["from"] as Vector3).lerp(view["to"], share), (view["at"] as Vector3).lerp(view["at_to"], share))


## The present picture goes on in a view of its own, over the new one, and fades out. On the
## way into the ship it is drawn once and stands still, so that the first steps cost no more.
func _start_dissolve(seconds: float) -> void:
	_end_dissolve()
	var screen := get_viewport()
	_dissolve_view = SubViewport.new()
	_dissolve_view.size = get_tree().root.size
	_dissolve_view.world_3d = screen.find_world_3d()
	_dissolve_view.msaa_3d = screen.msaa_3d
	_dissolve_view.scaling_3d_scale = screen.scaling_3d_scale
	_dissolve_view.positional_shadow_atlas_size = screen.positional_shadow_atlas_size
	_dissolve_view.mesh_lod_threshold = screen.mesh_lod_threshold
	_dissolve_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_open else SubViewport.UPDATE_ONCE
	_dissolve_camera = Camera3D.new()
	_dissolve_camera.far = _camera.far
	_dissolve_camera.near = _camera.near
	_dissolve_camera.cull_mask = 1
	_dissolve_view.add_child(_dissolve_camera)
	add_child(_dissolve_view)
	_dissolve_from = framing
	_dissolve_camera.fov = _camera.fov
	_dissolve_camera.global_transform = _camera.global_transform
	_dissolve_long = seconds
	_dissolve_left = seconds
	_dissolve.texture = _dissolve_view.get_texture()
	_dissolve.modulate.a = 1.0
	_dissolve.visible = true


func _end_dissolve() -> void:
	_dissolve_left = 0.0
	_dissolve.visible = false
	_dissolve.texture = null
	if _dissolve_view != null:
		_dissolve_view.queue_free()
		_dissolve_view = null
		_dissolve_camera = null


# --- The opening ---

func _run_opening(delta: float) -> void:
	_waited += delta
	# Behind the black, every framing is drawn once or twice, so that no shader is made later.
	if _drawn < WARM_FRAMES * FRAMINGS.size():
		_place_camera(_camera, (_drawn / WARM_FRAMES + 1) % FRAMINGS.size(), 0.0)
		_drawn += 1
	var steady := _drawn >= WARM_FRAMES * FRAMINGS.size() and delta < 0.05 or _waited > WARM_LIMIT
	# One slow frame must not swallow a part of the opening.
	var next := _opening + minf(delta, 0.05) * (HURRY if _hurry else 1.0)
	_opening = next if steady else minf(next, PICTURE_IN[0] - 0.01)
	_play_opening(_opening)
	if _opening >= MENU_IN[1]:
		_finish_opening()


func _play_opening(at: float) -> void:
	_set_sea(smoothstep(0.0, 1.6, at))
	_black.modulate.a = 1.0 - smoothstep(PICTURE_IN[0], PICTURE_IN[1], at)
	_set_parts(smoothstep(TITLE_IN[0], TITLE_IN[1], at), smoothstep(MENU_IN[0], MENU_IN[1], at))


func _finish_opening() -> void:
	if _opening < 0.0:
		return
	_opening = -1.0
	_set_sea(1.0)
	_black.visible = false
	_set_parts(1.0, 1.0)


func _set_parts(title: float, menu: float) -> void:
	if _opening >= 0.0:
		for part: CanvasItem in [_page.footer, _page.rule, _page.content, _hint]:
			var old: Variant = part.get_meta(&"kit_tween") if part.has_meta(&"kit_tween") else null
			if old is Tween:
				(old as Tween).kill()
		_page.content.modulate.a = 1.0
		_page.content.position = Vector2.ZERO
	_lockup.modulate.a = title
	for part: CanvasItem in [_steps[step] if step != Step.CREDITS else _home, _page.footer, _page.rule, _hint]:
		part.modulate.a = menu


func _set_sea(loud: float) -> void:
	var bus := AudioServer.get_bus_index("OceanWind")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, lerpf(-36.0, 0.0, sqrt(loud)))


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	var pressed := event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton)
	if _opening >= 0.0:
		if pressed and not _hurry:
			_hurry = true
			get_viewport().set_input_as_handled()
		return
	if _is_leaving and not event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()
	elif step == Step.HOME and _page.visible and not _page.is_asking() and event.is_action_pressed("toggle_night"):
		get_viewport().set_input_as_handled()
		GameState.toggle_night()
	elif step == Step.CREDITS and _paper.visible:
		var way := {&"ui_up": -1, &"ui_down": 1, &"ui_page_up": -5, &"ui_page_down": 5}
		for action: StringName in way:
			if event.is_action_pressed(action, true):
				_credits.scroll_vertical += way[action] * 110
				get_viewport().set_input_as_handled()
				return


# --- Credits ---

## The words of assets/ATTRIBUTION.md, without its checksums and code marks.
func _build_credits() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_paper.content.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var title := KitText.new("Credits", KitType.DISPLAY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_credits_back = KitItem.new("Back", "Return to the title.")
	_credits_back.size_flags_vertical = Control.SIZE_SHRINK_END
	_credits_back.pressed.connect(step_back)
	top.add_child(_credits_back)
	column.add_child(_space(10))
	column.add_child(KitRule.new())
	column.add_child(_space(10))
	_credits.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_credits.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_credits.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_credits.focus_mode = Control.FOCUS_NONE
	column.add_child(_credits)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	var columns := HFlowContainer.new()  # Two columns, or one if the text is large.
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("h_separation", 64)
	_credits.add_child(columns)
	columns.add_child(list)
	column.add_child(_space(8))
	column.add_child(KitRule.new())
	var source := FileAccess.get_file_as_string("res://assets/ATTRIBUTION.md")
	var long := 0
	for entry: Array in read_credits(source):
		if entry[0] == KitType.HEADING:
			if long * 2 > source.length() and columns.get_child_count() == 1:
				list = list.duplicate(0) as VBoxContainer
				for old in list.get_children():
					old.free()
				columns.add_child(list)
			list.add_child(_space(26))
		var text := KitText.new(entry[1], entry[0], "brass" if entry[0] == KitType.LABEL else "text")
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(text)
		long += int(entry[1].length() * 1.1)


## [style, words] for each heading and paragraph.
static func read_credits(source: String) -> Array:
	var link := RegEx.create_from_string("\\[([^\\]]+)\\]\\([^)]*\\)")
	var hash_ := RegEx.create_from_string("[`(]*[0-9a-f]{40,64}[`)]*")
	var number := RegEx.create_from_string("^[0-9]+\\. ")
	var entries := []
	for raw in source.split("\n"):
		var line := raw.strip_edges()
		if line == "" or line.begins_with("---") or line.begins_with("|--") or line.begins_with("| --") or line.begins_with("# "):
			continue
		if hash_.search(line) != null and not line.begins_with("|") or line.contains("Checksum"):
			continue
		line = link.sub(hash_.sub(line, "", true), "$1", true).replace("**", "").replace("`", "")
		if line.begins_with("### "):
			entries.append([KitType.LABEL, number.sub(line.trim_prefix("### "), "")])
		elif line.begins_with("## "):
			entries.append([KitType.HEADING, line.trim_prefix("## ")])
		elif line.begins_with("|"):
			var cells := Array(line.split("|")).map(func(c: String) -> String: return c.strip_edges()).filter(func(c: String) -> bool: return c != "")
			entries.append([KitType.READING, ". ".join(cells)])
		else:
			entries.append([KitType.READING, line.trim_prefix("- ")])
	return entries
