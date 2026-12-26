extends MiniInteraction

## The watertight door between Boiler Rooms 6 and 5. The hand lever, or the switch on the
## bridge, frees the clutch, and the leaf falls by its own weight.
## Place it at the space's origin, in a room that has the moving parts named in PARTS. It adds
## the leaf's collider.
##
## Documented: 25 to 30 seconds, slow until the last two feet or so, then a free fall; the
## bell for 10 seconds before the bridge's switch. Reconstructed: how far the lever and
## clutch move, how the gears are joined, and how the door is raised again.
##
## The door moves with reduced motion too. The visitor starts it, it fills a small part of a
## view that stands still, and it is all there is to see. Only the shake is left out.

enum State { RAISED, WARNING, FALLING, SHUT, RAISING }

const PARTS: Array[String] = ["Leaf", "Lever", "Link", "Clutch", "Coupling", "Shaft"]

const Piano := preload("res://scripts/interactions/mini_interactions/piano.gd")
const SHADE := preload("res://assets/materials/watertight_door_shade.gdshader")
const DUST := preload("res://assets/materials/door_dust.gdshader")
const LEVER_KEY := KEY_L
const BRIDGE_KEY := KEY_B
const SPEED_KEY := KEY_F

## Metres from raised to shut. The leaf then stands 4 mm above the plates.
const DROP := 2.056
## In the middle of the documented 25 to 30 seconds.
const FALL_SECONDS := 28.0
## Wilding: the cylinders let go for the last 18 inches to 2 feet.
const FREE_DROP := 0.55
const GRAVITY := 9.8
const BELL_SECONDS := 10.0
const BELL_EVERY := 2.5
const FASTER := 5.0

const LEVER_PULLED := 0.30
const CLUTCH_FREE := Vector3(0, 0, -0.04)
## From the start of the pull until the door moves. The slack is taken up, the lever is thrown
## over, and the clutch comes out as it nears its stop.
const LEVER_SECONDS := 0.55
const SLACK := 0.035
const SLACK_SECONDS := 0.13
const THROW_SECONDS := 0.24
const CLUTCH_SECONDS := 0.16
## From the lever's boss to the pin of the rod that it moves.
const LINK_ARM := 0.085

## Metres from tooth to tooth of the racks, and the pinions' radius where they meet them.
const TOOTH := 0.04
const PINION_RADIUS := 0.083
## Share of its speed that the door loses and gains as each tooth takes the weight.
const COGGING := 0.5
## Winding the whole door up again.
const RAISE_SECONDS := 2.6
## The leaf springs off the sill once or twice before it lies still.
const REBOUND := 0.006
const REBOUND_SECONDS := 0.5
const SHAKE := 0.011
const DUST_SECONDS := 2.4
const PUFFS := 26

## The doorway and the dead end beyond it. The door never moves while a visitor is here.
const KEEP_CLEAR := AABB(Vector3(1.9, -0.5, 7.6), Vector3(1.6, 3.0, 2.2))
## Where a visitor found there is moved to: the passage in front of the door.
const STEP_BACK := Vector3(2.7, 0.05, 6.6)

var state := State.RAISED
var faster := false
## Metres the leaf has come down.
var lowered := 0.0
var from_bridge := false
var waiting := false

var _space: Node3D
var _leaf: MeshInstance3D
var _lever: Node3D
var _link: Node3D
var _clutch: Node3D
var _coupling: Node3D
var _shaft: Node3D
var _raised_at: Vector3
var _clutch_at: Vector3
var _link_at: Vector3
var _body: AnimatableBody3D
var _shade: ShaderMaterial
var _fall_time := 0.0
var _shown_second := -1
var _raise_time := 0.0
var _raise_from := 0.0
## What the visitor asked for while the door was down. It waits until the door is up.
var _after_raising := Callable()
## Seconds since the door landed, or INF.
var _landed := INF
var _dust: MultiMeshInstance3D
var _shaken: Camera3D


