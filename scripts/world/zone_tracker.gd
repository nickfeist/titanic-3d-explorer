extends Area3D

## Tracks when the player enters a named exterior zone (e.g., Boat Deck vs. Open Bridge)
## and updates GameState zone and sheltered AudioManager acoustics without a fade.

@export var zone_id: String = "boat_deck"
@export var audio_profile: String = "exterior"


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 # Exterior player physics layer
	monitoring = true
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		GameState.set_zone(zone_id)
		AudioManager.set_environment_profile(audio_profile)
