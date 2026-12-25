extends RefCounted

## Holds the gains of Milestone 4 part 19 in place: what is made ready before it is seen,
## and how much the ship may ask of the renderer. Speed itself is measured in rendered runs:
## tests/time_hitches.gd for single slow frames, tests/time_views.gd for each view.

const LOCATION := "boat_deck"
## The dearest views on deck, and the ship from afar.
## The most parts the ship may have, and the most surfaces: each can be a draw call.
const MOST_PARTS := 720
const MOST_SURFACES := 1850
const VIEWS := [
	["deck_chairs", Vector3(6.8, 17.86, 71.0), 14, 0],
	["boat_deck", Vector3(8.1, 18.08, -62.5), 18, -2],
	{"name": "orbit_beam_high", "orbit": [90.0, 22.0, 225.0]},
	{"name": "orbit_stbd_bow", "orbit": [132.0, 11.0, 205.0]},
]

var suite: SceneTree
var main: Node


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	await _check_warm_up()
	await _check_rooms()
	_check_letters()
	_check_levels()
	_check_parts()


func _check_warm_up() -> void:
	var warm: WarmUp = null
	for effect in main.exterior_effects.get_children():
		if effect is WarmUp:
			warm = effect
	var atmosphere: Node = main.atmosphere
	var before: float = atmosphere.night_blend
	var heard: Array[float] = []
	var listen := func(t: float) -> void: heard.append(t)
	atmosphere.blend_changed.connect(listen)
	var frames := Engine.get_process_frames()
	await warm.run(atmosphere)
	frames = Engine.get_process_frames() - frames
	atmosphere.blend_changed.disconnect(listen)
	suite._assert(warm.done and 0.0 in heard and 1.0 in heard and heard[-1] == before and atmosphere.night_blend == before,
		"The ship is drawn by day and by night before it is seen, and the time of day comes back")
	suite._assert(frames <= TitleScreen.WARM_FRAMES * TitleScreen.FRAMINGS.size(),
		"This is over before the title's black lifts (%d frames)" % frames)
	await suite.process_frame
	suite._assert(warm.get_child_count() == 0, "Nothing of it stays in memory")


func _check_rooms() -> void:
	var rooms: Node = main.interior_manager
	var state: Node = suite.root.get_node("GameState")
	state.set_setting("reduced_motion", false, false)
	var black: ColorRect = main.get_node("UILayer/FadeRect")
	var dark := [0]
	var count := func() -> void:
		if rooms.is_indoors and black.color.a > 0.99:
			dark[0] += 1
	suite.process_frame.connect(count)
	var there: bool = await rooms.travel_to_location("cafe_parisien")
	suite.process_frame.disconnect(count)
	suite._assert(there and dark[0] >= rooms.SETTLE_EVEN and black.color.a == 0.0,
		"A room's first pictures are drawn behind the black (%d frames), which then lifts" % dark[0])
	state.set_setting("reduced_motion", true, false)
	await rooms.exit_current_interior(false, true)


func _check_letters() -> void:
	var missing := ""
	for place: Dictionary in suite.root.get_node("FactDatabase").locations_by_id.values():
		for letter: String in str(place.get("name", "")):
			if letter not in DisplayText.LETTERS and letter not in missing:
				missing += letter
	suite._assert(missing == "", "Every letter in the name of a place is ready before it is shown '%s'" % missing)


func _check_levels() -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var screen := suite.root
	var seen := []
	for level: int in [quality.LOW, quality.MEDIUM, quality.HIGH, quality.ULTRA]:
		quality.set_level(level, false)
		seen.append([screen.scaling_3d_scale, screen.msaa_3d])
	quality.set_level(quality.HIGH, false)
	var wanted := [[0.7, Viewport.MSAA_2X], [0.85, Viewport.MSAA_4X], [1.0, Viewport.MSAA_8X], [1.0, Viewport.MSAA_8X]]
	suite._assert(range(4).all(func(i: int) -> bool: return is_equal_approx(seen[i][0], wanted[i][0]) and seen[i][1] == wanted[i][1]),
		"Each level draws its own share of the picture %s" % [seen])
	suite._assert(quality.LEVELS.values().all(func(set_up: Dictionary) -> bool: return set_up["shadow_filter"] > RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW),
		"No level uses the shadow filter that dots white walls")


func _check_parts() -> void:
	var parts := 0
	var surfaces := 0
	for part: MeshInstance3D in main.ship_root.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null and part.is_visible_in_tree():
			parts += 1
			surfaces += part.mesh.get_surface_count()
	suite._assert(parts <= MOST_PARTS and surfaces <= MOST_SURFACES, "The ship stays within its share of draw calls (%d parts, %d surfaces)" % [parts, surfaces])
