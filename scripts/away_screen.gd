class_name AwayScreen
extends Control

## The away-from-the-table screen, shown after leaving a table (win or lose).
## The Merchant and the upgrade mechanic are not designed yet, so this only
## shows the player's wallet, debt and library, and offers a stand-in for the one
## thing coin is known to do: pay down the debt.

signal sit_pressed
signal pay_debt_pressed
signal restart_pressed
signal merchant_pressed

const GOLD := Color(0.92, 0.78, 0.35)
const GREEN := Color(0.35, 0.95, 0.55)
const RED := Color(1, 0.3, 0.3)

var title_label: Label
var lines_label: Label
var wallet_label: Label
var debt_label: Label
var library_label: Label
var next_label: Label
var pay_btn: Button
var sit_btn: Button
var restart_btn: Button
var merchant_btn: Button

func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.95)
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	add_child(center)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var heading := _label("AWAY FROM THE TABLE", 14, Color(0.6, 0.6, 0.6))
	box.add_child(heading)
	title_label = _label("", 40, GOLD)
	box.add_child(title_label)
	lines_label = _label("", 18, Color(0.9, 0.9, 0.85))
	lines_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	lines_label.custom_minimum_size = Vector2(560, 0)
	box.add_child(lines_label)
	box.add_child(HSeparator.new())
	wallet_label = _label("", 22, Color(0.9, 0.9, 0.85))
	box.add_child(wallet_label)
	debt_label = _label("", 18, RED)
	box.add_child(debt_label)
	library_label = _label("", 16, Color(0.6, 0.6, 0.6))
	box.add_child(library_label)
	box.add_child(HSeparator.new())
	next_label = _label("", 20, GREEN)
	box.add_child(next_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	merchant_btn = _button("THE MERCHANT", Color(0.72, 0.52, 0.92))
	merchant_btn.pressed.connect(func() -> void: merchant_pressed.emit())
	row.add_child(merchant_btn)
	pay_btn = _button("PAY DEBT", GOLD)
	pay_btn.pressed.connect(func() -> void: pay_debt_pressed.emit())
	row.add_child(pay_btn)
	sit_btn = _button("SIT AT THE TABLE", GREEN)
	sit_btn.pressed.connect(func() -> void: sit_pressed.emit())
	row.add_child(sit_btn)
	restart_btn = _button("RESTART RUN", RED)
	restart_btn.pressed.connect(func() -> void: restart_pressed.emit())
	row.add_child(restart_btn)

	hide()

func present(title: String, lines: Array, coin: int, favor: int, debt: int, library_count: int, hand_size: int, merchant_open: bool, next_text: String, can_sit: bool) -> void:
	title_label.text = title
	lines_label.text = "\n".join(PackedStringArray(lines))
	library_label.text = "Dice owned: %d   (hand: %d)" % [library_count, hand_size]
	next_label.text = next_text
	sit_btn.visible = can_sit
	merchant_btn.visible = merchant_open
	update_wallet(coin, favor, debt)
	show()

func update_wallet(coin: int, favor: int, debt: int) -> void:
	wallet_label.text = "COIN %d     FAVOR %d" % [coin, favor]
	debt_label.text = "DEBT OWED TO THE HOUSE: %d" % debt if debt > 0 else "DEBT PAID IN FULL"
	pay_btn.disabled = coin <= 0 or debt <= 0

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _button(text: String, color: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(190, 44)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = color
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(0)
	var hover := normal.duplicate()
	hover.bg_color = Color(color.r, color.g, color.b, 0.15)
	var disabled := normal.duplicate()
	disabled.border_color = Color(color.r, color.g, color.b, 0.25)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", color)
	btn.add_theme_color_override("font_disabled_color", Color(color.r, color.g, color.b, 0.35))
	return btn
