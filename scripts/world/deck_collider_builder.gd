extends Node3D

## Builds canonical sheer-matched walkable colliders for Boat Deck & Open Bridge
## plus safety railings and deckhouse blockers aligned within < 1 cm of the
## visible Boat Deck mesh (`exterior_alignment_report.json`).

const DECK_Z_START := -76.5
const DECK_Z_END := 75.5

# Sampled Boat Deck surface heights from KantLex alignment report (canonical Godot Y)
const SHEER_SAMPLES: Array[Vector2] = [
	Vector2(-76.5, 18.47),
	Vector2(-75.0, 18.434),
	Vector2(-72.0, 18.339),
	Vector2(-68.0, 18.220),
	Vector2(-64.0, 18.116),
	Vector2(-60.0, 18.020),
	Vector2(-56.0, 17.937),
	Vector2(-52.0, 17.867),
	Vector2(-48.0, 17.806),
	Vector2(-44.0, 17.758),
	Vector2(-40.0, 17.720),
	Vector2(-30.0, 17.678),
	Vector2(0.0, 17.678),
	Vector2(30.0, 17.678),
	Vector2(60.0, 17.711),
	Vector2(75.5, 17.860),
]


func _ready() -> void:
	_build_boat_deck_floor()
	_build_perimeter_railings()
	_build_deckhouse_and_boat_blockers()


static func sample_boat_deck_y(z_val: float) -> float:
	if z_val <= SHEER_SAMPLES[0].x:
		return SHEER_SAMPLES[0].y
	if z_val >= SHEER_SAMPLES[-1].x:
		return SHEER_SAMPLES[-1].y
	for i in range(SHEER_SAMPLES.size() - 1):
		var a := SHEER_SAMPLES[i]
		var b := SHEER_SAMPLES[i + 1]
		if z_val >= a.x and z_val <= b.x:
			var t := (z_val - a.x) / maxf(b.x - a.x, 0.0001)
			return lerpf(a.y, b.y, t)
	return 17.678


func _build_boat_deck_floor() -> void:
	## Piecewise-sloped teak Boat Deck surface matching true sheer curve (< 1 cm error).
	var body := StaticBody3D.new()
	body.name = "BoatDeckFloorCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", "teak")
	add_child(body)

	var faces := PackedVector3Array()
	for i in range(SHEER_SAMPLES.size() - 1):
		var z0 := SHEER_SAMPLES[i].x
		var y0 := SHEER_SAMPLES[i].y
		var z1 := SHEER_SAMPLES[i + 1].x
		var y1 := SHEER_SAMPLES[i + 1].y
		var hw := 11.2 if z0 < -71.0 else 13.8
		var p00 := Vector3(-hw, y0, z0)
		var p10 := Vector3(hw, y0, z0)
		var p01 := Vector3(-hw, y1, z1)
		var p11 := Vector3(hw, y1, z1)
		# Upward-facing winding (+Y normal)
		faces.append(p00)
		faces.append(p10)
		faces.append(p11)
		faces.append(p00)
		faces.append(p11)
		faces.append(p01)

	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.name = "SheerFloorShape"
	col.shape = shape
	body.add_child(col)


func _build_perimeter_railings() -> void:
	## Keep the explorer safely on the Boat Deck and Bridge Wings.
	# Forward Bridge Windbreak (z = -76.5)
	_add_blocker("BridgeFrontRail", Vector3(0.0, 19.6, -76.6), Vector3(22.6, 2.6, 0.35), "teak")
	# Bridge Wing outer edges (x = +/-11.0, z = -76.6..-72.0)
	_add_blocker("BridgeWingRail_Stbd", Vector3(11.0, 19.6, -74.3), Vector3(0.35, 2.6, 4.8), "teak")
	_add_blocker("BridgeWingRail_Port", Vector3(-11.0, 19.6, -74.3), Vector3(0.35, 2.6, 4.8), "teak")
	# Starboard & Port Boat Deck outboard limits (inboard of stowed lifeboats #1-#8)
	# Keep the invisible stops below the davit inspection sightline.
	_add_blocker("BoatDeckRail_Stbd_Fwd", Vector3(9.1, 18.4, -58.0), Vector3(0.35, 1.8, 28.5), "teak")
	_add_blocker("BoatDeckRail_Port_Fwd", Vector3(-9.1, 18.4, -58.0), Vector3(0.35, 1.8, 28.5), "teak")
	# M1 Aft boundary (keep visitors cleanly on the authored M1 Boat Deck route, z >= -43.5)
	_add_blocker("M1_AftBoundary", Vector3(0.0, 19.0, -43.0), Vector3(24.0, 2.6, 0.4), "teak")


func _build_deckhouse_and_boat_blockers() -> void:
	# Officers' Quarters solid deckhouse (X in [-6.62, +6.62], Z in [-72.23, -53.87])
	_add_blocker("OfficersHouseBlocker", Vector3(0.0, 19.5, -63.05), Vector3(13.24, 3.2, 18.36), "steel")
	# Marconi Wireless Room deckhouse (X in [-2.6, +2.6], Z in [-54.0, -50.0])
	_add_blocker("MarconiHouseBlocker", Vector3(0.0, 19.4, -52.0), Vector3(5.2, 3.2, 4.0), "steel")
	# Wheelhouse front/center core (allow walking cleanly across starboard/port bridge wings & front bridge)
	_add_blocker("WheelhouseCore", Vector3(0.0, 19.7, -73.86), Vector3(7.1, 2.8, 3.60), "teak")

	# Keep the eye clear of the stowed boats, bench backs and wing glazing.
	for side in [-1, 1]:
		_add_blocker("Collapsible%d" % side, Vector3(9.2 * side, 18.95, -68.9), Vector3(1.72, 1.55, 5.4), "teak")
		_add_blocker("WingScreen%d" % side, Vector3(10.03 * side, 19.63, -74.03), Vector3(2.4, 2.5, 0.16), "steel")
		_add_blocker("Vent%d" % side, Vector3(8.0 * side, 19.0, -48.75 if side > 0 else -48.28), Vector3(1.28, 2.55, 1.4), "steel")
	_add_blocker("TelegraphStand", Vector3(4.35, 19.06, -74.9), Vector3(0.36, 1.3, 0.46), "steel")
	_add_blocker("BinnacleStand", Vector3(6.2, 19.0, -75.0), Vector3(0.52, 1.22, 0.44), "steel")
	_add_blocker("ForwardBench", Vector3(6.98, 18.63, -65.0), Vector3(0.55, 0.95, 1.82), "teak")
	_add_blocker("AftBench", Vector3(6.98, 18.44, -58.2), Vector3(0.55, 0.95, 1.82), "teak")


func _add_blocker(node_name: String, center: Vector3, size: Vector3, surface: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = center
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", surface)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	add_child(body)
