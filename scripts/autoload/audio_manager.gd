extends Node

## Manages Godot audio buses, dynamic indoor low-pass filtering on OceanWind,
## room tone crossfades, surface-aware footsteps, and tactile/UI sound effects.

const BUS_AMBIENT := "Ambient"
const BUS_OCEAN := "OceanWind"
const BUS_SFX := "SFX"
const BUS_UI := "UI"
## Short sounds pass through the echo of the room on their way to Master.
const BUS_ROOM := "Room"
const PEAK_CEILING_DB := -3.0
const SoundPlaces := preload("res://scripts/world/sound_places.gd")
const STEP_DB := -14.0
const STEP_VARIANTS := 5
const LOOPS: Array[String] = [
	"ocean_wind", "bridge_tone", "marconi_tone", "staircase_tone", "cafe_tone",
	"second_class_tone", "third_class_tone", "boiler_room_tone", "swimming_bath_tone",
]
const SILENT_DB := -60.0
const SOUND_DIR := "res://assets/audio/"
## How many short sounds can overlap. When all are busy, the oldest gives way.
const SFX_VOICES := 20
## Loops that belong to the surroundings. They use the Ambient slider and fade in and out.
const AMBIENT_LOOPS: Array[String] = ["crowd_murmur", "flag_flap"]
const AMBIENT_FADE_SECONDS := 0.6

var _ocean_player: AudioStreamPlayer
var _room_tone_player: AudioStreamPlayer
var _room_tone_fading: AudioStreamPlayer  # the previous room's tone, on its way out
var _sfx_voices: Array[AudioStreamPlayer] = []  # the one used longest ago comes first
var _footstep_player: AudioStreamPlayer
var _playing_loops: Dictionary = {}  # ID from play_loop() -> its player
var _last_loop_id := 0
var _ui_player: AudioStreamPlayer

var _ocean_lpf: AudioEffectLowPassFilter
var _target_cutoff_hz: float = 18000.0
var _target_ocean_db: float = -8.0
var _target_room_db: float = SILENT_DB
var _current_room_profile: String = "exterior"
var _last_step: int = 0
var _places: SoundPlaces

var _streams: Dictionary = {}


func _ready() -> void:
	_setup_buses()
	_preload_streams()
	_setup_players()
	GameState.settings_changed.connect(_apply_volumes)
	_apply_volumes()
	set_environment_profile("exterior", true)
	_places = SoundPlaces.new()
	add_child(_places)


func _setup_buses() -> void:
	_ensure_bus(BUS_AMBIENT, "Master")
	_ensure_bus(BUS_OCEAN, BUS_AMBIENT)
	_ensure_bus(BUS_ROOM, "Master")
	_ensure_bus(BUS_SFX, BUS_ROOM)
	_ensure_bus(BUS_UI, "Master")

	# However much sounds at once, the whole stays under the ceiling.
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = PEAK_CEILING_DB
	AudioServer.add_bus_effect(0, limiter)
	var echo := AudioEffectReverb.new()
	echo.dry = 1.0
	echo.wet = 0.0
	var room_idx := AudioServer.get_bus_index(BUS_ROOM)
	AudioServer.add_bus_effect(room_idx, echo)
	AudioServer.set_bus_effect_enabled(room_idx, 0, false)

	var ocean_idx := AudioServer.get_bus_index(BUS_OCEAN)
	if ocean_idx >= 0:
		var found := false
		for i in range(AudioServer.get_bus_effect_count(ocean_idx)):
			var eff := AudioServer.get_bus_effect(ocean_idx, i)
			if eff is AudioEffectLowPassFilter:
				_ocean_lpf = eff
				found = true
				break
		if not found:
			_ocean_lpf = AudioEffectLowPassFilter.new()
			_ocean_lpf.cutoff_hz = 18000.0
			_ocean_lpf.resonance = 0.5
			AudioServer.add_bus_effect(ocean_idx, _ocean_lpf)


func _ensure_bus(bus_name: String, send_to: String) -> void:
	if AudioServer.get_bus_index(bus_name) == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, send_to)


