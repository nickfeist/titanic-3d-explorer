class_name Kit
extends RefCounted

## The numbers and colours every kit piece shares. See docs/milestone-4/UI_KIT.md.

const MARGIN := 128.0  ## From the edge of the screen to the type, at 1920 x 1080.
const GUTTER := 24.0
const NUDGE := 8.0     ## How far the chosen item moves.
const QUICK := 0.15    ## Brightening, small changes.
const STEP := 0.22     ## The focus rule, a new tab.
const PAGE := 0.30     ## A page opening.

const NAVY := Color(0.035, 0.062, 0.110)
const ART := "res://assets/ui/art/"

const ON_PICTURE := {
	"text": Color(0.965, 0.937, 0.867),
	"quiet": Color(0.875, 0.858, 0.812),
	"brass": Color(0.918, 0.776, 0.482),
	"hair": Color(0.965, 0.937, 0.867, 0.20),
}
const ON_PAPER := {
	"text": Color(0.095, 0.110, 0.155),
	"quiet": Color(0.270, 0.255, 0.235),
	"brass": Color(0.385, 0.232, 0.055),
	"hair": Color(0.095, 0.110, 0.155, 0.28),
}


static var _art: Dictionary = {}


## The colour `role` ("text", "quiet", "brass" or "hair") on the page that holds `node`.
static func color(node: Node, role: String) -> Color:
	var at := node
	while at != null:
		if at.has_meta(&"paper"): # A slip of paper on the display.
			return ON_PAPER[role]
		at = at.get_parent()
	var page := KitPage.of(node)
	return (ON_PAPER if page != null and page.kind == KitPage.Kind.PAPER else ON_PICTURE)[role]


static func text_scale() -> float:
	return clampf(float(GameState.get_setting("text_scale", 1.0)), 0.9, 1.3)


## WCAG contrast between two solid colours.
static func contrast(a: Color, b: Color) -> float:
	var la := a.srgb_to_linear().get_luminance() + 0.05
	var lb := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(la, lb) / minf(la, lb)


## Kept, because a texture that is only drawn is not held by anything else.
static func art(name: String) -> Texture2D:
	if not _art.has(name):
		_art[name] = load(ART + name + ".png")
	return _art[name]


## A line one screen pixel thick or a little more, set on whole pixels, so that it never
## thickens or drops out at sizes such as 1280 x 720.
static func hairline(item: Control, from_x: float, to_x: float, y: float, tint: Color, pixels: float = 1.0) -> void:
	var zoom := maxf(0.1, item.get_viewport().get_final_transform().get_scale().y)
	var top := floorf((item.global_position.y + y) * zoom) / zoom - item.global_position.y
	item.draw_rect(Rect2(from_x, top, to_x - from_x, maxf(1.0, roundf(pixels * zoom)) / zoom), tint)
