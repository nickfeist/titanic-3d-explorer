class_name KitNudge
extends StyleBoxEmpty

## Moves the words of a Label or Button 8 px and brightens them when chosen.

var amount := 0.0


func step(control: Control, chosen: bool, delta: float, color_names: Array) -> void:
	amount = KitMotion.approach(amount, 1.0 if chosen else 0.0, delta)
	var tint := Kit.color(control, "quiet").lerp(Kit.color(control, "text"), amount)
	if control.get_theme_color(color_names[0]) == tint:
		return
	content_margin_left = 0.0 if KitMotion.reduced() else Kit.NUDGE * amount
	content_margin_right = Kit.NUDGE - content_margin_left
	for name: String in color_names:
		control.add_theme_color_override(name, tint)
