class_name KitType
extends RefCounted

## The named type styles. Nothing on a kit page sets a font or a size by hand.

enum {
	DISPLAY,  ## The title of a page. One to a page.
	HEADING,  ## A title inside a page, or the question of a confirm step.
	ITEM,     ## Things to choose: menu items, the names of settings, their values.
	READING,  ## Sentences. Keep lines to 55 to 75 characters (`measure()`).
	LABEL,    ## Small capitals: tabs, overlines, footer hints. A few words at most.
	KEY,      ## The letter on a key picture.
	NUMERAL,  ## Figures that change or line up in a column.
	TITLE,    ## The name of the game, on the title screen only. Large enough at any text size.
	STRAP,    ## The quiet line under it, widely spaced.
}

const FONTS := "res://assets/ui/fonts/"
## [font, size at 1080p, weight (0 if the font has one), letter spacing, capitals]
const STYLES := {
	DISPLAY: ["LibreCaslonDisplay-Regular", 104, 0, 0, false],
	HEADING: ["LibreCaslonDisplay-Regular", 54, 0, 0, false],
	ITEM: ["LibreCaslonText-Variable", 28, 400, 0, false],
	READING: ["LibreCaslonText-Variable", 23, 400, 0, false],
	LABEL: ["LibreFranklin-Variable", 19, 560, 3, true],
	KEY: ["LibreFranklin-Variable", 17, 600, 0, false],
	NUMERAL: ["LibreCaslonText-Variable", 26, 400, 1, false],
	TITLE: ["LibreCaslonDisplay-Regular", 236, 0, -3, false],
	STRAP: ["LibreCaslonText-Variable", 19, 400, 5, true],
}

static var _fonts: Dictionary = {}


static func font(style: int) -> Font:
	if not _fonts.has(style):
		var spec: Array = STYLES[style]
		var made := FontVariation.new()
		made.base_font = load(FONTS + spec[0] + ".ttf")
		if spec[2] > 0:
			made.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): spec[2]}
		made.spacing_glyph = spec[3]
		_fonts[style] = made
	return _fonts[style]


## In pixels of the 1920 x 1080 page, with the visitor's text size.
static func size(style: int) -> int:
	return roundi(STYLES[style][1] * (1.0 if style == TITLE else Kit.text_scale()))


static func shown(style: int, text: String) -> String:
	return text.to_upper() if STYLES[style][4] else text


static func width(style: int, text: String) -> float:
	return font(style).get_string_size(shown(style, text), HORIZONTAL_ALIGNMENT_LEFT, -1, size(style)).x


static func height(style: int) -> float:
	return font(style).get_height(size(style))


## The width of a paragraph of about 66 characters.
static func measure() -> float:
	return size(READING) * 0.5 * 66.0


## Puts one line on `item`, with its middle at `y`.
static func draw(item: CanvasItem, style: int, text: String, x: float, y: float, color: Color) -> void:
	var face := font(style)
	var px := size(style)
	var base := y + (face.get_ascent(px) - face.get_descent(px)) / 2.0
	item.draw_string(face, Vector2(x, base), shown(style, text), HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## Gives a Button or Label a style. KitText and the kit's buttons call it again when the text size changes.
static func apply(control: Control, style: int) -> void:
	control.add_theme_font_override("font", font(style))
	control.add_theme_font_size_override("font_size", size(style))
