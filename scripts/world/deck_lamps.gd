class_name DeckLamps
extends Node3D

## The lamps on deck at night: their light, the shadows of the few nearest the visitor, their
## glasses with a small glare, and the ship's navigation lights.
## tools/blender/bake_ship_light.py reads LAMPS. Bake again after changing it.

const POST := "post" ## a lantern on a post, shining all round
const BOWL := "bowl" ## a glass bowl under a deck, shining down
const WALL := "wall" ## a caged lamp on a wall, shining down and out
const GLOW := "glow" ## light without a lamp of its own, as from skylights. Never has shadows.
const BOTH: Array[int] = [-1, 1]
const FORWARD := Vector3.FORWARD
const AFT := Vector3.BACK
const OUT := Vector3.RIGHT ## away from the centre line

## [kind, sides, x, y, strength, reach in m, places along the ship, way a wall lamp faces,
## whether its fitting is missing from the models and is added here]
## The places are those of the fittings in build_ship_detail.py and build_hero_props.py.
const LAMPS: Array[Array] = [
	[POST, BOTH, 13.74, 20.04, 5.0, 10.0, [-36, -26, -16, -6, 4, 14, 24, 34, 44, 54, 64]],
	[POST, BOTH, 13.49, 20.19, 5.0, 10.0, [74]],
	[POST, BOTH, 3.3, 17.46, 1.35, 11.0, [-122]],
	[POST, BOTH, 6.8, 16.48, 1.45, 12.0, [-106]],
	[POST, BOTH, 13.1, 17.42, 1.9, 12.0, [82]],
	[POST, BOTH, 10.9, 15.29, 1.7, 13.0, [108]],
	[POST, BOTH, 8.7, 15.70, 1.6, 12.0, [120]],
	[POST, BOTH, 7.2, 18.40, 1.3, 10.0, [123.95]],
	[BOWL, BOTH, 11.95, 18.21, 1.5, 7.0, [-69]],
	[BOWL, BOTH, 12.76, 17.96, 1.5, 7.0, [-59]],
	[BOWL, BOTH, 13.34, 17.78, 1.8, 7.0, [-49]],
	[BOWL, BOTH, 11.2, 18.02, 6.0, 9.3, [-70]],
	[BOWL, BOTH, 11.2, 17.71, 6.0, 9.3, [-58]],
	[BOWL, BOTH, 11.8, 17.52, 7.5, 9.3, [-46]],
	[BOWL, BOTH, 11.8, 17.42, 9.5, 9.3, [-34, -22, -10, 2, 14, 26, 38]],
	[BOWL, BOTH, 12.6, 17.44, 9.5, 9.3, [50, 62]],
	[WALL, [1], 7.02, 19.92, 4.5, 11.0, [-68, -61, -55.2], OUT, false],
	[WALL, [-1], 7.02, 19.92, 4.5, 11.0, [-68, -61, -55.2], OUT, true],
	[WALL, BOTH, 4.62, 20.05, 5.0, 12.0, [-23.86, 11.8, 47], OUT, true],
	[WALL, BOTH, 10.25, 17.50, 1.1, 9.0, [-78.15], FORWARD, false],
	[WALL, BOTH, 7.5, 13.10, 6.5, 14.0, [-95.98], AFT, true],
	[WALL, BOTH, 7.5, 13.00, 6.5, 14.0, [87.29], AFT, true],
	[WALL, [1], 0.98, 13.60, 2.2, 8.0, [-90.5], OUT, true],
	[GLOW, BOTH, 4.6, 23.0, 2.6, 8.0, [-58.6, -23.86, 11.8, 47]],
	[GLOW, [1], 0.0, 29.0, 0.28, 4.2, [-89.8]],
]
const LAMP_LIGHT := Color("ffaf68")
const FROM_WALL := 0.40 ## m from a wall to the light of its lamp

## Shadowed lamps at one time for each GraphicsQuality level.
const SHADOWS: Array[int] = [0, 2, 4, 4]
const SHADOW_REACH := 17.0 ## m from the eye to the farthest shadowed lamp
const SHADOW_FADE := 1.6 ## Share of a shadow's strength that may change in a second
const KEEP := 1.2 ## m by which a new lamp must be nearer to take over
const CUT := 6.0 ## m the eye may move in a frame before it counts as a new view

