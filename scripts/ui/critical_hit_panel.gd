class_name CriticalHitPanel
extends PanelContainer

## The Critical Hit panel (design-docs/modifier-damage-critical-hit.txt): a small
## panel on the left of the table with three rows of three squares. The player
## banks sets of three Blades into the rows; once all three rows are full the
## title turns gold and the Critical Hit can be used. This is only the display
## and its two buttons; the rules live in TableController, which also places the
## panel (see TableController._add_side_panel).

signal bank_pressed
signal use_pressed

const GOLD_TITLE := Color(1.0, 0.82, 0.25)
const PLAIN_TITLE := Color(0.92, 0.92, 0.88)
const SLOT_SIZE := 36.0

var _title: Label
var _slots: Array[Panel] = []        # row-major, ROWS * SET_SIZE of them
var _bank_btn: Button
var _use_btn: Button
var _style: StyleBoxFlat
var _full := false
var _pulse_time := 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(210, 0)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0, 0, 0, 0.6)          # semi-transparent
	_style.border_color = Color(0.45, 0.45, 0.45)
	_style.set_border_width_all(2)
	_style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", _style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	_title = UIStyle.label("Critical Hit", 28, PLAIN_TITLE)
	box.add_child(_title)

	# Subtitle with a horizontal line either side.
	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 8)
	var left_line := HSeparator.new()
	left_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub.add_child(left_line)
	sub.add_child(UIStyle.label("Bank", 15, UIStyle.MUTED))
	var right_line := HSeparator.new()
	right_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub.add_child(right_line)
	box.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = RunState.CRIT_SET_SIZE
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(grid)
	for i in range(RunState.CRIT_ROWS * RunState.CRIT_SET_SIZE):
		var slot := _make_slot()
		grid.add_child(slot)
		_slots.append(slot)

	_bank_btn = UIStyle.button("BANK", UIStyle.GOOD, Vector2(0, 34), 15)
	_bank_btn.pressed.connect(func() -> void: bank_pressed.emit())
	box.add_child(_bank_btn)
	_use_btn = UIStyle.button("UNLEASH", UIStyle.GOLD, Vector2(0, 34), 15)
	_use_btn.pressed.connect(func() -> void: use_pressed.emit())
	box.add_child(_use_btn)

	set_rows(0)
	set_bank_enabled(false)
	set_use_enabled(false)

func _make_slot() -> Panel:
	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.04)
	sb.border_color = Color(0.7, 0.7, 0.7, 0.8)
	sb.set_border_width_all(2)
	slot.add_theme_stylebox_override("panel", sb)
	var icon := TextureRect.new()
	icon.texture = Sym.texture(Sym.Kind.BLADE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 3
	icon.offset_top = 3
	icon.offset_right = -3
	icon.offset_bottom = -3
	icon.visible = false
	slot.add_child(icon)
	return slot

## Shows `rows` full rows (0 to CRIT_ROWS), filled from the top.
func set_rows(rows: int) -> void:
	for i in range(_slots.size()):
		(_slots[i].get_child(0) as TextureRect).visible = i < rows * RunState.CRIT_SET_SIZE
	_full = rows >= RunState.CRIT_ROWS
	_title.add_theme_color_override("font_color", GOLD_TITLE if _full else PLAIN_TITLE)
	set_process(_full)
	if not _full:
		_style.border_color = Color(0.45, 0.45, 0.45)

func set_bank_enabled(enabled: bool) -> void:
	_bank_btn.disabled = not enabled

func set_use_enabled(enabled: bool) -> void:
	_use_btn.disabled = not enabled

## While all rows are full the panel's border pulses red.
func _process(delta: float) -> void:
	_pulse_time += delta
	var t := 0.5 + 0.5 * sin(_pulse_time * 5.0)
	_style.border_color = Color(0.45, 0.45, 0.45).lerp(Color(1.0, 0.2, 0.2), t)
