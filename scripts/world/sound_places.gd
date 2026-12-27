extends Node
## Places the ship's sounds: how loud each is where the visitor stands, the echo of each
## room, the creaks, and the crack of the wireless spark. AudioManager owns one.

## Loop name -> [bus, level in dB where it is loudest].
const LAYERS := {
	"wash_bow": ["OceanWind", -8.0], "wash_hull": ["OceanWind", -10.0], "wake_stern": ["OceanWind", -9.0],
	"deck_wind": ["OceanWind", -14.0], "halyard_tap": ["OceanWind", -11.0], "funnel_roar": ["OceanWind", -13.0],
	"steam_hiss": ["OceanWind", -19.0], "engine_hum": ["Ambient", -15.0],
	"flag_flap": ["OceanWind", -15.0], "crowd_murmur": ["Ambient", -19.0],
}
const POINT_SOURCES := ["halyard_tap", "flag_flap", "funnel_roar", "steam_hiss"]
const STAFF := Vector3(0, Ensign.HEAD, Ensign.STAFF)
const DECK := ["exterior", "bridge_sheltered", "promenade_enclosed", "crows_nest_exposed"]
## Echo: wet, room size, damping, pre-delay in ms. Open deck has none.
const ECHOES := {
	"open": [0.0, 0.2, 0.5, 10.0],
	"promenade_enclosed": [0.05, 0.35, 0.6, 15.0],
	"grand_staircase": [0.22, 0.75, 0.55, 25.0], # large and wooden
	"boiler_room": [0.26, 0.85, 0.15, 30.0], # large and iron
	"swimming_bath": [0.3, 0.7, 0.12, 22.0], # tiles, steel and water
	"cafe_parisien": [0.09, 0.4, 0.8, 12.0], # soft
	"library": [0.09, 0.4, 0.85, 12.0],
	"third_class": [0.11, 0.45, 0.45, 12.0], # the plain painted general room
	"cabin": [0.05, 0.12, 0.75, 4.0], # small and dry
	"marconi_room": [0.05, 0.12, 0.7, 4.0],
}
const HUM_IN_ROOMS := {"boiler_room": 1.0, "swimming_bath": 0.75, "third_class": 0.8, "second_class": 0.55, "cafe_parisien": 0.4, "grand_staircase": 0.35, "marconi_room": 0.3}
const FUNNELS: Array[float] = [-58.6, -23.86, 11.8]
const SILENT := 0.001

## Added to the sea's level: it comes nearer as an orbiting view comes low.
var sea_lift := 0.0
## Where tests stand to listen, and the hour they listen at. The camera and the sky otherwise.
var listener: Variant = null
var night_override := -1.0
var players := {} # Loop name -> player
var creak := AudioStreamPlayer.new()
var echo := [0.0, 0.2, 0.5, 10.0]
## Its own player, not one of the effect voices: it belongs to the key and stops with it.
var spark := AudioStreamPlayer.new()
var _gains := {}
var _clock := 0.0
var _creak_in := 9.0
var _activity := AudioStreamPlayer3D.new()
var _activity_in := 0.0
var _activity_place := ""
var _key: Node
var _marks := 0


func _ready() -> void:
	name = "SoundPlaces"
	for key: String in LAYERS:
		# Distance is already in levels(). Only point sources should pan with the camera.
		var player: Variant = AudioStreamPlayer3D.new() if key in POINT_SOURCES else AudioStreamPlayer.new()
		if player is AudioStreamPlayer3D:
			player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			player.panning_strength = 0.65
		player.name = "Place_" + key
		player.bus = LAYERS[key][0]
		player.stream = load("res://assets/audio/%s.wav" % key)
		add_child(player)
		players[key] = player
		_gains[key] = 0.0
	_activity.name = "RoomActivity"
	_activity.bus = "Ambient"
	_activity.unit_size = 4.5
	_activity.max_distance = 24.0
	_activity.max_db = -7.0
	add_child(_activity)
	spark.name = "SparkPlayer"
	spark.bus = "SFX"
	spark.volume_db = -10.0
	add_child(spark)
	creak.name = "CreakPlayer"
	creak.bus = "Ambient"
	add_child(creak)


## 1 within `near` metres, nothing beyond `far`.
static func _near(distance: float, near: float, far: float) -> float:
	return 1.0 - smoothstep(near, far, distance)


