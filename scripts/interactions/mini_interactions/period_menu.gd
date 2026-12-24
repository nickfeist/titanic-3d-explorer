extends MiniInteraction

## Three menu cards dated 14 April 1912, set in modern type, with a comparison and what is
## known of the café's own food. A folder on the table holds them. The pages are on screen.
## None of the three cards is this café's, and every page says so.

## The page, the way it is shown, or the enlarged item changed.
signal menu_changed

const TRANSCRIPT_KEY := KEY_T
const COVER_OPEN := deg_to_rad(172.0)
const COVER_SECONDS := 0.5

## Dining rooms: The Shipbuilder, 1911. The cards themselves name no room.
const NOT_CAFE := "Not from this café."
const ROOM_NOTE := "The card names no room. We matched it to its class."

## The words of each card, line by line. ["head", text], ["row", item, item...], ["note", text]
## or ["fine", text]. The cards set most lines in small capitals: here, capitals and small
## letters. Spelling and stops are the cards' own. Words in [square brackets] are ours.
const CARDS := {
	"first": {
		"title": "First-class luncheon",
		"class": "First class (not printed on the card)",
		"meal": "Luncheon",
		"room": "First-class dining saloon, D-Deck",
		"sources": ["menu_first_luncheon_1912", "menu_first_luncheon_dublin", "christies_first_luncheon"],
		"left_out": "Left out: White Star's flag and emblem.",
		"lines": [
			["note", "R.M.S. “TITANIC.”"],
			["note", "April 14, 1912."],
			["head", "LUNCHEON."],
			["row", "Consommé Fermier", "Cockie Leekie"],
			["row", "Fillets of Brill"],
			["row", "Egg à l'Argenteuil"],
			["row", "Chicken à la Maryland"],
			["row", "Corned Beef, Vegetables, Dumplings"],
			["head", "FROM THE GRILL."],
			["row", "Grilled Mutton Chops"],
			["row", "Mashed, Fried & Baked Jacket Potatoes"],
			["row", "Custard Pudding"],
			["row", "Apple Meringue", "Pastry"],
			["head", "BUFFET."],
			["row", "Salmon Mayonnaise", "Potted Shrimps"],
			["row", "Norwegian Anchovies", "Soused Herrings"],
			["row", "Plain & Smoked Sardines"],
			["row", "Roast Beef"],
			["row", "Round of Spiced Beef"],
			["row", "Veal & Ham Pie"],
			["row", "Virginia & Cumberland Ham"],
			["row", "Bologna Sausage", "Brawn"],
			["row", "Galantine of Chicken"],
			["row", "Corned Ox Tongue"],
			["row", "Lettuce", "Beetroot", "Tomatoes"],
			["head", "CHEESE."],
			["row", "Cheshire, Stilton, Gorgonzola, Edam,"],
			["row", "Camembert, Roquefort, St. Ivel."],
			["row", "Cheddar"],
			["fine", "Iced draught Munich Lager Beer 3d. & 6d. a Tankard."],
		],
	},
	"second": {
		"title": "Second-class dinner",
		"class": "Second class",
		"meal": "Dinner",
		"room": "Second-class dining saloon, D-Deck",
		"sources": ["menu_second_dinner_1912", "menu_second_dinner_rmg"],
		"left_out": "Left out: a picture of the ship. The line above it is cut off in the photograph we read.",
		"lines": [
			["note", "Triple Screw Steamer “Titanic.”"],
			["note", "2nd. Class"],
			["note", "April 14, 1912."],
			["head", "DINNER."],
			["row", "Consommé Tapioca"],
			["row", "Baked Haddock, Sharp Sauce"],
			["row", "Curried Chicken & Rice"],
			["row", "Spring Lamb, Mint Sauce"],
			["row", "Roast Turkey, Cranberry Sauce"],
			["row", "Green Peas", "Purée Turnips"],
			["row", "Boiled Rice"],
			["row", "Boiled & Roast Potatoes"],
			["row", "Plum Pudding"],
			["row", "Wine Jelly", "Cocoanut Sandwich"],
			["row", "American Ice Cream"],
			["row", "Nuts Assorted"],
			["row", "Fresh Fruit"],
			["row", "Cheese", "Biscuits"],
			["row", "Coffee"],
		],
	},
	"third": {
		"title": "Third class, the whole day",
		"class": "Third class",
		"meal": "Breakfast, dinner, tea and supper",
		"room": "Third-class dining saloon, F-Deck",
		"sources": ["menu_third_1912"],
		"left_out": "Left out: a picture of the ship. No stop shows after the R in the photograph we read.",
		"lines": [
			["note", "WHITE STAR LINE."],
			["note", "R M.S. “TITANIC.”"],
			["note", "April 14, 1912."],
			["note", "THIRD CLASS."],
			["head", "BREAKFAST."],
			["row", "Oatmeal Porridge & Milk"],
			["row", "Smoked Herrings, Jacket Potatoes"],
			["row", "Ham & Eggs"],
			["row", "Fresh Bread & Butter"],
			["row", "Marmalade", "Swedish Bread"],
			["row", "Tea", "Coffee"],
			["head", "DINNER."],
			["row", "Rice Soup"],
			["row", "Fresh Bread", "Cabin Biscuits"],
			["row", "Roast Beef, Brown Gravy"],
			["row", "Sweet Corn", "Boiled Potatoes"],
			["row", "Plum Pudding, Sweet Sauce"],
			["row", "Fruit"],
			["head", "TEA."],
			["row", "Cold Meat"],
			["row", "Cheese", "Pickles"],
			["row", "Fresh Bread & Butter"],
			["row", "Stewed Figs & Rice"],
			["row", "Tea"],
			["head", "SUPPER."],
			["row", "Gruel", "Cabin Biscuits", "Cheese"],
			["fine", "Any complaint respecting the Food supplied, want of attention or incivility, should be at once reported to the Purser or Chief Steward. For purposes of identification, each Steward wears a numbered badge on the arm."],
		],
	},
}