func _preload_streams() -> void:
	var paths := {
		"ocean_wind": "res://assets/audio/ocean_wind_loop.wav",
		"bridge_tone": "res://assets/audio/bridge_room_tone.wav",
		"marconi_tone": "res://assets/audio/marconi_room_tone.wav",
		"staircase_tone": "res://assets/audio/grand_staircase_tone.wav",
		"cafe_tone": "res://assets/audio/cafe_parisien_tone.wav",
		"second_class_tone": "res://assets/audio/second_class_tone.wav",
		"third_class_tone": "res://assets/audio/third_class_tone.wav",
		"boiler_room_tone": "res://assets/audio/boiler_room_tone.wav",
		"swimming_bath_tone": "res://assets/audio/swimming_bath_tone.wav",
		"telegraph_bell": "res://assets/audio/telegraph_bell.wav",
		"telegraph_reply": "res://assets/audio/telegraph_reply.wav",
		"door_wood": "res://assets/audio/door_wood_open.wav",
		"ladder_climb": "res://assets/audio/ladder_climb.wav",
		"ui_chime": "res://assets/audio/ui_chime.wav",
		"ui_click": "res://assets/audio/ui_click.wav",
	}
	for k in paths.keys():
		var p: String = paths[k]
		if ResourceLoader.exists(p):
			var st := ResourceLoader.load(p)
			# The newer loops carry their own loop points; the rest repeat from end to end
			if st is AudioStreamWAV and k in LOOPS and st.loop_mode == AudioStreamWAV.LOOP_DISABLED:
				st.loop_mode = AudioStreamWAV.LOOP_FORWARD
				st.loop_begin = 0
				st.loop_end = int(st.get_length() * float(st.mix_rate))
			_streams[k] = st
	# Every other sound goes by its file name, so a new one needs no change here
	for file in ResourceLoader.list_directory(SOUND_DIR):
		var key := file.get_basename()
		if file.get_extension() == "wav" and not _streams.has(key):
			_streams[key] = ResourceLoader.load(SOUND_DIR + file)


func _setup_players() -> void:
	_ocean_player = AudioStreamPlayer.new()
	_ocean_player.name = "OceanWindPlayer"
	_ocean_player.bus = BUS_OCEAN
	add_child(_ocean_player)

	_room_tone_player = AudioStreamPlayer.new()
	_room_tone_player.name = "RoomTonePlayer"
	_room_tone_player.bus = BUS_AMBIENT
	_room_tone_player.volume_db = -40.0
	add_child(_room_tone_player)

	_room_tone_fading = AudioStreamPlayer.new()
	_room_tone_fading.name = "RoomToneFadingPlayer"
	_room_tone_fading.bus = BUS_AMBIENT
	_room_tone_fading.volume_db = SILENT_DB
	add_child(_room_tone_fading)

	for i in SFX_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "SFXPlayer%d" % (i + 1)
		voice.bus = BUS_SFX
		add_child(voice)
		_sfx_voices.append(voice)

	_footstep_player = AudioStreamPlayer.new()
	_footstep_player.name = "FootstepPlayer"
	_footstep_player.bus = BUS_SFX
	add_child(_footstep_player)

	_ui_player = AudioStreamPlayer.new()
	_ui_player.name = "UIPlayer"
	_ui_player.bus = BUS_UI
	add_child(_ui_player)

	if _streams.has("ocean_wind"):
		_ocean_player.stream = _streams["ocean_wind"]
		_ocean_player.volume_db = _target_ocean_db
		_ocean_player.play()


func _process(delta: float) -> void:
	var rate := clampf(delta * 4.5, 0.0, 1.0)
	if _ocean_lpf != null:
		_ocean_lpf.cutoff_hz = lerpf(_ocean_lpf.cutoff_hz, _target_cutoff_hz, rate)
	if _ocean_player != null:
		_ocean_player.volume_db = lerpf(_ocean_player.volume_db, _target_ocean_db + _places.sea_lift, rate)
	if _room_tone_player != null and _room_tone_player.playing:
		_room_tone_player.volume_linear = lerpf(_room_tone_player.volume_linear, db_to_linear(_target_room_db), rate)
		if _target_room_db == SILENT_DB and _room_tone_player.volume_db < SILENT_DB + 1.0:
			_room_tone_player.stop()
	if _room_tone_fading != null and _room_tone_fading.playing:
		_room_tone_fading.volume_linear = lerpf(_room_tone_fading.volume_linear, 0.0, rate)
		if _room_tone_fading.volume_db < SILENT_DB + 1.0:
			_room_tone_fading.stop()


