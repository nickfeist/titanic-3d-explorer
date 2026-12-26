extends Node3D

## Builds canonical sheer-matched walkable colliders across the full 269m RMS Titanic
## exterior: Forecastle/Bow, Forward Well Deck, Crow's Nest, Navigating Bridge,
## full Boat Deck, A-Deck Promenade (with Forward Brow & Aft Terrace), Aft Well Deck,
## Poop Deck/Stern, Docking Bridge, and all 6 exterior stair runs.

# Sampled deck surface heights from KantLex alignment report (canonical Godot Y)
const BOAT_DECK_SHEER: Array[Vector2] = [
	Vector2(-76.5, 18.467),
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
	Vector2(55.0, 17.688),
	Vector2(60.0, 17.711),
	Vector2(65.0, 17.746),
	Vector2(70.0, 17.795),
	Vector2(75.77, 17.860),
]

const A_DECK_SHEER: Array[Vector2] = [
	Vector2(-80.77, 15.720),
	Vector2(-77.53, 15.603),
	Vector2(-74.0, 15.501),
	Vector2(-68.0, 15.323),
	Vector2(-60.0, 15.121),
	Vector2(-50.0, 14.951),
	Vector2(-40.0, 14.825),
	Vector2(-30.0, 14.783),
	Vector2(0.0, 14.783),
	Vector2(45.0, 14.783),
	Vector2(55.0, 14.791),
	Vector2(60.0, 14.811),
	Vector2(65.0, 14.847),
	Vector2(70.0, 14.894),
	Vector2(74.27, 14.941),
	Vector2(86.87, 15.150),
]

const FORECASTLE_SHEER: Array[Vector2] = [
	Vector2(-133.55, 15.929),
	Vector2(-132.0, 15.855),
	Vector2(-124.0, 15.295),
	Vector2(-116.0, 14.780),
	Vector2(-108.0, 14.309),
	Vector2(-100.0, 13.835),
	Vector2(-96.43, 13.640),
]

const FWD_WELL_SHEER: Array[Vector2] = [
	Vector2(-96.50, 10.751),
	Vector2(-95.0, 10.666),
	Vector2(-91.0, 10.503),
	Vector2(-86.0, 10.315),
	Vector2(-82.0, 10.176),
	Vector2(-80.77, 10.143),
]

const AFT_WELL_SHEER: Array[Vector2] = [
	Vector2(86.87, 9.628),
	Vector2(88.0, 9.644),
	Vector2(92.0, 9.722),
	Vector2(96.0, 9.808),
	Vector2(101.0, 9.922),
	Vector2(102.53, 9.971),
]

const POOP_DECK_SHEER: Array[Vector2] = [
	Vector2(102.53, 12.811),
	Vector2(104.0, 12.837),
	Vector2(110.0, 13.025),
	Vector2(118.0, 13.299),
	Vector2(124.0, 13.532),
	Vector2(130.0, 13.778),
	Vector2(133.0, 13.913),
	Vector2(134.30, 13.958),
]

## The cranes' pedestals: 0.66 m in tools/blender/deck_machinery.py, less a little to pass them by.
const CRANE_RADIUS := 0.60

const BOW_HALF_BEAM: Array[Vector2] = [
	Vector2(-133.55, 0.55),
	Vector2(-129.65, 1.75),
	Vector2(-123.78, 3.36),
	Vector2(-115.97, 5.19),
	Vector2(-109.13, 6.59),
	Vector2(-103.27, 7.68),
	Vector2(-96.43, 8.82),
]

const STERN_HALF_BEAM: Array[Vector2] = [
	Vector2(102.53, 12.09),
	Vector2(111.51, 10.79),
	Vector2(117.50, 9.60),
	Vector2(121.49, 8.58),
	Vector2(125.49, 7.29),
	Vector2(129.48, 5.56),
	Vector2(131.48, 4.37),
	Vector2(133.47, 2.59),
	Vector2(134.38, 0.55),
]

## Where the rail of the Boat Deck stands: 11.5 cm inside DECK_EDGE of tools/blender/lifeboats.py.
const BOAT_DECK_EDGE: Array[Vector2] = [
	Vector2(-76.5, 11.345), Vector2(-71.65, 11.845), Vector2(-65.67, 12.395), Vector2(-59.7, 12.855),
	Vector2(-53.72, 13.245), Vector2(-47.74, 13.545), Vector2(-41.77, 13.775), Vector2(-39.5, 13.83),
	Vector2(28.0, 13.955), Vector2(53.0, 13.955), Vector2(64.5, 13.93),
]

## The cowl vents: X, Z, 1 for a mouth that looks aft or -1 for one that looks forward, and 1 for
## the large size or 0 for the small one, as align_exterior_model.py places them.
const COWL_VENTS: Array[Vector4] = [
	Vector4(8.0, -48.53, -1, 0), Vector4(-8.0, -48.53, 1, 1), Vector4(-9.0, -35.53, 1, 0),
	Vector4(-8.3, -16.63, -1, 1), Vector4(8.5, -16.53, 1, 0), Vector4(8.0, 2.47, 1, 1), Vector4(-8.0, 2.47, -1, 0),
	Vector4(8.0, 25.47, 1, 0), Vector4(-8.0, 25.47, -1, 0), Vector4(9.0, 38.22, 1, 0), Vector4(-9.0, 38.47, -1, 1),
	Vector4(10.0, 69.47, 1, 1), Vector4(-10.0, 69.47, -1, 0),
]
## Radius of the trunk's collar, height where the trunk ends, and height and radius of the mouth
## with its rolled edge, from cowl_vent() in deck_fittings.py: small, then large.
const COWL_SIZES: Array[Vector4] = [Vector4(0.445, 0.96, 1.60, 0.623), Vector4(0.447, 1.58, 2.24, 0.635)]
## How far the mouth's edge stands ahead of the middle of the trunk.
const COWL_REACH: Array[float] = [0.89, 0.91]

