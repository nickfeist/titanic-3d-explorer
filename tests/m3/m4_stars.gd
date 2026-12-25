extends RefCounted

## Milestone 4, part 03: the night sky of 14 April 1912.

const LOCATION := "bow"
const VIEWS := [
	["funnel_up", Vector3(6.8, 17.86, 71.0), 14, 40],
	["over_bow", Vector3(2.1, 15.22, -122.0), 8, 12],
	["north", Vector3(8.1, 18.08, -62.5), -94, 32],
	["crows_nest", Vector3(0.0, 28.47, -90.4), 12, 3],
	{"name": "orbit_low", "orbit": [132.0, 3.0, 205.0]},
	["stern", Vector3(3.2, 16.52, 123.97), 190, 8],
	{"name": "title_bow", "from": Vector3(30, 3.4, -194), "to": Vector3(39, 19, -90), "fov": 46.0},
]
## Taken by capture().
const WINDOW := ["cafe_window", Vector3(0.0, 0.05, -4.6), -80, 6]
## From JPL Horizons for 15 April 1912, 01:18 UT, at the ship: bearing from true north, height.
const MARS := Vector2(281.21, 26.26)
const SHIP_LATITUDE := 41.7667
const SHIP_LONGITUDE := -50.2333
const HEADING := 266.0
## Right ascension in hours and declination for 1900, from the catalogue's own older columns.
const STARS_1900 := {
	"Polaris": [1.37603, 88.7739],
	"Sirius": [6.67906, -16.5789],
	"Regulus": [10.05078, 12.4561],
	"Arcturus": [14.18500, 19.7031],
	"Vega": [18.55919, 38.6906],
}

var suite: SceneTree
var main: Node
var state: Node
var stars: NightStars


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	stars = main.atmosphere.night_stars
	_check_polaris()
	_check_bright_stars()
	_check_count()
	_check_no_moon()
	await _check_day()
	_check_twinkling()
	await _check_rooms()


## Where a star stood, worked out apart from the build script: Newcomb's yearly precession from
## 1900 and his sidereal time, instead of the modern precession from 2000. x bearing, y height.
static func place(hours: float, declination: float) -> Vector2:
	var years := 12.29
	var ra := deg_to_rad(hours * 15.0)
	var dec := deg_to_rad(declination)
	for _i in 100:  # small steps, because Polaris is so near the pole
		var step := years / 100.0
		ra += deg_to_rad((46.0851 + 20.0468 * sin(ra) * tan(dec)) * step / 3600.0)
		dec += deg_to_rad(20.0468 * cos(ra) * step / 3600.0)
	var days := 2419507.5 - 2415020.0
	var sidereal := 6.6460656 + 2400.051262 * days / 36525.0 + 1.3 * 1.00273791 + SHIP_LONGITUDE / 15.0
	var hour_angle := deg_to_rad(fposmod(sidereal, 24.0) * 15.0) - ra
	var latitude := deg_to_rad(SHIP_LATITUDE)
	var height := asin(sin(latitude) * sin(dec) + cos(latitude) * cos(dec) * cos(hour_angle))
	var bearing := atan2(-cos(dec) * sin(hour_angle), sin(dec) * cos(latitude) - cos(dec) * cos(hour_angle) * sin(latitude))
	return Vector2(fposmod(rad_to_deg(bearing), 360.0), rad_to_deg(height))


static func ship_direction(at: Vector2) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(at.y)).rotated(Vector3.UP, -deg_to_rad(at.x - HEADING))


## The nearest light of about this brightness, and how far away it is in degrees.
func _nearest(direction: Vector3, dimmest: float) -> Array:
	var best := [-1, 180.0]
	for i in stars.directions.size():
		var apart := rad_to_deg(stars.directions[i].angle_to(direction))
		if stars.magnitudes[i] < dimmest and apart < best[1]:
			best = [i, apart]
	return best


func _check_polaris() -> void:
	var found := _nearest(ship_direction(place(STARS_1900["Polaris"][0], STARS_1900["Polaris"][1])), 3.0)
	var at: Vector3 = stars.directions[found[0]]
	var height := rad_to_deg(asin(at.y))
	var bearing := rad_to_deg(atan2(at.x, -at.z))
	suite._assert(found[1] < 0.2 and absf(height - 41.8) < 1.3 and absf(bearing - 94.0) < 1.7,
		"Polaris stands %.2f degrees up, %.2f to starboard of the bow" % [height, bearing])


