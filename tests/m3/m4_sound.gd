extends RefCounted

## M4 sound, checked by measurement: the files, the loop joins, the echo of each room, where
## each source is loud, and the level of what Godot really mixes. Nobody hears it here.

const REAL_TIME := true
const Places := preload("res://scripts/world/sound_places.gd")
const LOOPS: Array[String] = [
	"ocean_wind_loop", "bridge_room_tone", "marconi_room_tone", "grand_staircase_tone", "cafe_parisien_tone",
	"wash_bow", "wash_hull", "wake_stern", "deck_wind", "steam_hiss", "engine_hum", "halyard_tap", "funnel_roar",
	"boiler_room_tone", "swimming_bath_tone", "third_class_tone", "second_class_tone",
]
const SURFACES: Array[String] = ["teak", "carpet", "linoleum", "steel", "marble"]
## Place -> [sound profile, where the visitor stands].
const STANDS := {
	"bow": ["exterior", Vector3(0, 17, -118)], "boat_deck": ["exterior", Vector3(10, 20, -40)],
	"stern": ["exterior", Vector3(0, 16, 122)], "crows_nest": ["crows_nest_exposed", Vector3(0, 30, -90)],
	"boiler_room": ["boiler_room", Vector3(0, -6, 0)], "swimming_bath": ["swimming_bath", Vector3(10, 3, -45)], "grand_staircase": ["grand_staircase", Vector3(0, 17, -45)],
}

var suite: SceneTree
var audio: Node
var places: Node
var _capture := AudioEffectCapture.new()


func check(tests: SceneTree, main: Node, _space: Node3D) -> void:
	suite = tests
	audio = suite.root.get_node("AudioManager")
	places = audio._places
	var state: Node = suite.root.get_node("GameState")
	var was: String = audio.get_environment_profile()
	_check_files()
	_check_places()
	_check_echoes()
	_check_steps()

	_capture.buffer_length = 3.0
	AudioServer.add_bus_effect(0, _capture)
	var index := AudioServer.get_bus_effect_count(0) - 1
	for slider in ["master_volume", "ambient_volume", "sfx_volume", "ui_volume"]:
		state.set_setting(slider, 1.0, false)
	await _check_mix()
	state.set_setting("ambient_volume", 0.0, false)
	_stand("boat_deck", 0.0)
	var muted: Array = await _listen(0.6)
	suite._assert(muted[1] < -70.0, "The Ambient slider silences the sea, wind and ship (%.1f)" % muted[1])
	state.set_setting("ambient_volume", 1.0, false)
	await _check_loudest()
	AudioServer.remove_bus_effect(0, index)
	for slider in ["master_volume", "ambient_volume", "sfx_volume", "ui_volume"]:
		state.set_setting(slider, state._default_settings()[slider], false)
	places.listener = null
	places.night_override = -1.0
	await _check_activity(main.get_node("InteriorManager"))
	audio.set_environment_profile(was, true)


func _check_files() -> void:
	var loud: Array = []
	var rough: Array = []
	for key in LOOPS:
		var stream: AudioStreamWAV = load("res://assets/audio/%s.wav" % key)
		# The import may compress, so the join is read from the file that was generated.
		var data := _samples("res://assets/audio/%s.wav" % key)
		var channels := 2 if stream.stereo else 1
		var begin := 32 * channels
		var end := data.size() - begin
		var width := 0.0
		var peak := 0.0
		var steepest := 0.0
		var square := 0.0
		for i in range(begin, end):
			peak = maxf(peak, absf(data[i]))
			square += data[i] * data[i]
			if i >= begin + channels:
				steepest = maxf(steepest, absf(data[i] - data[i - channels]))
			if stream.stereo and i % 2 == 0:
				width += pow(data[i] - data[i + 1], 2)
		if key.ends_with("_tone") or key in ["ocean_wind_loop", "wash_bow", "wash_hull", "wake_stern", "deck_wind"]:
			suite._assert(stream.stereo and width > 0.01 * square, "%s has distinct left and right channels" % key)
		print("  %s: peak %.1f dB, rms %.1f dB, %.1f s" % [key, linear_to_db(peak),
			linear_to_db(sqrt(square / (end - begin))), stream.get_length()])
		if peak > db_to_linear(-3.0):
			loud.append(key)
		if stream.loop_mode != AudioStreamWAV.LOOP_FORWARD or stream.get_length() < 10.0 \
				or stream.loop_begin != 32 or stream.loop_end * channels != end \
				or data.slice(0, begin) != data.slice(end - begin, end) or data.slice(end) != data.slice(begin, 2 * begin) \
				or absf(data[begin] - data[end - channels]) > steepest or absf(data[begin + channels - 1] - data[end - 1]) > steepest:
			rough.append(key)
	suite._assert(loud.is_empty(), "Every loop peaks under -3 dBFS %s" % [loud])
	suite._assert(rough.is_empty(), "Every loop lasts 10 s or more and joins without a step %s" % [rough])