## How loud each layer is (0 to 1) for a listener at `at`, in the sound profile `place`.
static func levels(at: Vector3, place: String, night: float, space: String = "") -> Dictionary:
	var out := {}
	for key: String in LAYERS:
		out[key] = 0.0
	if place not in DECK:
		out.engine_hum = HUM_IN_ROOMS.get(place, 0.3)
		if place == "cafe_parisien" or (place == "third_class" and space == "General Room"):
			out.crowd_murmur = 1.0 - 0.55 * night
		return out
	var aft := clampf((at.z + 60.0) / 140.0, 0.0, 1.0)
	var low := clampf((22.0 - at.y) / 18.0, 0.0, 1.0)
	var off := Vector2(at.x, maxf(absf(at.z) - 135.0, 0.0)).length() # from the ship's centreline
	var rail := clampf(absf(at.x) / 13.0, 0.0, 1.0)
	var hull := _near(off, 20.0, 140.0)
	out.wash_bow = _near(at.distance_to(Vector3(0, 6, -130)), 15.0, 120.0)
	out.wash_hull = hull * (0.3 + 0.7 * rail) * (0.45 + 0.55 * low)
	out.wake_stern = _near(at.distance_to(Vector3(0, 6, 136)), 15.0, 120.0)
	var shelter := 0.35 if place in ["bridge_sheltered", "promenade_enclosed"] else 1.0
	out.deck_wind = shelter * clampf(0.2 + 0.8 * smoothstep(8.0, 29.0, at.y), 0.0, 1.0) * _near(off, 30.0, 250.0)
	out.engine_hum = (0.15 + 0.3 * aft + 0.3 * low) * _near(off, 15.0, 60.0)
	out.halyard_tap = (1.0 - night) * _near(at.distance_to(STAFF), 10.0, 45.0)
	out.flag_flap = _near(at.distance_to(STAFF), 6.0, 31.0) * (1.0 - smoothstep(0.25, 0.5, night))
	for z in FUNNELS:
		out.funnel_roar = maxf(out.funnel_roar, shelter * _near(at.distance_to(Vector3(0, 24, z)), 8.0, 45.0))
	for pipe in AirPuffs.STEAM:
		out.steam_hiss = maxf(out.steam_hiss, shelter * _near(at.distance_to(pipe), 14.0, 42.0))
	# A night at sea is calm.
	out.wash_hull *= 1.0 - 0.45 * night
	out.deck_wind *= 1.0 - 0.6 * night
	return out


static func sea_lift_at(at: Vector3, place: String) -> float:
	if place != "exterior" or (absf(at.x) < 20.0 and absf(at.z) < 140.0):
		return 0.0
	return 4.0 * (1.0 - smoothstep(4.0, 35.0, at.y))


static func echo_for(place: String, space: String = "") -> Array:
	if space.contains("Cabin") or space.contains("Stateroom"):
		return ECHOES.cabin
	if place == "second_class":
		return ECHOES.library
	return ECHOES.get(place, ECHOES.open)


## Softer when slow. Walking is 4.4 m/s.
func step_offset_db() -> float:
	var player := get_tree().root.find_child("Player", true, false) as CharacterBody3D
	if player == null:
		return 0.0
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	return 0.0 if speed < 0.05 else clampf((speed - 4.4) * 2.0, -7.0, 1.5)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var at: Variant = listener if listener != null else (camera.global_position if camera else null)
	var place: String = AudioManager.get_environment_profile()
	var night := night_override
	if night < 0.0:
		var atmosphere := get_tree().root.find_child("AtmosphereController", true, false)
		night = atmosphere.night_blend if atmosphere else 0.0
	var rate := clampf(delta * 2.5, 0.0, 1.0)
	_clock += delta
	sea_lift = sea_lift_at(at, place) if at != null else 0.0
	sea_lift -= 4.0 * night # The sea of that night was flat calm.
	var space: Node3D = null
	if place not in DECK:
		var manager := get_tree().root.find_child("InteriorManager", true, false)
		if manager and is_instance_valid(manager.active_space):
			space = manager.active_space
	var room_name := String(space.name) if space else ""
	var wanted := levels(at, place, night, room_name) if at != null else {}
	# Slow gusts that never quite repeat.
	var gust := 0.75 + 0.17 * sin(_clock * 0.43) + 0.08 * sin(_clock * 1.13 + 2.0)
	for key: String in players:
		var target: float = wanted.get(key, 0.0)
		_gains[key] = lerpf(_gains[key], target, rate)
		var gain: float = _gains[key] * (gust if key == "deck_wind" else 1.0)
		var player: Variant = players[key]
		# They are part of the sea: where the sea is stopped outright, so are they.
		if not AudioManager._ocean_player.playing:
			player.stop()
		elif gain > SILENT:
			if player is AudioStreamPlayer3D and at != null:
				var source := _source_point(key, at)
				player.position = player.position.lerp(source, rate) if player.playing else source
			player.volume_db = LAYERS[key][1] + linear_to_db(gain)
			if not player.playing:
				player.play(randf() * (player.stream.get_length() - 0.01))
		elif player.playing and target <= SILENT:
			player.stop()
	_set_echo(place, room_name, rate)
	_room_activity(place, space, delta)
	_creaks(place, delta)
	_hear_key(place)


