class_name Sidebar
extends PanelContainer

## The left-hand column of the table: the ROLL / BET / STICK buttons, and the Skulls, Coin and Favor counters, each in its own panel.
## It only displays things and reports button presses; TableController owns the
## rules and feeds it numbers (set_coin, set_favor).
##
## The panel colours come from a SidebarTheme: call apply_theme() with a different one
## (a new floor, a boss table) and every panel and label is recoloured. The buttons are not
## part of the theme: they use the game-wide button look and colours (see UIStyle.button).

signal roll_pressed
signal bet_pressed
signal stick_pressed

const GAP := 10
const COUNTER_ICON_SIZE := 36
## Counting up: seconds per point, and the longest a count-up may take.
const COUNT_STEP := 0.03
const COUNT_MAX_TIME := 1.2
const HIGHLIGHT_BRIGHT := Color(1.6, 1.6, 1.6)   # a button pulses between this and normal

var roll_button: Button
var bet_button: Button
var stick_button: Button
## The value labels of the Coin and Favor panels (the clash flies dice to them).
var coin_value: Label
var favor_value: Label

var _buttons_panel: PanelContainer
var _skull_panel: PanelContainer
var _skull_title: Label
## Where skulled dice land (see SkullTracker).
var skull_tracker: SkullTracker
var _coin_panel: PanelContainer
var _favor_panel: PanelContainer
var _bottom_slot: VBoxContainer
var _theme_data: SidebarTheme
var _coin_target := 0
var _coin_shown := 0
var _coin_tween: Tween
var _favor_target := 0
var _favor_shown := 0
var _favor_tween: Tween
var _highlighted: Button
var _highlight_tween: Tween

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", GAP)
	margin.add_child(column)

	_buttons_panel = _make_panel(column)
	var button_column := VBoxContainer.new()
	button_column.add_theme_constant_override("separation", 10)
	_buttons_panel.get_child(0).add_child(button_column)
	roll_button = _add_button(button_column, "ROLL", UIStyle.BUTTON_GREEN, roll_pressed)
	bet_button = _add_button(button_column, "BET", UIStyle.BUTTON_BLUE, bet_pressed)
	stick_button = _add_button(button_column, "STICK", UIStyle.BUTTON_ORANGE, stick_pressed)

	_skull_panel = _make_panel(column)
	var skull_column := VBoxContainer.new()
	skull_column.add_theme_constant_override("separation", 6)
	_skull_panel.get_child(0).add_child(skull_column)
	_skull_title = UIStyle.label("SKULLS", 16, UIStyle.MUTED, false)
	skull_column.add_child(_skull_title)
	skull_tracker = SkullTracker.new()
	skull_column.add_child(skull_tracker)

	# Coin and Favor share a line, each with the symbol that appears on the dice.
	var currency_row := HBoxContainer.new()
	currency_row.add_theme_constant_override("separation", GAP)
	column.add_child(currency_row)
	_coin_panel = _make_panel(currency_row)
	coin_value = _make_counter(_coin_panel, Face.Kind.COIN)
	_favor_panel = _make_panel(currency_row)
	favor_value = _make_counter(_favor_panel, Face.Kind.FAVOR)

	# Whatever is left of the column's height is a gap, then the bottom slot (see
	# add_to_bottom): the developer switches live there in debug builds.
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)
	_bottom_slot = VBoxContainer.new()
	_bottom_slot.add_theme_constant_override("separation", GAP)
	column.add_child(_bottom_slot)

	apply_theme(SidebarTheme.new())

## Makes `button` pulse to draw the eye (the tutorial uses this), or stops any pulse
## when `button` is null. Asking for the button already pulsing changes nothing.
func set_highlight(button: Button) -> void:
	if button == _highlighted:
		return
	if _highlight_tween:
		_highlight_tween.kill()
	if _highlighted:
		_highlighted.modulate = Color.WHITE
	_highlighted = button
	if button == null:
		return
	_highlight_tween = create_tween().set_loops()
	_highlight_tween.tween_property(button, "modulate", HIGHLIGHT_BRIGHT, 0.5).set_trans(Tween.TRANS_SINE)
	_highlight_tween.tween_property(button, "modulate", Color.WHITE, 0.5).set_trans(Tween.TRANS_SINE)

## Puts `panel` at the bottom of the sidebar, below everything else, stretched to its width.
func add_to_bottom(panel: Control) -> void:
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom_slot.add_child(panel)

# ------------------------------------------------------------------ display --

## Coin and Favor count up one at a time when they go up (about COUNT_STEP seconds per
## point, never more than COUNT_MAX_TIME in all) and snap when they go down.
func set_coin(amount: int) -> void:
	if amount == _coin_target:
		return
	_coin_tween = _count_to(coin_value, _coin_shown, amount, _coin_tween, func(n: int) -> void: _coin_shown = n)
	_coin_target = amount

func set_favor(amount: int) -> void:
	if amount == _favor_target:
		return
	_favor_tween = _count_to(favor_value, _favor_shown, amount, _favor_tween, func(n: int) -> void: _favor_shown = n)
	_favor_target = amount

func _count_to(label: Label, from: int, to: int, running: Tween, remember: Callable) -> Tween:
	if running != null and running.is_valid():
		running.kill()
	if to <= from:
		label.text = str(to)
		remember.call(to)
		return null
	var tween := create_tween()
	tween.tween_method(func(n: float) -> void:
		var shown := roundi(n)
		label.text = str(shown)
		remember.call(shown)
	, float(from), float(to), minf(float(to - from) * COUNT_STEP, COUNT_MAX_TIME))
	return tween

# ------------------------------------------------------------------- theme --

## Recolours the whole sidebar from `colors`. Safe to call at any time.
func apply_theme(colors: SidebarTheme) -> void:
	_theme_data = colors
	add_theme_stylebox_override("panel", _box(colors.background_fill, colors.background_edge, 3, 12))

	_style_block(_buttons_panel, colors.buttons_block)

	_style_block(_skull_panel, colors.skulls)
	_skull_title.add_theme_color_override("font_color", colors.skulls.label)
	_style_block(_coin_panel, colors.coin)
	coin_value.add_theme_color_override("font_color", colors.coin.value)
	_style_block(_favor_panel, colors.favor)
	favor_value.add_theme_color_override("font_color", colors.favor.value)
	skull_tracker.apply_colors(colors.skulls.border, colors.skulls.value)

# ----------------------------------------------------------------- building --

## A panel with room inside; its first child is the margin that holds the content.
func _make_panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)
	parent.add_child(panel)
	return panel

## A counter: the die symbol for `face` on the left, the number on the right.
func _make_counter(panel: PanelContainer, face: int) -> Label:
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.get_child(0).add_child(row)
	var icon := TextureRect.new()
	icon.texture = Face.texture(face)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(COUNTER_ICON_SIZE, COUNTER_ICON_SIZE)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	row.add_child(UIStyle.spacer())
	var value := UIStyle.label("0", 30, UIStyle.TEXT, false)
	row.add_child(value)
	return value

func _add_button(parent: Control, text: String, color: Color, signal_to_emit: Signal) -> Button:
	var btn := UIStyle.button(text, color, Vector2(0, 48), 20)
	btn.pressed.connect(func() -> void: signal_to_emit.emit())
	parent.add_child(btn)
	return btn

func _style_block(panel: PanelContainer, colors: SidebarBlockColors) -> void:
	panel.add_theme_stylebox_override("panel", _box(colors.fill, colors.border, 2, 8))

func _box(fill: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style
