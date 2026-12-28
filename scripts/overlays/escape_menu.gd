class_name EscapeMenu
extends Control

## The pop-up that Escape opens over the table: Resume, Leave the table, and Quit to Main
## Menu. The last two ask "Are you sure?" first, in a second pop-up in the same place. This
## only asks and reports; TableController decides what leaving or quitting does.
## Escape closes the menu (or backs out of a question). While it is open the whole game is
## paused (dice, timers, animations); it keeps running itself (process_mode ALWAYS).

signal leave_table_confirmed
signal quit_to_menu_confirmed

const LEAVE_QUESTION := "This will end your current sit with no refund. Are you sure?"
const QUIT_QUESTION := "This will end your current run. Are you sure?"
const BUTTON_SIZE := Vector2(300, 58)
const BUTTON_FONT := 24

var _menu_panel: PanelContainer
var _leave_button: Button
var _confirm: ConfirmPopup
var _on_yes: Signal

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # nothing behind it can be clicked

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_menu_panel = PanelContainer.new()
	_menu_panel.add_theme_stylebox_override("panel", UIStyle.popup_style())
	center.add_child(_menu_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	_menu_panel.add_child(column)

	_add_button(column, "RESUME", UIStyle.BUTTON_BLUE, close)
	_leave_button = _add_button(column, "LEAVE THE TABLE", UIStyle.BUTTON_ORANGE, _ask.bind(LEAVE_QUESTION, leave_table_confirmed))
	_add_button(column, "QUIT TO MAIN MENU", UIStyle.BUTTON_RED, _ask.bind(QUIT_QUESTION, quit_to_menu_confirmed))

	_confirm = ConfirmPopup.new()
	_confirm.confirmed.connect(_on_confirmed)
	_confirm.cancelled.connect(_show_menu)
	center.add_child(_confirm)

## Shows the menu. `can_leave` is false when there is no table to leave (the player is
## already away from it), which greys out Leave the table.
func open(can_leave: bool) -> void:
	_leave_button.disabled = not can_leave
	_show_menu()
	show()
	get_tree().paused = true

func close() -> void:
	hide()
	if is_inside_tree():
		get_tree().paused = false

## Never leave the game frozen if the menu goes away while open.
func _exit_tree() -> void:
	if visible and get_tree() != null:
		get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _confirm.visible:
		_show_menu()
	else:
		close()

func _add_button(parent: Control, text: String, color: Color, on_pressed: Callable) -> Button:
	var btn := UIStyle.button(text, color, BUTTON_SIZE, BUTTON_FONT)
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)
	return btn

func _show_menu() -> void:
	_confirm.hide()
	_menu_panel.show()

func _ask(question: String, answer: Signal) -> void:
	_on_yes = answer
	_menu_panel.hide()
	_confirm.ask(question)

func _on_confirmed() -> void:
	close()
	_on_yes.emit()
