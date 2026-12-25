extends MiniInteraction

## Looking into the fourth funnel. Its starboard side lifts away to show what it carried, and
## a working funnel stands beside it for comparison. Place it at the ship's origin.
##
## The ship's own Funnel4 is hidden only while the cutaway stands in its place. _show_ship_funnel()
## is the one place that decides, and every way out goes through _reset().

## The section opened or shut, or another path was chosen.
signal section_changed

const MODEL := preload("res://assets/models/props/fourth_funnel_cutaway.glb")
const LIFT_SHADER := preload("res://assets/materials/funnel_lift.gdshader")
const OPEN_KEY := KEY_O
const LIFT_SECONDS := 1.2
const NONE := -1

## The same lean as in build_fourth_funnel.py.
const LEAN := 0.0345
const WORKING := -13.6

## Each path has its own number and shape, so that none depends on colour.
## "tag" is how far aft of the centre the label hangs, and "to_path" where its line ends.
## "lanes" are [x, metres aft of the centre at the bottom, the same higher up, height where they meet].
const PATHS: Array[Dictionary] = [
	{
		"key": KEY_1, "label": "Turbine-room air", "shape": "chevron", "colour": Color(0.55, 0.86, 1.0),
		"lanes": [[-1.0, 1.85, 1.85, 0.0], [-1.0, -1.85, -1.85, 0.0]], "from": 20.6, "to": 41.0, "step": 2.3, "size": 1.0, "speed": 1.5,
		"tag": 6.6, "tag_y": 34.5, "to_path": 2.2, "ahead": 0.0,
		"status": "1. Air from the turbine room below, through the funnel. Documented in 1911. The upward direction is our assumption.",
	},
	{
		"key": KEY_2, "label": "Galley smoke", "shape": "arrow", "colour": Color(1.0, 0.72, 0.22),
		"lanes": [[-0.5, 0.0, 0.0, 0.0]], "from": 20.6, "to": 41.4, "step": 2.0, "size": 0.95, "speed": 2.0,
		"tag": -6.2, "tag_y": 32.0, "to_path": -0.35, "ahead": 0.0,
		"status": "2. Smoke from the galleys, up a chimney built into the funnel. Documented in 1911. Its size and place here are reconstructed.",
	},
	{
		"key": KEY_3, "label": "Boiler smoke", "shape": "drop", "colour": Color(0.93, 0.9, 0.84),
		"lanes": [[-0.7, 2.0, 0.95, 26.0], [-0.7, -2.0, -0.95, 26.0]], "from": 20.8, "to": 41.0, "step": 2.2, "size": 1.25, "speed": 2.4,
		"tag": -6.4, "tag_y": 30.0, "to_path": -1.4, "ahead": WORKING,
		"status": "3. A working funnel, simplified. Smoke from two boiler rooms joined and filled it. Funnel 4 was joined to no boiler.",
	},
]
const DIM := 0.5
## Labels hang just clear of the cut.
const LABEL_X := 0.45
const GLOW_BY_DAY := 0.12
const GLOW_AT_NIGHT := 0.55

var section_open := false
var traced := NONE
## 1 while the starboard side is in place, 0 once it is lifted away.
var cover := 1.0:
	set(value):
		cover = value
		for paint in _covers:
			paint.set_shader_parameter("lowest", lerpf(43.2, 19.6, cover))

var _model: Node3D
var _covers: Array[ShaderMaterial] = []
var _ship_funnel: MeshInstance3D
var _streams: Array[MultiMeshInstance3D] = []
var _tags: Array[Label3D] = []
var _titles: Array[Label3D] = []
var _lines: Array[MeshInstance3D] = []
var _inside: Array[StandardMaterial3D] = []
var _travel := 0.0


