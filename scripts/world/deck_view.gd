class_name DeckView
extends Node3D

## The real deck seen through a room's windows, cut from the exterior by
## tools/blender/build_deck_view.py. The exterior is hidden indoors, so this
## copy sits on the room's render layer and borrows the ship's own finishes.
## Day and night changes to those finishes therefore show here as well.

## The room's origin in ship space. The node cancels it, so ship coordinates
## line up with the room.
@export var room_origin := Vector3.ZERO


func _ready() -> void:
	position = -room_origin


## Returns the names of any materials that the ship does not have.
func borrow_finishes(ship_root: Node) -> PackedStringArray:
	var finishes := {}
	for mi: MeshInstance3D in ship_root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(i)
			if source != null and not finishes.has(source.resource_name):
				finishes[source.resource_name] = mi.get_active_material(i)
	var missing: PackedStringArray = []
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var key := mi.mesh.surface_get_material(i).resource_name
			if not finishes.has(key):
				missing.append(key)
				continue
			mi.set_surface_override_material(i, finishes[key])
			if finishes[key] is ShaderMaterial:
				# The plank pattern and its contact shading are laid out in ship space.
				mi.set_instance_shader_parameter("ship_origin", room_origin)
	if not missing.is_empty():
		push_warning("DeckView: no ship finish for %s" % ", ".join(missing))
	return missing
