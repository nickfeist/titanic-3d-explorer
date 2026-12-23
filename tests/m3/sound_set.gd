extends RefCounted

## Checks for the Milestone 3 sounds and for AudioManager's overlapping voices and loops.
## The levels are measured in what Godot really mixes. Only a person can judge how they sound.

## Sound is mixed in real time, so these checks cannot run faster.
const REAL_TIME := true
const DIR := "res://assets/audio/"
const SOUNDS: Array[String] = [
	"morse_dot", "morse_dash", "lookout_bell", "telephone_ring", "telephone_lift", "door_warning_bell",
	"door_lever", "door_shut", "page_turn", "piano_c4", "piano_cs4", "piano_d4", "piano_ds4", "piano_e4",
	"piano_f4", "piano_fs4", "piano_g4", "piano_gs4", "piano_a4", "piano_as4", "piano_b4", "piano_c5",
	"whistle_distant", "crockery", "shovel_coal",
]
const LOOPS := {"door_rumble": "SFX", "crowd_murmur": "Ambient", "flag_flap": "Ambient"}
const CHORD: Array[String] = ["piano_c4", "piano_e4", "piano_g4", "piano_as4", "piano_d4", "piano_c5"]

var suite: SceneTree
var audio: Node
var state: Node
var _capture := AudioEffectCapture.new()


func check(tests: SceneTree, _main: Node, _space: Node3D) -> void:
	suite = tests
	audio = suite.root.get_node("AudioManager")
	state = suite.root.get_node("GameState")
	_check_files()
	_check_names()
	for key: String in LOOPS:
		_check_join(key)
	await _check_voices()
	await _check_activity()

	# The wind would hide what is being measured.
	audio._ocean_player.stop()
	audio._room_tone_player.stop()
	audio._room_tone_fading.stop()
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(0, _capture)
	for slider in ["master_volume", "ambient_volume", "sfx_volume"]:
		state.set_setting(slider, 1.0, false)
	await _check_chord()
	await _check_sliders()
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	for slider in ["master_volume", "ambient_volume", "sfx_volume"]:
		state.set_setting(slider, state._default_settings()[slider], false)
	audio._ocean_player.play()
	audio._room_tone_player.play()


func _check_files() -> void:
	var missing: Array = (SOUNDS + LOOPS.keys()).filter(func(key: String) -> bool:
		return not ResourceLoader.exists(DIR + key + ".wav") or not audio._streams.has(key))
	suite._assert(missing.is_empty(), "All 28 sounds exist and are found by name %s" % [missing])
	suite._assert(SOUNDS.all(func(key: String) -> bool: return _stream(key).loop_mode == AudioStreamWAV.LOOP_DISABLED),
		"The 25 short sounds end by themselves")
	suite._assert(LOOPS.keys().all(func(key: String) -> bool: return _stream(key).loop_mode == AudioStreamWAV.LOOP_FORWARD),
		"The 3 loops carry their own loop points")
	var clicks := SOUNDS.filter(func(key: String) -> bool:
		var heard := _mix(_stream(key), int(_stream(key).get_length() * AudioServer.get_mix_rate()))
		return absf(heard[0]) > 0.02 or absf(heard[heard.size() - 8]) > 0.002)
	suite._assert(clicks.is_empty(), "Every short sound starts and ends in silence %s" % [clicks])


## MiniInteraction.stop_work() stops every file whose name begins with a key it played.
func _check_names() -> void:
	var names: Array[String] = []
	for file in ResourceLoader.list_directory(DIR):
		names.append(file.get_basename())
	var clashes := []
	for key: String in audio._streams:
		for other in names:
			# door_wood is the old short name for door_wood_open, and has that file to itself
			if other.begins_with(key) and audio._streams[other] != audio._streams[key]:
				clashes.append("%s / %s" % [key, other])
	suite._assert(clashes.is_empty(), "No key is the start of another sound's file name %s" % [clashes])
	audio.play_sfx("no_such_sound")
	suite._assert(audio.play_loop("no_such_sound") == 0 and _heard().is_empty(), "A missing sound is silent")
	audio.stop_loop(0)