const CROWS_NEST_Y := 28.47
const DOCKING_BRIDGE_Y := 16.52


func _ready() -> void:
	_build_boat_deck()
	_build_a_deck_promenade()
	_build_forecastle_and_fwd_well()
	_build_aft_well_and_poop_deck()
	_build_crows_nest_and_foremast_access()
	_build_all_exterior_stairs()


static func _interp_curve(samples: Array[Vector2], z_val: float) -> float:
	if z_val <= samples[0].x:
		return samples[0].y
	if z_val >= samples[-1].x:
		return samples[-1].y
	for i in range(samples.size() - 1):
		var a := samples[i]
		var b := samples[i + 1]
		if z_val >= a.x and z_val <= b.x:
			var t := (z_val - a.x) / maxf(b.x - a.x, 0.0001)
			return lerpf(a.y, b.y, t)
	return samples[0].y


static func sample_boat_deck_y(z_val: float) -> float:
	return _interp_curve(BOAT_DECK_SHEER, z_val)


static func sample_a_deck_y(z_val: float) -> float:
	return _interp_curve(A_DECK_SHEER, z_val)


static func sample_forecastle_y(z_val: float) -> float:
	return _interp_curve(FORECASTLE_SHEER, z_val)


static func sample_fwd_well_y(z_val: float) -> float:
	return _interp_curve(FWD_WELL_SHEER, z_val)


static func sample_aft_well_y(z_val: float) -> float:
	return _interp_curve(AFT_WELL_SHEER, z_val)


static func sample_poop_deck_y(z_val: float) -> float:
	return _interp_curve(POOP_DECK_SHEER, z_val)


# --- Boat Deck & Open Navigating Bridge ---

