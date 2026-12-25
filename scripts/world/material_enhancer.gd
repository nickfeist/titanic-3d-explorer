class_name MaterialEnhancer
extends RefCounted

## Apply material overrides without modifying imported resources. Only the deck
## plates use the ship-space plank shader. Fittings keep continuous wood grain.


const ROOM_SHADER := preload("res://assets/materials/room_surface.gdshader")
const ROOM_SHADER_TWO_SIDED := preload("res://assets/materials/room_surface_two_sided.gdshader")
const TIMBER := "res://assets/textures/dark_wood_diff_2k.jpg"
const LINEN := "res://assets/textures/linen_normal.png"

## Finishes for rooms lit by tools/blender/interior_light.py. The shell uses
## "Room_X" with a light texture and detail parts use "RoomV_X" with baked
## vertex light. Channels name the finish_roughness.png layer.
const ROOM_FINISHES := {
	"Oak": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.315, 0.150, 0.056), "roughness": 0.92, "finish": Vector4(0, 0, 0, 1)},
	"White": {"tint": Vector3(0.80, 0.775, 0.71), "roughness": 0.56},
	"Tile": {"diffuse": "res://assets/textures/staircase_floor.png", "roughness": 0.30},
	"Lino": {"tint": Vector3(0.23, 0.10, 0.075), "roughness": 0.62},
	"StairLino": {"tint": Vector3(0.50, 0.46, 0.37), "roughness": 0.60},
	"TileBand": {"tint": Vector3(0.085, 0.080, 0.075), "roughness": 0.30},
	"Iron": {"tint": Vector3(0.035, 0.036, 0.04), "roughness": 0.42, "metallic": 0.35},
	"Gilt": {"tint": Vector3(0.93, 0.66, 0.27), "roughness": 0.34, "metallic": 0.92},
	"Brass": {"tint": Vector3(0.86, 0.63, 0.30), "roughness": 0.26, "metallic": 0.95},
	"DullBrass": {"tint": Vector3(0.60, 0.42, 0.19), "roughness": 0.30, "metallic": 0.95}, # Among bright paint
	"Bronze": {"tint": Vector3(0.29, 0.17, 0.082), "roughness": 0.38, "metallic": 0.52},
	"Velvet": {"tint": Vector3(0.055, 0.125, 0.075), "roughness": 0.9, "sheen": 0.55, "relief": LINEN, "relief_depth": 0.3, "repeat": 5.0},
	"Leaf": {"tint": Vector3(0.075, 0.17, 0.05), "roughness": 0.5, "two_sided": true},
	"Stone": {"tint": Vector3(0.45, 0.40, 0.33), "roughness": 0.55},
	"Dial": {"tint": Vector3(1.25, 1.2, 1.08), "roughness": 0.35},
	"Ink": {"tint": Vector3(0.02, 0.018, 0.018), "roughness": 0.5, "two_sided": true},
	"Plank": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.105, 0.062, 0.036), "roughness": 0.62},
	"Wicker": {"diffuse": "res://assets/textures/wicker_albedo.png", "relief": "res://assets/textures/wicker_normal.png", "relief_depth": 0.8, "repeat": Vector2(38.3, 19.3), "roughness": 0.66},
	"Cane": {"tint": Vector3(0.55, 0.36, 0.17), "roughness": 0.45},
	"Ivy": {"tint": Vector3(0.07, 0.155, 0.04), "roughness": 0.48, "two_sided": true},
	"Stem": {"tint": Vector3(0.10, 0.085, 0.04), "roughness": 0.8},
	"TableTop": {"tint": Vector3(0.03, 0.055, 0.045), "roughness": 0.16},
	"China": {"tint": Vector3(0.86, 0.84, 0.79), "roughness": 0.14},
	"Linen": {"tint": Vector3(0.84, 0.82, 0.77), "roughness": 0.9, "relief": LINEN, "relief_depth": 0.4, "repeat": 6.0},
	"Silver": {"tint": Vector3(0.80, 0.78, 0.74), "roughness": 0.2, "metallic": 0.95},
	"Fruit": {"tint": Vector3(0.62, 0.21, 0.04), "roughness": 0.4},
	"Pastry": {"tint": Vector3(0.52, 0.28, 0.10), "roughness": 0.6},
	"Rose": {"tint": Vector3(0.55, 0.07, 0.10), "roughness": 0.6},
	"DarkGlass": {"tint": Vector3(0.012, 0.014, 0.017), "roughness": 0.08},


	# --- 2C Library ---
	# Patterned finishes repeat in metres: the kit's UVs are 2.3 x 1.16 m, divided
	# by the texture's size in tools/blender/build_interior_textures.py.
	"Sycamore": {"diffuse": "res://assets/textures/sycamore.png", "tint": Vector3(1.02, 1.03, 1.14), "roughness": 0.85, "finish": Vector4(0, 0, 0, 1)},
	"Mahogany": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.205, 0.072, 0.036), "roughness": 0.78, "finish": Vector4(0, 0, 0, 1)},
	"Tapestry": {"diffuse": "res://assets/textures/tapestry.png", "repeat": Vector2(2.3, 1.16) / 1.2, "roughness": 0.92, "sheen": 0.2, "relief": LINEN, "relief_depth": 0.35},
	"Wilton": {"diffuse": "res://assets/textures/library_wilton.png", "repeat": Vector2(2.3, 1.16) / 4.0, "roughness": 0.95, "sheen": 0.15},
	"Silk": {"diffuse": "res://assets/textures/silk.png", "repeat": Vector2(2.3, 1.16) / 0.36, "roughness": 0.42, "sheen": 0.45, "two_sided": true},
	"Diaper": {"diffuse": "res://assets/textures/library_diaper.png", "repeat": Vector2(2.3, 1.16) / 0.32, "roughness": 0.92, "sheen": 0.2, "relief": LINEN, "relief_depth": 0.25},
	"CurtainSilk": {"diffuse": "res://assets/textures/silk.png", "tint": Vector3(0.62, 0.74, 0.60), "repeat": Vector2(2.3, 1.16) / 0.36, "roughness": 0.5, "sheen": 0.35, "two_sided": true},
	"CeilingWhite": {"tint": Vector3(0.96, 0.885, 0.755), "roughness": 0.60},
	"ShadeSilk": {"tint": Vector3(0.44, 0.21, 0.075), "roughness": 0.8, "two_sided": true},
	"Books": {"diffuse": "res://assets/textures/library_books.png", "tint": Vector3(1.45, 1.42, 1.36), "roughness": 0.85},
	"NotePaper": {"tint": Vector3(0.78, 0.74, 0.63), "roughness": 0.9, "two_sided": true},
	"Leather": {"tint": Vector3(0.030, 0.052, 0.034), "roughness": 0.52},
	"DeckPine": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.56, 0.43, 0.29), "roughness": 1.15, "finish": Vector4(0, 0, 0, 1)},


	# --- 2C Stateroom ---
	"Enamel": {"tint": Vector3(0.82, 0.805, 0.755), "roughness": 0.80, "finish": Vector4(0, 1, 0, 0)},
	"Porcelain": {"tint": Vector3(0.88, 0.875, 0.85), "roughness": 0.10},
	"CabinCarpet": {"diffuse": "res://assets/textures/cabin_carpet.png", "repeat": Vector2(2.3, 1.16) / 1.1, "tint": Vector3(0.86, 0.86, 0.9), "roughness": 0.95, "sheen": 0.12},
	"Floral": {"diffuse": "res://assets/textures/floral.png", "repeat": Vector2(2.3, 1.16) / 0.62, "roughness": 0.86, "two_sided": true},
	"CabinMahogany": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.118, 0.041, 0.022), "roughness": 0.72, "finish": Vector4(0, 0, 0, 1)},
	"SetteeCloth": {"diffuse": "res://assets/textures/tapestry.png", "tint": Vector3(1.15, 1.1, 1.25), "repeat": Vector2(2.3, 1.16) / 0.8, "roughness": 0.94, "sheen": 0.2, "relief": LINEN, "relief_depth": 0.45},
	"MirrorGlass": {"tint": Vector3(0.20, 0.195, 0.18), "roughness": 0.05, "metallic": 0.92},
	"Tumbler": {"tint": Vector3(0.44, 0.48, 0.45), "roughness": 0.06},
	"Counterpane": {"tint": Vector3(0.80, 0.775, 0.70), "roughness": 0.95, "sheen": 0.15, "relief": LINEN, "relief_depth": 1.0, "repeat": Vector2(2.3, 1.16) * 1.3},


	# --- 2C General Room ---
	"PinePaint": {"tint": Vector3(0.79, 0.775, 0.72), "roughness": 1.0, "finish": Vector4(0, 1, 0, 0)},
	"Dado": {"tint": Vector3(0.105, 0.042, 0.026), "roughness": 1.05, "finish": Vector4(0, 1, 0, 0)},
	"Teak": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.27, 0.142, 0.060), "roughness": 1.0, "finish": Vector4(0, 0, 0, 1)},
	"PatternTile": {"diffuse": "res://assets/textures/pattern_tile.png", "repeat": Vector2(2.3, 1.16) / 3.6, "roughness": 0.42},
	"PianoCase": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.085, 0.034, 0.018), "roughness": 0.55, "finish": Vector4(0, 0, 0, 1)},
	"Paper": {"diffuse": "res://assets/textures/general_room_papers.png", "roughness": 0.72},


	# --- Swimming bath ---
	"PoolTile": {"diffuse": "res://assets/textures/pool_tile.png", "repeat": Vector2(2.3, 1.16) / 0.608, "roughness": 0.13},
	"PoolBlue": {"diffuse": "res://assets/textures/pool_tile.png", "repeat": Vector2(2.3, 1.16) / 0.608, "tint": Vector3(0.050, 0.085, 0.205), "roughness": 0.13},
	"BathFloor": {"diffuse": "res://assets/textures/bath_floor.png", "repeat": Vector2(2.3 / 1.8, 1.16 / 1.0392), "roughness": 0.36},
	"Marble": {"tint": Vector3(0.80, 0.795, 0.77), "roughness": 0.20},
	"BathTeak": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.215, 0.092, 0.038), "roughness": 0.62, "finish": Vector4(0, 0, 0, 1)},
	"CostumeBlue": {"tint": Vector3(0.030, 0.048, 0.115), "roughness": 0.96, "sheen": 0.25, "relief": LINEN, "relief_depth": 0.7, "repeat": 7.0},


	# --- 2C Third-class cabin ---
	"CabinPaint": {"tint": Vector3(0.71, 0.70, 0.655), "roughness": 1.35, "finish": Vector4(0, 1, 0, 0)},
	"SalmonLino": {"diffuse": "res://assets/textures/salmon_lino.png", "repeat": Vector2(2.3, 1.16) / 2.4, "tint": Vector3(1.22, 1.72, 2.25), "roughness": 0.50},
	"Blanket": {"tint": Vector3(0.60, 0.565, 0.48), "roughness": 0.97, "sheen": 0.3, "relief": LINEN, "relief_depth": 0.9, "repeat": Vector2(2.3, 1.16) * 1.6},
	"BerthBoard": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.068, 0.032, 0.020), "roughness": 0.95, "finish": Vector4(0, 0, 0, 1)},
	"BerthCloth": {"diffuse": "res://assets/textures/third_class_cabin_cloth.png", "roughness": 0.96, "sheen": 0.12},
	"LifeCanvas": {"tint": Vector3(0.62, 0.56, 0.43), "roughness": 0.95, "relief": LINEN, "relief_depth": 0.7, "repeat": 6.0},


	# --- 2C Boiler Room ---
	"BoilerPlate": {"diffuse": "res://assets/textures/boiler_plate.png", "repeat": Vector2(2.3, 1.16) / 2.4, "roughness": 0.50, "metallic": 0.30},
	"Lagging": {"tint": Vector3(0.52, 0.485, 0.415), "roughness": 0.94, "relief": LINEN, "relief_depth": 0.8, "repeat": Vector2(2.3, 1.16) * 1.2},
	"ChequerPlate": {"diffuse": "res://assets/textures/chequer_plate.png", "repeat": Vector2(2.3, 1.16) / 0.48, "roughness": 0.44, "metallic": 0.45, "relief": "res://assets/textures/chequer_plate_normal.png", "relief_depth": 0.8},
	"Coal": {"diffuse": "res://assets/textures/coal.png", "repeat": Vector2(2.3, 1.16) / 0.9, "roughness": 0.46, "relief": "res://assets/textures/coal_normal.png", "relief_depth": 0.35},
	"Ash": {"tint": Vector3(0.115, 0.105, 0.095), "roughness": 1.0, "relief": "res://assets/textures/coal_normal.png", "relief_depth": 0.35, "repeat": Vector2(2.3, 1.16) / 0.45},
	"RedLead": {"tint": Vector3(0.36, 0.075, 0.032), "roughness": 1.45, "finish": Vector4(0, 1, 0, 0)},
	"GaugeGlass": {"tint": Vector3(0.62, 0.66, 0.64), "roughness": 0.07},
	"SootyLagging": {"tint": Vector3(0.255, 0.232, 0.19), "roughness": 0.96, "relief": LINEN, "relief_depth": 0.8, "repeat": Vector2(2.3, 1.16) * 1.2},
	"WornSteel": {"diffuse": "res://assets/textures/boiler_plate.png", "tint": Vector3(2.4, 2.45, 2.5), "repeat": Vector2(2.3, 1.16) / 2.4, "roughness": 0.42, "metallic": 0.45},
	"SignalRed": {"tint": Vector3(0.20, 0.008, 0.006), "roughness": 0.14},
	"SignalBlue": {"tint": Vector3(0.010, 0.035, 0.19), "roughness": 0.14},
	"ToolWood": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.30, 0.19, 0.105), "roughness": 1.2, "finish": Vector4(0, 0, 0, 1)},
}


