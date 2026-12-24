extends SceneTree

## Lists every window and porthole of the ship with the room behind it, for
## assets/materials/ship_window.gdshader. Run again after rebuilding the exterior model:
##   godot --headless --script res://tools/windows/build_window_table.gd
##
## Writes two images to assets/windows/:
##   window_map.res    where to look up a pane, by side of the ship, length and height
##   window_rooms.res  three pixels a pane, as in RECORD below
## Panes less than JOIN apart are one window. They share a room, and all its light.

const MODEL := "res://assets/models/exterior/titanic_exterior.glb"
const OUT := "res://assets/windows/"
const GLASS := ["window_glass", "porthole_glass", "nightglow_porthole", "nightglow_window", "nightglow_house_window", "nightglow_bridge_window"]

## The same numbers are in the shader.
const CELL := 0.15
const COLUMNS := 1800
const ROWS := 134
const BOTTOM := 1.4
const LAYERS := 7               # port and starboard: outer, middle, inner; then fore and aft faces

enum { CABIN, PUBLIC, CORRIDOR, WHEELHOUSE, PROMENADE }
const JOIN := 0.95

var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 19120414
	var panes := find_panes(load(MODEL))
	var rooms := _group(panes)
	var map := Image.create_empty(COLUMNS, ROWS * LAYERS, false, Image.FORMAT_RG8)
	var table := Image.create_empty(3, panes.size() + 1, false, Image.FORMAT_RGBAF)
	table.set_pixel(1, 0, Color(CABIN, 0, 2, 1))
	var clashes := 0
	var lit := 0
	var was_lit := 0
	var id := 1
	for room: Dictionary in rooms:
		for pane: Dictionary in room["panes"]:
			# RECORD: middle of the room along the ship, floor, half width, light
			table.set_pixel(0, id, Color(room["along"], room["floor"], room["half"], room["light"]))
			#         kind of room, seed, depth, which way is out
			table.set_pixel(1, id, Color(room["kind"], room["seed"], room["depth"], pane["out"]))
			#         middle of the pane along and up, its half width and half height
			table.set_pixel(2, id, Color(pane["along"], pane["y"], pane["half"].x, pane["half"].y))
			was_lit += int(pane["lit"])
			lit += int(room["light"] > 0.0)
			clashes += _mark(map, pane, id)
			id += 1
	if clashes > 0:
		printerr("%d cells are wanted by two panes" % clashes)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	ResourceSaver.save(map, OUT + "window_map.res", ResourceSaver.FLAG_COMPRESS)
	ResourceSaver.save(table, OUT + "window_rooms.res", ResourceSaver.FLAG_COMPRESS)
	print("%d panes, %d rooms, lit %.1f%% (model %.1f%%), clashes %d" % [panes.size(), rooms.size(), 100.0 * lit / panes.size(), 100.0 * was_lit / panes.size(), clashes])
	quit(1 if clashes > 0 else 0)


static func layer_of(at: Vector3, faces_side: bool, port: bool) -> int:
	if not faces_side:
		return 6
	var ring := 0 if port or absf(at.x) > 11.0 else (1 if absf(at.x) > 4.5 else 2)
	return ring * 2 + int(at.x > 0.0)


## Column and row of a point on a pane.
static func cell_of(at: Vector3, faces_side: bool, port: bool) -> Vector2i:
	var along := at.z + 135.0 if faces_side else at.x + (15.0 if at.z < 0.0 else (105.0 if at.z > 120.0 and at.z < 124.0 else 60.0))
	return Vector2i(floori(along / CELL), floori((at.y - BOTTOM) / CELL) + ROWS * layer_of(at, faces_side, port))


func _mark(map: Image, pane: Dictionary, id: int) -> int:
	var clashes := 0
	var box: AABB = pane["box"].grow(0.02)
	var low := cell_of(box.position, pane["side"], pane["port"])
	var high := cell_of(box.end, pane["side"], pane["port"])
	# The ring round the ship is the pane's own, whichever corner is asked.
	var base := ROWS * layer_of(box.get_center(), pane["side"], pane["port"])
	for x in range(low.x, high.x + 1):
		for y in range(floori((box.position.y - BOTTOM) / CELL), floori((box.end.y - BOTTOM) / CELL) + 1):
			if map.get_pixel(x, base + y).r8 + map.get_pixel(x, base + y).g8 > 0:
				clashes += 1
			map.set_pixel(x, base + y, Color8(id & 255, id >> 8, 0))
	return clashes


## Every separate piece of glass: its box, the way it faces, and whether its material glows.
static func find_panes(scene: PackedScene) -> Array[Dictionary]:
	var panes: Array[Dictionary] = []
	var root := scene.instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var kind := src.resource_name.to_lower().get_slice(".", 0) if src else ""
			if kind not in GLASS:
				continue
			for box: AABB in _pieces(mi.mesh.surface_get_arrays(i)):
				var side := "porthole" in kind or box.size.x < box.size.z
				panes.append({"box": box, "side": side, "lit": "nightglow" in kind, "glass": kind, "port": "porthole" in kind,
					"along": box.get_center().z if side else box.get_center().x, "y": box.get_center().y,
					"half": Vector2(box.size.z if side else box.size.x, box.size.y) * 0.5, "out": _outward(box, side)})
	root.free()
	return panes