func _apply_volumes() -> void:
	_set_bus_linear("Master", float(GameState.get_setting("master_volume", 0.85)))
	_set_bus_linear(BUS_AMBIENT, float(GameState.get_setting("ambient_volume", 0.75)))
	_set_bus_linear(BUS_SFX, float(GameState.get_setting("sfx_volume", 0.85)))
	_set_bus_linear(BUS_UI, float(GameState.get_setting("ui_volume", 0.70)))


func _set_bus_linear(bus_name: String, linear_val: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampf(linear_val, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, clamped <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.001)))


func set_environment_profile(profile: String, immediate: bool = false) -> void:
	## Profiles: "exterior", "bridge_sheltered", "promenade_enclosed", "crows_nest_exposed", "marconi_room",
	## "grand_staircase", "cafe_parisien", "second_class", "third_class", "boiler_room", "swimming_bath"
	_current_room_profile = profile
	match profile:
		"marconi_room":
			_target_cutoff_hz = 880.0
			_target_ocean_db = -21.0
			_target_room_db = -10.0
			_switch_room_tone("marconi_tone")
		"grand_staircase":
			_target_cutoff_hz = 620.0
			_target_ocean_db = -25.0
			_target_room_db = -12.0
			_switch_room_tone("staircase_tone")
		"cafe_parisien":
			_target_cutoff_hz = 1500.0
			_target_ocean_db = -17.0
			_target_room_db = -15.0
			_switch_room_tone("cafe_tone")
		"second_class":
			_target_cutoff_hz = 380.0
			_target_ocean_db = -27.0
			_target_room_db = -16.0
			_switch_room_tone("second_class_tone")
		"third_class":
			_target_cutoff_hz = 560.0
			_target_ocean_db = -21.0
			_target_room_db = -14.0
			_switch_room_tone("third_class_tone")
		"boiler_room":
			_target_cutoff_hz = 180.0
			_target_ocean_db = -46.0
			_target_room_db = -15.0
			_switch_room_tone("boiler_room_tone")
		"swimming_bath":
			_target_cutoff_hz = 420.0
			_target_ocean_db = -23.0
			_target_room_db = -13.0
			_switch_room_tone("swimming_bath_tone")
		"bridge_sheltered":
			_target_cutoff_hz = 4800.0
			_target_ocean_db = -13.0
			_target_room_db = -16.0
			_switch_room_tone("bridge_tone")
		"promenade_enclosed":
			_target_cutoff_hz = 3200.0
			_target_ocean_db = -14.5
			_target_room_db = -20.0
			_switch_room_tone("bridge_tone")
		"crows_nest_exposed":
			_target_cutoff_hz = 19500.0
			_target_ocean_db = -5.5
			_target_room_db = SILENT_DB
		_:
			_target_cutoff_hz = 18000.0
			_target_ocean_db = -8.0
			_target_room_db = SILENT_DB
	if immediate:
		if _ocean_lpf != null:
			_ocean_lpf.cutoff_hz = _target_cutoff_hz
		if _ocean_player != null:
			_ocean_player.volume_db = _target_ocean_db
		if _room_tone_player != null:
			_room_tone_player.volume_db = _target_room_db
			if _target_room_db == SILENT_DB:
				_room_tone_player.stop()
		if _room_tone_fading != null:
			_room_tone_fading.stop()


func get_environment_profile() -> String:
	return _current_room_profile


