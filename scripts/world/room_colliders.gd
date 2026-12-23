class_name RoomColliders
extends StaticBody3D

## Walkable collision for a period room, built from compact exported lists.
## Stairs use smooth ramps under the treads, as the exterior stairs do.

## Pairs of vectors: centre, size.
@export var boxes: PackedVector3Array = []
## Groups of four vectors: the ramp's top corners, in order round the edge.
@export var ramps: PackedVector3Array = []
## Convex shapes, each a list of its corner points, for anything a box cannot follow.
@export var hulls: Array[PackedVector3Array] = []
@export var surface: String = "marble"


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	set_meta("surface", surface)
	for i in range(0, boxes.size(), 2):
		var shape := BoxShape3D.new()
		shape.size = boxes[i + 1]
		_add(shape, boxes[i])
	for i in range(0, ramps.size(), 4):
		var hull := ConvexPolygonShape3D.new()
		var pts := ramps.slice(i, i + 4)
		for p in ramps.slice(i, i + 4):
			pts.append(p - Vector3(0, 0.18, 0))
		hull.points = pts
		_add(hull, Vector3.ZERO)
	for points in hulls:
		if points.size() < 4:
			push_warning("RoomColliders: a hull needs at least 4 points, got %d" % points.size())
			continue
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		_add(hull, Vector3.ZERO)


func _add(shape: Shape3D, at: Vector3) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = at
	add_child(col)
