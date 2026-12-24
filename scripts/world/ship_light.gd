extends Node3D

## Gives everything around the ship the light that tools/blender/bake_ship_light.py measured:
## the share of the sky that each place sees, and what decks, paint and lamps send back.
## ship_paint and deck read the map themselves. The other finishes get it here:
##   - people, loose props and wind-blown cloth keep their shader, with the map read last;
##   - imported opaque materials wear a shader that draws them as before and reads the map.
## Rooms are not touched. Without the map the ship keeps the even light of the sky.

const SKY := "res://assets/textures/ship_light_sky.png"
const SUN := "res://assets/textures/ship_light_sun.png"
const WAY := "res://assets/textures/ship_light_way.png"
const INCLUDE := "#include \"res://assets/materials/ship_light.gdshaderinc\"\n"
const READS_MAP: Array[Shader] = [
	preload("res://assets/materials/ship_paint.gdshader"),
	preload("res://assets/materials/deck.gdshader"),
]
const TAKES_MAP: Array[Shader] = [
	preload("res://assets/models/people/person.gdshader"),
	preload("res://assets/models/props/life/life_prop.gdshader"),
	preload("res://assets/materials/cloth_wind.gdshader"),
]
const LAST_LINES := """
	{
		vec4 map_irradiance = vec4(0.0);
		vec4 map_radiance = vec4(0.0);
		ship_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz%s, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz),
			normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), map_irradiance, map_radiance);
		IRRADIANCE = map_irradiance;
		RADIANCE = map_radiance;
	}
"""

static var _shaders := {}

var _maps: Array[Texture3D] = []
var _lit := {} # Every ShaderMaterial that reads the map
var _worn := {} # StandardMaterial3D to the ShaderMaterial worn instead
var _atmosphere: Node


func _ready() -> void:
	for path: String in [SKY, SUN, WAY]:
		var map := load(path) as Texture3D if ResourceLoader.exists(path) else null
		if map == null:
			return
		_maps.append(map)
	var ship := get_parent().get_parent()
	_atmosphere = get_tree().root.find_child("AtmosphereController", true, false)
	light(ship)
	if _atmosphere:
		_atmosphere.blend_changed.connect(_set_night)
	# People and props may join later. Their finish is set in their own _ready().
	get_tree().node_added.connect(func(node: Node) -> void:
		if node is MeshInstance3D and ship.is_ancestor_of(node):
			_light_mesh.call_deferred(node))


func light(node: Node) -> void:
	if node is MeshInstance3D:
		_light_mesh(node)
	for child in node.get_children():
		light(child)


func materials() -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	found.assign(_lit.keys())
	return found


## What is drawn in place of an imported finish, or null.
func worn_for(mat: StandardMaterial3D) -> ShaderMaterial:
	return _worn.get(mat)


func _set_night(t: float) -> void:
	for mat in _lit:
		mat.set_shader_parameter("ship_light_night", t)


func _light_mesh(mi: MeshInstance3D) -> void:
	if not is_instance_valid(mi) or mi.mesh == null or not mi.layers & 1:
		return
	if mi.material_override:
		_take(mi.material_override)
		return
	var own := mi.is_in_group(MaterialEnhancer.OWN_MATERIALS)
	for i in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(i)
		if mat is ShaderMaterial:
			_take(mat)
		elif mat is StandardMaterial3D and not own and can_wear(mat):
			if not _worn.has(mat):
				_worn[mat] = wear(mat)
				_take(_worn[mat])
			# Only the renderer is told. The node keeps its own finish, which other scripts and
			# the tests ask for, and a finish set on it later takes over as usual.
			RenderingServer.instance_set_surface_override_material(mi.get_instance(), i, _worn[mat].get_rid())


