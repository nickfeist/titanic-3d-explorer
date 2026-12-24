extends MiniInteraction

## The watertight door between Boiler Rooms 6 and 5. The hand lever, or the switch on the
## bridge, frees the clutch, and the leaf falls by its own weight.
## Place it at the space's origin, in a room that has WatertightDoorLeaf, WatertightDoorLever
## and WatertightDoorClutch. It adds the leaf's collider.
##
## Documented: 25 to 30 seconds, slow until the last two feet or so, then a free fall; the
## bell for 10 seconds before the bridge's switch. Reconstructed: how far the lever and
## clutch move.

enum State { RAISED, WARNING, FALLING, SHUT }

const Piano := preload("res://scripts/interactions/mini_interactions/piano.gd")
const SHADE := preload("res://assets/materials/watertight_door_shade.gdshader")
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
const LEVER_SECONDS := 0.4
const CLUTCH_SECONDS := 0.25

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
var _clutch: Node3D
var _raised_at: Vector3
var _clutch_at: Vector3
var _body: AnimatableBody3D
var _shade: ShaderMaterial
var _fall_time := 0.0
var _shown_second := -1


func _ready() -> void:
	set_physics_process(false)
	var room: Node = self
	while room != null and not room.is_in_group("room_space"):
		room = room.get_parent()
	if room == null:
		return
	_space = room
	_leaf = room.find_child("WatertightDoorLeaf", true, false)
	_lever = room.find_child("WatertightDoorLever", true, false)
	_clutch = room.find_child("WatertightDoorClutch", true, false)
	_raised_at = _leaf.position
	_clutch_at = _clutch.position
	_shade = ShaderMaterial.new()
	_shade.shader = SHADE
	_shade.set_shader_parameter("raised_foot", _raised_at.y)
	_build_collider()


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


# --- The activity ---

func _play() -> void:
	step_clear()
	_show_state()


func _reset() -> void:
	set_physics_process(false)
	state = State.RAISED
	from_bridge = false
	waiting = false
	_fall_time = 0.0
	_shown_second = -1
	_lever.rotation.x = 0.0
	_clutch.position = _clutch_at
	set_lowered(0.0)
	_show_state()


## Both ways of closing the door, at the faster speed.
func _play_demo() -> void:
	step_clear()
	_show_state()
	after(1.0, _pull_lever)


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
	_start_again()
	_pull_lever()


func close_from_bridge() -> void:
	_start_again()
	_ring_from_bridge()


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

func _start_again() -> void:
	if not is_active:
		return
	stop_work()
	_reset()
	step_clear()


func _pull_lever() -> void:
	if not is_active:
		return
	animate(_lever, ^"rotation:x", LEVER_PULLED, LEVER_SECONDS)
	play_sound("door_lever", "[Lever] The hand lever comes over and frees the clutch.")
	_free_clutch()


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
		_free_clutch())


func _free_clutch() -> void:
	animate(_clutch, ^"position", _clutch_at + CLUTCH_FREE, CLUTCH_SECONDS)
	state = State.FALLING
	_show_state()
	after(LEVER_SECONDS, set_physics_process.bind(true))


func _physics_process(delta: float) -> void:
	if waiting != is_way_blocked():
		waiting = not waiting
		if waiting:
			stop_loop("door_rumble")
		_show_state()
	if waiting:
		return
	var slow := FALL_SECONDS - free_fall_seconds()
	if GameState.is_reduced_motion():
		_fall_time = FALL_SECONDS
	elif _fall_time < slow:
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


func start_rumble() -> void:
	if not _loops.has("door_rumble"):
		start_loop("door_rumble", "[Rumble] The door creeps down its guides.")


func _land() -> void:
	set_physics_process(false)
	stop_loop("door_rumble")
	state = State.SHUT
	play_sound("door_shut", "[Thud] The door drops the last two feet and shuts.")
	_show_state()
	if demo_running:
		after(2.5, finish_demo if from_bridge else _demo_bridge)


## The demonstration's second half: raise the door and close it again from the bridge.
func _demo_bridge() -> void:
	_reset()
	after(0.8, _ring_from_bridge)


static func free_fall_seconds() -> float:
	return sqrt(2.0 * FREE_DROP / GRAVITY)


## Slow and even while the cylinders hold the door back, then a free fall.
static func lowered_after(seconds: float) -> float:
	var slow := FALL_SECONDS - free_fall_seconds()
	if seconds <= slow:
		return (DROP - FREE_DROP) * maxf(seconds, 0.0) / slow
	return minf(DROP - FREE_DROP + 0.5 * GRAVITY * pow(seconds - slow, 2.0), DROP)


## Puts the leaf, its collider and its light at this height at once.
func set_lowered(metres: float) -> void:
	lowered = clampf(metres, 0.0, DROP)
	_leaf.position = _raised_at + Vector3.DOWN * lowered
	_shade.set_shader_parameter("drop", lowered)
	_leaf.material_overlay = _shade if lowered > 0.0 else null


func finish_demo() -> void:
	super()
	_show_state()


func _show_state() -> void:
	match state:
		State.RAISED:
			set_status("The door is raised. A clutch holds it up.")
		State.WARNING:
			set_status("The warning bell is ringing (%s)" % speed_name())
		State.FALLING when waiting:
			set_status("The door waits until the doorway is clear")
		State.FALLING:
			set_status("Falling: %d of about %d seconds (%s)" % [int(_fall_time), int(FALL_SECONDS), speed_name()])
		State.SHUT:
			set_status("Shut. The real doors took between 25 and 30 seconds.")
