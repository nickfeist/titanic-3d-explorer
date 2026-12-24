extends RefCounted

## Checks and review cameras for the "second_class" content set. Positions are metres from this space's own origin.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const Library := preload("res://tests/m2c/second_class_library.gd")
const LOCATION := "second_class"
const SPACE := "Library"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(5.5, 0.05, -4.9), 180, -4],
	["writing_desk", Vector3(6.6, 0.05, -2.0), -58, -14],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := Library.ROUTES
const ID := "second_class_survival"
const TABLE := "res://assets/media/blueprints/survival_table.svg"
const CLASSES := ["first", "second", "third"]
const GROUPS := ["women", "men", "boys", "girls"]
## The table "Numbers Saved" in the British inquiry's report, as printed: [saved, aboard].
const INQUIRY := {
	"first": {"women": [140, 144], "men": [57, 175], "boys": [5, 5], "girls": [1, 1], "total": [203, 325]},
	"second": {"women": [80, 93], "men": [14, 168], "boys": [11, 11], "girls": [13, 13], "total": [118, 285]},
	"third": {"women": [76, 165], "men": [75, 462], "boys": [13, 48], "girls": [14, 31], "total": [178, 706]},
	"all": {"total": [499, 1316]},
}


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). `space` is null on deck.
## For each new story, call Story.check_story() and Story.check_marker().
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	_check_totals(suite)
	await Story.check_story(suite, main, ID)
	await Story.check_marker(suite, main, space, ID + "_marker", LOCATION, Vector3(7.1, 0.05, -2.0), ROUTES, ID)


## Reads the figures from the published table and adds them up again.
func _check_totals(suite: SceneTree) -> void:
	var drawing := FileAccess.get_file_as_string(TABLE)
	var shown := {}
	var shares := {}
	var find := RegEx.create_from_string("<text id=\"(\\w+?)_(\\w+)\"[^>]*>([^<]*)</text>")
	for m in find.search_all(drawing):
		var row := m.get_string(1)
		var column := m.get_string(2)
		if column.ends_with("_share"):
			shares[row + "/" + column.trim_suffix("_share")] = m.get_string(3)
		else:
			var parts := m.get_string(3).replace(",", "").split(" of ")
			shown[row + "/" + column] = Vector2i(int(parts[0]), int(parts[1]))
	suite._assert(shown.size() == 20 and shares.size() == 20, "The survival table shows 20 figures, each with its share")
	if shown.size() != 20 or shares.size() != 20:
		return

	var wrong := []
	for row: String in INQUIRY:
		for column: String in INQUIRY[row]:
			if shown[row + "/" + column] != Vector2i(INQUIRY[row][column][0], INQUIRY[row][column][1]):
				wrong.append(row + "/" + column)
	suite._assert(wrong.is_empty(), "Every figure matches the British inquiry's table %s" % [wrong])
	for row: String in CLASSES + ["all"]:
		var sum := Vector2i.ZERO
		for column: String in GROUPS:
			sum += shown[row + "/" + column]
		suite._assert(sum == shown[row + "/total"], "Survival row \"%s\" adds up to %d of %d" % [row, sum.x, sum.y])
	for column: String in GROUPS + ["total"]:
		var sum := Vector2i.ZERO
		for row: String in CLASSES:
			sum += shown[row + "/" + column]
		suite._assert(sum == shown["all/" + column], "Survival column \"%s\" adds up to %d of %d" % [column, sum.x, sum.y])
	var off := shown.keys().filter(func(k: String) -> bool: return shares[k] != _share(shown[k]))
	suite._assert(off.is_empty(), "Every share is worked out from its figures %s" % [off])

	# The story, its chart and their descriptions must use the same numbers.
	var fact: Dictionary = suite.root.get_node("FactDatabase").get_fact(ID)
	var chart := FileAccess.get_file_as_string("res://assets/media/blueprints/survival_chart.svg")
	var second: Array = [shown["second/women"], shown["second/men"], shown["second/boys"] + shown["second/girls"]]
	suite._assert(second.all(func(v: Vector2i) -> bool: return fact["headline_stat"].contains("%d of %d" % [v.x, v.y])), "The headline has the table's second-class figures")
	var missing := []
	for row: String in CLASSES:
		var total: Vector2i = shown[row + "/total"]
		if not fact["body"].contains("%d of %d in %s (%s)" % [total.x, total.y, row, _share(total)]) or not fact["blueprint_alt"].contains("%d of %d" % [total.x, total.y]):
			missing.append(row + "/total")
		var children: Vector2i = shown[row + "/boys"] + shown[row + "/girls"]
		for v: Vector2i in [shown[row + "/women"], shown[row + "/men"], children]:
			if not chart.contains(">%d of %d<" % [v.x, v.y]) or not chart.contains(">%s<" % _share(v)) or not fact["archival_alt"].contains(_share(v)):
				missing.append("%s %s" % [row, v])
		for group: String in ["women", "men"]:
			if not fact["body"].contains(_share(shown[row + "/" + group])):
				missing.append("%s/%s share" % [row, group])
	var third: Vector2i = shown["third/boys"] + shown["third/girls"]
	suite._assert(missing.is_empty() and fact["body"].contains("499 of 1,316") and fact["body"].contains("%d of %d in third" % [third.x, third.y]),
		"The story, chart and descriptions repeat the table's figures %s" % [missing])
	suite._assert(fact["evidence_note"].contains("British inquiry") and fact["evidence_note"].contains("Other counts differ"), "The story names its table and says that other counts differ")


static func _share(v: Vector2i) -> String:
	return "%d%%" % roundi(100.0 * v.x / v.y)


func capture(tool: SceneTree, main: Node, space: Node3D, time: String) -> void:
	await preload("res://tests/m3/grand_staircase.gd").capture_stories(tool, main, space, time, [ID])
