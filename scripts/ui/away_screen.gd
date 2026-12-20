class_name AwayScreen
extends OverlayScreen

## The away-from-the-table screen, shown after leaving a table (win or lose):
## the player's wallet, debt and dice, and the way back to the Merchant or the
## table. Paying the debt is the one thing Coin is known to do besides buying.

signal sit_pressed
signal pay_debt_pressed
signal restart_pressed
signal merchant_pressed

var _title: Label
var _lines: Label
var _wallet: Label
var _debt: Label
var _library: Label
var _next: Label
var _pay_btn: Button
var _sit_btn: Button
var _merchant_btn: Button

func _ready() -> void:
	var box := _build_column(Color(0, 0, 0, 0.95), 14)

	box.add_child(UIStyle.label("AWAY FROM THE TABLE", 14, UIStyle.MUTED))
	_title = UIStyle.label("", 40, UIStyle.GOLD)
	box.add_child(_title)
	_lines = UIStyle.label("", 18, UIStyle.TEXT)
	_lines.autowrap_mode = TextServer.AUTOWRAP_WORD
	_lines.custom_minimum_size = Vector2(560, 0)
	box.add_child(_lines)
	box.add_child(HSeparator.new())
	_wallet = UIStyle.label("", 22, UIStyle.TEXT)
	box.add_child(_wallet)
	_debt = UIStyle.label("", 18, UIStyle.DANGER)
	box.add_child(_debt)
	_library = UIStyle.label("", 16, UIStyle.MUTED)
	box.add_child(_library)
	box.add_child(HSeparator.new())
	_next = UIStyle.label("", 20, UIStyle.GOOD)
	box.add_child(_next)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_merchant_btn = _add_button(row, "THE MERCHANT", UIStyle.FAVOUR, merchant_pressed)
	_pay_btn = _add_button(row, "PAY DEBT", UIStyle.GOLD, pay_debt_pressed)
	_sit_btn = _add_button(row, "SIT AT THE TABLE", UIStyle.GOOD, sit_pressed)
	_add_button(row, "RESTART RUN", UIStyle.DANGER, restart_pressed)

func _add_button(row: Control, text: String, color: Color, pressed_signal: Signal) -> Button:
	var btn := UIStyle.button(text, color)
	btn.pressed.connect(func() -> void: pressed_signal.emit())
	row.add_child(btn)
	return btn

func present(title: String, lines: Array[String], next_text: String, can_sit: bool, merchant_open: bool, sit_text := "SIT AT THE TABLE") -> void:
	_title.text = title
	_lines.text = "\n".join(PackedStringArray(lines))
	_next.text = next_text
	_sit_btn.visible = can_sit
	_sit_btn.text = sit_text
	_merchant_btn.visible = merchant_open
	show()

func update_wallet(coin: int, favor: int, debt: int) -> void:
	_wallet.text = "COIN %d     FAVOR %d" % [coin, favor]
	_debt.text = "DEBT OWED TO THE HOUSE: %d" % debt if debt > 0 else "DEBT PAID IN FULL"
	_pay_btn.disabled = coin <= 0 or debt <= 0

func update_library(library_count: int, hand_size: int) -> void:
	_library.text = "Dice owned: %d   (hand: %d)" % [library_count, hand_size]