func _build_boat_deck() -> void:
	var half_widths: Array[float] = []
	for pt in BOAT_DECK_SHEER:
		half_widths.append(11.35 if pt.x < -71.0 else 13.95)
	_build_sheer_floor("BoatDeckFloorCollider", BOAT_DECK_SHEER, half_widths, "teak")

	# Forward Bridge windbreak & wing rails (preserved from M1.5)
	_add_blocker("BridgeFrontRail", Vector3(0.0, 19.6, -76.6), Vector3(22.6, 2.6, 0.35), "teak")
	_add_blocker("BridgeWingRail_Stbd", Vector3(11.0, 19.6, -74.3), Vector3(0.35, 2.6, 4.8), "teak")
	_add_blocker("BridgeWingRail_Port", Vector3(-11.0, 19.6, -74.3), Vector3(0.35, 2.6, 4.8), "teak")

	# Forward lifeboat rails (inboard of boats #3-#8, keeping davit sightlines clear)
	_add_blocker("BoatDeckRail_Stbd_Fwd", Vector3(9.1, 18.4, -56.15), Vector3(0.35, 1.8, 32.1), "teak")
	_add_blocker("BoatDeckRail_Port_Fwd", Vector3(-9.1, 18.4, -56.15), Vector3(0.35, 1.8, 32.1), "teak")
	for s in [-1, 1]:
		# From the forward end of that rail to the wing's, behind the wing's screen. Without it
		# a visitor can pass outboard of the raft and walk off the edge beside the boats.
		_add_blocker("BoatDeckRail_WingEnd_%d" % s, Vector3(s * 10.1, 19.2, -72.05), Vector3(2.35, 2.0, 0.35), "teak")
		# The rail that can be seen, at the edge itself, wherever the one above keeps visitors inboard.
		_add_polyline_rail("BoatDeckEdgeFwd_%d" % s, BOAT_DECK_EDGE.slice(1, 8), s, sample_boat_deck_y, 2.0)
		_add_polyline_rail("BoatDeckEdgeAft_%d" % s, BOAT_DECK_EDGE.slice(8), s, sample_boat_deck_y, 2.0)
	# Small transverse step-out stops at Z = -40.1 closing the gap behind boats #7/#8
	for s in [-1, 1]:
		_add_blocker("BoatDeckStepOut_%d" % s, Vector3(s * 11.4, 18.5, -40.1), Vector3(4.9, 1.6, 0.35), "teak")
		# Open midship Boat Deck guardrails (Z = -40.1 .. +28.8)
		_add_blocker("BoatDeckRail_Mid_%d" % s, Vector3(s * 13.85, 18.6, -5.65), Vector3(0.35, 2.0, 69.0), "teak")
		# Aft lifeboat rails (inboard of boats #9-#16, Z = 28.8 .. 63.9)
		_add_blocker("BoatDeckStepInAft_%d" % s, Vector3(s * 12.15, 18.5, 28.8), Vector3(3.6, 1.6, 0.35), "teak")
		_add_blocker("BoatDeckRail_AftBoats_%d" % s, Vector3(s * 10.45, 18.4, 46.35), Vector3(0.35, 1.8, 35.1), "teak")
		_add_blocker("BoatDeckStepOutAft_%d" % s, Vector3(s * 12.15, 18.5, 63.9), Vector3(3.6, 1.6, 0.35), "teak")
		# Open aft Boat Deck side rails (Z = 63.9 .. 75.77)
		_add_blocker("BoatDeckRail_AftEnd_%d" % s, Vector3(s * 13.75, 18.7, 69.85), Vector3(0.35, 2.0, 12.0), "teak")

	# Aft Boat Deck transverse rail (Z = 75.77) with 1.7m openings at X = ±6.80 for stairs to A-Deck
	_add_transverse_rail_with_gaps("BoatDeckAftRail", 75.75, 18.85, -13.75, 13.75, [Vector2(-7.65, -5.95), Vector2(5.95, 7.65)], 2.1)

	# Forward Boat Deck structures & M1.5 fittings
	_add_blocker("OfficersHouseBlocker", Vector3(0.0, 19.5, -63.05), Vector3(13.24, 3.2, 18.36), "steel")
	_add_blocker("MarconiHouseBlocker", Vector3(0.0, 19.4, -52.0), Vector3(5.2, 3.2, 4.0), "steel")
	_add_blocker("GrandEntranceBlocker", Vector3(0.0, 19.3, -45.53), Vector3(11.0, 3.2, 8.0), "steel")
	_add_blocker("WheelhouseCore", Vector3(0.0, 19.7, -73.86), Vector3(7.1, 2.8, 3.60), "teak")
	for side in [-1, 1]:
		_add_blocker("Collapsible%d" % side, Vector3(9.2 * side, 18.95, -68.9), Vector3(1.72, 1.55, 5.4), "teak")
		_add_blocker("WingScreen%d" % side, Vector3(10.03 * side, 19.63, -74.03), Vector3(2.4, 2.5, 0.16), "steel")
		# One on each wing, and one between the wing and the binnacle, against the front bulwark.
		# The way across the bridge, 0.76 m wide in front of the wheelhouse, stays free.
		_add_blocker("BridgeTelegraph%d" % side, Vector3(10.03 * side, 19.25, -76.05), Vector3(0.46, 1.66, 0.50), "steel")
		_add_blocker("BridgeTelegraphInner%d" % side, Vector3(8.0 * side, 19.25, -76.05), Vector3(0.46, 1.66, 0.50), "steel")
	for i in COWL_VENTS.size():
		_add_cowl_vent("CowlVent_%d" % i, COWL_VENTS[i])
	_add_blocker("TelegraphStand", Vector3(4.35, 19.06, -74.9), Vector3(0.36, 1.3, 0.46), "steel")
	_add_blocker("BinnacleStand", Vector3(6.2, 19.0, -75.0), Vector3(0.52, 1.22, 0.44), "steel")
	_add_blocker("ForwardBench", Vector3(6.98, 18.63, -65.0), Vector3(0.55, 0.95, 1.82), "teak")
	_add_blocker("AftBench", Vector3(6.98, 18.44, -58.2), Vector3(0.55, 0.95, 1.82), "teak")

	# Midship & Aft Boat Deck deckhouses & funnel casings
	_add_blocker("GymHouseBlocker", Vector3(6.50, 19.2, -35.28), Vector3(8.30, 3.0, 9.80), "steel")
	_add_blocker("Casing2Blocker", Vector3(0.0, 19.0, -24.25), Vector3(8.50, 2.8, 8.20), "steel")
	_add_blocker("FanRoomBlocker", Vector3(0.0, 19.0, -7.03), Vector3(11.10, 2.8, 26.30), "steel")
	_add_blocker("Casing3Blocker", Vector3(0.0, 19.0, 10.82), Vector3(8.50, 2.8, 9.46), "steel")
	_add_blocker("SkylightHouseBlocker", Vector3(0.0, 19.0, 19.47), Vector3(10.10, 2.8, 7.90), "steel")
	_add_blocker("Casing4Blocker", Vector3(0.0, 19.0, 46.36), Vector3(8.50, 2.8, 10.25), "steel")
	_add_blocker("SecondEntranceBlocker", Vector3(0.0, 19.08, 67.0), Vector3(5.90, 2.9, 8.10), "steel")


# --- A-Deck Promenade, Forward Brow & Aft Terrace ---

