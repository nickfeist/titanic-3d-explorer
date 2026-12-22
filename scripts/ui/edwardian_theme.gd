class_name EdwardianTheme
extends RefCounted

## Shared Edwardian Navy, Parchment, and Brushed Brass UI styling helpers.

const COL_NAVY := Color(0.055, 0.090, 0.149, 0.94)
const COL_NAVY_DEEP := Color(0.035, 0.062, 0.110, 0.96)
const COL_PARCHMENT := Color(0.957, 0.925, 0.847, 1.0)
const COL_INK := Color(0.11, 0.14, 0.20, 1.0)
const COL_BRASS := Color(0.784, 0.635, 0.322, 1.0)
const COL_BRASS_DIM := Color(0.58, 0.47, 0.24, 0.85)
const COL_MUTED := Color(0.74, 0.78, 0.84, 1.0)
const COL_CRIMSON := Color(0.68, 0.20, 0.18, 1.0)


static func make_panel_style(bg: Color = COL_NAVY, border: Color = COL_BRASS, radius: int = 8, border_w: int = 2, pad: int = 18) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 12
	return sb


static func style_button(btn: Button, primary: bool = false) -> void:
	var bg := Color(0.72, 0.56, 0.25, 1.0) if primary else Color(0.10, 0.16, 0.26, 0.95)
	var bg_h := Color(0.84, 0.67, 0.33, 1.0) if primary else Color(0.16, 0.24, 0.38, 0.98)
	var fg := Color(0.06, 0.09, 0.15, 1.0) if primary else COL_PARCHMENT
	var sb := make_panel_style(bg, COL_BRASS, 6, 1, 10)
	sb.shadow_size = 0
	var sbh := make_panel_style(bg_h, COL_PARCHMENT, 6, 1, 10)
	sbh.shadow_size = 0
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sbh)
	btn.add_theme_stylebox_override("pressed", sbh)
	btn.add_theme_stylebox_override("focus", sbh)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_focus_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)


static func scaled_font(base_size: int) -> int:
	var sc := float(GameState.get_setting("text_scale", 1.0))
	return clampi(int(round(float(base_size) * sc)), 12, 38)
