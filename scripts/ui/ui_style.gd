class_name UIStyle
extends RefCounted

## Shared look for the prototype's line-art UI: one place for the palette and
## for building labels and outline buttons, instead of each screen repeating it.

const TEXT := Color(0.9, 0.9, 0.85)
const MUTED := Color(0.6, 0.6, 0.6)
const DIM := Color(0.5, 0.5, 0.5)
const GOOD := Color(0.35, 0.95, 0.55)
const GOLD := Color(0.92, 0.78, 0.35)
const FAVOUR := Color(0.72, 0.52, 0.92)
const DANGER := Color(1.0, 0.3, 0.3)

static func label(text: String, font_size: int, color: Color, centered := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

static func button(text: String, color: Color, min_size := Vector2(190, 44), font_size := 16) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	style_button(btn, color, font_size)
	return btn

static func style_button(btn: Button, color: Color, font_size := 16) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = color
	normal.set_border_width_all(2)
	var hover := normal.duplicate()
	hover.bg_color = Color(color, 0.18)
	var disabled := normal.duplicate()
	disabled.border_color = Color(color, 0.25)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", normal)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", color)
	btn.add_theme_color_override("font_pressed_color", color)
	btn.add_theme_color_override("font_disabled_color", Color(color, 0.4))
	btn.add_theme_font_size_override("font_size", font_size)

## A horizontal expander, used to push the next control to the far edge of a row.
static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c