func _samples(path: String) -> PackedFloat32Array:
	var bytes := FileAccess.get_file_as_bytes(path)
	var out := PackedFloat32Array()
	out.resize(bytes.decode_u32(40) / 2)
	for i in out.size():
		out[i] = bytes.decode_s16(44 + i * 2) / 32768.0
	return out


func _at(place: String, night: float = 0.0) -> Dictionary:
	return Places.levels(STANDS[place][1], STANDS[place][0], night)


func _check_places() -> void:
	var bow := _at("bow")
	var mid := _at("boat_deck")
	var stern := _at("stern")
	var nest := _at("crows_nest")
	suite._assert(bow.wash_bow > mid.wash_bow and bow.wash_bow > stern.wash_bow, "The bow wave is loudest near the bow")
	suite._assert(stern.wake_stern > mid.wake_stern and stern.wake_stern > bow.wake_stern, "The wake is loudest at the stern")
	var rail: Dictionary = Places.levels(Vector3(13, 12, 0), "exterior", 0.0)
	suite._assert(rail.wash_hull > Places.levels(Vector3(0, 20, 0), "exterior", 0.0).wash_hull, "The wash is louder at a low rail")
	suite._assert(nest.deck_wind > mid.deck_wind and mid.deck_wind > Places.levels(Vector3(9, 9, 0), "exterior", 0.0).deck_wind,
		"The wind rises with the deck")
	suite._assert(Places.levels(Vector3(0, -2, 90), "exterior", 0.0).engine_hum > Places.levels(Vector3(0, 20, -90), "exterior", 0.0).engine_hum,
		"The engines are felt more aft and below")
	suite._assert(stern.halyard_tap > 0.5 and _at("stern", 1.0).halyard_tap == 0.0, "The halyard taps at the stern by day only")
	var funnel: Dictionary = Places.levels(Vector3(5, 20, -24), "exterior", 0.0)
	suite._assert(funnel.funnel_roar > 0.8 and bow.funnel_roar == 0.0, "The funnels roar close by")
	suite._assert(Places.levels(AirPuffs.STEAM[0] + Vector3(2, -18, 0), "exterior", 0.0).steam_hiss > 0.5 and stern.steam_hiss == 0.0,
		"Steam hisses near the exhaust pipes")
	suite._assert(stern.flag_flap > 0.5 and _at("stern", 1.0).flag_flap == 0.0 and bow.flag_flap == 0.0,
		"The flag is audible by the stern staff only while flying")
	for key in Places.POINT_SOURCES:
		suite._assert(places.players[key] is AudioStreamPlayer3D and places.players[key].bus == "OceanWind",
			"%s follows the listener's heading and the outdoor filter" % key)
	var room := Places.levels(Vector3.ZERO, "third_class", 0.0, "General Room")
	var cabin := Places.levels(Vector3.ZERO, "third_class", 0.0, "Cabin")
	suite._assert(room.crowd_murmur > 0.0 and cabin.crowd_murmur == 0.0, "Conversation stays in the general room")
	var inside := _at("grand_staircase")
	suite._assert(inside.keys().all(func(key: String) -> bool: return key == "engine_hum" or inside[key] == 0.0),
		"Indoors only the engines come through the placed sounds")
	suite._assert(Places.sea_lift_at(Vector3(80, 5, 0), "exterior") > 3.0 and Places.sea_lift_at(Vector3(80, 60, 0), "exterior") == 0.0,
		"The sea comes nearer as orbit comes low")


func _check_echoes() -> void:
	var stairs := Places.echo_for("grand_staircase")
	var boiler := Places.echo_for("boiler_room")
	var library := Places.echo_for("second_class", "SecondClassLibrary")
	var cabin := Places.echo_for("third_class", "ThirdClassCabin")
	suite._assert(stairs[1] > library[1] and boiler[2] < stairs[2] and boiler[1] > library[1], "Staircase large and wooden, boiler room large and iron")
	suite._assert(cabin[0] < library[0] and Places.echo_for("marconi_room")[1] < 0.2 and Places.echo_for("cafe_parisien")[2] >= 0.75,
		"Cabins and wireless room small and dry, library and café soft")
	var promenade: float = Places.echo_for("promenade_enclosed")[0]
	suite._assert(promenade > 0.0 and promenade <= 0.06 and Places.echo_for("exterior")[0] == 0.0, "A hint on the promenade, none on open deck")


