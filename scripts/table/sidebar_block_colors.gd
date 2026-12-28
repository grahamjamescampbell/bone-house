class_name SidebarBlockColors
extends Resource

## The four colours of one block in the sidebar (see SidebarTheme): the panel's
## fill and border, the small label, and the main text or value.

@export var fill := UIStyle.PANEL_FILL
@export var border := UIStyle.PANEL_BORDER
@export var label := UIStyle.MUTED   # (the Coin and Favor blocks show a symbol instead of a label, so ignore it)
@export var value := UIStyle.TEXT

## A block in the default fill and label colours, with its own border and value colours.
static func make(border_color: Color, value_color: Color) -> SidebarBlockColors:
	var colors := SidebarBlockColors.new()
	colors.border = border_color
	colors.value = value_color
	return colors
