extends SceneTree

## Makes the colour tables in assets/looks/, which ShipLook blends:
##   godot --headless --script res://tools/look/build_looks.gd
## A table is a strip of SIZE slices, blue from top to bottom, of what the screen should show
## for each colour it would have shown. Keep them subtle: exposure and light do the real work.

## As in ship_look.gd, which cannot be read from here because it needs the running game.
const SIZE := 33
const LOOKS: Array[String] = ["day", "night", "lamplight"]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/looks")
	for look: String in LOOKS:
		var strip := Image.create(SIZE, SIZE * SIZE, false, Image.FORMAT_RGBAH)
		for b in SIZE:
			for g in SIZE:
				for r in SIZE:
					var shown: Color
					if look == "lamplight":
						# Rooms: the engine reads the middle of cell i at (i + 0.5) / SIZE.
						shown = _lamplight(Color(r + 0.5, g + 0.5, b + 0.5) / SIZE)
						shown = Color(0.0 if r == 0 else shown.r, 0.0 if g == 0 else shown.g, 0.0 if b == 0 else shown.b)
					else:
						# Outdoors ShipLook.FIT has moved the colours to the middles of the cells.
						shown = call("_" + look, Color(r, g, b) / (SIZE - 1.0))
					strip.set_pixel(r, b * SIZE + g, Color(clampf(shown.r, 0, 1), clampf(shown.g, 0, 1), clampf(shown.b, 0, 1)))
		var error := ResourceSaver.save(strip, "res://assets/looks/%s.res" % look, ResourceSaver.FLAG_COMPRESS)
		print(look, " ", error_string(error))
	quit()


static func _grey(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722


## `rich` in the middle tones, falling to `pale` in the brightest, as film does.
static func _saturate(c: Color, rich: float, pale: float) -> Color:
	var grey := _grey(c)
	var amount := lerpf(rich, pale, smoothstep(0.62, 1.0, grey))
	return Color(grey, grey, grey).lerp(c, amount) if amount <= 1.0 else Color(grey + (c.r - grey) * amount, grey + (c.g - grey) * amount, grey + (c.b - grey) * amount)


## Adds a tint where a tone is strongest: near `centre`, nothing at black or white.
static func _tint(c: Color, tint: Vector3, centre: float) -> Color:
	var grey := _grey(c)
	var much := exp(-pow((grey - centre) / 0.22, 2.0)) * smoothstep(0.0, 0.08, grey)
	return Color(c.r + tint.x * much, c.g + tint.y * much, c.b + tint.z * much)


## Raises or lowers the middle and leaves black and white alone.
static func _gamma(c: Color, power: float) -> Color:
	return Color(pow(maxf(c.r, 0.0), power), pow(maxf(c.g, 0.0), power), pow(maxf(c.b, 0.0), power))


## A film curve: black and white stay where they are and are approached softly.
static func _contrast(c: Color, much: float) -> Color:
	return Color(lerpf(c.r, smoothstep(0.0, 1.0, c.r), much), lerpf(c.g, smoothstep(0.0, 1.0, c.g), much), lerpf(c.b, smoothstep(0.0, 1.0, c.b), much))


## Clear April sun: rich buff and brass, white paint that stays white, faintly cool shade.
static func _day(c: Color) -> Color:
	c = _contrast(_saturate(c, 1.13, 0.72), 0.16)
	return _tint(c, Vector3(-0.004, 0.0, 0.007), 0.22)


## Eyes in the dark lose weak colour first, so only the lamps keep theirs.
static func _night(c: Color) -> Color:
	var strongest := maxf(c.r, maxf(c.g, c.b))
	var cold := clampf((c.b - c.r) / maxf(strongest, 0.001), 0.0, 1.0)
	c = _saturate(c, lerpf(1.06, 0.62, cold), 0.85)
	return _gamma(c, 0.93)


## Lamplight indoors: warm but not orange, soft in the bright parts.
static func _lamplight(c: Color) -> Color:
	c = _saturate(c, 1.12, 0.88)
	return _tint(c, Vector3(0.004, 0.001, -0.003), 0.35)
