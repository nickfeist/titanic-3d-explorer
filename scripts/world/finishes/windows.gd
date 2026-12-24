extends RefCounted

## Windows, portholes, skylights and the dome, seen from outside. The clear "WindowGlass" of
## the cranes and telegraphs is not among them: there is something real behind it.

const SHADER := preload("res://assets/materials/ship_window.gdshader")
const MAP := preload("res://assets/windows/window_map.res")
const ROOMS := preload("res://assets/windows/window_rooms.res")

enum { WINDOW, PORTHOLE, SKYLIGHT, DOME }

## By material name, without its number. "nightglow" once meant lit: the table knows that now.
const GLASS := {
	"window_glass": WINDOW,
	"nightglow_window": WINDOW,
	"nightglow_house_window": WINDOW,
	"nightglow_bridge_window": WINDOW,
	"porthole_glass": PORTHOLE,
	"nightglow_porthole": PORTHOLE,
	"nightglow_skylight": SKYLIGHT,
	"nightglow_dome_glass": DOME,
}

static var _map: ImageTexture
static var _rooms: ImageTexture


static func finish(src: StandardMaterial3D) -> Material:
	var glass: int = GLASS.get(src.resource_name.to_lower().get_slice(".", 0), -1)
	if glass < 0:
		return null
	if _map == null:
		_map = ImageTexture.create_from_image(MAP)
		_rooms = ImageTexture.create_from_image(ROOMS)
	var made := ShaderMaterial.new()
	made.resource_name = src.resource_name
	made.shader = SHADER
	made.set_shader_parameter("glass", glass)
	made.set_shader_parameter("window_map", _map)
	made.set_shader_parameter("window_rooms", _rooms)
	return made


## `lamps` is 0 by day and 1 at night, `night` the change of the sky.
static func light(made: ShaderMaterial, lamps: float, night: float) -> void:
	made.set_shader_parameter("lamps", lamps)
	made.set_shader_parameter("daylight", 1.0 - night)


static func set_simple(made: ShaderMaterial, simple: bool) -> void:
	made.set_shader_parameter("simple", simple)
