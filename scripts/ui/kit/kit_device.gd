class_name KitDevice
extends Node

## Which device the visitor used last, so key pictures can match it.

signal changed()

enum { KEYS, MOUSE, PAD }

static var _one: KitDevice
var using: int = KEYS


static func watch() -> KitDevice:
	if not is_instance_valid(_one):
		_one = KitDevice.new()
		_one.name = "KitDevice"
		_one.process_mode = Node.PROCESS_MODE_ALWAYS
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_one)
	return _one


func _input(event: InputEvent) -> void:
	var now := using
	if event is InputEventKey:
		now = KEYS
	elif event is InputEventMouseButton or event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0:
		now = MOUSE
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
		now = PAD
	if now != using:
		using = now
		changed.emit()
