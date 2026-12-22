class_name BetPicker
extends PanelContainer

## The face picker for a bet-reroll: a small panel with one button per face the
## player could call. Each button shows the symbol and how many hits the
## rerolled dice are expected to land, so choosing is also a quick odds read.
## It only displays options and reports the choice; TableController builds the
## options (see TableController._bet_options) and does the rolling.
##
## Each option is {"kind": Sym.Kind, "dice": number of rerolled dice that carry
## the face, "expected": average hits, "chance": chance of at least one hit}.

signal face_chosen(kind: int)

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
	box.add_child(UIStyle.label("Call a face: only it scores, the other dice are duds.   (hits = average, % = chance of at least one)", 14, UIStyle.MUTED))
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
	var kind: int = option.kind
	var hittable: bool = option.dice > 0
	var text := "%s\n%.1f hits  ·  %d%%" % [Sym.display_name(kind), option.expected, roundi(option.chance * 100.0)]
	var btn := UIStyle.button(text, Sym.symbol_color(kind), Vector2(150, 64), 14)
	btn.icon = Sym.texture(kind)
	btn.add_theme_constant_override("icon_max_width", 30)
	btn.disabled = not hittable
	if not hittable:
		btn.tooltip_text = "None of the dice you're rerolling has this face."
	btn.pressed.connect(func() -> void: face_chosen.emit(kind))
	return btn