## Half of the arc over which each light shows, by the rules for ships at sea: a masthead
## light and both side lights show from right ahead to two points abaft the beam.
const MASTHEAD_ARC := 112.5
const SIDE_ARC := 56.25
const ARC_EDGE := 1.5 ## Degrees over which a light goes out at the end of its arc
## Place of the starboard side light, on the outer post of the bridge wing. An estimate.
const SIDE_LIGHT := Vector3(11.46, 19.9, -76.55)
const RED := Color(1.0, 0.055, 0.03)
const GREEN := Color(0.05, 1.0, 0.36)
const WHITE := Color(1.0, 0.90, 0.74)

const GLASS := preload("res://assets/materials/lamp_glass.gdshader")
const FITTING := preload("res://assets/materials/lamp_fitting.gdshader")
const GLARE := preload("res://assets/materials/lamp_glare.gdshader")
## Materials of the imported glasses that are drawn here, by the start of their names.
const GLASSES: Array[String] = ["nightglow deck light", "nightglow_bulkheadlantern", "nightglow_masthead", "lamp"]

## Every light on deck, with its strength at night in the meta "night_energy".
var lights: Array[Light3D] = []
## {name, at, axis, half, color}: the navigation lights. `axis` is the middle of the arc.
var signals: Array[Dictionary] = []
var night := 0.0
var _burning := false
var _casters: Array[Light3D] = [] ## Lights that may have shadows
var _glasses: Array[ShaderMaterial] = []
var _fittings: Array[MeshInstance3D] = []
var _metals := {} ## An imported finish to the one worn at night
var _glare := MultiMeshInstance3D.new()
var _glows: Array[Dictionary] = []
var _eye := Vector3(INF, INF, INF)


static func is_glass(material_name: String) -> bool:
	return GLASSES.any(func(start: String) -> bool: return material_name.begins_with(start))


func _ready() -> void:
	name = "DeckLamps"
	_make_lights()
	_find_all.call_deferred()


func _find_all() -> void:
	var ship := get_parent().get_parent()
	var rig := ship.get_node_or_null("NightLightingRig")
	if rig:
		for light: Light3D in rig.get_children():
			if light.shadow_enabled:
				_casters.append(light)
			# This one has no fitting. It only stands in for light sent back by the paint, most
			# of which the baked map has.
			_keep(light, light.light_energy * (0.25 if light.name == "BoatDeckLampFwd" else 1.0))
	var models := ship.get_node_or_null("ExteriorVisualSlot")
	if models:
		_dress(models)
	_make_side_lights()
	_make_glare()
	var atmosphere: Node = get_tree().root.find_child("AtmosphereController", true, false)
	if atmosphere:
		atmosphere.blend_changed.connect(_use_night)
		_use_night(atmosphere.night_blend)


## All the lamps of the table: {kind, at, energy, reach, facing, added}.
static func places() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for row in LAMPS:
		for side: int in row[1]:
			for z: float in row[6]:
				var facing: Vector3 = row[7] if row.size() > 7 else Vector3.ZERO
				found.append({"kind": row[0], "at": Vector3(row[2] * side, row[3], z), "energy": row[4], "reach": row[5],
					"facing": Vector3(facing.x * side, 0.0, facing.z), "added": row.size() > 8 and row[8]})
	return found


func _make_lights() -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 1912
	for lamp in places():
		var light: Light3D
		if lamp["kind"] in [POST, GLOW]:
			var round_light := OmniLight3D.new()
			round_light.omni_range = lamp["reach"]
			round_light.omni_attenuation = 1.65 if lamp["kind"] == GLOW else 2.0
			round_light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID # Half the cost of a cube
			light = round_light
		else:
			var cone := SpotLight3D.new()
			cone.spot_range = lamp["reach"]
			cone.spot_attenuation = 2.0
			cone.spot_angle = 79.0
			cone.spot_angle_attenuation = 0.4 # A wide even beam, soft at its edge
			var way: Vector3 = Vector3.DOWN if lamp["kind"] == BOWL else (lamp["facing"] + Vector3.DOWN).normalized()
			cone.basis = Basis.looking_at(way, Vector3.FORWARD if lamp["kind"] == BOWL else Vector3.UP)
			light = cone
		light.position = lamp["at"]
		light.set_meta("kind", lamp["kind"])
		# No two carbon filaments were quite alike.
		light.light_color = LAMP_LIGHT.lerp(Color("ffa253") if chance.randf() < 0.5 else Color("ffbd80"), chance.randf() * 0.6)
		light.light_cull_mask = 1
		add_child(light)
		if lamp["kind"] != GLOW:
			_casters.append(light)
		_keep(light, lamp["energy"] * chance.randf_range(0.88, 1.1))