## Finishes of the loose props built by tools/blender/build_life_props.py, named "Prop_X".
## A finish that is not here is looked up in ROOM_FINISHES. "wear" is uneven colour and
## polish, "relief_repeat" repeats the relief apart from the picture, and "dyed" lets a
## prop choose its colour with the instance shader parameter "wash".
const LIFE := "res://assets/models/props/life/"
const PROP_FINISHES := {
	"Print": {"diffuse": LIFE + "life_prints.webp", "roughness": 0.86},
	"PrintHalf": {"diffuse": LIFE + "life_prints.webp", "roughness": 0.92},
	"Newsprint": {"tint": Vector3(0.66, 0.60, 0.47), "roughness": 0.92},
	# Cloth
	"Tartan": {"diffuse": LIFE + "life_tartan.webp", "repeat": Vector2(2.3, 1.16) / 0.19, "tint": Vector3(1.5, 1.5, 1.5), "roughness": 0.96, "sheen": 0.25, "relief": LINEN, "relief_depth": 0.8, "relief_repeat": Vector2(2.3, 1.16) * 3.0},
	"TartanFringe": {"tint": Vector3(0.045, 0.06, 0.05), "roughness": 0.96},
	"Wool": {"tint": Vector3(0.50, 0.46, 0.38), "roughness": 0.97, "sheen": 0.3, "relief": LINEN, "relief_depth": 1.0, "repeat": Vector2(2.3, 1.16) * 1.8, "worn": 0.25, "dyed": true},
	"Yarn": {"diffuse": LIFE + "life_rope.webp", "tint": Vector3(0.80, 1.0, 1.5), "roughness": 0.97, "sheen": 0.3, "relief": LIFE + "life_rope_normal.webp", "relief_depth": 0.9, "dyed": true},
	"CoatWool": {"tint": Vector3(0.060, 0.057, 0.055), "roughness": 0.96, "sheen": 0.3, "relief": LINEN, "relief_depth": 0.8, "repeat": Vector2(2.3, 1.16) * 2.2, "worn": 0.35, "dyed": true},
	"CoatVelvet": {"tint": Vector3(0.020, 0.018, 0.018), "roughness": 0.9, "sheen": 0.5, "relief": LINEN, "relief_depth": 0.3, "repeat": 5.0},
	"Tweed": {"tint": Vector3(0.155, 0.125, 0.088), "roughness": 0.97, "sheen": 0.2, "relief": LINEN, "relief_depth": 1.2, "repeat": Vector2(2.3, 1.16) * 1.6, "worn": 0.8, "dyed": true},
	"Felt": {"tint": Vector3(0.018, 0.017, 0.017), "roughness": 0.82, "sheen": 0.35, "worn": 0.2},
	"Ribbon": {"tint": Vector3(0.022, 0.018, 0.020), "roughness": 0.45, "sheen": 0.3, "relief": LINEN, "relief_depth": 0.25, "repeat": 8.0},
	"RibbonRose": {"tint": Vector3(0.30, 0.055, 0.075), "roughness": 0.42, "sheen": 0.4, "relief": LINEN, "relief_depth": 0.2, "repeat": 8.0},
	"Rose": {"tint": Vector3(0.42, 0.07, 0.10), "roughness": 0.75, "sheen": 0.3},
	"RosePale": {"tint": Vector3(0.62, 0.34, 0.33), "roughness": 0.75, "sheen": 0.3},
	"Straw": {"diffuse": "res://assets/textures/wicker_albedo.png", "tint": Vector3(1.5, 1.35, 1.0), "repeat": Vector2(38.3, 19.3) * 1.6, "roughness": 0.75, "relief": "res://assets/textures/wicker_normal.png", "relief_depth": 0.5},
	"Mohair": {"tint": Vector3(0.36, 0.225, 0.095), "roughness": 0.97, "sheen": 0.45, "relief": LINEN, "relief_depth": 1.6, "repeat": Vector2(2.3, 1.16) * 3.2, "worn": 0.6},
	"Pad": {"tint": Vector3(0.50, 0.36, 0.20), "roughness": 0.95, "relief": LINEN, "relief_depth": 0.5, "repeat": 9.0},
	"Lining": {"tint": Vector3(0.055, 0.040, 0.028), "roughness": 0.9},
	"UmbrellaSilk": {"tint": Vector3(0.020, 0.021, 0.024), "roughness": 0.55, "sheen": 0.4, "relief": LINEN, "relief_depth": 0.3, "repeat": 6.0},
	"CottonCord": {"diffuse": LIFE + "life_rope.webp", "tint": Vector3(1.0, 1.12, 1.45), "roughness": 0.96, "relief": LIFE + "life_rope_normal.webp", "relief_depth": 0.8},
	"Cotton": {"tint": Vector3(0.52, 0.46, 0.36), "roughness": 0.95, "relief": LINEN, "relief_depth": 0.8, "repeat": 9.0},
	"CottonDirty": {"tint": Vector3(0.30, 0.27, 0.22), "roughness": 0.96, "worn": 1.0},
	# Leather, canvas and book covers
	"Hide": {"tint": Vector3(0.245, 0.108, 0.040), "roughness": 0.52, "relief": LIFE + "life_hide.webp", "relief_depth": 0.45, "relief_repeat": Vector2(2.3, 1.16) / 0.13, "worn": 0.75},
	"HideDark": {"tint": Vector3(0.105, 0.043, 0.019), "roughness": 0.50, "relief": LIFE + "life_hide.webp", "relief_depth": 0.4, "relief_repeat": Vector2(2.3, 1.16) / 0.11, "worn": 0.75},
	"ShoeBlack": {"tint": Vector3(0.016, 0.015, 0.015), "roughness": 0.26, "worn": 0.3},
	"ShoeBrown": {"tint": Vector3(0.105, 0.042, 0.020), "roughness": 0.32, "worn": 0.5},
	"WorkLeather": {"tint": Vector3(0.062, 0.043, 0.030), "roughness": 0.72, "relief": LIFE + "life_hide.webp", "relief_depth": 0.6, "relief_repeat": Vector2(2.3, 1.16) / 0.09, "worn": 1.0},
	"Sole": {"tint": Vector3(0.050, 0.030, 0.018), "roughness": 0.6, "worn": 0.6},
	"Lace": {"tint": Vector3(0.020, 0.017, 0.015), "roughness": 0.9},
	"Canvas": {"tint": Vector3(0.150, 0.142, 0.098), "roughness": 0.88, "relief": LINEN, "relief_depth": 0.7, "repeat": Vector2(2.3, 1.16) * 1.4, "worn": 0.8},
	"BookCloth": {"tint": Vector3(0.24, 0.045, 0.036), "roughness": 0.78, "relief": LINEN, "relief_depth": 0.5, "repeat": Vector2(2.3, 1.16) * 3.0, "worn": 0.4, "dyed": true},
	"BookRed": {"tint": Vector3(0.155, 0.032, 0.026), "roughness": 0.78, "relief": LINEN, "relief_depth": 0.5, "repeat": Vector2(2.3, 1.16) * 3.0, "worn": 0.4},
	"BookGreen": {"tint": Vector3(0.036, 0.072, 0.045), "roughness": 0.78, "relief": LINEN, "relief_depth": 0.5, "repeat": Vector2(2.3, 1.16) * 3.0, "worn": 0.4},
	"BookBlue": {"tint": Vector3(0.032, 0.050, 0.094), "roughness": 0.78, "relief": LINEN, "relief_depth": 0.5, "repeat": Vector2(2.3, 1.16) * 3.0, "worn": 0.4},
	# Wood, rope and bristle. Timber grain runs along the first texture axis, as in the rooms
	"ToolWood": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.33, 0.215, 0.118), "roughness": 0.80, "worn": 0.6},
	"TrunkWood": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.24, 0.125, 0.056), "roughness": 0.60, "worn": 0.6},
	"BucketWood": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.30, 0.175, 0.085), "roughness": 0.72, "worn": 0.6},
	"ToyWood": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.50, 0.36, 0.20), "roughness": 0.60},
	"Briar": {"diffuse": TIMBER, "grain_mean": 0.0435, "tint": Vector3(0.13, 0.045, 0.020), "roughness": 0.26},
	"Rope": {"diffuse": LIFE + "life_rope.webp", "roughness": 0.93, "relief": LIFE + "life_rope_normal.webp", "relief_depth": 1.0},
	"Bristle": {"tint": Vector3(0.20, 0.125, 0.060), "roughness": 0.92, "worn": 1.0},
	"Cork": {"tint": Vector3(0.36, 0.22, 0.11), "roughness": 0.9, "worn": 0.8},
	"Horn": {"tint": Vector3(0.030, 0.022, 0.017), "roughness": 0.30},
	"Bone": {"tint": Vector3(0.66, 0.58, 0.43), "roughness": 0.35, "worn": 0.2},
	# Metal, enamel and china
	"Brass": {"tint": Vector3(0.62, 0.42, 0.18), "roughness": 0.34, "metallic": 0.9, "worn": 0.7},
	"Gilt": {"tint": Vector3(0.72, 0.50, 0.20), "roughness": 0.34, "metallic": 0.85},
	"Steel": {"tint": Vector3(0.46, 0.46, 0.45), "roughness": 0.35, "metallic": 0.85},
	"WornSteel": {"tint": Vector3(0.20, 0.195, 0.185), "roughness": 0.45, "metallic": 0.6, "worn": 1.0},
	"Galvanised": {"tint": Vector3(0.30, 0.31, 0.31), "roughness": 0.50, "metallic": 0.55, "worn": 0.9},
	"WornTin": {"tint": Vector3(0.36, 0.35, 0.33), "roughness": 0.42, "metallic": 0.6, "worn": 1.0},
	"OilyCopper": {"tint": Vector3(0.34, 0.165, 0.085), "roughness": 0.36, "metallic": 0.7, "worn": 1.0},
	"CrewEnamel": {"tint": Vector3(0.72, 0.71, 0.66), "roughness": 0.22, "worn": 0.15},
	"EnamelBlue": {"tint": Vector3(0.030, 0.060, 0.155), "roughness": 0.20, "worn": 0.3},
	"BlueLine": {"tint": Vector3(0.045, 0.080, 0.20), "roughness": 0.15},
	"GiltLine": {"tint": Vector3(0.50, 0.33, 0.12), "roughness": 0.28, "metallic": 0.5},
	"BottleGlass": {"tint": Vector3(0.010, 0.026, 0.012), "roughness": 0.07},
	"Tea": {"tint": Vector3(0.115, 0.036, 0.010), "roughness": 0.06},
	"Crust": {"tint": Vector3(0.40, 0.23, 0.09), "roughness": 0.9},
	"Flame": {"tint": Vector3(1.0, 0.7, 0.35), "roughness": 1.0, "glow": 3.0},
	# Painted toys
	"ToyRed": {"tint": Vector3(0.36, 0.040, 0.026), "roughness": 0.42, "worn": 0.5},
	"ToyBlue": {"tint": Vector3(0.035, 0.085, 0.21), "roughness": 0.42, "worn": 0.5},
	"ToyYellow": {"tint": Vector3(0.56, 0.34, 0.055), "roughness": 0.42, "worn": 0.5},
	"ToyGreen": {"tint": Vector3(0.042, 0.115, 0.055), "roughness": 0.42, "worn": 0.5},
	"ToyWhite": {"tint": Vector3(0.58, 0.55, 0.47), "roughness": 0.50, "worn": 0.6},
	"ToyGrey": {"tint": Vector3(0.17, 0.165, 0.155), "roughness": 0.55},
	"ToyMane": {"tint": Vector3(0.045, 0.036, 0.030), "roughness": 0.95},
}