## Plays three rounds of a loop. A click at the join would be a burst of high-frequency energy.
func _check_join(key: String) -> void:
	for output_rate: float in [44100.0, 48000.0]:
		var join := _measure_join(_stream(key), output_rate)
		suite._assert(join.x < join.y and join.x < 2.5,
			"%s has no click at its join at %d Hz: %.2f times the median, %.2f at most inside it" % [key, output_rate, join.x, join.y])
	# The same measurement on loops cut short. By luck, one cut alone may happen to match.
	var bad := 0.0
	for cut: int in [20, 40, 100, 333]:
		var spoilt: AudioStreamWAV = _stream(key).duplicate()
		spoilt.loop_end -= cut
		bad = maxf(bad, _measure_join(spoilt, 44100.0).x)
	suite._assert(bad > 5.0, "%s: a badly cut loop would be noticed: %.2f times the median" % [key, bad])


## Returns the sharpest moment at the joins and inside the loop, as multiples of the median.
func _measure_join(stream: AudioStreamWAV, output_rate: float) -> Vector2:
	var rate := AudioServer.get_mix_rate()
	var per_sample := rate / stream.mix_rate
	var period := int((stream.loop_end - stream.loop_begin) * per_sample)
	var scale := rate / output_rate
	var size := int(period / scale)
	var heard := _mix(stream, size * 3 + 4000, scale)
	var first := stream.loop_end * per_sample / scale
	var middle := _sharpness(heard, int(first * 0.02), int(first * 0.98))
	middle.sort()
	var median: float = middle[middle.size() / 2]
	var worst := 0.0
	for lap in 2:
		var join := int(first + lap * float(size))
		worst = maxf(worst, _sharpness(heard, join - 8, join + 24).max())
	return Vector2(worst, middle[-1]) / median


func _check_voices() -> void:
	for key in CHORD:
		audio.play_sfx(key)
	audio.play_footstep("steel")
	await suite.create_timer(0.3).timeout
	audio.play_footstep("steel")
	var heard := _heard()
	suite._assert(audio._footstep_player.playing and CHORD.all(func(key: String) -> bool: return key + ".wav" in heard), "Six notes and footsteps sound together")
	audio.play_sfx("piano_c4")
	suite._assert(_heard().count("piano_c4.wav") == 1, "A key struck again takes its string back")
	for i in 3:
		audio.play_sfx("lookout_bell")
	suite._assert(_heard().count("lookout_bell.wav") == 3 and _heard().size() >= 9, "Bell strokes ring over each other and over the notes")
	for i in audio.SFX_VOICES:
		audio.play_sfx("whistle_distant")
	audio.play_sfx("page_turn")
	suite._assert("page_turn.wav" in _heard(), "A new sound is heard even when every voice is busy")
	_silence()


## The base from F01, with nothing filled in, driving the real AudioManager.
func _check_activity() -> void:
	var activity := MiniInteraction.new()
	suite.root.add_child(activity)
	activity.is_active = true
	activity.play_sound("piano_c4", "")
	audio.play_sfx("piano_cs4")
	audio.play_sfx("piano_c5")
	activity.play_sound("door_shut", "")
	audio.play_sfx("door_lever")
	activity.stop_work()
	var heard := _heard()
	heard.sort()
	suite._assert(heard == ["door_lever.wav", "piano_c5.wav", "piano_cs4.wav"], "An activity stops its own sounds and no others %s" % [heard])
	_silence()

	for key: String in LOOPS:
		activity.start_loop(key, "")
		activity.start_loop(key, "")
	heard = _heard()
	suite._assert(heard.size() == 3 and LOOPS.keys().all(func(key: String) -> bool: return key + ".wav" in heard), "An activity's loops start once each")
	activity.stop_loop("door_rumble")
	suite._assert(not "door_rumble.wav" in _heard(), "stop_loop() stops a machine at once")
	activity.start_loop("door_rumble", "")
	var other: int = audio.play_loop("door_rumble")
	activity.end_interaction()
	await suite.create_timer(audio.AMBIENT_FADE_SECONDS + 0.2).timeout
	suite._assert(_heard() == ["door_rumble.wav"], "Closing an activity stops its loops, but not the same loop started elsewhere")
	audio.stop_loop(other)
	audio.stop_loop(other)
	await suite.process_frame
	suite._assert(_heard().is_empty() and audio._playing_loops.is_empty()
		and audio.find_children("LoopPlayer*", "AudioStreamPlayer", true, false).is_empty(), "Stopped loops leave nothing behind")
	activity.free()