func _check_steps() -> void:
	var repeats := 0
	var missing := 0
	for surface in SURFACES:
		var heard := {}
		var last: AudioStream = null
		for i in 60:
			audio.play_footstep(surface)
			var now: AudioStream = audio._footstep_player.stream
			repeats += int(now == last)
			last = now
			heard[now] = true
		missing += int(heard.size() != 5 or not last.resource_path.contains("footstep_" + surface))
	audio._footstep_player.stop()
	suite._assert(repeats == 0 and missing == 0, "Five steps to a surface, never the same twice running")


func _stand(place: String, night: float) -> void:
	audio.set_environment_profile(STANDS[place][0], true)
	places.listener = STANDS[place][1]
	places.night_override = night
	var wanted := _at(place, night)
	for key: String in wanted:
		places._gains[key] = wanted[key]


## [peak, rms] in dB of what reaches Master.
func _listen(seconds: float) -> Array:
	await suite.create_timer(0.3).timeout
	_capture.clear_buffer()
	await suite.create_timer(seconds).timeout
	var frames := _capture.get_buffer(_capture.get_frames_available())
	var peak := 0.0
	var square := 0.0
	for frame in frames:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		square += (frame.x * frame.x + frame.y * frame.y) * 0.5
	return [linear_to_db(peak), linear_to_db(sqrt(square / maxi(frames.size(), 1)))]


func _check_mix() -> void:
	var peaks: Array = []
	var levels: Array = []
	for place: String in STANDS:
		for night in [0.0, 1.0]:
			_stand(place, night)
			var heard: Array = await _listen(1.5)
			print("  mix %s %s: peak %.1f dB, rms %.1f dB" % [place, "night" if night else "day", heard[0], heard[1]])
			peaks.append(heard[0])
			levels.append(heard[1])
		var outside: bool = STANDS[place][0] in Places.DECK
		var running: Array = places.players.keys().filter(func(key: String) -> bool: return places.players[key].playing and key != "engine_hum")
		if not outside:
			suite._assert(running.is_empty() and audio._target_cutoff_hz < 1000.0, "%s: the outdoors is muffled and its sources stopped %s" % [place, running])
	suite._assert(peaks.max() <= -3.0, "Every place peaks under -3 dBFS")
	suite._assert(levels.min() > -55.0 and levels.max() < -14.0, "Every place is audible and none is loud")


func _check_loudest() -> void:
	_stand("boiler_room", 0.0)
	places._creak_in = 0.0
	await suite.process_frame
	await suite.process_frame
	suite._assert(places.creak.playing, "A room creaks")
	_stand("bow", 0.0)
	await suite.process_frame
	await suite.process_frame
	suite._assert(not places.creak.playing, "The creak stops on leaving the room")
	for key in ["whistle_distant", "door_warning_bell", "lookout_bell", "telephone_ring", "telegraph_bell", "shovel_coal", "door_shut", "spark_dash", "morse_dash"]:
		audio.play_sfx(key, 6.0)
		audio.play_sfx(key, 6.0)
	var heard: Array = await _listen(0.8)
	suite._assert(heard[0] <= -2.9, "With everything sounding at once the peak stays at -3 dBFS (%.1f)" % heard[0])
	for voice: AudioStreamPlayer in audio._sfx_voices:
		voice.stop()


func _check_activity(manager: Node) -> void:
	var state := suite.root.get_node("GameState")
	var still: bool = state.is_reduced_motion()
	for room in ["cafe_parisien", "boiler_room"]:
		state.set_setting("reduced_motion", room != "boiler_room", false)
		var arrived: bool = await manager.travel_to_location(room, false, true)
		await suite._until(func() -> bool: return places._activity_place == room)
		places._activity_in = 0.0
		await suite._until(func() -> bool: return places._activity.playing)
		var key := "crockery" if room == "cafe_parisien" else "shovel_coal"
		suite._assert(arrived and places._activity.playing and places._activity.stream == audio._streams[key]
			and places._activity.bus == "Ambient", "%s plays at a person in %s" % [key, room])
		if room == "cafe_parisien":
			suite._assert(places.players.crowd_murmur.playing, "Café patrons are audible")
		await manager.exit_current_interior(false, true)
		await suite._until(func() -> bool: return places._activity_place.is_empty())
		suite._assert(not places._activity.playing, "%s stops when going on deck" % key)
	state.set_setting("reduced_motion", still, false)
	await suite.create_timer(2.0).timeout
	suite._assert(not audio._room_tone_player.playing and not audio._room_tone_fading.playing,
		"Indoor ambience fades out completely on deck")
