class_name CreditsPage
extends FolioSheet

## Whose work the ship is built on, set to be read. The photographs come from
## data/photographs.json. One step further stands the full list: every word of
## assets/ATTRIBUTION.md, and the licences that must be given whole.

const LIST := "res://assets/ATTRIBUTION.md"
## [heading, [[name, note], ...]]. Notes keep each licence line in full.
const CREDITS := [
	["The ship", [
		["KantLex", "3D-Titanic-Model, the outside of the ship. MIT License (Copyright © 2026 KantLex)."],
		["Jonathan About", "Titanic-4D, another model of the ship, which was tried and can still be used. MIT License (Copyright © 2026 Jonathan About)."],
		["robloxdoge479", "Cherub with Torch Lamp, from Sketchfab, made with Meshy. CC BY 4.0. Cut down for this game, with a new base and shaft: the bronze on the Grand Staircase."],
		["Made for this game", "The rest of the rooms, furniture, machinery, props, drawings and diagrams, in Blender 5.3.1."],
	]],
	["The people aboard", [
		["Data Collection AB, Joel Palmius and Jonas Hauquier", "Bodies from MPFB 2.0.18, released as CC0. Clothes, hair, tools and movements were made for this game. No face is modelled on a real person."],
	]],
	["Sky and timber", [
		["Greg Zaal and Jarod Guest", "The sky of earlier versions: Kloofendal 38d Partly Cloudy (Pure Sky), from Poly Haven, CC0."],
		["Dario Barresi, Dimitrios Savva and Rico Cilliers", "Dark Wood, from Poly Haven, CC0."],
	]],
	["The stars", [
		["Dorrit Hoffleit and Wayne H. Warren Jr.", "Yale Bright Star Catalogue, 5th Revised Edition (preliminary version). Astronomical Data Center, NSSDC/ADC, 1991. Public data."],
	]],
	["Sounds and music", [
		["Made for this game", "Every sound is synthesised. No recording is used."],
		["Henry Bishop, 1786 to 1855", "“Home, Sweet Home”, on the third-class piano. The notes follow I Hear America Singing, Boston, 1917, listed as public domain on Wikimedia Commons."],
	]],
	["Lettering", [
		["The Libre Caslon Display Authors", "Copyright 2012 The Libre Caslon Display Authors. SIL Open Font License 1.1."],
		["The Libre Caslon Text Project Authors", "Copyright 2020 The Libre Caslon Text Project Authors. SIL Open Font License 1.1."],
		["The Libre Franklin Project Authors", "Copyright 2020 The Libre Franklin Project Authors. SIL Open Font License 1.1."],
	]],
	["The engine", [
		["Godot Engine", "Copyright © 2014 to the present, Godot Engine contributors. Copyright © 2007 to 2014, Juan Linietsky, Ariel Manzur. MIT License."],
	]],
]

var back := KitItem.new("Back", "Return to the title.")
var full := KitItem.new("The full list")
var scroll: ScrollContainer:
	get:
		return _full.scroll if _full.visible else _short.scroll
var _short := FolioScroll.new()
var _full := FolioScroll.new()
var _title := KitText.new("Credits", KitType.DISPLAY)


func _init() -> void:
	super()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	fill(self, column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 44)
	column.add_child(top)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	for item: KitItem in [full, back]:
		item.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(item)
	column.add_child(KitRule.new())
	column.add_child(_short)
	column.add_child(_full)
	_full.visible = false
	full.pressed.connect(_show_full)
	back.pressed.connect(back_requested.emit)


## Opens on the readable credits, laid out the first time.
func open_credits() -> void:
	if _short.column.get_child_count() == 0:
		_fill_short()
	_full.visible = false
	_short.visible = true
	full.visible = true
	_title.text = "Credits"
	_short.to_top()
	turn_to(back, true)
	footer.show_hints([[["ui_up", "ui_down"], "Read on"], [["ui_left", "ui_right"], "Choose"], [["ui_accept"], "Select"], [["pause_cancel"], "Back"]])


## Out of the full list. False if the credits themselves are showing.
func leave_full() -> bool:
	if not _full.visible:
		return false
	_full.visible = false
	_short.visible = true
	full.visible = true
	_title.text = "Credits"
	KitMotion.arrive(_short)
	KitSound.paper()
	full.grab_focus()
	return true


func _show_full() -> void:
	if _full.column.get_child_count() == 0:
		_fill_full()
	_short.visible = false
	_full.visible = true
	full.visible = false
	_title.text = "Every source in full"
	_full.to_top()
	KitMotion.arrive(_full)
	KitSound.paper()
	back.grab_focus()


