extends RefCounted

## A trial arrangement of the sample figures, for the tests, captures and benchmark of F18.
## It never ships. F20 to F22 decide who is really aboard, in scenes/life/.

## [name, figure, clip, place, yaw, time of day, path points]. Walkers have a path instead of
## a place. Twelve people are on deck by day and four by night.
const PLACES := {
	"boat_deck": [
		["LadyOnTheBench", "woman", "sit", Vector3(6.98, 18.18, -65.4), -90, "day", []],
		["LadyAtTheBoats", "woman", "talk", Vector3(-8.75, 18, -62.6), 170, "day", []],
		["HandAtTheBoats", "fireman", "talk", Vector3(-8.8, 18, -61.6), -5, "day", []],
		["LadyAtTheRail", "woman", "lean_rail", Vector3(-8.8, 18, -57.0), 90, "day", []],
		["HandAtTheRail", "fireman", "stand", Vector3(-8.7, 18, -54.6), 70, "day", []],
		["HandAtWork", "fireman", "work", Vector3(-3.7, 18, -51.4), 90, "day", []],
		["LadyStanding", "woman", "stand", Vector3(-5.2, 18, -52.6), 150, "day", []],
		["HandStanding", "fireman", "stand", Vector3(-8.7, 18, -51.6), 100, "day", []],
		["LadyWalking", "woman", "walk", Vector3.ZERO, 0, "day", [Vector3(-7.5, 18.2, -69), Vector3(-7.5, 18, -58), Vector3(-7.4, 17.8, -50.4)]],
		["HandWalking", "fireman", "walk", Vector3.ZERO, 0, "day", [Vector3(-7.5, 18.2, -69), Vector3(-7.5, 18, -58), Vector3(-7.4, 17.8, -50.4)]],
		["LadyStarboard", "woman", "walk", Vector3.ZERO, 0, "day", [Vector3(8.3, 17.8, -50.4), Vector3(8.3, 18, -60.5)]],
		["HandStarboard", "fireman", "walk", Vector3.ZERO, 0, "day", [Vector3(8.3, 17.8, -50.4), Vector3(8.3, 18, -60.5)]],
		["NightHand", "fireman", "stand", Vector3(-8.8, 18, -62.0), 100, "night", []],
		["NightWork", "fireman", "work", Vector3(-3.7, 18, -51.4), 90, "night", []],
		["NightLady", "woman", "talk", Vector3(-8.6, 18, -55.6), 160, "night", []],
		["NightWalker", "fireman", "walk", Vector3.ZERO, 0, "night", [Vector3(-7.5, 18.2, -69), Vector3(-7.5, 18, -58), Vector3(-7.4, 17.8, -50.4)]],
	],
	"second_class": [
		["Reader", "woman", "sit_read", Vector3(3.36, 0, 5.62), 0, "both", []],
		["Neighbour", "woman", "sit", Vector3(3.98, 0, 5.62), 0, "day", []],
		["Evening", "woman", "sit", Vector3(-3.36, 0, 5.62), 0, "night", []],
		["Walker", "woman", "walk", Vector3.ZERO, 0, "both", [Vector3(-6.6, 0, -4.4), Vector3(-6.6, 0, 4.2)]],
	],
	"boiler_room": [
		["Stoker1", "fireman", "work", Vector3(-6.7, 0, -3.35), 180, "both", []],
		["Stoker2", "fireman", "work", Vector3(6.6, 0, -3.35), 180, "both", []],
		["Stoker3", "fireman", "work", Vector3(-6.7, 0, 3.6), 0, "both", []],
		["Trimmer", "fireman", "walk", Vector3.ZERO, 0, "both", [Vector3(-9.2, 0, 4.4), Vector3(-1.4, 0, 4.4)]],
	],
}


## For the benchmark: takes everyone from the whole cast in turn, so that a crowd holds as many
## different figures as it can. Each still does what is asked.
static var mixed := false
const CAST := ["first_class_man", "woman", "second_class_man", "second_class_woman", "third_class_man", "third_class_woman", "girl", "steward", "officer", "fireman"]


static func _cast_for(clip: String, from: int) -> String:
	for i in CAST.size():
		var figure: String = CAST[(from + i) % CAST.size()]
		if Person.info(figure)["clips"].has(clip):
			return figure
	return ""


static func build(place: String, parent: Node3D, time := "") -> Node3D:
	var holder := Node3D.new()
	holder.name = "TrialPeople"
	parent.add_child(holder)
	var tracks := {}
	for entry: Array in PLACES[place]:
		if time and entry[5] not in ["both", time]:
			continue
		if entry[6] and not tracks.has(entry[6]):
			var track := Path3D.new()
			track.curve = Curve3D.new()
			for point: Vector3 in entry[6]:
				track.curve.add_point(point)
			holder.add_child(track)
			tracks[entry[6]] = track
		add(holder, entry, 1 if place == "boat_deck" else 2, tracks.get(entry[6]))
	return holder


static func add(holder: Node3D, entry: Array, layer: int, track: Path3D = null) -> Node3D:
	var person: Node3D = (load("res://scenes/people/%s.tscn" % (_cast_for(entry[2], holder.find_children("*", "Person", true, false).size()) if mixed else entry[1])) as PackedScene).instantiate()
	person.name = entry[0]
	person.clip = entry[2]
	person.position = entry[3]
	person.rotation.y = deg_to_rad(entry[4])
	person.time_of_day = entry[5]
	person.render_layer = layer
	person.phase = holder.get_child_count() * 1.7
	if track:
		person.path = NodePath("../" + String(track.name))
	holder.add_child(person)
	return person
