extends RefCounted

## Written by tools/blender/life_light.py. Corners of each room's light grid, in the space's own metres.
const SCALE := 2.0
const GRIDS := {
	"boiler_room": {
		"high": [
			13.0155,
			8.5,
			8.7118
		],
		"low": [
			-13.0176,
			0.0,
			-8.22
		]
	},
	"cafe_parisien": {
		"high": [
			2.4601,
			2.52,
			12.4
		],
		"low": [
			-2.35,
			-0.004,
			-12.4
		]
	},
	"grand_staircase": {
		"high": [
			5.4147,
			6.8636,
			7.0
		],
		"low": [
			-5.4244,
			-2.88,
			-4.0
		]
	},
	"second_class_library": {
		"high": [
			13.7619,
			2.754,
			6.1
		],
		"low": [
			-13.7612,
			-0.003,
			-6.1
		]
	},
	"second_class_stateroom": {
		"high": [
			3.7072,
			2.304,
			1.5
		],
		"low": [
			-1.3004,
			0.0,
			-1.5
		]
	},
	"swimming_bath": {
		"high": [
			4.04,
			2.554,
			7.25
		],
		"low": [
			-4.04,
			-2.3141,
			-7.25
		]
	},
	"third_class_cabin": {
		"high": [
			1.4624,
			2.2009,
			1.2
		],
		"low": [
			-1.45,
			0.0,
			-1.2
		]
	},
	"third_class_general_room": {
		"high": [
			5.5333,
			2.504,
			5.502
		],
		"low": [
			-5.8032,
			0.0,
			-5.5029
		]
	}
}