func _switch_room_tone(stream_key: String) -> void:
	if not _streams.has(stream_key) or _room_tone_player == null:
		return
	if _room_tone_player.stream != _streams[stream_key]:
		# Swap players, so the old room fades out under the new one instead of being cut off
		var previous := _room_tone_player
		_room_tone_player = _room_tone_fading
		_room_tone_fading = previous
		if _room_tone_player.stream == _streams[stream_key] and _room_tone_player.playing:
			return
		_room_tone_player.volume_db = SILENT_DB
		_room_tone_player.stream = _streams[stream_key]
	if not _room_tone_player.playing:
		_room_tone_player.play(randf() * (_room_tone_player.stream.get_length() - 0.01))


## A step is never the same recording twice running, and is softer when walking slowly.
func play_footstep(surface: String = "teak") -> void:
	if surface not in ["steel", "marble", "carpet", "linoleum"]:
		surface = "teak"
	_last_step = (_last_step + randi_range(1, STEP_VARIANTS - 1)) % STEP_VARIANTS
	var key := "footstep_%s_%d" % [surface, _last_step + 1]
	if _streams.has(key):
		_footstep_player.stream = _streams[key]
		_footstep_player.pitch_scale = randf_range(0.965, 1.035)
		_footstep_player.volume_db = STEP_DB + _places.step_offset_db() + randf_range(-1.5, 1.0)
		_footstep_player.play()


## Plays a short sound by its file name in assets/audio. Sounds overlap. A missing file is silent.
func play_sfx(key: String, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	if not _streams.has(key):
		return
	var stream: AudioStream = _streams[key]
	if _is_loop(stream):
		push_warning("AudioManager: %s never ends by itself. Use play_loop()." % key)
		return
	var voice := _free_voice(stream if key.begins_with("piano_") else null)
	_sfx_voices.erase(voice)
	_sfx_voices.append(voice)
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.play()


## A piano key that is struck again uses its own strings again, so it takes back its voice.
func _free_voice(same: AudioStream) -> AudioStreamPlayer:
	if same != null:
		for voice in _sfx_voices:
			if voice.playing and voice.stream == same:
				return voice
	for voice in _sfx_voices:
		if not voice.playing:
			return voice
	return _sfx_voices[0]


## Starts a sound that repeats until stop_loop() is given the ID returned here. The ID is 0
## if there is no such loop. Whoever starts a loop must stop it, including when it is removed.
func play_loop(key: String, volume_db: float = -12.0) -> int:
	if not _streams.has(key):
		return 0
	if not _is_loop(_streams[key]):
		push_warning("AudioManager: %s is not a loop. Use play_sfx()." % key)
		return 0
	_last_loop_id += 1
	var player := AudioStreamPlayer.new()
	player.name = "LoopPlayer%d" % _last_loop_id
	player.stream = _streams[key]
	player.bus = BUS_SFX
	player.volume_db = volume_db
	add_child(player)
	if key in AMBIENT_LOOPS:
		player.bus = BUS_AMBIENT
		player.volume_db = SILENT_DB
		_fade(player, volume_db)
	player.play()
	_playing_loops[_last_loop_id] = player
	return _last_loop_id


## Safe to call twice, or with 0.
func stop_loop(id: int) -> void:
	if not _playing_loops.has(id):
		return
	var player: AudioStreamPlayer = _playing_loops[id]
	_playing_loops.erase(id)
	if player.bus == BUS_AMBIENT and is_inside_tree():
		_fade(player, SILENT_DB).tween_callback(player.queue_free)
	else:
		player.stop()
		player.queue_free()


func _fade(player: AudioStreamPlayer, volume_db: float) -> Tween:
	if player.has_meta("fade"):
		player.get_meta("fade").kill()
	var tween := player.create_tween()
	tween.tween_property(player, "volume_linear", db_to_linear(volume_db), AMBIENT_FADE_SECONDS)
	player.set_meta("fade", tween)
	return tween


func _is_loop(stream: AudioStream) -> bool:
	return stream is AudioStreamWAV and stream.loop_mode != AudioStreamWAV.LOOP_DISABLED


func play_ui(key: String, volume_db: float = -7.0) -> void:
	if not _streams.has(key):
		return
	_ui_player.stream = _streams[key]
	_ui_player.volume_db = volume_db
	_ui_player.play()
