class_name ExteriorEffects
extends Node3D

## Everything added to the world around the ship: spray, birds, distant ice and so on.
## Add the preloaded scene or script to EFFECTS. Its root must be a Node3D, in ship
## coordinates. main.gd makes each one once, on layer 1.
## This node is a child of ShipRoot, which InteriorManager hides in rooms and shows in
## orbit, together with AtmosphereController.set_active_render_layer(). A hidden effect
## still gets _process(): check is_visible_in_tree() before costly work.

const EFFECTS: Array[Resource] = [
	preload("res://scripts/world/ship_wash.gd"),
	preload("res://scripts/world/ship_light.gd"),
	preload("res://scripts/world/air/funnel_smoke.gd"),
	preload("res://scripts/world/air/air_puffs.gd"),
	preload("res://scripts/world/deck_lamps.gd"),
	preload("res://scripts/world/ensign.gd"),
	preload("res://scripts/world/sea_birds.gd"),
	preload("res://scripts/world/warm_up.gd"),
]


func _ready() -> void:
	for source in EFFECTS:
		add_effect(source)


func add_effect(source: Resource) -> Node3D:
	var effect: Node3D = (source as PackedScene).instantiate() if source is PackedScene else (source as GDScript).new()
	add_child(effect)
	_keep_outdoors(effect) # After its _ready(), which may have made more nodes.
	return effect


func _keep_outdoors(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = 1
	if node is Light3D:
		(node as Light3D).light_cull_mask = 1
	for child in node.get_children():
		_keep_outdoors(child)
