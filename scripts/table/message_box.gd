class_name MessageBox
extends PanelContainer

## The status message ("Your move. Roll the bones.", "BUST...") in a panel under the
## playing field. It only shows text; TableController decides what to say. Coloured
## from the `message` block of a SidebarTheme, like the sidebar panels.

const HEIGHT := 72.0

var label: Label

func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)
	label = UIStyle.label("", 18, UIStyle.TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	margin.add_child(label)
	apply_theme(SidebarTheme.new())

func set_text(text: String) -> void:
	label.text = text

func apply_theme(colors: SidebarTheme) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = colors.message.fill
	style.border_color = colors.message.border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	add_theme_stylebox_override("panel", style)
	label.add_theme_color_override("font_color", colors.message.value)