func _fill_short() -> void:
	_short.column.add_child(gap(26))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 90)
	_short.column.add_child(columns)
	var left := _column(columns)
	for part: Array in CREDITS:
		_heading(left, part[0])
		for credit: Array in part[1]:
			_credit(left, credit[0], [credit[1]])
	var right := _column(columns)
	_heading(right, "Photographs")
	var by := {}
	for photo in PhotoLibrary.all():
		if not by.has(photo["photographer"]):
			by[photo["photographer"]] = []
		by[photo["photographer"]].append(photo)
	for name_: String in by:
		var notes: Array = by[name_].map(func(p: Dictionary) -> String: return photo_line(p))
		_credit(right, name_, notes)


static func photo_line(photo: Dictionary) -> String:
	var ship: String = {"titanic": "Titanic", "olympic": "Olympic", "both": "Titanic and Olympic", "uncertain": "Ship uncertain"}.get(photo["ship"], "Not the ship")
	return "%s, %s. %s. %s" % [ship, FolioDates.written(str(photo["date"])), photo["archive"], photo["rights"]]


func _column(parent: Control) -> VBoxContainer:
	var made := VBoxContainer.new()
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.custom_minimum_size.x = (WIDE - 90.0) / 2.0
	made.add_theme_constant_override("separation", 0)
	parent.add_child(made)
	return made


func _heading(column: Control, words: String) -> void:
	if column.get_child_count() > 0:
		column.add_child(gap(26))
	column.add_child(FolioText.new(words, KitType.LABEL, "brass"))
	column.add_child(gap(8))


func _credit(column: Control, name_: String, notes: Array) -> void:
	column.add_child(FolioText.new(name_, KitType.ITEM))
	for note: String in notes:
		column.add_child(FolioText.new(note, KitType.READING, "quiet", true))
		column.add_child(gap(10))
	column.add_child(gap(10))


func _fill_full() -> void:
	_full.column.add_theme_constant_override("separation", 10)
	var entries := read_credits(FileAccess.get_file_as_string(LIST))
	entries.append([KitType.HEADING, "The MIT License"])
	entries.append([KitType.READING, "It covers the ship models by KantLex (Copyright © 2026 KantLex) and Jonathan About (Copyright © 2026 Jonathan About), and Godot Engine."])
	for paragraph in Engine.get_license_text().split("\n\n"):
		entries.append([KitType.READING, paragraph.replace("\n", " ").strip_edges()])
	for entry: Array in entries:
		if entry[0] == KitType.HEADING:
			_full.column.add_child(gap(22))
		var small: bool = entry[0] == KitType.READING
		var words := FolioText.new(entry[1], entry[0], "brass" if entry[0] == KitType.LABEL else "text", small)
		if small:
			# Lines of a comfortable length, not as wide as the sheet.
			words.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			words.ready.connect(func() -> void: words.custom_minimum_size.x = 1080.0)
			GameState.settings_changed.connect(func() -> void: words.set_deferred(&"custom_minimum_size", Vector2(1080.0, 0.0)))
		_full.column.add_child(words)


## [style, words] for each heading and paragraph, without checksums and code marks.
static func read_credits(source: String) -> Array:
	var link := RegEx.create_from_string("\\[([^\\]]+)\\]\\([^)]*\\)")
	var hash_ := RegEx.create_from_string("[`(]*[0-9a-f]{40,64}[`)]*")
	var number := RegEx.create_from_string("^[0-9]+\\. ")
	var entries := []
	for raw in source.split("\n"):
		var line := raw.strip_edges()
		if line == "" or line.begins_with("---") or line.begins_with("|--") or line.begins_with("| --") or line.begins_with("# "):
			continue
		if hash_.search(line) != null and not line.begins_with("|") or line.contains("Checksum"):
			continue
		line = link.sub(hash_.sub(line, "", true), "$1", true).replace("**", "").replace("`", "")
		if line.begins_with("### "):
			entries.append([KitType.LABEL, number.sub(line.trim_prefix("### "), "")])
		elif line.begins_with("## "):
			entries.append([KitType.HEADING, line.trim_prefix("## ")])
		elif line.begins_with("|"):
			var cells := Array(line.split("|")).map(func(c: String) -> String: return c.strip_edges()).filter(func(c: String) -> bool: return c != "")
			entries.append([KitType.READING, ". ".join(cells)])
		else:
			entries.append([KitType.READING, line.trim_prefix("- ")])
	return entries


func _input(event: InputEvent) -> void:
	super(event)
	if not is_visible_in_tree():
		return
	if (_full if _full.visible else _short).read_on(event):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left", true) or event.is_action_pressed("ui_right", true):
		step_along(content, 1 if event.is_action("ui_right") else -1)
		get_viewport().set_input_as_handled()