## Our grouping of the cards' own words. Third class is its dinner only.
const COMPARE_COLUMNS := ["First-class luncheon", "Second-class dinner", "Third-class dinner"]
const COMPARE := [
	["Soup", ["Consommé Fermier", "Cockie Leekie"], ["Consommé Tapioca"], ["Rice Soup"]],
	["Fish", ["Fillets of Brill", "Salmon Mayonnaise", "Potted Shrimps", "Norwegian Anchovies", "Soused Herrings", "Plain & Smoked Sardines"], ["Baked Haddock, Sharp Sauce"], []],
	["Meat, poultry and egg", ["Egg à l'Argenteuil", "Chicken à la Maryland", "Corned Beef, Vegetables, Dumplings", "Grilled Mutton Chops", "Roast Beef", "Round of Spiced Beef", "Veal & Ham Pie",
		"Virginia & Cumberland Ham", "Bologna Sausage", "Brawn", "Galantine of Chicken", "Corned Ox Tongue"],
		["Curried Chicken & Rice", "Spring Lamb, Mint Sauce", "Roast Turkey, Cranberry Sauce"], ["Roast Beef, Brown Gravy"]],
	["Vegetables and rice", ["Mashed, Fried & Baked Jacket Potatoes", "Lettuce", "Beetroot", "Tomatoes"], ["Green Peas", "Purée Turnips", "Boiled Rice", "Boiled & Roast Potatoes"], ["Sweet Corn", "Boiled Potatoes"]],
	["Sweets", ["Custard Pudding", "Apple Meringue", "Pastry"], ["Plum Pudding", "Wine Jelly", "Cocoanut Sandwich", "American Ice Cream"], ["Plum Pudding, Sweet Sauce"]],
	["Fruit and nuts", [], ["Nuts Assorted", "Fresh Fruit"], ["Fruit"]],
	["Cheese, bread and biscuits", ["Cheshire, Stilton, Gorgonzola, Edam,", "Camembert, Roquefort, St. Ivel.", "Cheddar"], ["Cheese", "Biscuits"], ["Fresh Bread", "Cabin Biscuits"]],
	["Drinks", ["Iced draught Munich Lager Beer 3d. & 6d. a Tankard."], ["Coffee"], []],
]