func _take(mat: Material) -> void:
	if not mat is ShaderMaterial or _lit.has(mat):
		return
	if mat.shader in TAKES_MAP:
		mat.shader = with_map(mat.shader)
	elif not mat.shader in READS_MAP and not mat.has_meta(&"ship_light"):
		return
	_lit[mat] = true
	mat.set_shader_parameter("ship_light_sky", _maps[0])
	mat.set_shader_parameter("ship_light_sun", _maps[1])
	mat.set_shader_parameter("ship_light_way", _maps[2])
	mat.set_shader_parameter("ship_light_on", 1.0)
	mat.set_shader_parameter("ship_light_night", _atmosphere.night_blend if _atmosphere else 0.0)


## The same shader, reading the map at the end of its fragment().
static func with_map(shader: Shader) -> Shader:
	if not _shaders.has(shader):
		var code := shader.code
		var at := code.find("{", code.find("void fragment()"))
		var depth := 0
		while true:
			depth += 1 if code[at] == "{" else (-1 if code[at] == "}" else 0)
			if depth == 0:
				break
			at += 1
		code = code.insert(at, LAST_LINES % "")
		var made := Shader.new()
		made.code = code.insert(code.find(";") + 1, "\n" + INCLUDE) if not "render_mode" in code \
			else code.insert(code.find(";", code.find("render_mode")) + 1, "\n" + INCLUDE)
		_shaders[shader] = made
	return _shaders[shader]


## Plain opaque finishes only. Lamps, glass and markers keep their own.
static func can_wear(mat: StandardMaterial3D) -> bool:
	var plain := mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not mat.emission_enabled \
		and mat.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and not mat.disable_ambient_light \
		and mat.specular_mode == BaseMaterial3D.SPECULAR_SCHLICK_GGX and mat.next_pass == null \
		and not (mat.rim_enabled or mat.anisotropy_enabled or mat.ao_enabled or mat.heightmap_enabled \
			or mat.subsurf_scatter_enabled or mat.backlight_enabled or mat.detail_enabled) \
		and mat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED and not mat.no_depth_test
	return plain and not mat.resource_name.is_empty() and mat.resource_name != "Blocker"


static func wear(src: StandardMaterial3D) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.resource_name = src.resource_name
	made.render_priority = src.render_priority
	for key in src.get_meta_list():
		made.set_meta(key, src.get_meta(key))
	made.set_meta(&"ship_light", true)
	made.shader = _fitting(src)
	var channels := [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(1, 1, 1, 0) / 3.0]
	var values := {
		"albedo": src.albedo_color, "roughness": src.roughness, "metallic": src.metallic, "specular": src.metallic_specular,
		"uv_scale": src.uv1_scale, "uv_offset": src.uv1_offset, "sharpness": src.uv1_triplanar_sharpness,
		"texture_albedo": src.albedo_texture, "texture_roughness": src.roughness_texture, "roughness_channel": channels[src.roughness_texture_channel],
		"texture_metallic": src.metallic_texture, "metallic_channel": channels[src.metallic_texture_channel],
		"texture_normal": src.normal_texture, "normal_scale": src.normal_scale, "grow": src.grow_amount if src.grow else 0.0,
		"clearcoat": src.clearcoat, "clearcoat_roughness": src.clearcoat_roughness,
	}
	for key: String in values:
		if values[key] != null:
			made.set_shader_parameter(key, values[key])
	return made


