extends Node

## Centralized input ownership router.
## Priority: transfer lock > top modal panel > active 3D prop interaction > camera/walk.
## Consumes E/click once so opening a panel cannot trigger a button underneath.

signal interact_requested()
signal toggle_map_requested()
signal toggle_log_requested()
signal toggle_pause_requested()
signal close_top_panel_requested()
signal exit_interaction_requested()
signal time_of_day_changed()

@export var player_path: NodePath
@export var orbit_rig_path: NodePath
@export var camera_rig_path: NodePath
@export var interior_manager_path: NodePath

var _player: Node
var _orbit_rig: Node
var _camera_rig: Node
var _interior_manager: Node

var _panel_stack: Array[Control] = []
var _active_interaction: Node = null
var _interaction_panel: Control = null
var _consume_release_guard: bool = false


func _ready() -> void:
	_player = get_node_or_null(player_path)
	_orbit_rig = get_node_or_null(orbit_rig_path)
	_camera_rig = get_node_or_null(camera_rig_path)
	_interior_manager = get_node_or_null(interior_manager_path)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		for holder: Node in [_player, _active_interaction]:
			if holder != null and holder.has_method("cancel_held_inputs"):
				holder.cancel_held_inputs()
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func push_panel(panel: Control) -> void:
	if panel == null:
		return
	if panel in _panel_stack:
		_panel_stack.erase(panel)
	_panel_stack.append(panel)
	_consume_release_guard = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_sync_mouse_and_player_lock()


func pop_panel(panel: Control) -> void:
	if panel in _panel_stack:
		_panel_stack.erase(panel)
	_sync_mouse_and_player_lock()


func clear_panels() -> void:
	_panel_stack.clear()
	_sync_mouse_and_player_lock()


func has_open_panel() -> bool:
	return not _panel_stack.is_empty()


func get_top_panel() -> Control:
	return _panel_stack[-1] if not _panel_stack.is_empty() else null


func set_active_interaction(node: Node, panel: Control = null) -> void:
	_active_interaction = node
	_interaction_panel = panel
	_sync_mouse_and_player_lock()


func has_active_interaction() -> bool:
	return _active_interaction != null


func capture_mouse_for_walk() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not has_open_panel() and _active_interaction == null and _is_first_person():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Gives movement and the mouse back to whichever view has them now.
func sync_controls() -> void:
	_sync_mouse_and_player_lock()


## Puts the keyboard back in a panel that has lost it, for example after a button hid itself.
func _recover_focus(event: InputEvent, panel: Control) -> void:
	if panel == null or not event.is_action_pressed("ui_focus_next") and not event.is_action_pressed("ui_focus_prev"):
		return
	if not PanelFocus.is_in(panel):
		PanelFocus.give(panel, PanelFocus.first_in(panel))
		get_viewport().set_input_as_handled()


func _sync_mouse_and_player_lock() -> void:
	var ui_blocking := has_open_panel() or _active_interaction != null
	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(ui_blocking or not _is_first_person())
	if DisplayServer.get_name() == "headless":
		return
	if ui_blocking or not _is_first_person():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _is_first_person() -> bool:
	if _camera_rig == null or not _camera_rig.has_method("get_mode_name"):
		return true
	return _camera_rig.get_mode_name() == "first_person"


func _is_orbit() -> bool:
	if _camera_rig == null or not _camera_rig.has_method("get_mode_name"):
		return false
	return _camera_rig.get_mode_name() == "orbit"


func _is_transferring() -> bool:
	return _interior_manager != null and bool(_interior_manager.get("is_transferring"))


func _input(event: InputEvent) -> void:
	if _is_transferring():
		if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return

	if _consume_release_guard and event is InputEventMouseButton and not (event as InputEventMouseButton).pressed:
		_consume_release_guard = false
		get_viewport().set_input_as_handled()
		return

	# Priority 1: Escape cascade
	# A controller's B steps back from an activity and the ship view. Pages hear it themselves.
	if event.is_action_pressed("pause_cancel") or event is InputEventJoypadButton and event.is_action_pressed("ui_cancel") and not has_open_panel() and (_active_interaction != null or _is_orbit()):
		get_viewport().set_input_as_handled()
		if has_open_panel():
			close_top_panel_requested.emit()
		elif _active_interaction != null:
			exit_interaction_requested.emit()
		elif _is_orbit():
			_camera_rig.toggle_orbit()
			_sync_mouse_and_player_lock()
		else:
			toggle_pause_requested.emit()
		return

	# Priority 2: Modal panels own keyboard/mouse (allow M/J toggles to close themselves)
	if has_open_panel():
		if event.is_action_pressed("toggle_map"):
			get_viewport().set_input_as_handled()
			toggle_map_requested.emit()
		elif event.is_action_pressed("toggle_log"):
			get_viewport().set_input_as_handled()
			toggle_log_requested.emit()
		else:
			_recover_focus(event, get_top_panel())
		return

	# Priority 3: Active 3D prop interaction (e.g., Engine Order Telegraph)
	if _active_interaction != null:
		if _active_interaction.has_method("handle_interaction_input"):
			if bool(_active_interaction.handle_interaction_input(event)):
				get_viewport().set_input_as_handled()
				return
		_recover_focus(event, _interaction_panel)
		return

	# Global exploration shortcuts (Walk or Orbit)
	if event.is_action_pressed("toggle_night"):
		get_viewport().set_input_as_handled()
		GameState.toggle_night()
		time_of_day_changed.emit()
		return

	if event.is_action_pressed("toggle_map"):
		get_viewport().set_input_as_handled()
		toggle_map_requested.emit()
		return

	if event.is_action_pressed("toggle_log"):
		get_viewport().set_input_as_handled()
		toggle_log_requested.emit()
		return

	if event.is_action_pressed("toggle_orbit"):
		get_viewport().set_input_as_handled()
		if _camera_rig != null:
			await _camera_rig.toggle_orbit()
			_sync_mouse_and_player_lock()
		return

	# Priority 4: Orbit camera controls
	if _is_orbit():
		if _orbit_rig != null and _orbit_rig.has_method("handle_input"):
			if bool(_orbit_rig.handle_input(event)):
				get_viewport().set_input_as_handled()
		return

	# Priority 5: First-person look & interact
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _player != null and _player.has_method("apply_mouse_look"):
			_player.apply_mouse_look((event as InputEventMouseMotion).relative)
		return

	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		interact_requested.emit()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
				return
			get_viewport().set_input_as_handled()
			interact_requested.emit()
			return
