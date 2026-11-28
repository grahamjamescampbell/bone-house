class_name OverlayScreen
extends Control

## Base for the full-screen panels drawn over the table (away screen, Merchant):
## a dimmed backdrop that swallows clicks, with a centred column to fill.

func _init() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()

## Builds the backdrop and returns the centred column the subclass fills.
func _build_column(dim_color: Color, separation: int, min_width := 0.0) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = dim_color
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	add_child(center)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", separation)
	column.custom_minimum_size = Vector2(min_width, 0)
	center.add_child(column)
	return column
