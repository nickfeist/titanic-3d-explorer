extends RefCounted

## Listens to the Morse key: every press sounds once, and nothing goes on sounding afterwards.

## Sound is mixed in real time, so these checks cannot run faster.
const REAL_TIME := true
const ROOM := "marconi_room"
const CALLS := "marconi_distress_calls"
## Longer than the longest sound the key makes.
const SETTLED := 0.6

var suite: SceneTree
var main: Node
var key: MiniInteraction


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	await main.interior_manager.travel_to_location(ROOM, false, true)
	key = main._find_interaction("morse_key")
	var longest := 0.0
	for file: String in ["morse_dot", "morse_dash"]:
		var stream := load("res://assets/audio/%s.wav" % file) as AudioStreamWAV
		suite._assert(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Morse sound: %s ends by itself" % file)
		longest = maxf(longest, stream.get_length())
	suite._assert(longest < 0.5, "Morse sound: the longest is %.2f s" % longest)

	_start()
	key.key_down("space")
	await _wait(0.1)
	var early := _sounding()
	key.key_up("space")
	suite._assert(early.is_empty() and _sounding() == ["morse_dot"], "Morse sound: a short tap sounds a dot")
	await _wait(SETTLED)
	suite._assert(_sounding().is_empty(), "Morse sound: and then silence")

	key.key_down("space")
	await _wait(0.4)
	suite._assert(_sounding() == ["morse_dash"], "Morse sound: a long press sounds a dash %s" % [_sounding()])
	await _wait(1.2)
	suite._assert(key.is_down() and _sounding().is_empty(), "Morse sound: a key still held after 1.6 s is silent")
	key.key_up("space")
	suite._assert(_sounding().is_empty(), "Morse sound: letting go late sounds nothing")

	key.key_down("space")
	await _wait(0.35)
	main.input_router._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _wait(SETTLED)
	suite._assert(_sounding().is_empty() and not key.is_down(), "Morse sound: losing the window leaves silence")

	key.key_down("space")
	await _wait(0.35)
	suite._assert(not _sounding().is_empty(), "Morse sound: a dash is sounding when the activity closes")
	main._on_exit_interaction()
	await _check_silent("closing during a dash")
	_start()
	key.play_example("SOS")
	await _wait(0.5)
	main._on_exit_interaction()
	await _check_silent("closing during an example")

	_start()
	key.key_down("space")
	await _wait(0.35)
	await main.interior_manager.travel_to_location("bow", false, true)
	await _check_silent("travelling away with the key held")

	# The scene goes while the key is down.
	await main.interior_manager.travel_to_location(ROOM, false, true)
	key = main._find_interaction("morse_key")
	key.start_interaction()
	key.key_down("space")
	await _wait(0.35)
	key.get_parent().remove_child(key)
	key.free()
	await _check_silent("freeing the key while it is held")


func _start() -> void:
	main._start_interaction_by_id("morse_key", main._find_hotspot_by_fact(CALLS))


## Silent at once, and still silent when anything pending would have sounded.
func _check_silent(how: String) -> void:
	await suite.process_frame
	await suite.process_frame
	var now := _sounding()
	await _wait(SETTLED)
	suite._assert(now.is_empty() and _sounding().is_empty(), "Morse sound: %s leaves silence" % how)


func _sounding() -> Array:
	return suite.root.get_node("AudioManager").find_children("*", "AudioStreamPlayer", true, false).filter(
		func(p: AudioStreamPlayer) -> bool: return p.playing and p.stream.resource_path.contains("morse_")).map(
		func(p: AudioStreamPlayer) -> String: return p.stream.resource_path.get_file().get_basename())


func _wait(seconds: float) -> void:
	await suite.create_timer(seconds).timeout