func _check_chord() -> void:
	var peaks: Array = SOUNDS.filter(func(key: String) -> bool: return key.begins_with("piano_")).map(func(key: String) -> float:
		return _peak(_mix(_stream(key), int(AudioServer.get_mix_rate()))))
	peaks.sort()
	var most: float = peaks.slice(-6).reduce(func(a: float, b: float) -> float: return a + b) * db_to_linear(-4.0)
	suite._assert(most < 1.0, "Any six notes stay below full scale, even if their peaks met: %.2f" % most)
	var peak := await _record(func() -> void:
		for key in CHORD:
			audio.play_sfx(key), 0.5)
	suite._assert(peak > 0.2 and peak < 1.0, "Six notes at once, with every slider at 100%%, peak at %.2f" % peak)


func _check_sliders() -> void:
	for start in range(0, SOUNDS.size(), 9):
		var group := SOUNDS.slice(start, start + 9)
		var play := func() -> void:
			for key in group:
				audio.play_sfx(key, -20.0)
		var full := await _record(play, 0.3)
		state.set_setting("sfx_volume", 0.0, false)
		var off := await _record(play, 0.3)
		state.set_setting("sfx_volume", 1.0, false)
		suite._assert(full > 0.01 and off < 0.0005, "Effects at 0%% silences %s to %s (%.3f to %.5f)" % [group[0], group[-1], full, off])
	var dash := func() -> void: audio.play_sfx("morse_dash")
	var loud := await _record(dash, 0.25)
	state.set_setting("sfx_volume", 0.5, false)
	var half := await _record(dash, 0.25)
	state.set_setting("sfx_volume", 1.0, false)
	suite._assert(absf(half / loud - 0.5) < 0.03, "Effects at 50%% halves a sound: %.3f to %.3f" % [loud, half])

	for key: String in LOOPS:
		var own := "sfx_volume" if LOOPS[key] == "SFX" else "ambient_volume"
		var others := "ambient_volume" if own == "sfx_volume" else "sfx_volume"
		var play := func() -> void: audio.play_loop(key)
		state.set_setting(others, 0.0, false)
		var on := await _record(play, 1.0)
		state.set_setting(others, 1.0, false)
		state.set_setting(own, 0.0, false)
		var off := await _record(play, 1.0)
		state.set_setting(own, 1.0, false)
		suite._assert(on > 0.01 and off < 0.0005, "%s obeys the %s slider alone (%.3f to %.5f)" % [key, LOOPS[key], on, off])


# --- Tools ---

func _stream(key: String) -> AudioStreamWAV:
	return audio._streams[key]


## What Godot's own mixer makes of a stream, one channel.
func _mix(stream: AudioStream, frames: int, scale := 1.0) -> PackedFloat32Array:
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	var out := PackedFloat32Array()
	for frame in playback.mix_audio(scale, frames):
		out.append(frame.x)
	return out


func _peak(samples: PackedFloat32Array) -> float:
	var peak := 0.0
	for s in samples:
		peak = maxf(peak, absf(s))
	return peak


## The sharpest corner in the wave in each run of 32 samples, starting one run every `step`.
func _sharpness(samples: PackedFloat32Array, from: int, to: int, step := 32) -> Array:
	var out := []
	for block in range(maxi(from, 2), to - 31, step):
		var most := 0.0
		for i in range(block, block + 32):
			most = maxf(most, absf(samples[i] - 2.0 * samples[i - 1] + samples[i - 2]))
		out.append(most)
	return out


## Plays something and returns the peak reaching the Master bus.
func _record(play: Callable, seconds: float) -> float:
	_silence()
	await suite.create_timer(0.1).timeout
	_capture.clear_buffer()
	play.call()
	await suite.create_timer(seconds).timeout
	var peak := 0.0
	for frame in _capture.get_buffer(_capture.get_frames_available()):
		peak = maxf(peak, absf(frame.x))
	_silence()
	return peak


## The files of the short sounds and loops now playing.
func _heard() -> Array:
	var out := []
	for player: AudioStreamPlayer in audio.find_children("*", "AudioStreamPlayer", true, false):
		if player.playing and (player in audio._sfx_voices or player.name.begins_with("LoopPlayer")):
			out.append(player.stream.resource_path.get_file())
	return out


func _silence() -> void:
	for voice: AudioStreamPlayer in audio._sfx_voices:
		voice.stop()
	for id: int in audio._playing_loops.keys():
		audio._playing_loops[id].stop()
		audio.stop_loop(id)