func _build_a_deck_promenade() -> void:
	var half_widths: Array[float] = []
	for pt in A_DECK_SHEER:
		var z := pt.x
		var hw := 14.0
		if z < -70.0:
			hw = lerpf(11.0, 12.15, (z + 80.77) / 10.77)
		elif z < -40.0:
			hw = lerpf(12.15, 13.95, (z + 70.0) / 30.0)
		elif z > 74.27:
			hw = lerpf(13.92, 13.43, (z - 74.27) / 12.6)
		half_widths.append(hw)
	_build_sheer_floor("ADeckFloorCollider", A_DECK_SHEER, half_widths, "teak")

	# Forward A-Deck Brow front rail (Z = -80.72) with openings at X = ±7.75 for switchback stairs
	_add_transverse_rail_with_gaps("ADeckBrowFrontRail", -80.72, 16.70, -10.95, 10.95, [Vector2(-8.42, -7.08), Vector2(7.08, 8.42)], 2.0)
	# Solid glazed forward A-Deck screen bulkhead (Z = -77.48) — crossed via Screen Door portals
	_add_blocker("ADeckForwardScreenWall", Vector3(0.0, 17.0, -77.48), Vector3(22.8, 2.8, 0.24), "steel")

	# Inner A-Deck deckhouse walls matching superA_walls exact X-steps
	_add_blocker("ADeckHouseFwd", Vector3(0.0, 16.35, -59.05), Vector3(19.12, 2.5, 35.95), "steel")
	_add_blocker("ADeckHouseMid", Vector3(0.0, 16.2, 4.58), Vector3(18.30, 2.8, 91.40), "steel")
	_add_blocker("ADeckHouseAft", Vector3(0.0, 16.2, 57.82), Vector3(23.30, 2.8, 15.15), "steel")

	# Outer A-Deck screens & promenade guardrails following hull taper
	var outer_z: Array[Vector2] = [
		Vector2(-80.77, 10.90),
		Vector2(-77.53, 11.36),
		Vector2(-70.0, 12.12),
		Vector2(-60.0, 12.92),
		Vector2(-50.0, 13.52),
		Vector2(-40.0, 13.88),
		Vector2(-30.0, 13.95),
		Vector2(60.0, 13.95),
		Vector2(74.27, 13.82),
		Vector2(86.87, 13.34),
	]
	for s in [-1, 1]:
		_add_polyline_rail("ADeckOuterRail_%d" % s, outer_z, s, sample_a_deck_y, 2.2)

	# Aft A-Deck Terrace transverse rail (Z = 86.82) with openings at X = ±9.00 for stairs to Aft Well Deck
	_add_transverse_rail_with_gaps("ADeckAftTerraceRail", 86.82, 16.15, -13.35, 13.35, [Vector2(-9.72, -8.28), Vector2(8.28, 9.72)], 2.1)


# --- Forecastle (Bow) & Forward Well Deck ---

func _build_forecastle_and_fwd_well() -> void:
	# 1. Forecastle floor
	var fc_hw: Array[float] = []
	for pt in FORECASTLE_SHEER:
		fc_hw.append(_interp_curve(BOW_HALF_BEAM, pt.x))
	_build_sheer_floor("ForecastleFloorCollider", FORECASTLE_SHEER, fc_hw, "teak")

	# Tapered bow guardrails following hull outline
	for s in [-1, 1]:
		_add_polyline_rail("BowHullRail_%d" % s, BOW_HALF_BEAM, s, sample_forecastle_y, 2.0)
	_add_blocker("BowStemTipStop", Vector3(0.0, 16.8, -132.4), Vector3(2.2, 2.0, 0.4), "teak")

	# Break-of-Forecastle rail (Z = -96.43) with clean openings at X = ±7.40 for stairs to Forward Well Deck
	_add_transverse_rail_with_gaps("ForecastleBreakRail", -96.43, 14.65, -8.75, 8.75, [Vector2(-8.16, -6.64), Vector2(6.64, 8.16)], 2.0)

	# The bollards at the prow, and the hatches with a cargo winch on each side (keep wide side
	# walkways open!). The anchor cables lie flat on the deck and are stepped over.
	_add_blocker("BowCenterAnchorBlock", Vector3(0.0, 16.05, -130.75), Vector3(1.1, 0.8, 1.5), "steel")
	_add_blocker("BowWindlassBlock", Vector3(0.0, 14.9, -113.55), Vector3(4.0, 1.4, 4.1), "steel")
	_add_cargo_winches("CargoWinchFwd", -113.025, 14.55, 2.0)
	_add_blocker("ForecastleHatch", Vector3(0.0, 14.24, -102.285), Vector3(4.39, 1.0, 2.55), "steel")
	_add_cargo_winches("CargoWinchMid", -102.285, 13.94, 2.195)
	# The centre anchor: its head, its shank and a fluke on each side
	_add_blocker("CentreAnchorHead", Vector3(0.0, 15.17, -117.62), Vector3(2.5, 0.9, 0.86), "steel")
	_add_blocker("CentreAnchorShank", Vector3(0.0, 14.9, -116.0), Vector3(0.3, 0.78, 2.4), "steel")
	for s in [-1, 1]:
		_add_blocker("CentreAnchorFluke_%d" % s, Vector3(s * 1.04, 15.15, -116.58), Vector3(0.74, 0.8, 1.26), "steel")

	# The capstans, where align_exterior_model.py puts them: outboard of the walk to the prow
	for s in [-1, 1]:
		_add_drum("CapstanFwd_%d" % s, Vector3(s * 3.66, 14.85, -118.1), 0.62, 1.08)
		_add_drum("CapstanAft_%d" % s, Vector3(s * 5.0, 14.47, -112.0), 0.62, 1.08)

	# 2. Forward Well Deck floor (C-Deck Fwd, Z = -96.50 .. -80.77)
	var fw_hw: Array[float] = [8.96, 9.15, 9.75, 10.38, 10.88, 11.00]
	_build_sheer_floor("ForwardWellFloorCollider", FWD_WELL_SHEER, fw_hw, "teak")

	# Hull bulwarks enclosing Forward Well Deck port/starboard & front/back bulkheads
	var fw_bulwark: Array[Vector2] = [
		Vector2(-96.45, 8.85),
		Vector2(-88.0, 10.10),
		Vector2(-80.75, 10.90),
	]
	for s in [-1, 1]:
		_add_polyline_rail("FwdWellBulwark_%d" % s, fw_bulwark, s, sample_fwd_well_y, 2.8)
	_add_blocker("FwdWellForeBulkhead", Vector3(0.0, 12.1, -96.55), Vector3(18.0, 3.0, 0.35), "steel")
	_add_blocker("FwdWellAftBulkhead", Vector3(0.0, 12.8, -80.70), Vector3(22.4, 5.4, 0.35), "steel")

	# Cargo hatches & crane pedestals on Forward Well Deck (clear walkways along |X| > 6.5 & beside hatches)
	_add_blocker("FwdHatch1", Vector3(0.0, 10.80, -89.50), Vector3(4.95, 0.96, 4.10), "steel")
	_add_blocker("FwdHatch2", Vector3(0.0, 10.60, -82.78), Vector3(4.95, 0.96, 3.65), "steel")
	for s in [-1, 1]:
		_add_drum("FwdCraneBaseA_%d" % s, Vector3(s * 5.2, 10.60, -94.03), CRANE_RADIUS, 3.2)
		_add_drum("FwdCraneBaseB_%d" % s, Vector3(s * 5.2, 10.16, -82.03), CRANE_RADIUS, 3.2)
	_add_blocker("ForemastShaft", Vector3(0.0, 12.5, -90.48), Vector3(1.10, 4.2, 1.10), "steel")


