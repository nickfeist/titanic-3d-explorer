extends RefCounted

## The painted steel of the hull, upperworks, funnels, masts, cranes and davits.

const SHADER := preload("res://assets/materials/ship_paint.gdshader")
const MARKS := preload("res://assets/textures/ship_paint.png")

enum { PLAIN, HULL, WALL, FUNNEL }

const WHITE := Color(0.908, 0.903, 0.885)
const BUFF := Color(0.60, 0.462, 0.265)
## By material name, without its number. Colours are the paint itself, in sRGB.
const PAINTS := {
	"hull_black": {"kind": HULL, "paint": Color(0.068, 0.073, 0.082), "gloss_roughness": 0.34, "sheen": 0.36, "salt": 0.085},
	"hull_red": {"kind": HULL, "paint": Color(0.43, 0.115, 0.085), "gloss_roughness": 0.78, "sheen": 0.35, "salt": 0.10},
	"hull_white": {"kind": HULL, "paint": WHITE, "gloss_roughness": 0.42, "sheen": 0.5},
	"super_white": {"kind": WALL, "paint": WHITE, "gloss_roughness": 0.42},
	"house_white": {"kind": WALL, "paint": WHITE, "gloss_roughness": 0.42},
	"bridge_white": {"kind": WALL, "paint": WHITE, "gloss_roughness": 0.42},
	"casing_white": {"kind": WALL, "paint": Color(0.888, 0.883, 0.865), "gloss_roughness": 0.47},
	"buff": {"kind": FUNNEL, "paint": BUFF, "gloss_roughness": 0.46, "soot": 1.0},
	"funnel_black": {"kind": FUNNEL, "paint": Color(0.10, 0.10, 0.102), "gloss_roughness": 0.50, "sheen": 0.4, "soot": 1.0},
	"mast_buff": {"kind": PLAIN, "paint": BUFF, "gloss_roughness": 0.46},
	"crane_buff": {"kind": PLAIN, "paint": BUFF, "gloss_roughness": 0.46},
	"ivory enamel": {"kind": WALL, "paint": WHITE, "gloss_roughness": 0.42}, # Bulkheads and rails of ship_detail
	"detail_white": {"kind": PLAIN, "paint": WHITE, "gloss_roughness": 0.42},
	"fitting_white": {"kind": PLAIN, "paint": WHITE, "gloss_roughness": 0.42},
	"davit_paint": {"kind": PLAIN, "paint": WHITE, "gloss_roughness": 0.40},
}

static var _girth: ImageTexture


static func finish(src: StandardMaterial3D) -> Material:
	var spec: Dictionary = PAINTS.get(src.resource_name.to_lower().get_slice(".", 0), {})
	if spec.is_empty():
		return null
	var made := ShaderMaterial.new()
	made.resource_name = src.resource_name
	made.shader = SHADER
	made.set_shader_parameter("marks", MARKS)
	for key: String in spec:
		made.set_shader_parameter(key, spec[key])
	if spec["kind"] == HULL:
		made.set_shader_parameter("girth", _girth_map())
		OceanSurface.bind(made)
	return made


## Half the hull's breadth at the deck, as the source model shapes it.
static func _half_breadth(z: float) -> float:
	if z < -30.0:
		return 14.12 * pow(maxf(1.0 - pow(minf((-z - 30.0) / 104.53, 1.0), 1.9), 0.0), 0.85)
	if z > 55.0:
		return 14.12 * sqrt(maxf(1.0 - pow(minf((z - 55.0) / 79.53, 1.0), 2.6), 0.0))
	return 14.12


## Metres along the plating from amidships, so that plates keep their length round the stern.
static func _girth_map() -> ImageTexture:
	if _girth == null:
		const STEPS := 1080
		var along := PackedFloat32Array()
		along.resize(STEPS)
		var walked := 0.0
		for i in STEPS:
			var z := (i + 0.5) / STEPS * 270.0 - 135.0
			var ahead := z + 270.0 / STEPS
			along[i] = walked
			walked += Vector2(ahead - z, _half_breadth(ahead) - _half_breadth(z)).length()
		_girth = ImageTexture.create_from_image(Image.create_from_data(STEPS, 1, false, Image.FORMAT_RF, along.to_byte_array()))
	return _girth
