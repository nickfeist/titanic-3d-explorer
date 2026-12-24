extends RefCounted

## The deck lamps at night, from scripts/world/deck_lamps.gd.

const LOCATION := "boat_deck"
const VIEWS := [
	["01_boat_deck_along", Vector3(8.0, 17.68, 28.0), 176, -5],
	["02_bench_shadow", Vector3(8.9, 17.9, -56.6), 40, -20],
	["03_person", Vector3(8.1, 18.08, -62.5), 18, -4],
	["04_promenade", Vector3(11.8, 14.80, -8.0), 172, -3],
	{"name": "05_bulb", "from": Vector3(12.6, 19.7, 5.0), "to": Vector3(13.74, 20.0, 4.0), "fov": 40.0},
	{"name": "06_orbit_port_bow", "orbit": [228.0, 11.0, 150.0]},
	{"name": "07_orbit_stbd_bow", "orbit": [132.0, 11.0, 150.0]},
]
const PACE := 5.0 / 60.0 ## m in a frame at a run

var suite: SceneTree
var main: Node
var state: Node
var lamps: DeckLamps


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	lamps = main.find_child("DeckLamps", true, false)
	state.set_night(false, false)
	await suite._until(func() -> bool: return main.atmosphere.night_blend == 0.0)
	await suite.process_frame
	suite._assert(lamps.lights.size() > 80 and lamps.lights.all(func(light: Light3D) -> bool: return not light.visible) and not lamps._glare.visible
		and lamps._glasses.all(func(glass: ShaderMaterial) -> bool: return glass.get_shader_parameter("lit") == 0.0) and lamps.shadowed().is_empty(),
		"No deck lamp is lit by day")
	state.set_night(true, false)
	await suite._until(func() -> bool: return main.atmosphere.night_blend == 1.0)
	_check_walks()
	_check_levels()
	_check_fittings()
	_check_signals()
	state.set_night(false, false)
	await suite._until(func() -> bool: return main.atmosphere.night_blend == 0.0)


## Runs along every guided path on deck, there and back.
func _check_walks() -> void:
	var ways: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/walkways.json"))
	var most := 0
	var fewest := 99
	var steepest := 0.0
	var pops := 0
	for walk: Array in ways["walks"]:
		var ends: Array[Vector3] = []
		for id: String in walk.slice(0, 2):
			var node: Dictionary = ways["nodes"][id]
			if node["place"] == "ship":
				ends.append(Vector3(node["at"][0], node["at"][1] + 1.65, node["at"][2]))
		if ends.size() < 2:
			continue
		var frames := maxi(ceili(ends[0].distance_to(ends[1]) / PACE), 1)
		lamps.share_shadows(ends[0], 1.0 / 60.0)
		var before := _strengths()
		for i in range(1, frames * 2 + 1):
			lamps.share_shadows(ends[0].lerp(ends[1], pingpong(float(i) / frames, 1.0)), 1.0 / 60.0)
			var now := _strengths()
			most = maxi(most, lamps.shadowed().size())
			fewest = mini(fewest, lamps.shadowed().size())
			for j in now.size():
				var change := absf(now[j] - before[j])
				steepest = maxf(steepest, change)
				if change > 0.5 and pops < 3:
					print("POP ", walk, i, " of ", frames, " ", lamps._casters[j].position, before[j], now[j], ends)
				pops += int(change > DeckLamps.SHADOW_FADE / 60.0 + 0.001)
			if now.count(0.0) == now.size() and i % 200 == 0:
				print("POP none ", walk, i)
			before = now
	suite._assert(most == 4 and fewest >= 1, "One to four lamps have shadows along every guided path on deck (%d to %d)" % [fewest, most])
	suite._assert(pops == 0 and steepest > 0.0, "Shadows come and go by at most %.3f of their strength in a frame (%.3f)" % [DeckLamps.SHADOW_FADE / 60.0, steepest])


func _strengths() -> PackedFloat32Array:
	var found := PackedFloat32Array()
	for light in lamps._casters:
		found.append(light.shadow_opacity if light.shadow_enabled else 0.0)
	return found


func _check_levels() -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var here := Vector3(8.1, 19.7, -62.5)
	var counts: Array[int] = []
	for level: int in [quality.LOW, quality.MEDIUM, quality.HIGH, quality.ULTRA]:
		quality.set_level(level, false)
		lamps.share_shadows(here + Vector3(0, 100, 0), 1.0)
		lamps.share_shadows(here, 1.0)
		lamps.share_shadows(here, 0.0)
		counts.append(lamps.shadowed().size())
	quality.set_level(quality.HIGH, false)
	lamps.share_shadows(Vector3(150, 40, -100), 1.0)
	lamps.share_shadows(Vector3(150, 40, -100), 1.0)
	suite._assert(counts == [0, 2, 4, 4] and lamps.shadowed().is_empty(), "Shadowed lamps follow the quality level, and none is seen from orbit %s" % [counts])


## Light comes from a fitting, and stays outdoors.
func _check_fittings() -> void:
	var astray := []
	for place in DeckLamps.places():
		if place["kind"] != DeckLamps.GLOW and not lamps._glows.any(func(glow: Dictionary) -> bool: return (glow["at"] as Vector3).distance_to(place["at"]) < 0.55):
			astray.append(place["at"])
	suite._assert(astray.is_empty(), "Every deck lamp shines from a fitting %s" % [astray])
	var inside := lamps.find_children("*", "VisualInstance3D", true, false).filter(func(node: VisualInstance3D) -> bool:
		return node.layers != 1 or (node is Light3D and node.light_cull_mask != 1))
	suite._assert(inside.is_empty(), "No deck lamp reaches the rooms' layer")


func _check_signals() -> void:
	var names := lamps.signals.map(func(light: Dictionary) -> String: return light["name"])
	var port := names.find("port")
	var starboard := names.find("starboard")
	var masthead := names.find("foremast")
	suite._assert(lamps.signals[port]["at"].x < -10.0 and lamps.signals[port]["color"] == DeckLamps.RED
		and lamps.signals[starboard]["at"].x > 10.0 and lamps.signals[starboard]["color"] == DeckLamps.GREEN, "Red shows to port and green to starboard")
	var wrong := []
	# Degrees from right ahead, to starboard: port, starboard and masthead light in view.
	for row: Array in [[10, 0, 1, 1], [-10, 1, 0, 1], [90, 0, 1, 1], [-90, 1, 0, 1], [109, 0, 1, 1], [116, 0, 0, 0], [-116, 0, 0, 0], [180, 0, 0, 0]]:
		var away := Vector3(sin(deg_to_rad(row[0])), 0.0, -cos(deg_to_rad(row[0]))) * 900.0
		for i in 3:
			var index: int = [port, starboard, masthead][i]
			if not is_equal_approx(lamps.seen(index, lamps.signals[index]["at"] + away), row[i + 1]):
				wrong.append([row[0], names[index]])
	suite._assert(wrong.is_empty(), "Each navigation light shows only over its own arc %s" % [wrong])