const ABOUT := [
	["head", "Three menus from one Sunday"],
	["text", "These are modern copies of three menu cards dated Sunday, 14 April 1912. The ship struck the iceberg late that night."],
	["strong", "They are not this café's menus. They were for first, second and third class, and we take them to come from the three dining saloons listed beside this page."],
	["text", "The words, spelling and stops follow photographs of the cards. The type is modern. The cards set most dishes in small capitals, and we use ordinary letters."],
	["text", "We read photographs of two copies of the first-class card, and of one copy of each of the others. Every word of the dishes could be read."],
	["text", "The last page tells what is known of the café's own food."],
]
const CAFE := [
	["head", "What was served in this café?"],
	["strong", "We have not found a menu for this room that we could read."],
	["text", "The Shipbuilder of 1912, as quoted by a modern website, says that lunches and dinners could be served here on the same terms as in the restaurant next door."],
	["text", "A modern account adds that the restaurant's staff cooked and served, and that meals cost extra. It names no source."],
	["text", "Christie's sold a card for 14 April 1912 with a picture of the café on its cover, and catalogued it as the café's. First-class passenger Adolphe Saalfeld had kept it. The catalogue page lists no dishes."],
	["text", "The same modern website repeats news reports that named some: oysters, salmon, roast duckling, sirloin of beef and chocolate and vanilla eclairs. We have not seen the card, so we do not copy it here."],
	["text", "We found no price for a meal in the café aboard Titanic."],
]

## In order. A page is a card, or "about", "compare" or "cafe".
const PAGES := ["about", "first", "second", "third", "compare", "cafe"]
const PAGE_NAMES := ["About", "First class", "Second class", "Third class", "Compare", "This café"]
const PAGE_STATUS := [
	"Modern copies of three menus. They are not this café's.",
	"First-class luncheon, 14 April 1912",
	"Second-class dinner, 14 April 1912",
	"Third-class meals, 14 April 1912",
	"One luncheon beside two dinners, 14 April 1912",
	"What is known of this café's own food",
]

var page := 0
var transcript := false
var item := ""
## The panel, which scrolls its own page.
var panel: Control

var _cover: Node3D


func _ready() -> void:
	_build_folder()


# --- The activity ---

func _play() -> void:
	animate(_cover, ^"rotation:x", -COVER_OPEN, COVER_SECONDS)
	_show_state()


func _reset() -> void:
	page = 0
	transcript = false
	item = ""
	_cover.rotation.x = 0.0
	_show_state()


func _play_demo() -> void:
	animate(_cover, ^"rotation:x", -COVER_OPEN, COVER_SECONDS)
	var at := 3.0
	for i in range(1, PAGES.size()):
		after(at, _go_to.bind(i))
		if i == 1:
			after(at + 1.5, _enlarge.bind("Cockie Leekie"))
			after(at + 4.0, _set_transcript.bind(true))
			after(at + 6.5, _set_transcript.bind(false))
			at += 4.0
		at += 4.0
	after(at, finish_demo)


