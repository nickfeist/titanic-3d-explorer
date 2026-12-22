class_name MaterialEnhancer
extends RefCounted

## Applies high-res procedural PBR Albedo, Normal, and Roughness textures (using
## world-space triplanar mapping on exterior meshes and UV mapping on custom interiors
## & hero props) so surfaces exhibit rich teak planking, riveted steel, varnished
## mahogany, Edwardian linoleum, brushed brass, and crisp Chadburn dial artwork.

static var _cache: Dictionary = {}


static func _tex(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t := ResourceLoader.load(path) as Texture2D
		_cache[path] = t
		return t
	return null


static func enhance_exterior(root_node: Node) -> void:
	_walk_and_enhance(root_node, true)


static func enhance_interior_or_prop(root_node: Node) -> void:
	_walk_and_enhance(root_node, false)


static func _walk_and_enhance(node: Node, is_exterior: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for idx in range(mi.mesh.get_surface_count()):
				var base_mat := mi.get_active_material(idx)
				if not (base_mat is StandardMaterial3D):
					continue
				var upgraded := _upgrade_material(base_mat as StandardMaterial3D, is_exterior)
				if upgraded != null:
					mi.set_surface_override_material(idx, upgraded)
	for child in node.get_children():
		_walk_and_enhance(child, is_exterior)


static func _upgrade_material(src: StandardMaterial3D, is_exterior: bool) -> StandardMaterial3D:
	var lname := src.resource_name.to_lower()
	# Skip nightglow / lamp materials so AtmosphereController controls them cleanly
	if "nightglow" in lname or "lamp" in lname or "porthole_lit" in lname:
		return null

	var m := src.duplicate() as StandardMaterial3D
	m.resource_name = src.resource_name

	# 1. Special UV-mapped archival artwork surfaces
	if "telegraph_dialface" in lname:
		m.albedo_texture = _tex("res://assets/textures/telegraph_dial.png")
		m.albedo_color = Color(1.0, 1.0, 1.0)
		m.roughness = 0.22
		return m

	if "marconi_wallchart" in lname:
		m.albedo_texture = _tex("res://assets/textures/atlantic_chart.png")
		m.albedo_color = Color(1.0, 1.0, 1.0)
		m.roughness = 0.70
		return m

	if "marconi_telegramsheet" in lname:
		m.albedo_texture = _tex("res://assets/textures/marconigram_sheet.png")
		m.albedo_color = Color(1.0, 1.0, 1.0)
		m.roughness = 0.78
		return m

	# 2. Teak wood planking (Boat Deck, Bridge deck, benches)
	if "deck_planks" in lname or "teak" in lname or "boat_wood" in lname or "boat_trim" in lname:
		m.albedo_texture = _tex("res://assets/textures/teak_albedo.png")
		m.normal_enabled = true
		m.normal_texture = _tex("res://assets/textures/teak_normal.png")
		m.normal_scale = 0.75
		m.roughness_texture = _tex("res://assets/textures/teak_roughness.png")
		m.albedo_color = Color(0.95, 0.92, 0.88)
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(0.45, 0.45, 0.45)
		return m

	# 3. Varnished Edwardian Mahogany
	if "mahogany" in lname or "handle" in lname:
		m.albedo_texture = _tex("res://assets/textures/mahogany_albedo.png")
		m.normal_enabled = true
		m.normal_texture = _tex("res://assets/textures/mahogany_normal.png")
		m.normal_scale = 0.45
		m.roughness_texture = _tex("res://assets/textures/mahogany_roughness.png")
		m.albedo_color = Color(0.95, 0.92, 0.90)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.85, 0.85, 0.85)
		return m

	# 4. Warm English Oak
	if "oak" in lname:
		m.albedo_texture = _tex("res://assets/textures/oak_albedo.png")
		m.normal_enabled = true
		m.normal_texture = _tex("res://assets/textures/oak_normal.png")
		m.normal_scale = 0.45
		m.roughness_texture = _tex("res://assets/textures/oak_roughness.png")
		m.albedo_color = Color(0.98, 0.96, 0.92)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.85, 0.85, 0.85)
		return m

	# 5. Edwardian Patterned Linoleum Floor (Marconi Room)
	if "marconi_linoleum" in lname:
		m.albedo_texture = _tex("res://assets/textures/marconi_floor_albedo.png")
		m.normal_enabled = true
		m.normal_texture = _tex("res://assets/textures/marconi_floor_normal.png")
		m.normal_scale = 0.55
		m.roughness_texture = _tex("res://assets/textures/marconi_floor_roughness.png")
		m.albedo_color = Color(0.96, 0.94, 0.90)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.65, 0.65, 0.65)
		return m

	# 6. Cream Painted Tongue-and-Groove Beadboard Walls
	if "wallcream" in lname:
		m.albedo_texture = _tex("res://assets/textures/wall_cream_albedo.png")
		m.normal_enabled = true
		m.normal_texture = _tex("res://assets/textures/wall_cream_normal.png")
		m.normal_scale = 0.42
		m.albedo_color = Color(1.0, 0.99, 0.96)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.70, 0.70, 0.70)
		return m

	# 7. Brushed Cast Brass & Copper
	if "brass" in lname or "copper" in lname or "bronze" in lname:
		m.normal_enabled = true
		m.normal_texture = _tex("res://assets/textures/brass_normal.png")
		m.normal_scale = 0.25
		m.roughness_texture = _tex("res://assets/textures/brass_roughness.png")
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(2.0, 2.0, 2.0)
		return m

	# 8. Painted Riveted Marine Steel (Hull, Superstructure, Deckhouses, Funnels, Davits)
	if is_exterior and (
		"hull_" in lname or "house_white" in lname or "bridge_white" in lname
		or "super_white" in lname or "buff" in lname or "funnel_black" in lname
		or "davit_" in lname or "boat_white" in lname or "casing_" in lname
	):
		m.normal_enabled = true
		m.normal_texture = _tex("res://assets/textures/steel_plate_normal.png")
		m.normal_scale = 0.32 if ("white" in lname or "boat_" in lname) else 0.52
		m.roughness_texture = _tex("res://assets/textures/steel_plate_roughness.png")
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		var sc := 0.22 if "hull_" in lname else 0.45
		m.uv1_scale = Vector3(sc, sc, sc)
		return m

	return null
