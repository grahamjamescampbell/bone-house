class_name BetPicker
extends PanelContainer

## The face picker for a bet-reroll: a small panel with one button per face the
## player could call. Each button shows the face as it is drawn on the dice.
## It only displays options and reports the choice; TableController builds the
## options (see TableController._bet_options) and does the rolling.
##
## Each option is {"face": Face.Kind, "dice": number of rerolled dice that carry
## the face, ...}; only "face" and "dice" are used here (the odds go unshown).

signal face_chosen(face: int)

## The dark tile behind each face button.
const TILE_FILL := Color(0.07, 0.07, 0.09)

var _row: HBoxContainer

func _init() -> void:
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.88)
	style.border_color = UIStyle.GOLD
	style.set_border_width_all(2)
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	box.add_child(UIStyle.label("Call a face: only it scores, the other dice are duds.", 14, UIStyle.MUTED))
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 10)
	box.add_child(_row)

## Rebuilds the buttons for `options` (see the class comment).
func present(options: Array[Dictionary]) -> void:
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	for option in options:
		_row.add_child(_make_button(option))
	reset_size()

func _make_button(option: Dictionary) -> Button:
	var face: int = option.face
	var hittable: bool = option.dice > 0
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(60, 60)
	btn.tooltip_text = Face.display_name(face) if hittable else "None of the dice you're rerolling has this face."
	btn.disabled = not hittable
	# A dark tile with the shared button look (shadow, white border under the cursor,
	# sinking when pressed); the die itself, below, is the picture on it.
	var tile := TILE_FILL
	UIStyle.set_button_states(btn, tile, tile.lerp(Face.color_of(face), 0.25), tile.darkened(0.3), tile.darkened(0.4),
		tile, 0, tile.darkened(0.4))

	var view := DieFaceView.new(face, 56)
	view.position = (btn.custom_minimum_size - view.custom_minimum_size) * 0.5
	view.modulate.a = 1.0 if hittable else 0.3
	btn.add_child(view)
	# The die sinks with its tile.
	var rest := view.position
	btn.button_down.connect(func() -> void: view.position = rest + Vector2(0, UIStyle.BUTTON_DROP))
	btn.button_up.connect(func() -> void: view.position = rest)
	btn.pressed.connect(func() -> void: face_chosen.emit(face))
	return btn
