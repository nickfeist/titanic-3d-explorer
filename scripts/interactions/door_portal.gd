extends Node3D

## Interactive deckhouse door portal connecting exterior Boat Deck and enclosed interiors,
## or two spaces inside one interior.

@export var portal_id: String = ""
@export var destination_zone: String = ""
@export var is_exit_door: bool = false
@export var is_exterior_shortcut: bool = false
## Leads to another space in the same room, arriving at the Marker3D named by
## target_marker and facing along its -Z axis. Uses shortcut_sfx and arrival_caption.
@export var is_room_passage: bool = false
@export var target_marker: StringName = &""
@export var target_position: Vector3 = Vector3.ZERO
@export var target_yaw_deg: float = 0.0
@export var shortcut_sfx: String = "door_wood"
@export var arrival_caption: String = ""
@export var plaque_text: String
@export var plaque_offset: Vector3 = Vector3(0.0, 1.938, 0.002)
@export var approach_height: float = 1.25
@export var prompt_title: String = "Marconi Wireless Room"
@export var prompt_question: String = ""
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
	bm.size = Vector3(0.45, 0.109, 0.014)
	_plaque_glow.mesh = bm
	_plaque_glow.position = plaque_offset
	_plaque_glow.layers = render_layer
	_plaque_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_plaque_mat = StandardMaterial3D.new()
	_plaque_mat.albedo_color = Color(0.84, 0.66, 0.28)
	_plaque_mat.metallic = 0.66
	_plaque_mat.roughness = 0.46
	_plaque_mat.emission_enabled = true
	_plaque_mat.emission = Color(0.95, 0.78, 0.38)
	_plaque_mat.emission_energy_multiplier = 0.1
	_plaque_glow.material_override = _plaque_mat
	add_child(_plaque_glow)

	var engraving := Label3D.new()
	engraving.text = plaque_text
	engraving.layers = render_layer
	engraving.font_size = 72
	# A long name is made smaller, so that it keeps a margin on the plate.
	var wide := ThemeDB.fallback_font.get_string_size(plaque_text, HORIZONTAL_ALIGNMENT_LEFT, -1, engraving.font_size).x
	engraving.pixel_size = minf(0.00078, bm.size.x * 0.9 / maxf(wide, 1.0)) if plaque_offset.y > 1.9 else 0.00078
	engraving.outline_size = 0
	engraving.modulate = Color("231910")
	engraving.position.z = bm.size.z / 2.0 + 0.001
	engraving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plaque_glow.add_child(engraving)


func is_interior_target() -> bool:
	return interior_target


func get_interaction_radius() -> float:
	return interaction_radius


func get_approach_position() -> Vector3:
	return global_position + Vector3(0.0, approach_height, 0.0)


func get_prompt_data() -> Dictionary:
	return {
		"type": "passage" if is_room_passage else ("shortcut" if is_exterior_shortcut else "door"),
		"portal_id": portal_id,
		"destination_zone": destination_zone,
		"is_exit_door": is_exit_door,
		"is_exterior_shortcut": is_exterior_shortcut,
		"is_room_passage": is_room_passage,
		"title": prompt_title,
		"question": prompt_question if not prompt_question.is_empty() else ("Step through to %s" % prompt_title),
		"action": prompt_action,
	}


func set_highlighted(active: bool) -> void:
	_highlighted = active
	_refresh_style()


func _refresh_style() -> void:
	if _plaque_mat == null:
		return
	var hc := str(GameState.get_setting("marker_mode", "subtle")) == "high_contrast"
	_plaque_mat.emission_energy_multiplier = 0.74 if hc else (0.31 if _highlighted else 0.07)
