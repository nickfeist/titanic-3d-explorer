class_name WarmUp
extends Node3D

## Draws the ship from the decks, by day and by night, while the title screen is still
## black. The first look at a lamp, a person or the smoke then compiles no shaders. The
## title draws its own framings in the same frames: see TitleScreen.WARM_FRAMES.
## It uses a small picture of its own, with the same antialiasing, because the shaders
## depend on that but not on the size.

const SIZE := Vector2i(320, 180)
## Where from and where to, in ship coordinates: every place with lamps and people.
const LOOKS := [
	[Vector3(5.4, 15.9, -106.9), Vector3(-10.0, 13.0, -80.0)],
	[Vector3(2.1, 16.9, -122.0), Vector3(0.0, 15.0, -90.0)],
	[Vector3(8.1, 19.7, -62.5), Vector3(4.0, 19.0, -90.0)],
	[Vector3(8.1, 19.7, -62.5), Vector3(10.0, 19.0, 0.0)],
	[Vector3(11.8, 16.4, -8.0), Vector3(11.0, 15.5, 40.0)],
	[Vector3(6.8, 19.5, 71.0), Vector3(3.0, 24.0, 20.0)],
	[Vector3(3.2, 18.1, 118.0), Vector3(0.0, 15.0, 90.0)],
]

var done := false


func _ready() -> void:
	var main := get_tree().current_scene
	if main != null and TitleScreen.wanted(main):
		if TitleScreen.is_first_start():
			for _i in TitleScreen.WORDS_FRAMES: # The title says first why this takes long.
				await get_tree().process_frame
		run(main.get_node("AtmosphereController"))


## Takes one frame for each look, half of them at the other time of day, and leaves
## everything as it was.
func run(atmosphere: Node) -> void:
	var screen := get_viewport()
	var view := SubViewport.new()
	view.size = SIZE
	view.world_3d = screen.find_world_3d()
	view.msaa_3d = screen.msaa_3d
	view.screen_space_aa = screen.screen_space_aa
	view.positional_shadow_atlas_size = screen.positional_shadow_atlas_size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera := Camera3D.new()
	camera.cull_mask = 1
	camera.far = 4000.0
	view.add_child(camera)
	add_child(view)
	camera.current = true
	for i in LOOKS.size():
		camera.look_at_from_position(LOOKS[i][0], LOOKS[i][1])
		var now: float = atmosphere.night_blend
		atmosphere._apply_blend(1.0 - now if i % 2 == 0 else now)
		await get_tree().process_frame
	atmosphere._apply_blend(atmosphere.night_blend)
	view.queue_free()
	done = true
