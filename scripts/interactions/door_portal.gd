extends Node3D

## Interactive deckhouse door portal connecting exterior Boat Deck and enclosed interiors.

@export var portal_id: String = ""
@export var destination_zone: String = ""
@export var is_exit_door: bool = false
@export var prompt_title: String = "Marconi Wireless Room"
@export var prompt_action: String = "Enter room"
@export var interaction_radius: float = 4.2
@export var interior_target: bool = false
@export var render_layer: int = 1

var _plaque_glow: MeshInstance3D
var _plaque_mat: StandardMaterial3D
var _highlighted: bool = false


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("door_portal")
	_build_indicator()
	GameState.settings_changed.connect(_refresh_style)
	_refresh_style()


func _build_indicator() -> void:
	_plaque_glow = MeshInstance3D.new()
	_plaque_glow.name = "DoorBrassIndicator"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.42, 0.14, 0.04)
	_plaque_glow.mesh = bm
	_plaque_glow.position = Vector3(0.0, 1.94, 0.0)
	_plaque_glow.layers = render_layer
	_plaque_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_plaque_mat = StandardMaterial3D.new()
	_plaque_mat.albedo_color = Color(0.84, 0.66, 0.28)
	_plaque_mat.metallic = 0.85
	_plaque_mat.roughness = 0.25
	_plaque_mat.emission_enabled = true
	_plaque_mat.emission = Color(0.95, 0.78, 0.38)
	_plaque_mat.emission_energy_multiplier = 0.8
	_plaque_glow.material_override = _plaque_mat
	add_child(_plaque_glow)


func is_interior_target() -> bool:
	return interior_target


func get_interaction_radius() -> float:
	return interaction_radius


func get_approach_position() -> Vector3:
	return global_position + Vector3(0.0, 1.25, 0.0)


func get_prompt_data() -> Dictionary:
	return {
		"type": "door",
		"portal_id": portal_id,
		"destination_zone": destination_zone,
		"is_exit_door": is_exit_door,
		"title": prompt_title,
		"question": "Step through to %s" % prompt_title,
		"action": prompt_action,
	}


func set_highlighted(active: bool) -> void:
	_highlighted = active
	_refresh_style()


func _refresh_style() -> void:
	if _plaque_mat == null:
		return
	var hc := str(GameState.get_setting("marker_mode", "subtle")) == "high_contrast"
	_plaque_mat.emission_energy_multiplier = 2.6 if (_highlighted or hc) else 0.75
