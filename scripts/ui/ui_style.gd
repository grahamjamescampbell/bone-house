class_name UIStyle
extends RefCounted

## The shared look of the UI: one place for the palette and for building labels, buttons and
## pop-up panels, instead of each screen repeating them.

const TEXT := Color(0.9, 0.9, 0.85)
const MUTED := Color(0.6, 0.6, 0.6)
const DIM := Color(0.5, 0.5, 0.5)
## The near-black fill of panels and boxes, and their grey border.
const PANEL_FILL := Color(0.03, 0.03, 0.04)
const PANEL_BORDER := Color(0.4, 0.4, 0.4)
## The glow on a die in the tray: kept, skulled (also the alert red used for skull
## highlights and the Critical Hit pulse), or a dud.
const MARK_KEPT := Color(0.2, 1.0, 0.4)
const ALERT_RED := Color(1.0, 0.15, 0.15)
const MARK_DUD := Color(0.25, 0.25, 0.3)
const GOOD := Color(0.35, 0.95, 0.55)
const GOLD := Color(0.92, 0.78, 0.35)
const FAVOR := Color(0.72, 0.52, 0.92)
const DANGER := Color(1.0, 0.3, 0.3)
## The background of the splash and title screens.
const TITLE_BACKGROUND := Color("#293B3F")
## The game title on the main screen: electric blue.
const TITLE_BLUE := Color("#1FB6FF")

## The filled menu buttons' colours: Play and Go back, Dice Bag, Options, Quit.
const BUTTON_GREEN := Color("#3E946D")
const BUTTON_BLUE := Color("#0055A0")
const BUTTON_ORANGE := Color("#EE9000")
const BUTTON_RED := Color("#F64539")
## Neutral: a button that is switched off or not chosen (e.g. a die not in your hand).
const BUTTON_GREY := Color("#5B6168")
## The one font every button label uses.
const BUTTON_FONT: Font = preload("res://assets/fonts/Quicksand-SemiBold.ttf")

## How rounded buttons are, how far their drop shadow sits below them (a pressed button sinks
## by the same amount, onto where the shadow was), and the border shown under the cursor.
const BUTTON_RADIUS := 8
const BUTTON_DROP := 4
const BUTTON_HIGHLIGHT := Color.WHITE
const BUTTON_HIGHLIGHT_WIDTH := 3
const BUTTON_SHADOW := Color(0, 0, 0, 0.55)

static func label(text: String, font_size: int, color: Color, centered := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## THE button. Every button in the game is built here, so they all share one look:
## rounded corners, drop shadow, white border under the cursor, sinking when pressed, one
## font, and one of the BUTTON_* colours for its fill (green, blue, orange, red; grey for
## neutral). Text is white; under the cursor the fill lightens and a white border shows;
## pressed, it sinks and loses its shadow.
static func button(text: String, fill: Color, min_size := Vector2(190, 44), font_size := 16, radius := BUTTON_RADIUS) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.add_theme_font_override("font", BUTTON_FONT)
	btn.add_theme_font_size_override("font_size", font_size)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(color_name, Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
	set_button_states(btn, fill, fill.lightened(0.12), fill.darkened(0.2), fill.darkened(0.5),
		fill, 0, fill.darkened(0.5), radius)
	return btn

## Gives `btn` the shared button look in every state (see BUTTON_*): drop shadow under it;
## a white border while the cursor is on it; and while pressed, no shadow and the button
## (box and text) shifted down BUTTON_DROP pixels, as if pushed in. `edge` is the border
## colour (width `edge_width`, 0 for none) when idle.
static func set_button_states(btn: Button, normal_fill: Color, hover_fill: Color, pressed_fill: Color, disabled_fill: Color, edge: Color, edge_width: int, disabled_edge: Color, radius := BUTTON_RADIUS) -> void:
	btn.add_theme_stylebox_override("normal", _button_box(normal_fill, edge, edge_width, radius, true, false))
	btn.add_theme_stylebox_override("hover", _button_box(hover_fill, BUTTON_HIGHLIGHT, BUTTON_HIGHLIGHT_WIDTH, radius, true, false))
	var pressed := _button_box(pressed_fill, BUTTON_HIGHLIGHT, BUTTON_HIGHLIGHT_WIDTH, radius, false, true)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", pressed)
	btn.add_theme_stylebox_override("disabled", _button_box(disabled_fill, disabled_edge, edge_width, radius, false, false))
	# No separate focus outline: the white border follows the cursor, and a clicked button
	# would otherwise keep a stray outline after the cursor moves on.
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

static func _button_box(fill: Color, edge: Color, edge_width: int, radius: int, shadow: bool, sunk: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	if edge_width > 0:
		box.border_color = edge
		box.set_border_width_all(edge_width)
	# The text sits a little lower when pressed. The margins always add up to the same, so
	# the button never changes size.
	box.content_margin_left = 0
	box.content_margin_right = 0
	box.content_margin_top = float(BUTTON_DROP) * (2.0 if sunk else 1.0)
	box.content_margin_bottom = 0.0 if sunk else float(BUTTON_DROP)
	if sunk:
		box.expand_margin_top = -BUTTON_DROP
		box.expand_margin_bottom = BUTTON_DROP
	if shadow:
		box.shadow_color = BUTTON_SHADOW
		box.shadow_size = 3
		box.shadow_offset = Vector2(0, BUTTON_DROP)
	return box

## The look of a pop-up panel (the Escape menu, its confirmations, the Dice Bag notice).
static func popup_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.09, 0.11)
	style.border_color = Color(0.62, 0.5, 0.2)
	style.set_border_width_all(3)
	style.set_corner_radius_all(16)
	style.set_content_margin_all(32)
	return style

## A horizontal expander, used to push the next control to the far edge of a row.
static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c