static func _source_point(key: String, at: Vector3) -> Vector3:
	if key == "steam_hiss":
		var pipes := AirPuffs.STEAM
		return pipes[0] if at.distance_squared_to(pipes[0]) < at.distance_squared_to(pipes[1]) else pipes[1]
	if key == "funnel_roar":
		var nearest := FUNNELS[0]
		for z in FUNNELS:
			if absf(at.z - z) < absf(at.z - nearest):
				nearest = z
		return Vector3(0, 30, nearest)
	return STAFF


## Pick an occupied table or a working stoker in the visible room. Never carry a
## shovel through a door, or play the café while orbiting the ship from indoors.
func _room_activity(place: String, space: Node3D, delta: float) -> void:
	if not space or not AudioManager._ocean_player.playing:
		if _activity_place != "":
			_activity.stop()
			_activity_place = ""
		return
	if place != _activity_place:
		_activity.stop()
		_activity_place = place
		_activity_in = randf_range(2.0, 5.0)
		return
	if place not in ["cafe_parisien", "boiler_room"]:
		return
	_activity_in -= delta
	if _activity_in > 0.0:
		return
	var cafe := place == "cafe_parisien"
	_activity_in = 0.08
	var life := space.get_node_or_null("Life")
	if not life:
		return
	var sources: Array[Person] = []
	for person in life.get_children():
		if not person is Person or not person.here:
			continue
		if cafe and person.clip == &"sit":
			sources.append(person)
		elif not cafe and person.clip == &"work":
			# clips.py puts the blade into the coal at 0.45 s and tips it at 2.65 s.
			var stroke: float = person.work_time()
			if (stroke >= 0.38 and stroke <= 0.55) or GameState.is_reduced_motion():
				sources.append(person)
	if sources.is_empty():
		return
	_activity_in = randf_range(8.0, 19.0) if cafe else randf_range(3.4, 6.5)
	var source: Person = sources.pick_random()
	_activity.global_position = source.to_global(Vector3(0, 0.8 if cafe else 0.2, -0.45))
	_activity.stream = AudioManager._streams["crockery" if cafe else "shovel_coal"]
	_activity.pitch_scale = randf_range(0.92, 1.05) if cafe else randf_range(0.97, 1.03)
	_activity.volume_db = randf_range(-16.0, -12.0) if cafe else randf_range(-8.0, -5.0)
	_activity.play()


func _set_echo(place: String, space: String, rate: float) -> void:
	var target := echo_for(place, space)
	for i in 4:
		echo[i] = lerpf(echo[i], target[i], rate)
	var bus := AudioServer.get_bus_index("Room")
	var reverb := AudioServer.get_bus_effect(bus, 0) as AudioEffectReverb
	reverb.wet = echo[0]
	reverb.room_size = echo[1]
	reverb.damping = echo[2]
	reverb.predelay_msec = echo[3]
	AudioServer.set_bus_effect_enabled(bus, 0, echo[0] > 0.004)


func _creaks(place: String, delta: float) -> void:
	if place in DECK or not AudioManager._ocean_player.playing:
		creak.stop()
		return
	_creak_in -= delta
	if _creak_in <= 0.0:
		_creak_in = randf_range(7.0, 24.0)
		creak.stream = load("res://assets/audio/creak_%d.wav" % randi_range(1, 4))
		creak.pitch_scale = randf_range(0.85, 1.1)
		creak.volume_db = randf_range(-18.0, -12.0)
		creak.play()


## The crack follows the marks, as the spark behind the glass does.
func _hear_key(place: String) -> void:
	if place != "marconi_room" or is_instance_valid(_key):
		return
	for found in get_tree().root.find_children("*", "MiniInteraction", true, false):
		if found.has_signal("morse_changed"):
			_key = found
			_marks = (_key.get("marks") as String).length()
			_key.morse_changed.connect(_crack)
			_key.interaction_closed.connect(func(_open: bool) -> void: spark.stop())


func _crack() -> void:
	var marks: String = _key.get("marks")
	if marks.length() > _marks:
		spark.stream = load("res://assets/audio/spark_%s.wav" % ("dot" if marks.ends_with(".") else "dash"))
		spark.play()
	_marks = marks.length()
