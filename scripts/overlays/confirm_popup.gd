class_name ConfirmPopup
extends PanelContainer

## A question with two answers: a message, a Yes button (blue) and a Go back button
## (green). It is a panel, not a whole screen: the Escape menu shows it in place of its own
## buttons. It only reports the answer; the caller decides what Yes does.

signal confirmed
signal cancelled

const BUTTON_SIZE := Vector2(200, 56)

var _message: Label

func _init() -> void:
	visible = false
	add_theme_stylebox_override("panel", UIStyle.popup_style())

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 28)
	add_child(column)

	_message = UIStyle.label("", 22, UIStyle.TEXT)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(460, 0)
	column.add_child(_message)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)

	var yes := UIStyle.button("YES", UIStyle.BUTTON_BLUE, BUTTON_SIZE, 24)
	yes.pressed.connect(func() -> void: confirmed.emit())
	row.add_child(yes)
	var back := UIStyle.button("GO BACK", UIStyle.BUTTON_GREEN, BUTTON_SIZE, 24)
	back.pressed.connect(func() -> void: cancelled.emit())
	row.add_child(back)

## Shows the panel with this question.
func ask(question: String) -> void:
	_message.text = question
	show()
