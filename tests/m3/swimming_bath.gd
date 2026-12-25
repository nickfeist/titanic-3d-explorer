extends RefCounted

## Checks and review cameras for the "swimming_bath" content set: the bath, Colonel Gracie's
## swim and the two watertight doors nearby. Positions are metres from this space's origin.

const Story := preload("res://tests/m2c/story_markers.gd")
const LOCATION := "swimming_bath"
const SPACE := "Swimming Bath"
const BATH := "swimming_bath_sea_water"
const GRACIE := "swimming_bath_gracie"
const DOORS := "swimming_bath_deck_doors"
## Story -> where a visitor reads it from.
const STANDS := {BATH: Vector3(0.85, 0.05, 4.4), GRACIE: Vector3(1.9, 0.05, -6.35), DOORS: Vector3(-0.8, 0.05, 5.6)}
## [name, feet position, yaw, pitch]
const VIEWS := [
	["bath_marker", Vector3(0.85, 0.05, 4.4), 0, -10],
	["gracie_marker", Vector3(1.9, 0.05, -6.35), 206, -12],
	["doors_marker", Vector3(-0.8, 0.05, 5.6), 170, -8],
]
const ROUTES := []


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var routes: Array = (load("res://tests/m2c/swimming_bath.gd") as GDScript).get_script_constant_map()["ROUTES"]
	for id: String in STANDS:
		await Story.check_story(suite, main, id)
		await Story.check_marker(suite, main, space, id + "_marker", LOCATION, STANDS[id], routes, id)
	_check_words(suite)


## What is disputed or estimated must be said where a visitor reads it.
func _check_words(suite: SceneTree) -> void:
	var db: Node = suite.root.get_node("FactDatabase")
	var bath: Dictionary = db.get_fact(BATH)
	var note: String = bath["evidence_note"]
	suite._assert(bath["evidence"] == "disputed" and ["32½ by 13", "33½ by 15", "names no source", "estimates"].all(func(t: String) -> bool: return t in note), "The bath's story says what is disputed and what is estimated")
	var gracie: Dictionary = db.get_fact(GRACIE)
	suite._assert(gracie["evidence_note"].contains("heated is disputed") and gracie["did_you_know"].contains("heated to a refreshing temperature"), "Gracie's story quotes him, and says that the heating is disputed")
	suite._assert(gracie["summary"].contains("last Sunday") and gracie["body"].contains("December 1912"), "Gracie's story has its dates")
	var doors: Dictionary = db.get_fact(DOORS)
	suite._assert(doors["body"].contains("key from E-Deck") and doors["body"].contains("nobody had ordered it") and doors["evidence_note"].contains("approximate"), "The doors' story follows Wheat, and says that their place is approximate")
	var drawn := FileAccess.get_file_as_string("res://assets/media/archival/swimming_bath_section_plate.svg")
	suite._assert(drawn.contains("4 ft 5½ in") and drawn.contains("estimates"), "The section gives the known depth, and names its estimates")
	suite._assert(not str(db.get_location(LOCATION)["description"]).contains("eated"), "The map does not claim that the water was heated")