# --- Aft Well Deck, Poop Deck (Stern) & Docking Bridge ---

func _build_aft_well_and_poop_deck() -> void:
	# 1. Aft Well Deck floor (C-Deck Aft, Z = 86.87 .. 102.53)
	var aw_hw: Array[float] = [13.43, 13.35, 13.10, 12.78, 12.35, 12.20]
	_build_sheer_floor("AftWellFloorCollider", AFT_WELL_SHEER, aw_hw, "teak")

	var aw_bulwark: Array[Vector2] = [
		Vector2(86.85, 13.35),
		Vector2(95.0, 12.80),
		Vector2(102.55, 12.10),
	]
	for s in [-1, 1]:
		_add_polyline_rail("AftWellBulwark_%d" % s, aw_bulwark, s, sample_aft_well_y, 2.8)
	_add_blocker("AftWellForeBulkhead", Vector3(0.0, 12.3, 86.78), Vector3(26.9, 5.4, 0.35), "steel")
	_add_blocker("AftWellAftBulkhead", Vector3(0.0, 11.4, 102.60), Vector3(24.4, 3.0, 0.35), "steel")

	# Aft cargo hatches, cranes & mainmast
	_add_blocker("AftHatch1", Vector3(0.0, 10.2, 93.47), Vector3(4.95, 1.0, 4.15), "steel")
	_add_blocker("AftHatch2", Vector3(0.0, 10.35, 98.97), Vector3(4.95, 1.0, 3.15), "steel")
	for s in [-1, 1]:
		_add_drum("AftCraneBaseA_%d" % s, Vector3(s * 5.2, 9.65, 88.47), CRANE_RADIUS, 3.2)
		_add_drum("AftCraneBaseB_%d" % s, Vector3(s * 5.2, 9.91, 100.97), CRANE_RADIUS, 3.2)
	_add_blocker("MainmastShaft", Vector3(0.0, 11.8, 95.52), Vector3(1.10, 4.2, 1.10), "steel")

	# 2. Poop Deck floor (B-Deck Aft, Z = 102.53 .. 134.30)
	var pd_hw: Array[float] = []
	for pt in POOP_DECK_SHEER:
		pd_hw.append(_interp_curve(STERN_HALF_BEAM, pt.x))
	_build_sheer_floor("PoopDeckFloorCollider", POOP_DECK_SHEER, pd_hw, "teak")

	for s in [-1, 1]:
		_add_polyline_rail("SternHullRail_%d" % s, STERN_HALF_BEAM, s, sample_poop_deck_y, 2.0)
	_add_blocker("PoopHatch", Vector3(0.0, 13.4, 110.47), Vector3(5.0, 1.0, 4.0), "steel")
	_add_cargo_winches("CargoWinchPoop", 110.47, 13.04, 2.5)
	_add_blocker("SternTipStop", Vector3(0.0, 14.8, 134.15), Vector3(3.4, 2.0, 0.4), "teak")

	# Break-of-Poop rail (Z = 102.53) with openings at X = ±9.60 for stairs from Aft Well Deck
	_add_transverse_rail_with_gaps("PoopBreakRail", 102.53, 13.80, -11.95, 11.95, [Vector2(-10.36, -8.84), Vector2(8.84, 10.36)], 2.0)

	# Docking Bridge support stanchions on Poop Deck (leave central passage open!)
	for s in [-1, 1]:
		_add_blocker("DockingBridgeLeg_%d" % s, Vector3(s * 7.1, 14.9, 123.95), Vector3(0.55, 3.0, 1.8), "steel")

	# 3. Docking Bridge elevated platform (Y = 16.52, Z = 122.97..124.97, X = -7.44..+7.44)
	_add_flat_deck("DockingBridgeFloor", Vector3(0.0, DOCKING_BRIDGE_Y, 123.97), Vector2(14.88, 2.00), "teak")
	_add_transverse_rail_with_gaps("DockingBridgeFwdRail", 122.98, DOCKING_BRIDGE_Y + 0.95, -7.40, 7.40, [Vector2(-5.76, -4.64), Vector2(4.64, 5.76)], 1.9)
	_add_blocker("DockingBridgeAftRail", Vector3(0.0, DOCKING_BRIDGE_Y + 0.95, 124.96), Vector3(14.9, 1.9, 0.25), "teak")
	for s in [-1, 1]:
		_add_blocker("DockingBridgeSideRail_%d" % s, Vector3(s * 7.42, DOCKING_BRIDGE_Y + 0.95, 123.97), Vector3(0.25, 1.9, 2.1), "teak")
		_add_blocker("DockingBridgeTelegraph_%d" % s, Vector3(s * 6.445, DOCKING_BRIDGE_Y + 0.8, 123.97), Vector3(0.42, 1.6, 0.42), "steel")
	# The closed shelter in the middle, with its telegraph inside, is as wide as the platform.
	_add_blocker("DockingBridgeShelter", Vector3(0.0, DOCKING_BRIDGE_Y + 0.95, 123.97), Vector3(2.64, 1.9, 1.84), "steel")