func _keep(light: Light3D, energy: float) -> void:
	light.set_meta("night_energy", energy)
	light.shadow_enabled = false
	light.visible = false
	if light in _casters:
		# Shadows that soften with distance. Under the low promenade they would show little.
		light.light_size = 0.0 if light.get_meta("kind", "") == BOWL else 0.07
		light.shadow_blur = 1.5 if light.light_size == 0.0 else 1.0
		light.shadow_opacity = 0.0
		light.shadow_bias = 0.04
		light.shadow_normal_bias = 1.0
	lights.append(light)


## Gives every imported glass its new look, and adds the wall lamps that the models lack.
func _dress(models: Node) -> void:
	var pattern: MeshInstance3D
	for mesh: MeshInstance3D in models.find_children("*", "MeshInstance3D", true, false):
		if mesh.name.begins_with("LampPost_") or mesh.name.begins_with("CeilingLamp_") or mesh.name.begins_with("BulkheadLamp"):
			_fittings.append(mesh)
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var old := mesh.get_active_material(i)
			if old == null or not is_glass(old.resource_name.to_lower()):
				continue
			var id := old.resource_name.to_lower()
			if id == "nightglow deck light":
				_mark_centres(mesh, i)
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mesh.set_surface_override_material(i, _new_glass(Vector3.ZERO, 0))
			elif id == "nightglow_bulkheadlantern":
				var at: Vector3 = mesh.global_transform * _middle(mesh, i)
				mesh.set_surface_override_material(i, _new_glass(at, 1))
				_glows.append({"at": at, "axis": Vector3.ZERO, "half": 180.0, "color": LAMP_LIGHT * 0.8, "nav": false})
				if pattern == null:
					pattern = mesh
			elif id == "nightglow_masthead":
				mesh.set_surface_override_material(i, _signal_glass(WHITE, FORWARD, MASTHEAD_ARC))
				_find_mastheads(mesh, i)
			else:
				mesh.set_surface_override_material(i, _new_glass(Vector3.ZERO, 2))
	if pattern == null:
		return
	var glass := -1
	for i in pattern.mesh.get_surface_count():
		var glazed := pattern.get_active_material(i) as ShaderMaterial
		if glazed and glazed.shader == GLASS:
			glass = i
	var middle := pattern.global_transform * _middle(pattern, glass)
	for lamp in places():
		if not lamp["added"]:
			continue
		var facing: Vector3 = lamp["facing"]
		var at: Vector3 = lamp["at"] - facing * (FROM_WALL - 0.12)
		var copy := MeshInstance3D.new()
		copy.mesh = pattern.mesh
		for i in pattern.mesh.get_surface_count():
			copy.set_surface_override_material(i, _new_glass(at, 1) if i == glass else pattern.get_active_material(i))
		add_child(copy)
		copy.layers = 1
		# The pattern faces starboard.
		copy.global_transform = Transform3D(Basis(Vector3.UP, atan2(-facing.z, facing.x)), at) * Transform3D(Basis.IDENTITY, -middle) * pattern.global_transform
		_fittings.append(copy)
		_glows.append({"at": at, "axis": Vector3.ZERO, "half": 180.0, "color": LAMP_LIGHT * 0.8, "nav": false})


func _middle(mesh: MeshInstance3D, surface: int) -> Vector3:
	var box := AABB()
	var points: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	box.position = points[0]
	for point in points:
		box = box.expand(point)
	return box.get_center()


func _new_glass(centre: Vector3, kind: int) -> ShaderMaterial:
	var glass := ShaderMaterial.new()
	glass.resource_name = "lamp_glass"
	glass.shader = GLASS
	glass.set_shader_parameter("centre", centre)
	glass.set_shader_parameter("kind", kind)
	_glasses.append(glass)
	return glass


func _signal_glass(tint: Color, axis: Vector3, half: float) -> ShaderMaterial:
	var glass := _new_glass(Vector3.ZERO, 2)
	glass.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	glass.set_shader_parameter("arc", _arc(axis, half))
	return glass


static func _arc(axis: Vector3, half: float) -> Color:
	return Color(axis.x, axis.z, deg_to_rad(half), deg_to_rad(ARC_EDGE))