func handle_interaction_input(event: InputEvent) -> bool:
	if not event is InputEventKey or event.is_command_or_control_pressed() or event.alt_pressed:
		return false
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var lists_items := card() != {} and not transcript
	if code not in [KEY_LEFT, KEY_RIGHT, KEY_PAGEUP, KEY_PAGEDOWN, TRANSCRIPT_KEY] and (lists_items or code not in [KEY_UP, KEY_DOWN]):
		return false
	if not event.pressed:
		return true
	match code:
		KEY_PAGEUP, KEY_PAGEDOWN:
			panel.scroll_page(0.8 if code == KEY_PAGEDOWN else -0.8)
		KEY_UP, KEY_DOWN:
			panel.scroll_page(0.15 if code == KEY_DOWN else -0.15)
		_ when event.echo:
			pass
		KEY_LEFT, KEY_RIGHT:
			turn(1 if code == KEY_RIGHT else -1)
		TRANSCRIPT_KEY:
			toggle_transcript()
	return true


# --- What the visitor does. Each stops the demonstration. ---

func open_page(index: int) -> void:
	_take_over()
	_go_to(index)


func turn(step: int) -> void:
	open_page(clampi(page + step, 0, PAGES.size() - 1))


func toggle_transcript() -> void:
	_take_over()
	if card() != {}:
		_set_transcript(not transcript)


func enlarge(text: String) -> void:
	if text != item:
		_take_over()
		_enlarge(text)


## The card on show, or an empty dictionary on the other pages.
func card() -> Dictionary:
	return CARDS.get(PAGES[page], {})


## The whole card as plain lines.
static func transcript_of(id: String) -> String:
	var text := ""
	for line: Array in CARDS[id]["lines"]:
		if line[0] == "head":
			text += "\n"
		text += "   •   ".join(line.slice(1)) + "\n"
	return text.strip_edges()


func _take_over() -> void:
	if demo_running:
		stop_work()
		_cover.rotation.x = -COVER_OPEN


func _go_to(index: int) -> void:
	if index == page:
		return
	page = index
	item = ""
	play_sound("page_turn", "[Paper] A page turns.", -6.0, 1.5)
	_show_state()


func _set_transcript(on: bool) -> void:
	transcript = on
	item = ""
	_show_state()


func _enlarge(text: String) -> void:
	item = text
	menu_changed.emit()


func _show_state() -> void:
	set_status("Page %d of %d: %s" % [page + 1, PAGES.size(), PAGE_STATUS[page]])
	menu_changed.emit()


# --- The folder on the table ---

## Lies flat, with its top edge towards the sea. The cover turns about its left edge.
func _build_folder() -> void:
	var board := _material(Color(0.30, 0.05, 0.06), 0.6)
	var paper := _material(Color(0.86, 0.81, 0.70), 0.9)
	_sheet(self, Vector3(0, 0.0015, 0), Vector3(0.27, 0.003, 0.20), board)
	_sheet(self, Vector3(0, 0.0042, 0), Vector3(0.25, 0.002, 0.18), paper)
	_words(self, Vector3(0, 0.0055, 0), "MODERN COPIES\n\nFirst-class luncheon\nSecond-class dinner\nThird-class meals\n\n14 April 1912", Color(0.12, 0.10, 0.09), 15)
	_cover = Node3D.new()
	_cover.name = "Cover"
	_cover.position = Vector3(0, 0.0055, -0.10)
	add_child(_cover)
	_sheet(_cover, Vector3(0, 0.0015, 0.10), Vector3(0.27, 0.003, 0.20), board)
	_words(_cover, Vector3(0, 0.0034, 0.10), "THREE MENUS\n\nfrom the ship's\ndining saloons\n\nModern copies", Color(0.93, 0.80, 0.50), 20)


func _material(colour: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	return material


func _sheet(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	var sheet := MeshInstance3D.new()
	sheet.mesh = box
	sheet.position = at
	sheet.layers = 2
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sheet)


func _words(parent: Node3D, at: Vector3, text: String, colour: Color, height_mm: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = serif()
	label.font_size = 64
	label.pixel_size = height_mm * 0.001 / 64.0
	label.modulate = colour
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.layers = 2
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.transform = Transform3D(Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP), at)
	parent.add_child(label)


static func serif() -> Font:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif", "serif"])
	return font