# --- Crow's Nest & Foremast Access Gangway ---

func _build_crows_nest_and_foremast_access() -> void:
	# Walkable steel gangway & 4-step approach up to Foremast Ladder Door (Forward Well Deck)
	var y_well := sample_fwd_well_y(-90.50)
	_add_ramp_x("ForemastApproachRamp", -90.50, 1.00, 3.70, y_well, 2.68, y_well + 0.94, "steel")
	_add_flat_deck("ForemastAccessPlatform", Vector3(1.66, y_well + 0.94, -90.50), Vector2(2.15, 1.02), "steel")

	# Crow's Nest walkable lookout floor & waist-high safety parapet
	_add_flat_deck("CrowsNestFloor", Vector3(0.0, CROWS_NEST_Y, -89.90), Vector2(1.92, 1.98), "teak")
	_add_blocker("CrowsNestRail_Fwd", Vector3(0.0, CROWS_NEST_Y + 1.05, -88.94), Vector3(2.0, 2.1, 0.16), "steel")
	_add_blocker("CrowsNestRail_Aft", Vector3(0.0, CROWS_NEST_Y + 1.05, -90.88), Vector3(2.0, 2.1, 0.16), "steel")
	_add_blocker("CrowsNestRail_Stbd", Vector3(0.95, CROWS_NEST_Y + 1.05, -89.90), Vector3(0.16, 2.1, 2.0), "steel")
	_add_blocker("CrowsNestRail_Port", Vector3(-0.95, CROWS_NEST_Y + 1.05, -89.90), Vector3(0.16, 2.1, 2.0), "steel")
	# The mast fills the middle of the nest, and at its full 0.37 m would leave no room to pass.
	# This keeps a visitor's eye outside it. It starts at chest height, so that the way down
	# behind the mast can still be chosen from in front of it.
	_add_blocker("CrowsNestMast", Vector3(0.0, 30.55, -89.88), Vector3(0.16, 1.6, 0.16), "steel")


# --- All 6 Exterior Companionway Stair Runs ---

func _build_all_exterior_stairs() -> void:
	for s in [-1, 1]:
		var tag := "Stbd" if s > 0 else "Port"

		# Run 1: Forecastle <-> Forward Well Deck
		_add_stair_ramp_z("Stair_Forecastle_%s" % tag, s * 7.40, 1.50, -96.55, 13.64, -91.68, 10.55, "teak")

		# Run 2: Forward Well Deck <-> Forward A-Deck Brow (U-Switchback)
		_add_stair_ramp_z("Stair_FwdWell_Lower_%s" % tag, float(s) * 9.42, 1.30, -82.65, 10.20, -85.55, 12.25, "steel")
		_add_stair_ramp_z("Stair_FwdWell_Upper_%s" % tag, float(s) * 7.75, 1.30, -85.55, 12.25, -80.65, 15.72, "steel")
		var fl_cx: float = float(s) * 8.55
		_add_flat_deck("Landing_FwdWell_%s" % tag, Vector3(fl_cx, 12.25, -86.15), Vector2(3.2, 1.35), "steel")
		_add_blocker("Landing_FwdWell_Back_%s" % tag, Vector3(fl_cx, 13.2, -86.82), Vector3(3.3, 1.9, 0.2), "steel")
		_add_blocker("Landing_FwdWell_Out_%s" % tag, Vector3(float(s) * 10.16, 13.2, -86.15), Vector3(0.2, 1.9, 1.4), "steel")
		_add_blocker("Landing_FwdWell_In_%s" % tag, Vector3(float(s) * 6.98, 13.2, -86.15), Vector3(0.2, 1.9, 1.4), "steel")

		# Run 3: Boat Deck Aft <-> Aft A-Deck Terrace
		_add_stair_ramp_z("Stair_BoatAft_%s" % tag, float(s) * 6.80, 1.70, 75.65, 17.86, 80.32, 15.04, "teak")

		# Run 4: Aft A-Deck Terrace <-> Aft Well Deck (U-Switchback)
		_add_stair_ramp_z("Stair_AftWell_Upper_%s" % tag, float(s) * 9.00, 1.40, 86.75, 15.15, 91.60, 11.70, "steel")
		_add_stair_ramp_z("Stair_AftWell_Lower_%s" % tag, float(s) * 11.30, 1.40, 91.60, 11.70, 88.67, 9.66, "steel")
		var al_cx: float = float(s) * 10.175
		_add_flat_deck("Landing_AftWell_%s" % tag, Vector3(al_cx, 11.70, 92.25), Vector2(3.95, 1.45), "steel")
		_add_blocker("Landing_AftWell_Back_%s" % tag, Vector3(al_cx, 12.65, 92.97), Vector3(4.0, 1.9, 0.2), "steel")
		_add_blocker("Landing_AftWell_Out_%s" % tag, Vector3(float(s) * 12.14, 12.65, 92.25), Vector3(0.2, 1.9, 1.5), "steel")
		_add_blocker("Landing_AftWell_In_%s" % tag, Vector3(float(s) * 8.22, 12.65, 92.25), Vector3(0.2, 1.9, 1.5), "steel")
		# The rail between the heads of the two flights
		_add_blocker("Landing_AftWell_Mid_%s" % tag, Vector3(float(s) * 10.15, 12.65, 91.45), Vector3(0.9, 1.9, 0.16), "steel")

		# Run 5: Aft Well Deck <-> Poop Deck
		_add_stair_ramp_z("Stair_Poop_%s" % tag, float(s) * 9.60, 1.50, 97.88, 9.85, 102.65, 12.81, "teak")

		# Run 6: Poop Deck <-> Docking Bridge
		_add_stair_ramp_z("Stair_DockingBridge_%s" % tag, float(s) * 5.20, 1.10, 118.88, 13.34, 123.08, DOCKING_BRIDGE_Y, "steel")