func _ready() -> void:
	_model = MODEL.instantiate()
	_model.name = "Cutaway"
	_model.hide()
	add_child(_model)
	for i in PATHS.size():
		_build_stream(i)
	_build_labels()
	# A night change or a loaded save ends the activity, as travelling and orbit do in main.gd.
	GameState.lighting_changed.connect(func(_night: bool) -> void: end_interaction())
	GameState.settings_changed.connect(_size_labels)
	_show_state()
	# main.gd paints the ship after the stories are ready, so copy its finishes just after that.
	# Doing it while loading, not at the first opening, saves a pause there.
	_dress_early.call_deferred()


func _dress_early() -> void:
	if _covers.is_empty():
		_dress()


func _process(delta: float) -> void:
	if section_open and traced != NONE and not GameState.is_reduced_motion():
		_travel += delta * float(PATHS[traced]["speed"])
		_place_stream(traced)


# --- The activity ---

func _play() -> void:
	_show_state()


func _reset() -> void:
	section_open = false
	traced = NONE
	cover = 1.0
	_travel = 0.0
	_show_state()


func _play_demo() -> void:
	after(0.8, open_section)
	for i in PATHS.size():
		after(3.0 + 5.0 * i, trace.bind(i))
	after(3.0 + 5.0 * PATHS.size(), close_section)
	after(3.4 + 5.0 * PATHS.size() + LIFT_SECONDS, finish_demo)


func handle_interaction_input(event: InputEvent) -> bool:
	if not event is InputEventKey or event.is_command_or_control_pressed() or event.alt_pressed:
		return false
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var path := PATHS.find_custom(func(p: Dictionary) -> bool: return p["key"] == code)
	if code != OPEN_KEY and path == NONE:
		return false
	if event.pressed and not event.echo:
		if path == NONE:
			toggle_section()
		else:
			choose(path)
	return true


## A press from the visitor stops the demonstration.
func toggle_section() -> void:
	_stop_demo()
	if section_open:
		close_section()
	else:
		open_section()


## Shows a path, or stops showing it if it is the one on view.
func choose(path: int) -> void:
	_stop_demo()
	trace(NONE if section_open and traced == path else path)


func open_section() -> void:
	if not is_active or section_open:
		return
	section_open = true
	_dress_early()
	for paint in _inside:
		paint.emission_energy_multiplier = GLOW_AT_NIGHT if GameState.is_night else GLOW_BY_DAY
	animate(self, ^"cover", 0.0, LIFT_SECONDS)
	_show_state()


func close_section() -> void:
	if not section_open:
		return
	section_open = false
	traced = NONE
	animate(self, ^"cover", 1.0, LIFT_SECONDS)
	# The ship's own funnel takes over once the side is back in place.
	if GameState.is_reduced_motion():
		_show_state()
	else:
		after(LIFT_SECONDS + 0.05, _show_state)
		_show_marks()


func trace(path: int) -> void:
	if not is_active:
		return
	if path != NONE:
		open_section()
	traced = path
	_travel = 0.0
	_show_state()


func _stop_demo() -> void:
	if demo_running:
		stop_work()
		cover = 0.0 if section_open else 1.0
		_show_state()


# --- What is shown ---

func _show_state() -> void:
	var on_view := is_active and (section_open or cover < 1.0)
	_model.visible = on_view
	_show_ship_funnel(not on_view)
	_show_marks()


## Never both, and never neither.
func _show_ship_funnel(shown: bool) -> void:
	var funnel := _find_ship_funnel()
	if funnel != null:
		funnel.visible = shown


func _show_marks() -> void:
	for i in PATHS.size():
		_streams[i].visible = is_active and section_open
		_tags[i].visible = is_active and section_open
		_tags[i].text = ("▶ %d  %s" if i == traced else "%d  %s") % [i + 1, PATHS[i]["label"]]
		_tags[i].modulate = Color(1.0, 0.94, 0.7) if i == traced else Color(0.94, 0.94, 0.92)
		var paint := _streams[i].material_override as ShaderMaterial
		paint.set_shader_parameter("strength", 1.0 if traced in [i, NONE] else 0.35)
		_place_stream(i)
	for mark: Node3D in _titles + _lines:
		mark.visible = is_active and section_open
	set_status(_status())
	section_changed.emit()