## All the lanterns and bowls are one mesh. Writes into each vertex where its lamp's light is.
func _mark_centres(mesh: MeshInstance3D, surface: int) -> void:
	var arrays := mesh.mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var boxes: Array[AABB] = []
	var owners := PackedInt32Array()
	var last := -1
	for point in points:
		var at: Vector3 = mesh.global_transform * point
		if last < 0 or not boxes[last].grow(0.24).has_point(at):
			last = boxes.find_custom(func(box: AABB) -> bool: return box.grow(0.24).has_point(at))
			if last < 0:
				last = boxes.size()
				boxes.append(AABB(at, Vector3.ZERO))
		boxes[last] = boxes[last].expand(at)
		owners.append(last)
	var centres := PackedFloat32Array()
	for lamp in owners:
		var centre := boxes[lamp].get_center()
		centres.append_array([centre.x, centre.y, centre.z])
	arrays[Mesh.ARRAY_CUSTOM0] = centres
	var made := ArrayMesh.new()
	for i in mesh.mesh.get_surface_count():
		var own := i == surface
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays if own else mesh.mesh.surface_get_arrays(i), [], {},
			Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if own else 0)
		made.surface_set_material(i, mesh.mesh.surface_get_material(i))
	mesh.mesh = made
	for box in boxes:
		_glows.append({"at": box.get_center(), "axis": Vector3.ZERO, "half": 180.0, "color": LAMP_LIGHT, "nav": false})


## The model has a light on each mast, joined into one surface.
func _find_mastheads(mesh: MeshInstance3D, surface: int) -> void:
	var boxes := {}
	for point: Vector3 in mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
		var at: Vector3 = mesh.global_transform * point
		var mast := "foremast" if at.z < 0.0 else "mainmast"
		boxes[mast] = (boxes[mast] as AABB).expand(at) if mast in boxes else AABB(at, Vector3.ZERO)
	for mast: String in boxes:
		_add_signal(mast, (boxes[mast] as AABB).get_center(), FORWARD, MASTHEAD_ARC, WHITE)


func _add_signal(id: String, at: Vector3, axis: Vector3, half: float, color: Color) -> void:
	signals.append({"name": id, "at": at, "axis": axis, "half": half, "color": color, "nav": true})


## A lamp box on the outer side of each bridge wing, with a coloured lens and a faint tint
## on what is close to it.
func _make_side_lights() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.035, 0.033, 0.03)
	paint.roughness = 0.55
	var box := BoxMesh.new()
	box.size = Vector3(0.20, 0.36, 0.30)
	box.material = paint
	var lens := CylinderMesh.new()
	lens.top_radius = 0.085
	lens.bottom_radius = 0.085
	lens.height = 0.21
	for side in BOTH:
		var color := GREEN if side > 0 else RED
		var at: Vector3 = Vector3(SIDE_LIGHT.x * side, SIDE_LIGHT.y, SIDE_LIGHT.z)
		var axis := Vector3(side * sin(deg_to_rad(SIDE_ARC)), 0.0, -cos(deg_to_rad(SIDE_ARC)))
		_add_signal("starboard" if side > 0 else "port", at, axis, SIDE_ARC, color)
		var house := MeshInstance3D.new()
		house.mesh = box
		house.position = at - Vector3(0.12 * side, 0.0, -0.10)
		add_child(house)
		var glass := MeshInstance3D.new()
		glass.mesh = lens
		glass.position = at
		glass.material_override = _signal_glass(color, axis, SIDE_ARC)
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(glass)
		var tint := SpotLight3D.new()
		tint.light_color = color
		tint.spot_range = 5.0
		tint.spot_attenuation = 1.6
		tint.spot_angle = 66.0
		tint.light_cull_mask = 1
		add_child(tint)
		tint.position = at
		tint.basis = Basis.looking_at(axis)
		_keep(tint, 0.35)
		for part: MeshInstance3D in [house, glass]:
			part.layers = 1


func _make_glare() -> void:
	_glows.append_array(signals)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.instance_count = _glows.size()
	for i in _glows.size():
		var glow := _glows[i]
		var color: Color = glow["color"]
		color.a = 1.0 if glow["nav"] else 0.0
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, glow["at"]))
		many.set_instance_color(i, color)
		many.set_instance_custom_data(i, _arc(glow["axis"], glow["half"]))
	many.custom_aabb = AABB(Vector3(-20, 5, -140), Vector3(40, 50, 280))
	var look := ShaderMaterial.new()
	look.shader = GLARE
	_glare.multimesh = many
	_glare.material_override = look
	_glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glare.layers = 1
	add_child(_glare)