# --- Geometry Builder Helpers ---

func _build_sheer_floor(node_name: String, sheer: Array[Vector2], half_widths: Array[float], surface: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", surface)
	add_child(body)

	# Long thin triangles let a walking visitor sink into the deck for a frame, so
	# cut the floor into pieces about 5 m each way. The surface is the same.
	var faces := PackedVector3Array()
	for i in range(sheer.size() - 1):
		var rows := ceili((sheer[i + 1].x - sheer[i].x) / 5.0)
		var cells := maxi(1, roundi((half_widths[i] + half_widths[i + 1]) / 5.0))
		for r in rows:
			var ends: Array[Vector3] = [] # Half width, height and Z at each end of this row
			for t: float in [float(r) / rows, float(r + 1) / rows]:
				ends.append(Vector3(half_widths[i], sheer[i].y, sheer[i].x).lerp(Vector3(half_widths[i + 1], sheer[i + 1].y, sheer[i + 1].x), t))
			for c in cells:
				var a := lerpf(-1.0, 1.0, float(c) / cells)
				var b := lerpf(-1.0, 1.0, float(c + 1) / cells)
				var p00 := Vector3(a * ends[0].x, ends[0].y, ends[0].z)
				var p10 := Vector3(b * ends[0].x, ends[0].y, ends[0].z)
				var p01 := Vector3(a * ends[1].x, ends[1].y, ends[1].z)
				var p11 := Vector3(b * ends[1].x, ends[1].y, ends[1].z)
				faces.append_array([p00, p10, p11, p00, p11, p01])

	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)


func _add_flat_deck(node_name: String, top_center: Vector3, size_xz: Vector2, surface: String) -> void:
	var thickness := 0.16
	_add_blocker(
		node_name,
		Vector3(top_center.x, top_center.y - thickness * 0.5, top_center.z),
		Vector3(size_xz.x, thickness, size_xz.y),
		surface
	)


func _add_stair_ramp_z(node_name: String, x_center: float, width: float, z0: float, y0: float, z1: float, y1: float, surface: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", surface)
	add_child(body)

	var hw := width * 0.5
	# Identify upper and lower ends; pull the top of the slope 0.38m outward with a flat
	# transition lip slightly proud (+1.5cm) so the 0.34m player capsule clears the upper
	# deck edge cleanly when walking up any stair run.
	var z_hi := z0 if y0 >= y1 else z1
	var y_hi := maxf(y0, y1) + 0.015
	var z_lo := z1 if y0 >= y1 else z0
	var y_lo := minf(y0, y1)
	var dir_to_lo := 1.0 if z_lo >= z_hi else -1.0
	var z_lip_out := z_hi + dir_to_lo * 0.38
	var z_lip_in := z_hi - dir_to_lo * 0.25

	var faces := PackedVector3Array()
	# Flat top transition lip bridging the upper deck edge cleanly
	var l00 := Vector3(x_center - hw, y_hi, minf(z_lip_in, z_lip_out))
	var l10 := Vector3(x_center + hw, y_hi, minf(z_lip_in, z_lip_out))
	var l01 := Vector3(x_center - hw, y_hi, maxf(z_lip_in, z_lip_out))
	var l11 := Vector3(x_center + hw, y_hi, maxf(z_lip_in, z_lip_out))
	faces.append_array([l00, l10, l11, l00, l11, l01])

	# Main inclined ramp from z_lip_out down to z_lo
	var za := minf(z_lip_out, z_lo)
	var ya := y_hi if z_lip_out <= z_lo else y_lo
	var zb := maxf(z_lip_out, z_lo)
	var yb := y_lo if z_lip_out <= z_lo else y_hi
	var p00 := Vector3(x_center - hw, ya, za)
	var p10 := Vector3(x_center + hw, ya, za)
	var p01 := Vector3(x_center - hw, yb, zb)
	var p11 := Vector3(x_center + hw, yb, zb)
	faces.append_array([p00, p10, p11, p00, p11, p01])

	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)

	# Flanking handrail blockers keeping the explorer safely on the stairs
	var r_za := minf(z0, z1)
	var r_zb := maxf(z0, z1)
	var mid_z := 0.5 * (r_za + r_zb)
	var mid_y := 0.5 * (y0 + y1) + 0.95
	var span_z := absf(r_zb - r_za)
	var span_y := absf(y1 - y0) + 1.8
	for side in [-1, 1]:
		_add_blocker(
			"%s_Rail_%d" % [node_name, side],
			Vector3(x_center + side * (hw + 0.08), mid_y, mid_z),
			Vector3(0.16, span_y, span_z),
			surface
		)