func _status() -> String:
	if not section_open:
		return "Funnel 4 is whole. Open it to see what it carried."
	if traced == NONE:
		return "Red edges show where we cut. The inside is a reconstruction. Choose a path to follow."
	return PATHS[traced]["status"]


func _find_ship_funnel() -> MeshInstance3D:
	if not is_instance_valid(_ship_funnel):
		var node: Node = self
		while node != null and node.get_node_or_null("ExteriorVisualSlot") == null:
			node = node.get_parent()
		if node != null:
			_ship_funnel = node.get_node("ExteriorVisualSlot").find_child("Funnel4", true, false) as MeshInstance3D
	return _ship_funnel


static func centre(y: float) -> float:
	return 46.36 + LEAN * (y - 20.0)


func _place_stream(path: int) -> void:
	var marks := _streams[path].multimesh
	for i in marks.instance_count:
		marks.set_instance_transform(i, mark_place(path, i))


## With reduced motion, and on a path that is not chosen, the marks stand still.
func mark_place(path: int, i: int) -> Transform3D:
	var spec := PATHS[path]
	var lanes: Array = spec["lanes"]
	var each := _streams[path].multimesh.instance_count / lanes.size()
	var span: float = each * spec["step"]
	var lane: Array = lanes[i / each]
	var up := fmod((i % each + 0.5) * spec["step"] + (_travel if path == traced else 0.0), span)
	var y: float = spec["from"] + up
	var along: float = lane[2] if lane[3] <= y else lerpf(lane[1], lane[2], inverse_lerp(spec["from"], lane[3], y))
	# Small at both ends, so that no mark appears or vanishes at once.
	var ends := clampf(minf(up, span - up) / 0.6 + 0.12, 0.0, 1.0)
	var size: float = spec["size"] * ends * (1.0 if path == traced else DIM if traced != NONE else 0.75)
	return Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(lane[0], y, centre(y) + along + spec["ahead"]))


# --- Building it ---

func _build_stream(path: int) -> void:
	var spec := PATHS[path]
	var marks := MultiMesh.new()
	marks.transform_format = MultiMesh.TRANSFORM_3D
	marks.mesh = _mark(spec["shape"])
	marks.instance_count = int((spec["to"] - spec["from"]) / spec["step"]) * spec["lanes"].size()
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://assets/materials/funnel_mark.gdshader")
	paint.set_shader_parameter("fill", spec["colour"])
	var stream := MultiMeshInstance3D.new()
	stream.name = "Path%d" % (path + 1)
	stream.multimesh = marks
	stream.material_override = paint
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stream.custom_aabb = AABB(Vector3(-3, 19, 28), Vector3(6, 25, 24))
	add_child(stream)
	_streams.append(stream)