func _ready() -> void:
	set_physics_process(false)
	set_process(false)
	var room: Node = self
	while room != null and not room.is_in_group("room_space"):
		room = room.get_parent()
	if room == null:
		return
	_space = room
	for part in PARTS:
		set("_" + part.to_lower(), room.find_child("WatertightDoor" + part, true, false))
	_raised_at = _leaf.position
	_clutch_at = _clutch.position
	_link_at = _link.position
	_shade = ShaderMaterial.new()
	_shade.shader = SHADE
	_shade.set_shader_parameter("raised_foot", _raised_at.y)
	_build_collider()
	_build_dust()


func _build_collider() -> void:
	var size := _leaf.get_aabb()
	var box := BoxShape3D.new()
	box.size = size.size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = size.get_center()
	_body = AnimatableBody3D.new()
	_body.name = "WatertightDoorBody"
	_body.sync_to_physics = false
	_body.collision_layer = 2
	_body.collision_mask = 0
	_body.add_child(shape)
	_leaf.add_child(_body)


func _build_dust() -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.instance_count = PUFFS
	var dice := RandomNumberGenerator.new()
	dice.seed = 1912
	for i in PUFFS:
		var along := (i + 0.5) / PUFFS * 2.0 - 1.0
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(along * 0.6, 0.0, -0.08)))
		many.set_instance_custom_data(i, Color(along, dice.randf(), dice.randf_range(0.22, 0.46), dice.randf()))
	many.custom_aabb = AABB(Vector3(-1.4, -0.2, -1.6), Vector3(2.8, 1.8, 2.4))
	_dust = MultiMeshInstance3D.new()
	_dust.name = "WatertightDoorDust"
	_dust.multimesh = many
	_dust.material_override = ShaderMaterial.new()
	_dust.material_override.shader = DUST
	_dust.layers = 2
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.visible = false
	add_child(_dust)
	_dust.global_position = _space.to_global(Vector3(_raised_at.x, 0.0, _raised_at.z))


# --- The activity ---

func _play() -> void:
	step_clear()
	_show_state()


func _reset() -> void:
	set_physics_process(false)
	stop_loop("door_rumble")
	_after_raising = Callable()
	_end_landing()
	state = State.RAISED
	from_bridge = false
	waiting = false
	_fall_time = 0.0
	_shown_second = -1
	_turn_lever(0.0)
	_clutch.position = _clutch_at
	set_lowered(0.0)
	_show_state()


## Both ways of closing the door, at the faster speed.
func _play_demo() -> void:
	step_clear()
	_show_state()
	after(1.0, _pull_lever)


## A door that is down is seen to go up again, and then the activity starts afresh.
func replay() -> void:
	_start_again(_play)


func play_captioned_demo() -> void:
	if is_active and not demo_running:
		stop_work()
		demo_running = true
		_raise_then(_play_demo)


func handle_interaction_input(event: InputEvent) -> bool:
	if not event is InputEventKey or event.is_command_or_control_pressed() or event.alt_pressed:
		return false
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if code not in [LEVER_KEY, BRIDGE_KEY, SPEED_KEY]:
		return false
	if event.pressed and not event.echo:
		match code:
			LEVER_KEY: pull_lever()
			BRIDGE_KEY: close_from_bridge()
			SPEED_KEY: toggle_speed()
	return true


# --- What the visitor can do ---

## Raises the door first if it is down, or already on its way.
func pull_lever() -> void:
	_start_again(_pull_lever)


func close_from_bridge() -> void:
	_start_again(_ring_from_bridge)


## May be changed while the door is falling.
func toggle_speed() -> void:
	if demo_running:
		return # The demonstration is always the faster one.
	faster = not faster
	_show_state()


func rate() -> float:
	return FASTER if faster or demo_running else 1.0


func speed_name() -> String:
	return "%d times faster" % int(FASTER) if rate() > 1.0 else "real time"


## True while a visitor stands under the leaf, or beyond it where it would shut them in.
func is_way_blocked() -> bool:
	return get_tree().get_nodes_in_group("player").any(func(p: Node3D) -> bool:
		return KEEP_CLEAR.has_point(_space.to_local(p.global_position)))


