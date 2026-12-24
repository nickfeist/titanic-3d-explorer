extends RefCounted

## The stern ensign, the gulls and the swaying aerial. The night pictures of the flag views
## show the bare staff. Positions are ship coordinates.

const LOCATION := "stern"
const VIEWS := [
	["flag_port", Vector3(-4.6, 13.8, 128.5), 214, 24],
	["flag_stbd", Vector3(4.6, 13.8, 128.5), 146, 24],
	{"name": "flag_orbit_astern", "orbit": [22.0, 10.0, 190.0]},
	{"name": "gulls", "from": Vector3(11.0, 19.0, 136.0), "to": Vector3(8.0, 28.0, 220.0), "fov": 40.0},
	{"name": "aerial", "from": Vector3(14.0, 30.0, -10.0), "to": Vector3(0.0, 47.0, 12.0), "fov": 45.0},
]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var state := suite.root.get_node("GameState")
	var flag := main.ship_root.find_child("Ensign", true, false) as Ensign
	var birds := main.ship_root.find_child("SeaBirds", true, false) as SeaBirds
	suite._assert(flag != null and birds != null, "The ensign and the gulls are on the ship")
	if flag == null or birds == null:
		return
	suite._assert(absf(Ensign.FLY - 4.57) < 0.001 and absf(Ensign.HOIST - 2.29) < 0.001 and Ensign.HEAD < Ensign.TRUCK,
		"The ensign is 4.57 x 2.29 m and flies below the truck")
	var picture := (flag.material_override as ShaderMaterial).get_shader_parameter("bunting") as Texture2D
	var image := picture.get_image()
	if image.is_compressed():
		image.decompress()
	var canton := image.get_pixel(image.get_width() / 4, image.get_height() / 4)
	var fly := image.get_pixel(image.get_width() * 3 / 4, image.get_height() / 4)
	suite._assert(canton.r > 0.4 and fly.b > fly.r * 2.0 and "cull_disabled" in (flag.material_override as ShaderMaterial).shader.code,
		"A Blue Ensign with the Union at the staff, seen from both sides")

	var clear := true
	for phase: float in [0.0, 0.4, 0.9, 1.7]:
		for i in 21:
			for j in 5:
				var at := Ensign.point(i / 20.0, j / 4.0, phase, 1.0)
				# The poop rail is below 15.6 m. The staff is forward of STAFF.
				clear = clear and at.y > 16.5 and at.z >= Ensign.STAFF - 0.001 and absf(at.x) < 1.0
	suite._assert(clear, "At four moments the ensign is clear of the rails and the staff")

	var far := true
	for bird in SeaBirds.COUNT:
		for step in 600:
			var at := SeaBirds.place(bird, step * 0.5)
			far = far and at.z > 160.0 and at.y > 15.0
	suite._assert(SeaBirds.COUNT >= 3 and SeaBirds.COUNT <= 6 and far, "Three to six gulls stay well astern of the ship and its people")
	suite._assert(flag.layers == 1 and birds.layers == 1, "Both are drawn outdoors only")

	var held := birds.clock
	await suite._physics(20)
	var still := birds.clock == held
	state.set_setting("reduced_motion", false, false)
	await suite._physics(20)
	suite._assert(still and birds.clock > held, "Reduced motion holds the gulls still")
	state.set_setting("reduced_motion", true, false)

	state.set_night(true, false)
	await suite._physics(100)
	var gone := not flag.visible and not birds.visible
	state.set_night(false, false)
	await suite._physics(100)
	suite._assert(gone and flag.visible and birds.visible, "The ensign and the gulls are there by day only")