## How strongly a navigation light shows to an eye at `from`, 0 to 1, as the shaders have it.
func seen(index: int, from: Vector3) -> float:
	var light := signals[index]
	var way: Vector3 = from - light["at"]
	var off := absf(Vector2(light["axis"].x, light["axis"].z).angle_to(Vector2(way.x, way.z)))
	return 1.0 - smoothstep(deg_to_rad(light["half"] - ARC_EDGE), deg_to_rad(light["half"] + ARC_EDGE), off)


func shadowed() -> Array[Light3D]:
	return _casters.filter(func(light: Light3D) -> bool: return light.shadow_enabled)


func _use_night(t: float) -> void:
	night = t
	var strength := smoothstep(0.25, 0.95, t)
	for light in lights:
		light.light_energy = float(light.get_meta("night_energy")) * strength
		light.visible = strength > 0.02
	for glass in _glasses:
		glass.set_shader_parameter("lit", strength)
	_glare.visible = strength > 0.02
	if _glare.material_override:
		(_glare.material_override as ShaderMaterial).set_shader_parameter("lit", strength)
	# A lamp would throw the shadow of its own gallery and cage over the deck. Its glass is a
	# wide light, which leaves next to none. The sun has no shadows by then.
	for fitting in _fittings:
		fitting.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if t > 0.98 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _burning != (strength > 0.02):
		_burning = strength > 0.02
		_wear_metals.call_deferred() # After ShipLight, which dresses new nodes in the same way


## Only the renderer is told, as in ShipLight, so the nodes keep their own finish.
func _wear_metals() -> void:
	var siblings := get_parent().get_children().filter(func(node: Node) -> bool: return node.has_method("worn_for"))
	var ship_light: Node = siblings[0] if siblings else null
	for fitting in _fittings:
		for i in fitting.mesh.get_surface_count():
			var own := fitting.get_active_material(i)
			var plain := fitting.mesh.surface_get_material(i) as StandardMaterial3D
			if plain == null or is_glass(own.resource_name.to_lower()):
				continue
			var worn: Material = own
			if _burning:
				if plain not in _metals:
					var made := ShaderMaterial.new()
					made.shader = FITTING
					made.set_shader_parameter("albedo", plain.albedo_color)
					made.set_shader_parameter("metallic", plain.metallic)
					made.set_shader_parameter("roughness", plain.roughness)
					_metals[plain] = made
				worn = _metals[plain]
			elif ship_light and own is StandardMaterial3D and ship_light.worn_for(own):
				worn = ship_light.worn_for(own)
			RenderingServer.instance_set_surface_override_material(fitting.get_instance(), i, worn.get_rid())


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		share_shadows(camera.global_position, delta)


## Gives the shadows to the lamps nearest the eye. A lamp takes over only once another has
## faded out, so there are never more than the level allows.
func share_shadows(eye: Vector3, delta: float) -> void:
	var most := SHADOWS[GraphicsQuality.level] if night > 0.98 and is_visible_in_tree() else 0
	var near: Array[Array] = []
	if most > 0:
		for light in _casters:
			var way := light.global_position - eye
			# Lamps of the decks above and below shine behind planks.
			var far := way.length() + 6.0 * maxf(maxf(-0.9 - way.y, way.y - 2.4), 0.0)
			if far < SHADOW_REACH:
				near.append([far - (KEEP if light.shadow_enabled else 0.0), light])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var wanted: Array = near.slice(0, most).map(func(pair: Array) -> Light3D: return pair[1])
	var jumped := eye.distance_to(_eye) > CUT
	_eye = eye
	var step := 1.0 if jumped else SHADOW_FADE * minf(delta, 1.0 / 30.0)
	var used := 0
	for light in _casters:
		if light.shadow_enabled and light not in wanted:
			light.shadow_opacity = maxf(light.shadow_opacity - step, 0.0)
			light.shadow_enabled = light.shadow_opacity > 0.0
		used += int(light.shadow_enabled)
	for light: Light3D in wanted:
		if not light.shadow_enabled:
			if used >= most:
				continue
			light.shadow_enabled = true
			used += 1
		light.shadow_opacity = minf(light.shadow_opacity + step, 1.0)
