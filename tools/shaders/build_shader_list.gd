extends SceneTree

## Writes assets/materials/shader_list.tscn: one material for every kind of shader that the
## game makes while it runs. Godot's exporter bakes only shaders that it finds in saved
## scenes, and nothing ever shows this scene. Without it, a first start is far longer.
## Run after adding a shader, or a new kind of material made in code. It needs a window:
##   godot --script res://tools/shaders/build_shader_list.gd

const OUT := "res://assets/materials/shader_list.tscn"
const FOLDERS: Array[String] = ["res://assets", "res://scripts"]
const ROOMS := "res://scenes/interiors"

var _kinds := {}    ## Switches and modes, which decide the shader -> material.
var _seen := {}


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var state := root.get_node("GameState")
	state.save_path = "user://shader_list_unused.json" # Never the visitor's own.
	state.has_completed_welcome = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(30)
	for night: bool in [false, true]:
		main.get_node("AtmosphereController")._apply_blend(float(night))
		await _wait(5)
		_look(main)
	for file in ResourceLoader.list_directory(ROOMS):
		if file.ends_with(".tscn"):
			var room: Node = load(ROOMS.path_join(file)).instantiate()
			root.add_child(room)
			await _wait(5)
			_look(room)
	var list := Node3D.new()
	list.name = "ShaderList"
	list.visible = false
	
	for folder in FOLDERS:
		_custom(folder, list)
	var custom := list.get_child_count()
	for kind: String in _kinds:
		_add(list, _bare(_kinds[kind]), "Made%d" % list.get_child_count())
	var scene := PackedScene.new()
	scene.pack(list)
	print("%d shader files and %d kinds made in code: %s" % [custom, _kinds.size(), error_string(ResourceSaver.save(scene, OUT))])
	list.free()
	main.queue_free()
	await _wait(3)
	quit()


func _wait(frames: int) -> void:
	for _i in frames:
		await process_frame


## Every standard material that a node or a resource holds, in a property or a variable.
func _look(thing: Variant) -> void:
	if thing is Array:
		for each: Variant in thing:
			_look(each)
	elif thing is Dictionary:
		for each: Variant in (thing as Dictionary).values():
			_look(each)
	elif thing is Object and is_instance_valid(thing) and (thing is Node or thing is Resource):
		if _seen.has(thing):
			return
		_seen[thing] = true
		if thing is BaseMaterial3D:
			_kinds[_kind(thing)] = thing
		if thing is ShaderMaterial and thing.shader and thing.shader.resource_path.get_extension() != "gdshader":
			_kinds[thing.shader.code] = thing # Written in code, as ship_light.gd does.
		if thing is Texture or thing is Script:
			return
		if thing is ArrayMesh:
			for i: int in thing.get_surface_count():
				_look(thing.surface_get_material(i))
			return
		for property: Dictionary in thing.get_property_list():
			if property["type"] in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY] and property["name"] not in ["owner", "multiplayer"]:
				if not property["name"].begins_with("draw_pass_") or int(property["name"]) <= thing.draw_passes:
					_look(thing.get(property["name"]))
		if thing is Node:
			for child: Node in thing.get_children(true):
				_look(child)


func _kind(material: BaseMaterial3D) -> String:
	var kind := material.get_class()
	for property: Dictionary in material.get_property_list():
		if property["type"] == TYPE_BOOL or property["type"] == TYPE_INT and property["hint"] == PROPERTY_HINT_ENUM:
			kind += " %d" % int(material.get(property["name"]))
	return kind


## The same switches without the pictures, which would only make the file large.
func _bare(material: Material) -> Material:
	if material is ShaderMaterial:
		var plain := ShaderMaterial.new()
		plain.shader = material.shader
		return plain
	var bare: BaseMaterial3D = material.duplicate()
	bare.resource_name = ""
	bare.next_pass = null
	for i in BaseMaterial3D.TEXTURE_MAX:
		bare.set_texture(i, null)
	return bare


func _custom(folder: String, list: Node3D) -> void:
	for entry in ResourceLoader.list_directory(folder):
		var path := folder.path_join(entry)
		if entry.ends_with("/"):
			_custom(path, list)
		elif entry.get_extension() == "gdshader":
			var material := ShaderMaterial.new()
			material.shader = load(path)
			_add(list, material, entry.get_basename().to_pascal_case())


func _add(list: Node3D, material: Material, called: String) -> void:
	var mode := (material as ShaderMaterial).shader.get_mode() if material is ShaderMaterial else Shader.MODE_SPATIAL
	var node: Node
	match mode:
		Shader.MODE_CANVAS_ITEM:
			node = ColorRect.new()
			node.material = material
		Shader.MODE_PARTICLES:
			node = GPUParticles3D.new()
			node.process_material = material
		Shader.MODE_SKY:
			node = WorldEnvironment.new()
			node.environment = Environment.new()
			node.environment.sky = Sky.new()
			node.environment.sky.sky_material = material
		_:
			node = MeshInstance3D.new()
			node.material_override = material
	node.name = called
	list.add_child(node)
	node.owner = list