## A flat sign one metre high that faces starboard and points up, with a dark rim.
## UV.x is 1 on the rim, which the shader paints dark.
static func _mark(shape: String) -> ArrayMesh:
	var outline := PackedVector2Array()
	match shape:
		"chevron":
			outline = [Vector2(0, 0.5), Vector2(0.6, -0.1), Vector2(0.6, -0.5), Vector2(0, 0.1), Vector2(-0.6, -0.5), Vector2(-0.6, -0.1)]
		"arrow":
			outline = [Vector2(0, 0.55), Vector2(0.45, 0.0), Vector2(0.18, 0.0), Vector2(0.18, -0.55), Vector2(-0.18, -0.55), Vector2(-0.18, 0.0), Vector2(-0.45, 0.0)]
		"drop":
			# Round below, with a point on top to show which way it goes.
			outline.append(Vector2(0, 0.62))
			for i in 25:
				var a := deg_to_rad(55.0 + 250.0 * i / 24.0)
				outline.append(Vector2(sin(a), cos(a)) * 0.38 - Vector2(0, 0.12))
	var rim: PackedVector2Array = Geometry2D.offset_polygon(outline, 0.09, Geometry2D.JOIN_MITER)[0]
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	for layer: Array in [[rim, 0.0, 1.0], [outline, 0.03, 0.0]]:
		var ring: PackedVector2Array = layer[0]
		for index in Geometry2D.triangulate_polygon(ring):
			points.append(Vector3(layer[1], ring[index].y, -ring[index].x))
			uvs.append(Vector2(layer[2], 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_labels() -> void:
	for i in PATHS.size():
		var y: float = PATHS[i]["tag_y"]
		var z: float = centre(y) + PATHS[i]["ahead"]
		_tags.append(_label(Vector3(LABEL_X, y, z + PATHS[i]["tag"])))
		_build_line(Vector3(LABEL_X, y - 0.55, z + PATHS[i]["tag"]), Vector3(LABEL_X, y - 1.3, z + PATHS[i]["to_path"]))
	for spec: Array in [["FUNNEL 4, CUT OPEN\nInside: reconstruction", 0.0], ["A WORKING FUNNEL\nDisplay model, simplified", WORKING]]:
		var title := _label(Vector3(LABEL_X, 44.4, centre(44.0) + spec[1]))
		title.text = spec[0]
		title.modulate = Color(1.0, 0.88, 0.58)
		_titles.append(title)
	_size_labels()


## A thin line from a label to its path.
func _build_line(from: Vector3, to: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.07, 0.07, from.distance_to(to))
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.97, 0.95, 0.88)
	box.material = paint
	var line := MeshInstance3D.new()
	line.mesh = box
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
	line.look_at_from_position(from.lerp(to, 0.5), to)
	_lines.append(line)


func _label(at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.no_depth_test = true
	label.render_priority = 4
	label.outline_render_priority = 3
	label.pixel_size = 0.0011
	label.outline_modulate = Color(0.02, 0.04, 0.08)
	add_child(label)
	return label


func _size_labels() -> void:
	for label: Label3D in _tags + _titles:
		label.font_size = EdwardianTheme.scaled_font(22)
		label.outline_size = 12


## The shell wears the same materials as the ship's funnel. The inside has plain ones, which
## glow a little so that the shaded side and the night can be read.
func _dress() -> void:
	var real := _find_ship_funnel()
	var finishes := {}
	if real != null:
		for i in real.mesh.get_surface_count():
			finishes[real.mesh.surface_get_material(i).resource_name] = real.get_active_material(i)
	var paints := {
		"In_Skin": Color(0.42, 0.44, 0.47), "In_Casing": Color(0.60, 0.57, 0.50), "In_Cut": Color(0.80, 0.09, 0.07),
		"In_Floor": Color(0.05, 0.05, 0.06), "In_Pipe": Color(0.24, 0.25, 0.27), "In_Soot": Color(0.07, 0.06, 0.055),
		"In_Stay": Color(0.16, 0.17, 0.19), "In_Stand": Color(0.05, 0.09, 0.16), "In_Trim": Color(0.72, 0.56, 0.26),
	}
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var surface := part.mesh.surface_get_material(i).resource_name
			if part.name == "Funnel4Cover":
				part.set_surface_override_material(i, _cover_paint(surface, finishes))
			elif surface == "In_Band":
				part.set_surface_override_material(i, finishes.get("buff.003"))
			elif surface in paints:
				var paint := StandardMaterial3D.new()
				paint.albedo_color = paints[surface]
				paint.roughness = 0.9
				paint.cull_mode = BaseMaterial3D.CULL_DISABLED
				paint.emission_enabled = true
				paint.emission = paints[surface]
				_inside.append(paint)
				part.set_surface_override_material(i, paint)
			else:
				part.set_surface_override_material(i, finishes.get(surface))


func _cover_paint(surface: String, finishes: Dictionary) -> Material:
	var paint := ShaderMaterial.new()
	paint.shader = LIFT_SHADER
	_covers.append(paint)
	var real: Material = finishes.get(surface)
	if real is BaseMaterial3D:
		paint.set_shader_parameter("paint", real.albedo_color)
	elif real is ShaderMaterial and real.get_shader_parameter("paint") != null:
		paint.set_shader_parameter("paint", real.get_shader_parameter("paint"))
	return paint