## Nodes in this group, and everything under them, keep the materials they were made with.
const OWN_MATERIALS := &"own_materials"


const WIND_CLOTH := &"wind_cloth"
static func enhance_exterior(root_node: Node) -> void:
	_walk_and_enhance(root_node, true, {})


static func enhance_interior_or_prop(root_node: Node) -> void:
	_walk_and_enhance(root_node, false, {})


static func _walk_and_enhance(node: Node, is_exterior: bool, finishes: Dictionary) -> void:
	if node.is_in_group(OWN_MATERIALS):
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for idx in range(mi.mesh.get_surface_count()):
				var base_mat := mi.get_active_material(idx)
				if not (base_mat is StandardMaterial3D):
					continue
				if base_mat.resource_name.begins_with("Prop_"):
					# Every prop model has its own copy of a finish, so these go by name.
					var key := base_mat.resource_name.get_slice(".", 0)
					if not finishes.has(key):
						finishes[key] = _prop_finish(key, PropLight.lighting_for(mi))
					if key == "Prop_Contact":
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.set_surface_override_material(idx, finishes[key])
					continue
				# Share finishes within this assembly only. Unloading a room
				# releases its shader state and keeps the next instance independent.
				if not finishes.has(base_mat):
					finishes[base_mat] = _upgrade_material(base_mat, is_exterior)
				var upgraded: Material = finishes[base_mat]
				if base_mat.resource_name == "WindowGlass":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif base_mat.resource_name == "Blocker":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				if upgraded != null:
					mi.set_surface_override_material(idx, upgraded)
				if is_exterior and base_mat.resource_name == "ensign_red":
					_furl_ensign(mi, idx, base_mat)
				# The aerial is in one surface with the stays. The shader moves only its wires.
				if is_exterior and base_mat.resource_name == "Graphite" and mi.name.begins_with("RailingsAndStays"):
					mi.set_surface_override_material(idx, _wind_cloth(base_mat, true))
	for child in node.get_children():
		_walk_and_enhance(child, is_exterior, finishes)


