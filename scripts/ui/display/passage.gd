class_name Passage
extends Control

## The way from one place to the next: the name of the place on a veil of lamplight, which
## lifts and leaves the name standing for a moment. Lies above everything else on screen.

## A place that was named this short a time ago is not named again when the visitor walks back.
const AGAIN := 90.0

var card := PlaceCard.new()
var main: Node
var _copy := BackBufferCopy.new()
var _veil: ColorRect
var _named := {}      # zone -> when, in seconds of walking
var _clock := 0.0
var _next := {}       # the name of a space inside a room
var _here := []


func _init() -> void:
	name = "Passage"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The shade behind the name must see the veil too.
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_copy.visible = false
	add_child(_copy)
	add_child(card)


func set_up(main_: Node, veil: ColorRect) -> void:
	main = main_
	_veil = veil
	_veil.material = ShaderMaterial.new()
	(_veil.material as ShaderMaterial).shader = preload("res://scripts/ui/display/passage.gdshader")
	main.interior_manager.transfer_started.connect(func(zone: String) -> void:
		(_veil.material as ShaderMaterial).set_shader_parameter("night", 1.0 if GameState.is_night else 0.0)
		_announce(zone))
	main.interior_manager.transfer_failed.connect(func(_why: String) -> void: card.dismiss())
	GameState.zone_changed.connect(_on_zone)
	GameState.lighting_changed.connect(func(_night: bool) -> void: _write())
	_on_zone(GameState.current_zone_id)


## The next journey ends in one space of a room that has two.
func name_next(title: String) -> void:
	var parts := title.split(", ")
	_next = {"name": parts[0], "deck": parts[1] if parts.size() > 1 else ""}


func _on_zone(zone: String) -> void:
	if not main.interior_manager.is_transferring and _named.has(zone) and _clock - float(_named[zone]) < AGAIN:
		_set_here(zone)
	elif zone != "" and not (main.interior_manager.is_transferring and _named.get(zone, -1.0) == _clock):
		_announce(zone)


func _announce(zone: String) -> void:
	_set_here(zone)
	_named[zone] = _clock
	card.announce(_here[0], _here[1])


func _set_here(zone: String) -> void:
	var place := FactDatabase.get_location(zone)
	_here = [_next.get("name", place.get("name", "RMS Titanic")), _next.get("deck", PromptWords.deck(place))]
	if not _next.is_empty() and _here[1] == "":
		_here[1] = str(place.get("name", ""))
	_next = {}
	_write()


func _write() -> void:
	card.name_place(_here[0], _here[1])


func _process(delta: float) -> void:
	if main == null:
		return
	var walking: bool = main.hud.is_walking()
	if walking:
		_clock += delta
	if card.held:
		var whole: bool = main.hud.is_orbiting()
		card.name_place("RMS Titanic" if whole else _here[0], "North Atlantic" if whole else _here[1])
	card.step(delta, walking or main.interior_manager.is_transferring and not main.input_router.has_open_panel() or card.held, main.interior_manager.is_transferring)
	_copy.visible = card.visible
