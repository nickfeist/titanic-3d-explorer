class_name MaterialEnhancer
extends RefCounted

## Apply material overrides without modifying imported resources. Only the deck
## plates use the ship-space plank shader. Fittings keep continuous wood grain.


const ROOM_SHADER := preload("res://assets/materials/room_surface.gdshader")
const ROOM_SHADER_TWO_SIDED := preload("res://assets/materials/room_surface_two_sided.gdshader")
const TIMBER := "res://assets/textures/dark_wood_diff_2k.jpg"
const LINEN := "res://assets/textures/linen_normal.png"

## Finishes for rooms lit by tools/blender/interior_light.py. The shell uses
## "Room_X" with a light texture and detail parts use "RoomV_X" with baked
## vertex light. Channels name the finish_roughness.png layer.
const ROOM_FINISHES := {
	"Oak": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.315, 0.150, 0.056), "roughness": 0.92, "finish": Vector4(0, 0, 0, 1)},
	"White": {"tint": Vector3(0.80, 0.775, 0.71), "roughness": 0.56},
	"Tile": {"diffuse": "res://assets/textures/staircase_floor.png", "roughness": 0.30},
	"Lino": {"tint": Vector3(0.23, 0.10, 0.075), "roughness": 0.62},
	"Iron": {"tint": Vector3(0.035, 0.036, 0.04), "roughness": 0.42, "metallic": 0.35},
	"Gilt": {"tint": Vector3(0.93, 0.66, 0.27), "roughness": 0.34, "metallic": 0.92},
	"Brass": {"tint": Vector3(0.86, 0.63, 0.30), "roughness": 0.26, "metallic": 0.95},
	"Bronze": {"tint": Vector3(0.34, 0.215, 0.115), "roughness": 0.36, "metallic": 0.8},
	"Velvet": {"tint": Vector3(0.055, 0.125, 0.075), "roughness": 0.9, "sheen": 0.55, "relief": LINEN, "relief_depth": 0.3, "repeat": 5.0},
	"Leaf": {"tint": Vector3(0.075, 0.17, 0.05), "roughness": 0.5, "two_sided": true},
	"Stone": {"tint": Vector3(0.45, 0.40, 0.33), "roughness": 0.55},
	"Dial": {"tint": Vector3(1.25, 1.2, 1.08), "roughness": 0.35},
	"Ink": {"tint": Vector3(0.02, 0.018, 0.018), "roughness": 0.5, "two_sided": true},
	"Plank": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.105, 0.062, 0.036), "roughness": 0.62},
	"Wicker": {"diffuse": "res://assets/textures/wicker_albedo.png", "relief": "res://assets/textures/wicker_normal.png", "relief_depth": 0.8, "repeat": Vector2(38.3, 19.3), "roughness": 0.66},
	"Cane": {"tint": Vector3(0.55, 0.36, 0.17), "roughness": 0.45},
	"Ivy": {"tint": Vector3(0.07, 0.155, 0.04), "roughness": 0.48, "two_sided": true},
	"Stem": {"tint": Vector3(0.10, 0.085, 0.04), "roughness": 0.8},
	"TableTop": {"tint": Vector3(0.03, 0.055, 0.045), "roughness": 0.16},
	"China": {"tint": Vector3(0.86, 0.84, 0.79), "roughness": 0.14},
	"Linen": {"tint": Vector3(0.84, 0.82, 0.77), "roughness": 0.9, "relief": LINEN, "relief_depth": 0.4, "repeat": 6.0},
	"Silver": {"tint": Vector3(0.80, 0.78, 0.74), "roughness": 0.2, "metallic": 0.95},
	"Fruit": {"tint": Vector3(0.62, 0.21, 0.04), "roughness": 0.4},
	"Pastry": {"tint": Vector3(0.52, 0.28, 0.10), "roughness": 0.6},
	"Rose": {"tint": Vector3(0.55, 0.07, 0.10), "roughness": 0.6},
	"DarkGlass": {"tint": Vector3(0.012, 0.014, 0.017), "roughness": 0.08},
}


static func enhance_exterior(root_node: Node) -> void:
	_walk_and_enhance(root_node, true, {})


static func enhance_interior_or_prop(root_node: Node) -> void:
	_walk_and_enhance(root_node, false, {})


