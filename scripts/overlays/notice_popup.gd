class_name NoticePopup
extends Control

## A simple pop-up over the whole screen: a dimmed backdrop, a panel with a message
## and an OK button. Used as a stand-in for screens that don't exist yet. Blocks
## clicks on whatever is behind it until it is closed.

func _init(message: String = "") -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.popup_style())
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	panel.add_child(column)

	var text := UIStyle.label(message, 22, UIStyle.TEXT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(460, 0)
	column.add_child(text)

	var ok := UIStyle.button("OK", UIStyle.BUTTON_GREEN, Vector2(160, 52), 22)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(hide)
	column.add_child(ok)

## Shows the pop-up.
func open() -> void:
	show()
