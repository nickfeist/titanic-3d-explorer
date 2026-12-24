extends Node3D

## Diegetic brass/amber historical fact beacon & named scene anchor.
## Child markers:
##   - ApproachMarker: reachable standing/aim position
##   - FocusTarget: exact 3D feature to frame
##   - CameraPose: preferred inspect camera position (checked for clipping before use)

@export var fact_id: String = ""
@export var anchor_id: String = ""
@export var interaction_radius: float = 6.2
@export var interior_target: bool = false
@export var render_layer: int = 1

var _beacon_mesh: MeshInstance3D
var _ring_mesh: MeshInstance3D
var _beacon_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _highlighted: bool = false
var _is_route_target: bool = false
var _time: float = 0.0


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("fact_hotspot")
	_build_beacon_visuals()
	GameState.discovery_added.connect(_on_state_changed)
	GameState.progress_reset.connect(_refresh_appearance)
	GameState.settings_changed.connect(_refresh_appearance)
	GameState.route_changed.connect(_on_route_changed)
	# The route may have started before this marker's room was loaded.
	_on_route_changed("", 0)


func _build_beacon_visuals() -> void:
	var holder := get_node_or_null("ApproachMarker") as Node3D
	var parent_node: Node3D = holder if holder != null else self

	_beacon_mesh = MeshInstance3D.new()
	_beacon_mesh.name = "BrassBeacon"
	var oct := SphereMesh.new()
	oct.radius = 0.036
	oct.height = 0.072
	oct.radial_segments = 16
	oct.rings = 8
	_beacon_mesh.mesh = oct
	_beacon_mesh.position = Vector3(0.0, 0.24, 0.0)
	_beacon_mesh.layers = render_layer
	_beacon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.albedo_color = Color(0.86, 0.68, 0.30)
	_beacon_mat.metallic = 0.80
	_beacon_mat.roughness = 0.22
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = Color(0.95, 0.74, 0.32)
	_beacon_mat.emission_energy_multiplier = 1.1
	_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beacon_mesh.material_override = _beacon_mat
	parent_node.add_child(_beacon_mesh)

	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.name = "HighlightHalo"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.069
	torus.outer_radius = 0.074
	torus.rings = 24
	torus.ring_segments = 10
	_ring_mesh.mesh = torus
	_ring_mesh.position = Vector3(0.0, 0.24, 0.0)
	_ring_mesh.layers = render_layer
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(0.96, 0.84, 0.48, 0.45)
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mesh.material_override = _ring_mat
	parent_node.add_child(_ring_mesh)


func _process(delta: float) -> void:
	if _beacon_mesh == null or not _beacon_mesh.visible:
		return
	if not GameState.is_reduced_motion():
		_time += delta
		var bob := sin(_time * 2.4) * 0.032
		_beacon_mesh.position.y = 0.24 + bob
		_ring_mesh.position.y = 0.24 + bob
		_ring_mesh.rotation.y += delta * (1.8 if _highlighted else 0.7)
		_ring_mesh.rotation.x = sin(_time * 1.3) * 0.25


func is_interior_target() -> bool:
	return interior_target


func get_interaction_radius() -> float:
	return interaction_radius


func get_approach_position() -> Vector3:
	var m := get_node_or_null("ApproachMarker") as Node3D
	return m.global_position if m != null else global_position


func get_focus_target_position() -> Vector3:
	var m := get_node_or_null("FocusTarget") as Node3D
	return m.global_position if m != null else get_approach_position()


func get_camera_pose_position() -> Vector3:
	var m := get_node_or_null("CameraPose") as Node3D
	return m.global_position if m != null else (get_approach_position() + Vector3(0.0, 1.2, 2.0))


func get_prompt_data() -> Dictionary:
	var f := FactDatabase.get_fact(fact_id)
	return {
		"type": "fact",
		"fact_id": fact_id,
		"title": str(f.get("title", fact_id)),
		"question": str(f.get("prompt_question", "")),
		"action": str(f.get("prompt_action", "Inspect")),
		"discovered": GameState.is_fact_discovered(fact_id),
		"has_interaction": not str(f.get("interaction_id", "")).is_empty(),
	}


func set_highlighted(active: bool) -> void:
	_highlighted = active
	_refresh_appearance()


func _on_state_changed(_fid: String) -> void:
	_refresh_appearance()


func _on_route_changed(_rid: String, _stop_idx: int) -> void:
	var stop := GameState.get_current_route_stop()
	_is_route_target = str(stop.get("fact_id", "")) == fact_id
	_refresh_appearance()


func _refresh_appearance() -> void:
	if _beacon_mesh == null or _ring_mesh == null:
		return
	var mode := str(GameState.get_setting("marker_mode", "subtle"))
	var discovered := GameState.is_fact_discovered(fact_id)

	if mode == "hidden":
		_beacon_mesh.visible = false
		_ring_mesh.visible = false
		return

	_beacon_mesh.visible = true
	_ring_mesh.visible = true

	var high_contrast := (mode == "high_contrast")
	var base_scale := 1.55 if (_highlighted or high_contrast) else (0.78 if discovered else 1.0)
	if _is_route_target and not discovered:
		base_scale *= 1.18
	_beacon_mesh.scale = Vector3.ONE * base_scale
	_ring_mesh.scale = Vector3.ONE * (base_scale * (1.25 if _highlighted else 1.0))

	if high_contrast:
		_beacon_mat.albedo_color = Color(1.0, 0.90, 0.35, 1.0 if not discovered else 0.55)
		_beacon_mat.emission = Color(1.0, 0.88, 0.30)
		_beacon_mat.emission_energy_multiplier = 3.2 if _highlighted else 2.2
		_ring_mat.albedo_color = Color(1.0, 0.96, 0.55, 0.92 if _highlighted else 0.72)
	elif discovered:
		_beacon_mat.albedo_color = Color(0.68, 0.64, 0.52, 0.50 if not _highlighted else 0.92)
		_beacon_mat.emission = Color(0.75, 0.68, 0.48)
		_beacon_mat.emission_energy_multiplier = 1.4 if _highlighted else 0.45
		_ring_mat.albedo_color = Color(0.84, 0.78, 0.60, 0.65 if _highlighted else 0.22)
	else:
		_beacon_mat.albedo_color = Color(0.88, 0.70, 0.30, 0.95)
		_beacon_mat.emission = Color(0.98, 0.78, 0.34)
		_beacon_mat.emission_energy_multiplier = 1.85 if _highlighted else (1.45 if _is_route_target else 0.95)
		_ring_mat.albedo_color = Color(0.98, 0.86, 0.50, 0.78 if _highlighted else (0.55 if _is_route_target else 0.30))
	if suppressed:
		_beacon_mesh.visible = false
		_ring_mesh.visible = false


var suppressed: bool = false


func set_suppressed(flag: bool) -> void:
	suppressed = flag
	_refresh_appearance()