func _check_bright_stars() -> void:
	var apart := {}
	for star: String in ["Vega", "Arcturus", "Regulus", "Sirius"]:
		apart[star] = snappedf(_nearest(ship_direction(place(STARS_1900[star][0], STARS_1900[star][1])), 2.5)[1], 0.01)
	suite._assert(apart.values().max() < 1.0, "Bright stars are where a separate reckoning puts them, degrees apart: %s" % [apart])


func _check_count() -> void:
	var up := 0
	for direction in stars.directions:
		up += int(direction.y > 0.0)
	suite._assert(up > 4300 and up < 4600 and stars.directions.size() - up < 250 and stars.custom_aabb.size.x > 1000.0,
		"%d of the catalogue's stars are above the horizon" % up)


func _check_no_moon() -> void:
	var mars: Vector3 = stars.directions[stars.planets[0]]
	var apart := rad_to_deg(mars.angle_to(ship_direction(MARS)))
	suite._assert(stars.planets.size() == 1 and apart < 0.2 and stars.magnitudes[0] > -1.5,
		"Mars is the only planet, %.2f degrees from where JPL puts it, and there is no moon" % apart)


func _check_day() -> void:
	var env: Environment = main.get_node("WorldEnvironment").environment
	var seen := []
	for night: bool in [true, false]:
		state.set_night(night, false)
		await suite.process_frame
		seen.append([stars.visible, env.fog_light_color.to_html(false), snappedf(env.fog_aerial_perspective, 0.01), env.fog_sky_affect])
	suite._assert(seen[0][0] and seen[1] == [false, "809cb5", 0.67, 1.0], "By day there are no stars, and the haze is as it was %s" % [seen[1]])


func _check_twinkling() -> void:
	var seen: Array[float] = []
	for reduced: bool in [false, true]:
		state.set_setting("reduced_motion", reduced, false)
		seen.append(stars.look.get_shader_parameter("twinkle"))
	var code := FileAccess.get_file_as_string("res://assets/materials/night_sky.gdshaderinc") + FileAccess.get_file_as_string("res://scripts/world/sky/night_air.gdshaderinc")
	var words := RegEx.create_from_string("(?m)^[^/\\n]*\\bTIME\\b")
	suite._assert(seen == [1.0, 0.0] and words.search(code) == null, "Stars twinkle, but not with reduced motion, and the sky itself never moves %s" % [seen])


func _check_rooms() -> void:
	var rooms: Node = main.interior_manager
	state.set_night(true, false)
	await rooms.travel_to_location("cafe_parisien", false, true)
	var window: OceanSurface = rooms.active_interior_instance.get_node("LocalOceanHorizon")
	var mirrored: bool = window.material_override.get_shader_parameter("star_streaks") == NightStars.SEA
	var seen := stars.is_visible_in_tree() and stars.layers & 2 != 0
	await rooms.exit_current_interior(false, true)
	state.set_night(false, false)
	suite._assert(mirrored and seen, "The same stars are seen from the café, and in its sea")


## Rendered runs only: the café window, and stars that hold still with reduced motion.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	if time != "night":
		return
	state = tool.root.get_node("GameState")
	var before: bool = state.is_reduced_motion()
	main_scene.get_node("UILayer").hide()
	main_scene.player.set_physics_process(false)
	await tool._pose(["up", Vector3(2.1, 15.22, -122.0), 100, 60], Transform3D.IDENTITY)
	var changed: Array[float] = []
	for reduced: bool in [false, true]:
		state.set_setting("reduced_motion", reduced, false)
		await tool._settle(6)
		var first: Image = tool.root.get_texture().get_image()
		await tool.create_timer(0.4).timeout
		await tool._settle(2)
		changed.append(_difference(first, tool.root.get_texture().get_image()))
	print("night sky: pictures 0.4 s apart differ by %.6f, with reduced motion %.6f" % changed)
	if changed[0] <= changed[1] * 2.0:
		push_error("Stars do not twinkle, or do not hold still with reduced motion")
	state.set_setting("reduced_motion", before, false)
	await main_scene.interior_manager.travel_to_location("cafe_parisien", false, true)
	await tool.create_timer(1.0).timeout
	main_scene.player.set_physics_process(false)
	await tool._pose(WINDOW, main_scene.interior_manager.active_space.global_transform)
	await tool._settle(24)
	await tool._capture("m4_stars_cafe_window_night")
	main_scene.player.set_physics_process(true)
	await main_scene.interior_manager.travel_to_location(LOCATION, false, true)


func _difference(a: Image, b: Image) -> float:
	var sum := 0.0
	var n := 0
	for y in range(0, a.get_height(), 3):
		for x in range(0, a.get_width(), 3):
			sum += absf(a.get_pixel(x, y).get_luminance() - b.get_pixel(x, y).get_luminance())
			n += 1
	return sum / n