static func _upgrade_material(src: StandardMaterial3D, is_exterior: bool) -> Material:
	if is_exterior:
		var own := ExteriorFinishes.finish(src)
		if own != null:
			return own
	var room_key := src.resource_name.get_slice(".", 0)
	if room_key.begins_with("Room_") or room_key.begins_with("RoomV_"):
		return _room_finish(room_key)

	var lname := src.resource_name.to_lower()
	# Skip nightglow / lamp materials so AtmosphereController controls them cleanly
	if "nightglow" in lname or "lamp" in lname or "porthole_lit" in lname:
		return null

	var m := src.duplicate() as StandardMaterial3D
	m.resource_name = src.resource_name
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	if "marconi_wallchart" in lname:
		m.albedo_texture = preload("res://assets/textures/atlantic_chart.png")
		m.albedo_color = Color(1.0, 1.0, 1.0)
		m.roughness = 0.70
		return m

	if "marconi_telegramsheet" in lname:
		m.albedo_texture = preload("res://assets/textures/marconigram_sheet.png")
		m.albedo_color = Color(1.0, 1.0, 1.0)
		m.roughness = 0.78
		return m

	# Only the imported deck plates use pitched seams. The source also uses
	# "teak" on doors, sills, the helm and gunwales, sometimes in one surface.
	if lname.get_slice(".", 0) == "deck_planks":
		var deck := ShaderMaterial.new()
		deck.resource_name = src.resource_name
		deck.shader = preload("res://assets/materials/deck.gdshader")
		deck.set_shader_parameter("timber", preload("res://assets/textures/dark_wood_diff_2k.jpg"))
		deck.set_shader_parameter("contact", preload("res://assets/textures/boat_deck_ao.png"))
		return deck

	var mahogany := "mahogany" in lname or "handle" in lname
	if mahogany or "oak" in lname or "teak" in lname or lname in ["boat_wood", "boat_trim"]:
		m.albedo_texture = preload("res://assets/textures/dark_wood_diff_2k.jpg")
		m.normal_enabled = false
		m.albedo_color = Color("deccb7") if mahogany else Color("d5dad6")
		if "oak" in lname:
			m.albedo_color = Color(1.18, 1.44, 1.62)
		m.roughness_texture = preload("res://assets/textures/finish_roughness.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
		m.roughness = 0.98 if mahogany else 1.0
		# Authored joinery carries metre-scale UVs along each member.
		if not (mahogany or "marconi_oak" in lname or "detail_teak" in lname):
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.46, 0.64, 0.46)
		m.clearcoat_enabled = true
		m.clearcoat = 0.24
		m.clearcoat_roughness = 0.31
		return m

	# Keep the gilded lettering proud of the curved shell after mesh compression.
	if lname == "name_yellow":
		m.grow = true
		m.grow_amount = 0.045
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color("f4c56a")
		m.metallic = 0.23
		return m

	if "glass" in lname:
		m.roughness_texture = preload("res://assets/textures/finish_roughness.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.roughness = 1.0
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.7
		if lname in ["instrumentglass", "windowglass", "marconi_glass"]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = 0.23 if lname == "marconi_glass" else 0.04
			m.metallic_specular = 0.22
			if lname == "windowglass":
				# Lamps would otherwise float in the view as hard gold discs.
				m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		elif lname in ["detail_glass", "portglass"]:
			m.albedo_color = Color("152c36")
			m.metallic = 0.19
		return m

	if lname == "boatcanvas" and is_exterior:
		return _wind_cloth(src, false)

	if "canvas" in lname or lname in ["linen", "bookcloth", "hemp", "rope"]:
		m.normal_enabled = true
		m.normal_texture = preload("res://assets/textures/linen_normal.png")
		m.normal_scale = 0.43
		m.roughness = 0.87
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 2.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m

	if "marconi_linoleum" in lname or "wallcream" in lname:
		var shell := ShaderMaterial.new()
		shell.resource_name = src.resource_name
		shell.shader = preload("res://assets/materials/marconi_shell.gdshader")
		shell.set_shader_parameter("transfer", preload("res://assets/textures/marconi_bounce.png"))
		if "linoleum" in lname:
			shell.set_shader_parameter("linoleum", true)
			shell.set_shader_parameter("diffuse", preload("res://assets/textures/marconi_floor_albedo.png"))
			shell.set_shader_parameter("relief", preload("res://assets/textures/marconi_floor_normal.png"))
		else:
			shell.set_shader_parameter("diffuse", preload("res://assets/textures/wall_cream_albedo.png"))
			shell.set_shader_parameter("relief", preload("res://assets/textures/wall_cream_normal.png"))
		return shell

	# Brushed Cast Brass & Copper
	if "brass" in lname or "copper" in lname or "bronze" in lname:
		m.normal_enabled = true
		m.normal_texture = preload("res://assets/textures/brass_normal.png")
		m.roughness = 1.0
		m.normal_scale = 0.18
		m.roughness_texture = preload("res://assets/textures/finish_roughness.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(2.0, 2.0, 2.0)
		return m

	# Painted Riveted Marine Steel (Hull, Superstructure, Deckhouses, Funnels, Davits)
	if is_exterior and (
		"hull_" in lname or "house_white" in lname or "bridge_white" in lname
		or "super_white" in lname or "buff" in lname or "funnel_black" in lname
		or "davit_" in lname or "boat_white" in lname or "casing_" in lname
		or lname in ["ivory enamel", "detail_white", "fitting_white"]
	):
		m.normal_enabled = true
		m.normal_texture = preload("res://assets/textures/steel_plate_normal.png")
		m.normal_scale = 0.49 if "white" in lname else 0.55
		m.roughness = 0.85
		if "white" in lname or "davit_paint" in lname:
			m.albedo_color = Color("e7e4da")
		elif "hull_black" in lname:
			m.albedo_color = Color("202732")
		if "white" in lname or "enamel" in lname or "paint" in lname:
			m.roughness_texture = preload("res://assets/textures/finish_roughness.png")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.normal_scale = 0.24
			if lname in ["boat_white", "detail_white", "ivory enamel", "davit_paint"]:
				m.normal_enabled = false
		else:
			m.roughness_texture = preload("res://assets/textures/steel_plate_roughness.png")
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		var sc := 0.22 if "hull_" in lname else 0.45
		m.uv1_scale = Vector3(sc, sc, sc)
		return m

	return null


## Cloth and slack lines that AtmosphereController moves with the wind. The boat covers keep
## the canvas finish below, and the wires the colour of the model.
static func _wind_cloth(src: StandardMaterial3D, lines: bool) -> ShaderMaterial:
	var cloth := ShaderMaterial.new()
	cloth.resource_name = src.resource_name
	cloth.shader = preload("res://assets/materials/cloth_wind.gdshader")
	cloth.set_meta(WIND_CLOTH, true)
	cloth.set_shader_parameter("lines", lines)
	cloth.set_shader_parameter("tint", src.albedo_color)
	cloth.set_shader_parameter("relief", preload("res://assets/textures/linen_normal.png"))
	cloth.set_shader_parameter("relief_depth", 0.0 if lines else 0.43)
	cloth.set_shader_parameter("roughness", src.roughness if lines else 0.87)
	cloth.set_shader_parameter("metallic", src.metallic if lines else 0.0)
	return cloth


## The model's ensign is a stiff, folded strip. Hide it: scripts/world/ensign.gd flies one.
static func _furl_ensign(part: MeshInstance3D, surface: int, src: StandardMaterial3D) -> void:
	var hidden := ShaderMaterial.new()
	hidden.resource_name = src.resource_name
	hidden.shader = preload("res://assets/materials/cloth_wind.gdshader")
	hidden.set_shader_parameter("furled", true)
	part.set_surface_override_material(surface, hidden)


## The texture files that a room's finishes will ask for.
static func finish_textures(room: Node) -> Array[String]:
	var paths: Array[String] = []
	_collect_finish_textures(room, paths)
	return paths


static func _collect_finish_textures(node: Node, paths: Array[String]) -> void:
	if node.is_in_group(OWN_MATERIALS):
		return
	var part := node as MeshInstance3D
	if part != null and part.mesh != null:
		for i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(i)
			if source == null:
				continue
			var spec := {}
			if source.resource_name.begins_with("Room"):
				spec = ROOM_FINISHES.get(source.resource_name.get_slice("_", 1), {})
			elif source.resource_name.begins_with("Prop_"):
				spec = _prop_spec(source.resource_name)
				for path in PropLight.textures(PropLight.lighting_for(part)):
					if not path in paths:
						paths.append(path)
			for slot in ["diffuse", "relief"]:
				if spec.has(slot) and not spec[slot] in paths:
					paths.append(spec[slot])
	for child in node.get_children():
		_collect_finish_textures(child, paths)


static func _room_finish(key: String) -> ShaderMaterial:
	var spec: Dictionary = ROOM_FINISHES.get(key.get_slice("_", 1), {})
	if spec.is_empty():
		push_warning("MaterialEnhancer: no room finish for %s" % key)
	var mat := ShaderMaterial.new()
	mat.resource_name = key
	mat.shader = ROOM_SHADER_TWO_SIDED if spec.get("two_sided", false) else ROOM_SHADER
	mat.set_meta("room_surface", true)
	mat.set_shader_parameter("from_vertices", key.begins_with("RoomV_"))
	mat.set_shader_parameter("tint", spec.get("tint", Vector3.ONE))
	mat.set_shader_parameter("roughness", spec.get("roughness", 0.5))
	mat.set_shader_parameter("metallic", spec.get("metallic", 0.0))
	mat.set_shader_parameter("sheen", spec.get("sheen", 0.0))
	var repeat: Variant = spec.get("repeat", 1.0)
	mat.set_shader_parameter("repeat_uv", repeat if repeat is Vector2 else Vector2.ONE * float(repeat))
	mat.set_shader_parameter("grain_mean", spec.get("grain_mean", 0.0))
	if spec.has("diffuse"):
		mat.set_shader_parameter("diffuse", load(spec["diffuse"]))
	if spec.has("relief"):
		mat.set_shader_parameter("relief", load(spec["relief"]))
		mat.set_shader_parameter("relief_depth", spec.get("relief_depth", 0.4))
	if spec.has("finish"):
		mat.set_shader_parameter("finish", preload("res://assets/textures/finish_roughness.png"))
		mat.set_shader_parameter("finish_channel", spec["finish"])
	return mat


static func _prop_spec(key: String) -> Dictionary:
	var finish := key.get_slice(".", 0).trim_prefix("Prop_")
	return PROP_FINISHES.get(finish, ROOM_FINISHES.get(finish, {}))


static func _prop_finish(key: String, lighting: RoomLighting) -> Material:
	if key == "Prop_Glass":
		var glass := StandardMaterial3D.new()
		glass.resource_name = key
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.albedo_color = Color(0.86, 0.92, 0.92, 0.10)
		glass.roughness = 0.06
		# The sky's ambient light would tint it blue in a room whose light is baked.
		glass.disable_ambient_light = not PropLight.textures(lighting).is_empty()
		return glass
	var mat := ShaderMaterial.new()
	mat.resource_name = key
	if key == "Prop_Contact":
		mat.shader = load(LIFE + "life_contact.gdshader")
		mat.set_shader_parameter("shade", load(LIFE + "life_contact.webp"))
		return mat
	var spec := _prop_spec(key)
	if spec.is_empty():
		push_warning("MaterialEnhancer: no prop finish for %s" % key)
	mat.shader = load(LIFE + "life_prop.gdshader")
	for name: String in ["tint", "roughness", "metallic", "sheen", "grain_mean", "worn", "glow", "dyed"]:
		if spec.has(name):
			mat.set_shader_parameter(name, spec[name])
	var repeat: Variant = spec.get("repeat", 1.0)
	repeat = repeat if repeat is Vector2 else Vector2.ONE * float(repeat)
	mat.set_shader_parameter("repeat_uv", repeat)
	if spec.has("diffuse"):
		mat.set_shader_parameter("diffuse", load(spec["diffuse"]))
	if spec.has("relief"):
		mat.set_shader_parameter("relief", load(spec["relief"]))
		mat.set_shader_parameter("relief_depth", spec.get("relief_depth", 0.4))
		mat.set_shader_parameter("relief_repeat", spec.get("relief_repeat", repeat))
	if spec.has("finish"):
		mat.set_shader_parameter("finish", preload("res://assets/textures/finish_roughness.png"))
		mat.set_shader_parameter("finish_channel", spec["finish"])
	if spec.has("worn"):
		mat.set_shader_parameter("wear", load(LIFE + "life_wear.webp"))
	if lighting != null:
		PropLight.light(mat, lighting)
	return mat