## Draws what StandardMaterial3D would, for the features that the ship's materials use.
static func _fitting(src: StandardMaterial3D) -> Shader:
	var parts := {
		"albedo": src.albedo_texture != null, "roughness": src.roughness_texture != null, "metallic": src.metallic_texture != null,
		"normal": src.normal_enabled and src.normal_texture != null,
	}
	var key := str([parts, src.uv1_triplanar, src.uv1_world_triplanar, src.cull_mode, src.clearcoat_enabled, src.vertex_color_use_as_albedo, src.vertex_color_is_srgb])
	if _shaders.has(key):
		return _shaders[key]
	var read := "three(%s)" if src.uv1_triplanar else "texture(%s, uv)"
	var cull: String = ["cull_back", "cull_front", "cull_disabled"][src.cull_mode]
	var code := "shader_type spatial;\nrender_mode %s;\n%s" % [cull, INCLUDE]
	code += """
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 1.0;
uniform float metallic = 0.0;
uniform float specular = 0.5;
uniform float normal_scale = 1.0;
uniform float clearcoat = 0.0;
uniform float clearcoat_roughness = 0.5;
uniform float grow = 0.0;
uniform float sharpness = 1.0;
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform vec4 roughness_channel = vec4(0.0);
uniform vec4 metallic_channel = vec4(0.0);
instance uniform vec3 ship_origin = vec3(0.0);
"""
	for part: String in parts:
		if parts[part]:
			var hint: String = {"albedo": "source_color, ", "normal": "hint_normal, "}.get(part, "")
			code += "uniform sampler2D texture_%s : %sfilter_linear_mipmap_anisotropic, repeat_enable;\n" % [part, hint]
	if src.uv1_triplanar:
		code += """
varying vec3 weight;
varying vec3 spot;

vec4 three(sampler2D picture) {
	return texture(picture, spot.xy) * weight.z + texture(picture, spot.xz) * weight.y
		+ texture(picture, spot.zy * vec2(-1.0, 1.0)) * weight.x;
}
"""
	code += "\nvoid vertex() {\n\tVERTEX += NORMAL * grow;\n"
	if src.uv1_triplanar:
		var world := src.uv1_world_triplanar
		code += "\tvec3 n = %s;\n" % ("normalize(MODEL_NORMAL_MATRIX * NORMAL)" if world else "NORMAL")
		code += "\tspot = (%s * uv_scale + uv_offset) * vec3(1.0, -1.0, 1.0);\n" % ("((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + ship_origin)" if world else "VERTEX")
		code += "\tweight = pow(abs(n), vec3(sharpness));\n\tweight /= dot(weight, vec3(1.0));\n"
		if parts["normal"] and not world:
			code += """	TANGENT = normalize(vec3(0.0, 0.0, -1.0) * abs(n.x) + vec3(1.0, 0.0, 0.0) * abs(n.y) + vec3(1.0, 0.0, 0.0) * abs(n.z));
	BINORMAL = normalize(vec3(0.0, 1.0, 0.0) * abs(n.x) + vec3(0.0, 0.0, -1.0) * abs(n.y) + vec3(0.0, 1.0, 0.0) * abs(n.z));
"""
	code += "}\n\nvoid fragment() {\n\tvec2 uv = UV * uv_scale.xy + uv_offset.xy;\n\tALBEDO = albedo.rgb;\n"
	if parts["albedo"]:
		code += "\tALBEDO *= %s.rgb;\n" % (read % "texture_albedo")
	if src.vertex_color_use_as_albedo:
		code += "\tALBEDO *= %s;\n" % ("mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)))" if src.vertex_color_is_srgb else "COLOR.rgb")
	code += "\tROUGHNESS = roughness%s;\n" % (" * dot(%s, roughness_channel)" % (read % "texture_roughness") if parts["roughness"] else "")
	code += "\tMETALLIC = metallic%s;\n" % (" * dot(%s, metallic_channel)" % (read % "texture_metallic") if parts["metallic"] else "")
	code += "\tSPECULAR = specular;\n"
	if parts["normal"]:
		code += "\tNORMAL_MAP = %s.rgb;\n\tNORMAL_MAP_DEPTH = normal_scale;\n" % (read % "texture_normal")
	if src.clearcoat_enabled:
		code += "\tCLEARCOAT = clearcoat;\n\tCLEARCOAT_ROUGHNESS = clearcoat_roughness;\n"
	code += LAST_LINES % " + ship_origin" + "}\n"
	var made := Shader.new()
	made.code = code
	_shaders[key] = made
	return made
