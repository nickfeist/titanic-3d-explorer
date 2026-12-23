class_name MiniInteraction
extends Node3D

## Base for every activity. Place one in a scene, set interaction_id and fact_id, and give
## its story in data/facts the same interaction_id. main.gd finds it by ID and does the rest.
##
## An activity fills in _play(), _reset(), _play_demo() and handle_interaction_input(). It
## makes every timer, sound and movement with after(), play_sound(), start_loop() and
## animate(), so that all of them stop when it is closed.

signal interaction_closed(open_dossier: bool)
## The overlay shows this text on its status line.
signal status_changed(text: String)

@export var interaction_id := ""
@export var fact_id := ""
## An InteractionOverlay script holding the activity's own controls. Empty for none.
@export var overlay_script: Script

var is_active := false
var demo_running := false
var status := ""

## Goes up whenever pending work is cancelled, so older timers know to do nothing.
var _work_id := 0
var _tweens: Array[Tween] = []
var _sounds: Array[String] = []
## Loop key -> the ID that AudioManager.play_loop() gave.
var _loops: Dictionary = {}


## Godot calls this at every level of a script's ancestry, so an activity is free to have
## its own _ready() and _exit_tree().
func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		add_to_group("mini_interaction")
	elif what == NOTIFICATION_EXIT_TREE:
		end_interaction()


# --- What an activity fills in ---

## Starts play, after start_interaction() and after replay().
func _play() -> void:
	pass


## Puts the prop back at its starting state at once, with no sound or movement.
func _reset() -> void:
	pass


## Plays the whole activity without input, using after(). Ends by calling finish_demo().
func _play_demo() -> void:
	finish_demo()


## Leaves the prop safe when the activity closes. Pending work has already stopped.
func _settle() -> void:
	_reset()


## Handles an event before the overlay's buttons see it. Returns true if it used the event.
func handle_interaction_input(_event: InputEvent) -> bool:
	return false


## The window lost focus, so a key or button may never be seen to come up. Let go of it.
func cancel_held_inputs() -> void:
	pass


# --- What main.gd and the overlay call ---

func get_interaction_id() -> String:
	return interaction_id


func start_interaction() -> void:
	if is_active:
		return
	is_active = true
	GameState.mark_fact_discovered(fact_id)
	GameState.mark_interaction_completed(interaction_id)
	_play()


## Safe to call at any moment, and does nothing if the activity is not running.
func end_interaction(open_dossier: bool = false) -> void:
	if not is_active:
		return
	is_active = false
	stop_work()
	_settle()
	interaction_closed.emit(open_dossier)


func replay() -> void:
	if not is_active:
		return
	stop_work()
	_reset()
	_play()


func play_captioned_demo() -> void:
	if not is_active or demo_running:
		return
	stop_work()
	_reset()
	demo_running = true
	_play_demo()


# --- Tools for activities ---

func finish_demo() -> void:
	demo_running = false


## Cancels every timer, movement and sound started with the tools below, and any demonstration.
func stop_work() -> void:
	_work_id += 1
	demo_running = false
	for tween in _tweens:
		tween.kill()
	_tweens.clear()
	for key: String in _loops.keys():
		stop_loop(key)
	for player: AudioStreamPlayer in AudioManager.find_children("*", "AudioStreamPlayer", true, false):
		if player.playing and player.stream != null:
			var file := player.stream.resource_path.get_file()
			if _sounds.any(func(key: String) -> bool: return file.begins_with(key)):
				player.stop()
	_sounds.clear()


## Calls `what` later, unless the activity is closed or replayed first.
func after(seconds: float, what: Callable) -> void:
	var id := _work_id
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if id == _work_id:
			what.call()
	)


## Moves a part, or sets it at once with reduced motion.
func animate(target: Object, property: NodePath, value: Variant, seconds: float) -> void:
	if GameState.is_reduced_motion():
		target.set_indexed(property, value)
		return
	_tweens = _tweens.filter(func(t: Tween) -> bool: return t.is_valid())
	var tween := create_tween()
	tween.tween_property(target, property, value, seconds).set_trans(Tween.TRANS_SINE)
	_tweens.append(tween)


## The caption is required: a visitor with the sound off must miss nothing.
func play_sound(key: String, caption: String, volume_db := -4.0, seconds := 3.0) -> void:
	if not key in _sounds:
		_sounds.append(key)
	AudioManager.play_sfx(key, volume_db)
	GameState.post_caption(caption, seconds)


func start_loop(key: String, caption: String, volume_db := -12.0, seconds := 3.0) -> void:
	GameState.post_caption(caption, seconds)
	if not _loops.has(key) and AudioManager.has_method("play_loop"):
		_loops[key] = AudioManager.call("play_loop", key, volume_db)


func stop_loop(key: String) -> void:
	if _loops.has(key):
		AudioManager.call("stop_loop", _loops[key])
		_loops.erase(key)


func set_status(text: String) -> void:
	status = text
	status_changed.emit(text)