func _add_ramp_x(node_name: String, z_center: float, width_z: float, x0: float, y0: float, x1: float, y1: float, surface: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", surface)
	add_child(body)

	var hw := width_z * 0.5
	var xa := minf(x0, x1)
	var ya := y0 if x0 <= x1 else y1
	var xb := maxf(x0, x1)
	var yb := y1 if x0 <= x1 else y0
	var p00 := Vector3(xa, ya, z_center - hw)
	var p10 := Vector3(xb, yb, z_center - hw)
	var p01 := Vector3(xa, ya, z_center + hw)
	var p11 := Vector3(xb, yb, z_center + hw)

	var faces := PackedVector3Array([p00, p10, p11, p00, p11, p01])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)


func _add_polyline_rail(prefix: String, stations_z_hb: Array[Vector2], side: int, y_fn: Callable, height: float) -> void:
	for i in range(stations_z_hb.size() - 1):
		var a := stations_z_hb[i]
		var b := stations_z_hb[i + 1]
		var p0 := Vector3(side * a.y, y_fn.call(a.x), a.x)
		var p1 := Vector3(side * b.y, y_fn.call(b.x), b.x)
		var mid := (p0 + p1) * 0.5 + Vector3(0.0, height * 0.5, 0.0)
		var seg_xz := Vector2(p1.x - p0.x, p1.z - p0.z)
		var length := seg_xz.length()
		if length < 0.05:
			continue
		var yaw := atan2(seg_xz.x, seg_xz.y)
		var body := StaticBody3D.new()
		body.name = "%s_%d" % [prefix, i]
		body.position = mid
		body.rotation.y = yaw
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta("surface", "teak")
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.32, height, length + 0.12)
		col.shape = box
		body.add_child(col)
		add_child(body)


func _add_transverse_rail_with_gaps(prefix: String, z_val: float, y_center: float, x0: float, x1: float, gaps: Array[Vector2], height: float) -> void:
	var sorted_gaps := gaps.duplicate()
	sorted_gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var cur := x0
	var idx := 0
	for g in sorted_gaps:
		if g.x > cur + 0.1:
			_add_blocker("%s_%d" % [prefix, idx], Vector3(0.5 * (cur + g.x), y_center, z_val), Vector3(g.x - cur, height, 0.30), "teak")
			idx += 1
		cur = maxf(cur, g.y)
	if x1 > cur + 0.1:
		_add_blocker("%s_%d" % [prefix, idx], Vector3(0.5 * (cur + x1), y_center, z_val), Vector3(x1 - cur, height, 0.30), "teak")


## A cowl vent in two solids: the round trunk, and the cowl that bends out of it to its mouth.
func _add_cowl_vent(node_name: String, vent: Vector4) -> void:
	var size := COWL_SIZES[int(vent.w)]
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(vent.x, sample_boat_deck_y(vent.y), vent.y)
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", "steel")
	var ring := func(center: Vector3, up: Vector3, radius: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		for k in 24:
			var a := TAU * k / 24.0
			out.append(center + (Vector3.RIGHT * cos(a) + up * sin(a)) * radius)
		return out
	var ahead := Vector3(0, 0, vent.z)
	var top := Vector3(0, size.y, 0)
	var trunk: PackedVector3Array = ring.call(Vector3(0, -0.05, 0), ahead, size.x) + ring.call(top, ahead, size.x)
	# Three rings round the bend, which widens as it goes. The last two are the mouth's rolled edge.
	var bend := size.z - size.y
	var reach: float = COWL_REACH[int(vent.w)]
	var cowl: PackedVector3Array = ring.call(top, ahead, size.x - 0.04)
	for k: int in [1, 2, 3]:
		var a := PI / 8.0 * k
		var along := bend * a / (bend * PI / 2.0 + reach - bend)
		cowl += ring.call(top + (ahead * (1.0 - cos(a)) + Vector3.UP * sin(a)) * bend,
			Vector3.UP * sin(a) - ahead * cos(a), lerpf(size.x - 0.04, size.w, pow(along, 2.1)))
	var mouth := ahead * reach + Vector3(0, size.z, 0)
	cowl += ring.call(mouth, Vector3.UP, size.w) + ring.call(mouth - ahead * 0.04, Vector3.UP, size.w)
	for points: PackedVector3Array in [trunk, cowl]:
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
	add_child(body)


## The upright round solid of a crane's pedestal or a capstan. foot is on the deck.
func _add_drum(node_name: String, foot: Vector3, radius: float, height: float) -> void:
	_add_blocker(node_name, foot + Vector3(0, height / 2.0, 0), Vector3.ONE, "steel")
	var drum := CylinderShape3D.new()
	drum.radius = radius
	drum.height = height
	(get_node(node_name).get_child(0) as CollisionShape3D).shape = drum


## The winch on each side of a hatch, at the size and place that deck_machinery.py gives it.
func _add_cargo_winches(node_name: String, z: float, deck_y: float, half_hatch: float) -> void:
	for s: int in [-1, 1]:
		_add_blocker("%s_%d" % [node_name, s], Vector3(s * (half_hatch + 0.465), deck_y + 0.5, z + s * 0.42), Vector3(0.68, 1.1, 1.7), "steel")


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
