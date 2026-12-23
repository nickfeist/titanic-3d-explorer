class_name MaterialEnhancer
extends RefCounted

## Apply material overrides without modifying imported resources. Only the deck
## plates use the ship-space plank shader. Fittings keep continuous wood grain.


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
				if upgraded != null:
					mi.set_surface_override_material(idx, upgraded)
	for child in node.get_children():
		_walk_and_enhance(child, is_exterior, finishes)


static func _upgrade_material(src: StandardMaterial3D, is_exterior: bool) -> Material:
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