static func _walk_and_enhance(node: Node, is_exterior: bool, finishes: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for idx in range(mi.mesh.get_surface_count()):
				var base_mat := mi.get_active_material(idx)
				if not (base_mat is StandardMaterial3D):
					continue
				# Share finishes within this assembly only. Unloading a room
				# releases its shader state and keeps the next instance independent.
				if not finishes.has(base_mat):
					finishes[base_mat] = _upgrade_material(base_mat, is_exterior)
				var upgraded: Material = finishes[base_mat]
				if base_mat.resource_name == "WindowGlass":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif base_mat.resource_name == "Blocker":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				if upgraded != null:
					mi.set_surface_override_material(idx, upgraded)
	for child in node.get_children():
		_walk_and_enhance(child, is_exterior, finishes)


static func _upgrade_material(src: StandardMaterial3D, is_exterior: bool) -> Material:
	var room_key := src.resource_name.get_slice(".", 0)
	if room_key.begins_with("Room_") or room_key.begins_with("RoomV_"):
		return _room_finish(room_key)

	var lname := src.resource_name.to_lower()
	# Skip nightglow / lamp materials so AtmosphereController controls them cleanly
	if ("nightglow" in lname and "window" not in lname) or "lamp" in lname or "porthole_lit" in lname:
		return null

	var m := src.duplicate() as StandardMaterial3D
	m.resource_name = src.resource_name
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	if "marconi_wallchart" in lname:
		m.albedo_texture = preload("res://assets/textures/atlantic_chart.png")
		m.albedo_color = Color(1.0, 1.0, 1.0)
		m.roughness = 0.70
		return m

	if "marconi_telegramsheet" in lname:
		m.albedo_texture = preload("res://assets/textures/marconigram_sheet.png")
		m.albedo_color = Color(1.0, 1.0, 1.0)
		m.roughness = 0.78
		return m

	# Only the imported deck plates use pitched seams. The source also uses
	# "teak" on doors, sills, the helm and gunwales, sometimes in one surface.
	if lname.get_slice(".", 0) == "deck_planks":
		var deck := ShaderMaterial.new()
		deck.resource_name = src.resource_name
		deck.shader = preload("res://assets/materials/deck.gdshader")
		deck.set_shader_parameter("timber", preload("res://assets/textures/dark_wood_diff_2k.jpg"))
		deck.set_shader_parameter("contact", preload("res://assets/textures/boat_deck_ao.png"))
		return deck

	var mahogany := "mahogany" in lname or "handle" in lname
	if mahogany or "oak" in lname or "teak" in lname or lname in ["boat_wood", "boat_trim"]:
		m.albedo_texture = preload("res://assets/textures/dark_wood_diff_2k.jpg")
		m.normal_enabled = false
		m.albedo_color = Color("deccb7") if mahogany else Color("d5dad6")
		if "oak" in lname:
			m.albedo_color = Color(1.18, 1.44, 1.62)
		m.roughness_texture = preload("res://assets/textures/finish_roughness.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
		m.roughness = 0.98 if mahogany else 1.0
		# Authored joinery carries metre-scale UVs along each member.
		if not (mahogany or "marconi_oak" in lname or "detail_teak" in lname):
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.46, 0.64, 0.46)
		m.clearcoat_enabled = true
		m.clearcoat = 0.24
		m.clearcoat_roughness = 0.31
		return m

	# Keep the gilded lettering proud of the curved shell after mesh compression.
	if lname == "name_yellow":
		m.grow = true
		m.grow_amount = 0.045
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color("f4c56a")
		m.metallic = 0.23
		return m

	if "glass" in lname or "nightglow_house_window" in lname or "nightglow_bridge_window" in lname:
		m.roughness_texture = preload("res://assets/textures/finish_roughness.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.roughness = 1.0
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.7
		if lname in ["instrumentglass", "windowglass", "marconi_glass"]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = 0.23 if lname == "marconi_glass" else 0.04
			m.metallic_specular = 0.22
			if lname == "windowglass":
				# Lamps would otherwise float in the view as hard gold discs.
				m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		elif lname in ["detail_glass", "portglass"]:
			m.albedo_color = Color("152c36")
			m.metallic = 0.19
		return m

	if "canvas" in lname or lname in ["linen", "bookcloth", "hemp", "rope"]:
		m.normal_enabled = true
		m.normal_texture = preload("res://assets/textures/linen_normal.png")
		m.normal_scale = 0.43
		m.roughness = 0.87
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 2.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m

	if "marconi_linoleum" in lname or "wallcream" in lname:
		var shell := ShaderMaterial.new()
		shell.resource_name = src.resource_name
		shell.shader = preload("res://assets/materials/marconi_shell.gdshader")
		shell.set_shader_parameter("transfer", preload("res://assets/textures/marconi_bounce.png"))
		if "linoleum" in lname:
			shell.set_shader_parameter("linoleum", true)
			shell.set_shader_parameter("diffuse", preload("res://assets/textures/marconi_floor_albedo.png"))
			shell.set_shader_parameter("relief", preload("res://assets/textures/marconi_floor_normal.png"))
		else:
			shell.set_shader_parameter("diffuse", preload("res://assets/textures/wall_cream_albedo.png"))
			shell.set_shader_parameter("relief", preload("res://assets/textures/wall_cream_normal.png"))
		return shell

	# Brushed Cast Brass & Copper
	if "brass" in lname or "copper" in lname or "bronze" in lname:
		m.normal_enabled = true
		m.normal_texture = preload("res://assets/textures/brass_normal.png")
		m.roughness = 1.0
		m.normal_scale = 0.18
		m.roughness_texture = preload("res://assets/textures/finish_roughness.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(2.0, 2.0, 2.0)
		return m

	# Painted Riveted Marine Steel (Hull, Superstructure, Deckhouses, Funnels, Davits)
	if is_exterior and (
		"hull_" in lname or "house_white" in lname or "bridge_white" in lname
		or "super_white" in lname or "buff" in lname or "funnel_black" in lname
		or "davit_" in lname or "boat_white" in lname or "casing_" in lname
		or lname in ["ivory enamel", "detail_white", "fitting_white"]
	):
		m.normal_enabled = true
		m.normal_texture = preload("res://assets/textures/steel_plate_normal.png")
		m.normal_scale = 0.49 if "white" in lname else 0.55
		m.roughness = 0.85
		if "white" in lname or "davit_paint" in lname:
			m.albedo_color = Color("e7e4da")
		elif "hull_black" in lname:
			m.albedo_color = Color("202732")
		if "white" in lname or "enamel" in lname or "paint" in lname:
			m.roughness_texture = preload("res://assets/textures/finish_roughness.png")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.normal_scale = 0.24
			if lname in ["boat_white", "detail_white", "ivory enamel", "davit_paint"]:
				m.normal_enabled = false
		else:
			m.roughness_texture = preload("res://assets/textures/steel_plate_roughness.png")
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		var sc := 0.22 if "hull_" in lname else 0.45
		m.uv1_scale = Vector3(sc, sc, sc)
		return m

	return null


static func _room_finish(key: String) -> ShaderMaterial:
	var spec: Dictionary = ROOM_FINISHES.get(key.get_slice("_", 1), {})
	if spec.is_empty():
		push_warning("MaterialEnhancer: no room finish for %s" % key)
	var mat := ShaderMaterial.new()
	mat.resource_name = key
	mat.shader = ROOM_SHADER_TWO_SIDED if spec.get("two_sided", false) else ROOM_SHADER
	mat.set_meta("room_surface", true)
	mat.set_shader_parameter("from_vertices", key.begins_with("RoomV_"))
	mat.set_shader_parameter("tint", spec.get("tint", Vector3.ONE))
	mat.set_shader_parameter("roughness", spec.get("roughness", 0.5))
	mat.set_shader_parameter("metallic", spec.get("metallic", 0.0))
	mat.set_shader_parameter("sheen", spec.get("sheen", 0.0))
	var repeat: Variant = spec.get("repeat", 1.0)
	mat.set_shader_parameter("repeat_uv", repeat if repeat is Vector2 else Vector2.ONE * float(repeat))
	mat.set_shader_parameter("grain_mean", spec.get("grain_mean", 0.0))
	if spec.has("diffuse"):
		mat.set_shader_parameter("diffuse", load(spec["diffuse"]))
	if spec.has("relief"):
		mat.set_shader_parameter("relief", load(spec["relief"]))
		mat.set_shader_parameter("relief_depth", spec.get("relief_depth", 0.4))
	if spec.has("finish"):
		mat.set_shader_parameter("finish", preload("res://assets/textures/finish_roughness.png"))
		mat.set_shader_parameter("finish_channel", spec["finish"])
	return mat
