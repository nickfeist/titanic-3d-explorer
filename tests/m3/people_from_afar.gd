extends "res://tests/fixtures/f23_visit.gd"

## The ship view as it moves out and in. The renderer fades each figure by distance, from the
## range set on its last model, so this works out how much of every person is drawn, frame by
## frame, from the same numbers.

const DEFAULT := 202.0
## Metres a frame, close to one press of the zoom key spread over a tenth of a second.
const PACE := 1.0
## The most that a figure may gain or lose in a frame at that pace: the fade is 24 m long.
const JUMP := 0.09


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	for night: bool in [false, true]:
		state.set_night(night, false)
		await suite.create_timer(2.0).timeout
		await main.camera_rig.enter_orbit(true)
		await _check_default("by night" if night else "by day")
		await _check_zoom("by night" if night else "by day")
		await main.camera_rig.exit_orbit(true)
		main.input_router.sync_controls()
	state.set_night(false, false)
	suite._assert(_not_free() == "", "The visitor is free after the ship view %s" % _not_free())


## From the distance at which the view opens, turned all the way round.
func _check_default(time: String) -> void:
	var rig: Node3D = main.orbit_rig
	var yaw: float = rig.yaw_deg
	var pitch: float = rig.pitch_deg
	var near := INF
	var shown := {}
	suite._assert(is_equal_approx(rig.distance, DEFAULT) and _people().size() > 0, "The ship view opens at %.0f m, with %d people on deck %s" % [rig.distance, _people().size(), time])
	for turn in 24:
		await suite.process_frame
		for person: Person in _people():
			near = minf(near, _far(person))
			if _drawn(person) > 0.0:
				shown[person.name] = "%.0f m at yaw %.0f" % [_far(person), rig.yaw_deg]
		rig.orbit_by(15.0, 0.0)
	rig.yaw_deg = yaw
	rig.pitch_deg = pitch
	rig._update_transform()
	suite._assert(shown.is_empty(), "Nobody shows at the default distance, all the way round %s: the nearest is %.0f m away %s" % [time, near, shown])


func _check_zoom(time: String) -> void:
	var rig: Node3D = main.orbit_rig
	var was := {}
	var wrong := {}
	var seen := {}
	var gone := {}
	var steps := range(int((DEFAULT - rig.min_distance) / PACE))
	for way: float in [-PACE, PACE]:
		for i in steps:
			rig.zoom_by(way)
			await suite.process_frame
			for person: Person in _people():
				var now := _drawn(person)
				if was.has(person) and absf(now - was[person]) > JUMP:
					wrong[person.name] = "from %.2f to %.2f at %.0f m" % [was[person], now, _far(person)]
				var models := person._meshes.filter(func(m: MeshInstance3D) -> bool: return m.visible and m.transparency < 1.0)
				if _far(person) < 98.0 and _is_in_view(person):
					seen[person] = true
					if models.is_empty() or now < 0.99:
						wrong[person.name] = "missing at %.0f m" % _far(person)
				if _far(person) > 122.0:
					gone[person] = true
				was[person] = now
	suite._assert(seen.size() > 0 and gone.size() == _people().size() and wrong.is_empty(), "%d people fade in and all %d fade out again with no jump %s %s" % [seen.size(), gone.size(), time, wrong])
	suite._assert(is_equal_approx(rig.distance, DEFAULT), "The view is back at %.0f m" % rig.distance)


func _far(person: Person) -> float:
	return suite.root.get_camera_3d().global_position.distance_to(person.global_position + Vector3.UP)


func _is_in_view(person: Person) -> bool:
	return suite.root.get_camera_3d().is_position_in_frustum(person.global_position + Vector3.UP)


## Share of the person that is drawn: the most of any model, by its own transparency and by
## its range, as in the renderer (from the end less the margin to the end plus the margin).
func _drawn(person: Person) -> float:
	var most := 0.0
	var camera := suite.root.get_camera_3d().global_position
	for mesh in person._meshes + person._tools:
		if not mesh.is_visible_in_tree():
			continue
		var share := 1.0
		if mesh.visibility_range_end > 0.0:
			var middle: Vector3 = mesh.global_transform * mesh.custom_aabb.get_center()
			var far := camera.distance_to(middle)
			share = clampf((mesh.visibility_range_end + mesh.visibility_range_end_margin - far) / (2.0 * mesh.visibility_range_end_margin), 0.0, 1.0)
		most = maxf(most, share * (1.0 - mesh.transparency))
	return most