## Moves a visitor out of the doorway, back into the room.
func step_clear() -> void:
	for visitor: Node3D in get_tree().get_nodes_in_group("player"):
		if KEEP_CLEAR.has_point(_space.to_local(visitor.global_position)):
			visitor.global_position = _space.to_global(STEP_BACK)


# --- How the door moves ---

func _start_again(then: Callable) -> void:
	if not is_active:
		return
	stop_work()
	step_clear()
	_raise_then(then)


## Winds the door up from wherever it is, and then calls `then`.
func _raise_then(then: Callable) -> void:
	if lowered <= 0.0:
		_reset()
		then.call()
		return
	_end_landing()
	from_bridge = false
	waiting = false
	state = State.RAISING
	_raise_time = 0.0
	_raise_from = lowered
	_after_raising = then
	var lever := _moves()
	lever.tween_method(_turn_lever, _lever.rotation.x, 0.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var clutch := _moves()
	clutch.tween_property(_clutch, "position", _clutch_at, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	start_loop("door_rumble", "[Gears] The door is wound up again.")
	set_physics_process(true)
	_show_state()


## A movement that stops with the activity, like animate(), but is never skipped.
func _moves() -> Tween:
	_tweens = _tweens.filter(func(t: Tween) -> bool: return t.is_valid())
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tweens.append(tween)
	return tween


func _pull_lever() -> void:
	if not is_active:
		return
	var throw := _moves()
	throw.tween_method(_turn_lever, 0.0, SLACK, SLACK_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	throw.tween_method(_turn_lever, SLACK, LEVER_PULLED, THROW_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	throw.tween_method(_turn_lever, LEVER_PULLED, LEVER_PULLED - 0.022, 0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	throw.tween_method(_turn_lever, LEVER_PULLED - 0.022, LEVER_PULLED, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	play_sound("door_lever", "[Lever] The hand lever comes over and frees the clutch.")
	_free_clutch(SLACK_SECONDS + THROW_SECONDS * 0.6)


## The lever, and the rod that hangs on its short arm.
func _turn_lever(angle: float) -> void:
	_lever.rotation.x = angle
	_link.position = _link_at + Vector3.DOWN * LINK_ARM * sin(angle)


func _ring_from_bridge() -> void:
	if not is_active:
		return
	from_bridge = true
	state = State.WARNING
	_show_state()
	var seconds := BELL_SECONDS / rate()
	var rings := maxi(1, roundi(seconds / BELL_EVERY))
	for i in rings:
		after(i * BELL_EVERY, play_sound.bind("door_warning_bell", "[Bell] The bridge warns that the doors are about to close."))
	after(seconds, func() -> void:
		play_sound("door_lever", "[Clutch] An electro-magnet frees the clutch. The lever does not move.")
		_free_clutch(0.12))


func _free_clutch(delay: float) -> void:
	var clutch := _moves()
	clutch.tween_property(_clutch, "position", _clutch_at + CLUTCH_FREE, CLUTCH_SECONDS).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	state = State.FALLING
	_show_state()
	after(LEVER_SECONDS, set_physics_process.bind(true))


func _physics_process(delta: float) -> void:
	if state == State.RAISING:
		_raise(delta)
		return
	if waiting != is_way_blocked():
		waiting = not waiting
		if waiting:
			stop_loop("door_rumble")
		_show_state()
	if waiting:
		return
	var slow := FALL_SECONDS - free_fall_seconds()
	if _fall_time < slow:
		start_rumble()
		_fall_time = minf(_fall_time + delta * rate(), slow)
	else:
		stop_loop("door_rumble")
		_fall_time += delta # The last drop is quick enough already.
	set_lowered(lowered_after(_fall_time))
	if _fall_time >= FALL_SECONDS:
		_land()
	elif int(_fall_time) != _shown_second:
		_shown_second = int(_fall_time)
		_show_state()


func _raise(delta: float) -> void:
	_raise_time += delta
	var seconds := RAISE_SECONDS * maxf(sqrt(_raise_from / DROP), 0.35)
	var t := clampf(_raise_time / seconds, 0.0, 1.0)
	# It gathers way slowly, because the leaf is heavy, and eases in to its stop.
	set_lowered(_raise_from * (1.0 - t * t * t * (t * (t * 6.0 - 15.0) + 10.0)))
	if t >= 1.0:
		var then := _after_raising
		_reset()
		then.call()


func start_rumble() -> void:
	if not _loops.has("door_rumble"):
		start_loop("door_rumble", "[Rumble] The door creeps down its guides.")


func _land() -> void:
	set_physics_process(false)
	stop_loop("door_rumble")
	state = State.SHUT
	play_sound("door_shut", "[Thud] The door drops the last two feet and shuts.")
	_landed = 0.0
	_dust.visible = true
	_shaken = null if GameState.is_reduced_motion() else get_viewport().get_camera_3d()
	set_process(true)
	_show_state()
	if demo_running:
		after(2.5, finish_demo if from_bridge else _demo_bridge)


## The blow: the leaf springs a little, the view shakes and dust rolls out of the doorway.
func _process(delta: float) -> void:
	_landed += delta
	var hit := 1.0 - _landed / REBOUND_SECONDS
	if hit > 0.0:
		_place_leaf(-REBOUND * absf(sin(_landed / REBOUND_SECONDS * TAU)) * hit * hit)
	else:
		_place_leaf(0.0)
	if is_instance_valid(_shaken):
		var force := SHAKE * exp(-_landed * 9.0)
		_shaken.v_offset = -force * cos(_landed * 71.0)
		_shaken.h_offset = force * 0.45 * sin(_landed * 53.0)
	_dust.material_override.set_shader_parameter("age", _landed)
	if _landed > DUST_SECONDS:
		_end_landing()


func _end_landing() -> void:
	set_process(false)
	_landed = INF
	_dust.visible = false
	_place_leaf(0.0)
	if is_instance_valid(_shaken):
		_shaken.h_offset = 0.0
		_shaken.v_offset = 0.0
	_shaken = null


## The demonstration's second half: raise the door and close it again from the bridge.
func _demo_bridge() -> void:
	_raise_then(func() -> void: after(0.8, _ring_from_bridge))


static func free_fall_seconds() -> float:
	return sqrt(2.0 * FREE_DROP / GRAVITY)


## Slow, tooth by tooth, while the cylinders hold the door back, then a free fall.
static func lowered_after(seconds: float) -> float:
	var slow := FALL_SECONDS - free_fall_seconds()
	if seconds <= slow:
		var even := (DROP - FREE_DROP) * maxf(seconds, 0.0) / slow
		# Each tooth of the racks takes the weight in turn, and lets it go.
		var ends := clampf(minf(even, DROP - FREE_DROP - even) / 0.1, 0.0, 1.0)
		return even - COGGING * ends * TOOTH / TAU * sin(even / TOOTH * TAU)
	return minf(DROP - FREE_DROP + 0.5 * GRAVITY * pow(seconds - slow, 2.0), DROP)


## Puts the leaf, its collider, its gears and its light at this height at once.
func set_lowered(metres: float) -> void:
	lowered = clampf(metres, 0.0, DROP)
	_place_leaf(0.0)
	_shade.set_shader_parameter("drop", lowered)
	_leaf.material_overlay = _shade if lowered > 0.0 else null


## The leaf, and the pinions that its racks turn. `extra` is a little further down, for the eye.
func _place_leaf(extra: float) -> void:
	_leaf.position = _raised_at + Vector3.DOWN * (lowered + extra)
	_shaft.rotation.x = (lowered + extra) / PINION_RADIUS
	_coupling.rotation.z = _shaft.rotation.x


func finish_demo() -> void:
	super()
	_show_state()


func _show_state() -> void:
	match state:
		State.RAISED:
			set_status("The door is raised. A clutch holds it up.")
		State.WARNING:
			set_status("The warning bell is ringing (%s)" % speed_name())
		State.RAISING:
			set_status("The door is being raised again")
		State.FALLING when waiting:
			set_status("The door waits until the doorway is clear")
		State.FALLING:
			set_status("Falling: %d of about %d seconds (%s)" % [int(_fall_time), int(FALL_SECONDS), speed_name()])
		State.SHUT:
			set_status("Shut. The real doors took between 25 and 30 seconds.")
