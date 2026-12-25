class_name ExteriorFinishes
extends RefCounted

## Finishes for the outside of the ship, asked before MaterialEnhancer's own rules.
## Each is a preloaded script in scripts/world/finishes/ with
##   static func finish(src: StandardMaterial3D) -> Material
## which returns null when the material is not its own. The first answer is used.
## Never change `src`. It is asked once for each material of the ship.

static var FINISHES: Array[GDScript] = [
	preload("res://scripts/world/finishes/paint.gd"),
	preload("res://scripts/world/finishes/windows.gd"),
]


static func finish(src: StandardMaterial3D) -> Material:
	for script in FINISHES:
		var made: Material = script.finish(src)
		if made != null:
			# Later steps find lamps, glass and cloth by name.
			if made.resource_name.is_empty():
				made.resource_name = src.resource_name
			return made
	return null
