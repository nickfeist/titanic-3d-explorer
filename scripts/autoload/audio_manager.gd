extends Node

## Manages Godot audio buses, dynamic indoor low-pass filtering on OceanWind,
## room tone crossfades, surface-aware footsteps, and tactile/UI sound effects.

const BUS_AMBIENT := "Ambient"
const BUS_OCEAN := "OceanWind"
const BUS_SFX := "SFX"
const BUS_UI := "UI"
const LOOPS: Array[String] = [
	"ocean_wind", "bridge_tone", "marconi_tone", "staircase_tone", "cafe_tone",
	"second_class_tone", "third_class_tone", "boiler_room_tone",
]
const SILENT_DB := -60.0

var _ocean_player: AudioStreamPlayer
var _room_tone_player: AudioStreamPlayer
var _room_tone_fading: AudioStreamPlayer  # the previous room's tone, on its way out
var _sfx_player: AudioStreamPlayer
var _sfx_player_alt: AudioStreamPlayer
var _ui_player: AudioStreamPlayer

var _ocean_lpf: AudioEffectLowPassFilter
var _target_cutoff_hz: float = 18000.0
var _target_ocean_db: float = -8.0
var _target_room_db: float = -40.0
var _current_room_profile: String = "exterior"
var _step_toggle: int = 0

var _streams: Dictionary = {}


func _ready() -> void:
	_setup_buses()
	_preload_streams()
	_setup_players()
	GameState.settings_changed.connect(_apply_volumes)
	_apply_volumes()
	set_environment_profile("exterior", true)


func _setup_buses() -> void:
	_ensure_bus(BUS_AMBIENT, "Master")
	_ensure_bus(BUS_OCEAN, BUS_AMBIENT)
	_ensure_bus(BUS_SFX, "Master")
	_ensure_bus(BUS_UI, "Master")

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
		"step_teak_1": "res://assets/audio/footstep_teak_1.wav",
		"step_teak_2": "res://assets/audio/footstep_teak_2.wav",
		"step_steel_1": "res://assets/audio/footstep_steel_1.wav",
		"step_steel_2": "res://assets/audio/footstep_steel_2.wav",
		"staircase_tone": "res://assets/audio/grand_staircase_tone.wav",
		"cafe_tone": "res://assets/audio/cafe_parisien_tone.wav",
		"step_marble_1": "res://assets/audio/footstep_marble_1.wav",
		"step_marble_2": "res://assets/audio/footstep_marble_2.wav",
		"step_carpet_1": "res://assets/audio/footstep_carpet_1.wav",
		"step_carpet_2": "res://assets/audio/footstep_carpet_2.wav",
		"step_linoleum_1": "res://assets/audio/footstep_linoleum_1.wav",
		"step_linoleum_2": "res://assets/audio/footstep_linoleum_2.wav",
		"second_class_tone": "res://assets/audio/second_class_tone.wav",
		"third_class_tone": "res://assets/audio/third_class_tone.wav",
		"boiler_room_tone": "res://assets/audio/boiler_room_tone.wav",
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

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "SFXPlayer"
	_sfx_player.bus = BUS_SFX
	add_child(_sfx_player)

	_sfx_player_alt = AudioStreamPlayer.new()
	_sfx_player_alt.name = "SFXPlayerAlt"
	_sfx_player_alt.bus = BUS_SFX
	add_child(_sfx_player_alt)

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
		_ocean_player.volume_db = lerpf(_ocean_player.volume_db, _target_ocean_db, rate)
	if _room_tone_player != null:
		_room_tone_player.volume_db = lerpf(_room_tone_player.volume_db, _target_room_db, rate)
	if _room_tone_fading != null and _room_tone_fading.playing:
		_room_tone_fading.volume_db = lerpf(_room_tone_fading.volume_db, SILENT_DB, rate)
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
	## "grand_staircase", "cafe_parisien", "second_class", "third_class", "boiler_room"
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
			_target_room_db = -42.0
		_:
			_target_cutoff_hz = 18000.0
			_target_ocean_db = -8.0
			_target_room_db = -42.0
	if immediate:
		if _ocean_lpf != null:
			_ocean_lpf.cutoff_hz = _target_cutoff_hz
		if _ocean_player != null:
			_ocean_player.volume_db = _target_ocean_db
		if _room_tone_player != null:
			_room_tone_player.volume_db = _target_room_db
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
		_room_tone_player.play()
	elif not _room_tone_player.playing:
		_room_tone_player.play()


func play_footstep(surface: String = "teak") -> void:
	_step_toggle = 1 - _step_toggle
	var suffix := "_1" if _step_toggle == 0 else "_2"
	var key := "step_teak" + suffix
	match surface:
		"steel":
			key = "step_steel" + suffix
		"marble":
			key = "step_marble" + suffix
		"carpet":
			key = "step_carpet" + suffix
		"linoleum":
			key = "step_linoleum" + suffix
	if _streams.has(key):
		_sfx_player_alt.stream = _streams[key]
		_sfx_player_alt.pitch_scale = randf_range(0.94, 1.06)
		_sfx_player_alt.volume_db = -11.0
		_sfx_player_alt.play()


func play_sfx(key: String, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	if not _streams.has(key):
		return
	var player := _sfx_player if not _sfx_player.playing else _sfx_player_alt
	player.stream = _streams[key]
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


func play_ui(key: String, volume_db: float = -7.0) -> void:
	if not _streams.has(key):
		return
	_ui_player.stream = _streams[key]
	_ui_player.volume_db = volume_db
	_ui_player.play()