static func _outward(box: AABB, side: bool) -> float:
	var at := box.get_center()
	if side:
		# The gymnasium also has windows towards the middle of the ship.
		return -1.0 if at.x > 2.3 and at.x < 2.5 else signf(at.x)
	return 1.0 if at.z > 124.0 or (at.z > 0.0 and at.z < 120.0) else -1.0


static func _pieces(arrays: Array) -> Array:
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var ids := {}
	var parent := PackedInt32Array()
	var own := PackedInt32Array()
	for p in at:
		var key := p.snappedf(0.004)
		if not ids.has(key):
			ids[key] = parent.size()
			parent.append(parent.size())
		own.append(ids[key])
	for t in range(0, index.size(), 3):
		var a := _root(parent, own[index[t]])
		parent[_root(parent, own[index[t + 1]])] = a
		parent[_root(parent, own[index[t + 2]])] = a
	var boxes := {}
	for i in at.size():
		var r := _root(parent, own[i])
		boxes[r] = boxes[r].expand(at[i]) if boxes.has(r) else AABB(at[i], Vector3.ZERO)
	return boxes.values()


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i


func _kind(pane: Dictionary) -> int:
	var at: Vector3 = pane["box"].get_center()
	if pane["port"]:
		return CORRIDOR if rng.randf() < 0.1 else CABIN
	if pane["glass"] == "nightglow_bridge_window" or at.z > 120.0:
		return WHEELHOUSE
	if pane["half"].x > 0.36 and pane["half"].x < 0.42 and pane["half"].y < 0.6:
		return PROMENADE            # the screen round the forward end of A Deck
	if "house" in pane["glass"]:
		return PUBLIC if at.z > -51.0 else CABIN
	if at.y > 15.0:                 # A Deck: cabins forward, then the public rooms
		return PUBLIC if at.z > -50.0 else CABIN
	return CORRIDOR if rng.randf() < 0.08 else CABIN


func _group(panes: Array[Dictionary]) -> Array[Dictionary]:
	var rows := {}
	for pane in panes:
		var at: Vector3 = pane["box"].get_center()
		# Glass of one size on one face of the ship. Decks are more than 2 m apart.
		var ring := 0 if pane["port"] or absf(at.x) > 10.7 else (1 if absf(at.x) > 4.5 else 2)
		var key := "%s %d %s %s %.1f" % [pane["port"], ring if pane["side"] else 0, at.x > 0.0 and pane["side"], pane["side"], pane["half"].x]
		if not pane["side"]:
			key += " %d" % roundi(at.z)
		if not rows.has(key):
			rows[key] = []
		rows[key].append(pane)
	var rooms: Array[Dictionary] = []
	for key: String in rows:
		var row: Array = rows[key]
		row.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["along"] < b["along"])
		var open: Array[Dictionary] = []
		for pane: Dictionary in row:
			var kind := _kind(pane)
			var home: Dictionary = {}
			for room in open:
				var last: Dictionary = room["panes"][-1]
				var gap: float = pane["along"] - last["along"]
				if pane["port"] or absf(pane["y"] - last["y"]) > 1.0:
					continue
				var limit := JOIN
				if room["kind"] == PUBLIC and kind == PUBLIC and pane["along"] - room["panes"][0]["along"] < 7.0:
					limit = 2.4
				elif room["kind"] in [WHEELHOUSE, PROMENADE] and kind == room["kind"]:
					limit = 2.0
				if gap < limit:
					home = room
			if home.is_empty():
				home = {"panes": [], "kind": kind}
				open.append(home)
				rooms.append(home)
			home["panes"].append(pane)
	for room in rooms:
		_furnish(room)
	return rooms


func _furnish(room: Dictionary) -> void:
	var glass: Array = room["panes"]
	var glowing := glass.filter(func(p: Dictionary) -> bool: return p["lit"]).size()
	var first: float = glass[0]["along"]
	var last: float = glass[-1]["along"]
	var sill := 0.0
	for pane: Dictionary in glass:
		sill += (pane["y"] - pane["half"].y) / glass.size()
	room["seed"] = rng.randf()
	room["along"] = (first + last) * 0.5 + rng.randf_range(-0.35, 0.35)
	room["half"] = (last - first) * 0.5 + rng.randf_range(1.15, 1.7)
	room["depth"] = rng.randf_range(2.3, 3.4)
	room["floor"] = sill - (1.45 if glass[0]["port"] else 0.92)
	# Most lamps burn full. Some rooms have only a bedside light.
	room["light"] = (rng.randf_range(0.65, 1.0) if rng.randf() < 0.72 else rng.randf_range(0.22, 0.45)) if glowing * 2 > glass.size() or (glowing * 2 == glass.size() and glass[0]["lit"]) else 0.0
	match room["kind"]:
		PUBLIC:
			room["half"] += 0.8
			room["depth"] = rng.randf_range(5.0, 7.0)
		CORRIDOR:
			room["half"] = maxf((last - first) * 0.5 + 0.4, 0.62)
			room["along"] = (first + last) * 0.5
			room["depth"] = 9.0
		WHEELHOUSE:
			room["depth"] = 3.0
			room["light"] = 0.3     # kept dark, so that the officers could see out
		PROMENADE:
			room["half"] += 1.0
			room["depth"] = 3.6
			room["light"] = 0.7
