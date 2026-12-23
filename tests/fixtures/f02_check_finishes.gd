extends SceneTree

## Headless checks for the F02 finishes and the sample sheet.
## godot --headless --script res://tests/fixtures/f02_check_finishes.gd

const FINISHES := ["Sycamore", "Mahogany", "Tapestry", "Wilton", "Silk", "Enamel", "Porcelain", "CabinCarpet", "Floral",
	"PinePaint", "Dado", "Teak", "PatternTile", "CabinPaint", "SalmonLino", "Blanket",
	"BoilerPlate", "Lagging", "ChequerPlate", "Coal", "Ash", "RedLead", "GaugeGlass"]
var checks := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("[FAIL] ", label)


func _initialize() -> void:
	for finish: String in FINISHES:
		var spec: Dictionary = MaterialEnhancer.ROOM_FINISHES.get(finish, {})
		_check(not spec.is_empty(), finish + " is defined")
		for map in ["diffuse", "relief"]:
			if spec.has(map):
				_check(load(spec[map]) is Texture2D, "%s loads its %s" % [finish, map])
		for prefix in ["Room_", "RoomV_"]:
			var src := StandardMaterial3D.new()
			src.resource_name = prefix + finish
			var mat := MaterialEnhancer._upgrade_material(src, false) as ShaderMaterial
			_check(mat != null and mat.get_shader_parameter("from_vertices") == (prefix == "RoomV_"), prefix + finish + " makes a room material")

	var sheet: Node = load("res://tests/fixtures/f02_sample_sheet.glb").instantiate()
	var used := {}
	for mi: MeshInstance3D in sheet.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var key: String = mi.mesh.surface_get_material(i).resource_name.get_slice(".", 0)
			used[key] = true
			if key.begins_with("Room"):
				_check(MaterialEnhancer.ROOM_FINISHES.has(key.get_slice("_", 1)), key + " has a finish")
	for finish: String in FINISHES:
		_check(used.has("Room_" + finish) and used.has("RoomV_" + finish), finish + " is on the sample sheet in both forms")
	var fold := sheet.find_child("WashbasinFold", true, false) as MeshInstance3D
	_check(fold != null, "WashbasinFold is a separate node")
	if fold:
		_check(fold.position.distance_to(Vector3(-2.3, 0.8, 3.27)) < 0.001, "WashbasinFold sits at its hinge, not %s" % fold.position)
		var closed := Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO) * fold.mesh.get_aabb()
		_check(closed.position.y > -0.12 and closed.end.y > 0.3 and closed.end.y < 0.4, "WashbasinFold folds up into its cabinet")
		_check(fold.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR != 0, "WashbasinFold keeps its baked light")
	sheet.free()
	await process_frame
	print("=== F02 finishes: %d checks, %d failed ===" % [checks, failed])
	quit(1 if failed else 0)
