class_name MerchantScreen
extends Control

## The Merchant (design-docs/the-merchant.md): wares for Coin, upgrades for
## Favour, and the place where the hand is swapped. Prices live in RunState and
## are placeholders. Items the doc lists but doesn't define yet are shown locked.

signal buy_die_pressed
signal extend_hand_pressed
signal hand_toggled(index: int)
signal leave_pressed

const PURPLE := Color(0.72, 0.52, 0.92)
const GOLD := Color(0.92, 0.78, 0.35)
const GREY := Color(0.5, 0.5, 0.5)

var wallet_label: Label
var die_btn: Button
var hand_btn: Button
var hand_title: Label
var hand_box: HFlowContainer

func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0, 0.04, 0.97)
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(760, 0)
	center.add_child(box)

	box.add_child(_label("THE MERCHANT", 36, PURPLE))
	box.add_child(_label("\"Mind the coat. Look at what's inside it.\"", 16, GREY))
	wallet_label = _label("", 22, Color(0.9, 0.9, 0.85))
	box.add_child(wallet_label)
	box.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	box.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)

	left.add_child(_label("WARES  (Coin)", 16, GOLD))
	die_btn = _button("", GOLD)
	die_btn.pressed.connect(func() -> void: buy_die_pressed.emit())
	left.add_child(die_btn)
	left.add_child(_locked("Special dice"))
	left.add_child(_locked("Dice fragments"))

	right.add_child(_label("UPGRADES  (Favour)", 16, PURPLE))
	hand_btn = _button("", PURPLE)
	hand_btn.pressed.connect(func() -> void: extend_hand_pressed.emit())
	right.add_child(hand_btn)
	right.add_child(_locked("Dice grinder"))
	right.add_child(_locked("Face-swap device"))

	box.add_child(HSeparator.new())
	hand_title = _label("", 16, Color(0.9, 0.9, 0.85))
	box.add_child(hand_title)
	hand_box = HFlowContainer.new()
	hand_box.alignment = FlowContainer.ALIGNMENT_CENTER
	hand_box.add_theme_constant_override("h_separation", 8)
	hand_box.add_theme_constant_override("v_separation", 8)
	box.add_child(hand_box)

	var leave := _button("LEAVE", Color(0.35, 0.95, 0.55))
	leave.pressed.connect(func() -> void: leave_pressed.emit())
	var wrap := CenterContainer.new()
	wrap.add_child(leave)
	box.add_child(wrap)
	hide()

func refresh(run: RunState, coin: int, favor: int) -> void:
	wallet_label.text = "COIN %d     FAVOR %d" % [coin, favor]
	die_btn.text = "Standard die  -  %d Coin" % RunState.DIE_PRICE
	die_btn.disabled = coin < RunState.DIE_PRICE
	if run.can_extend_hand():
		hand_btn.text = "Bigger hand (+1)  -  %d Favour" % run.hand_upgrade_price()
		hand_btn.disabled = favor < run.hand_upgrade_price()
	else:
		hand_btn.text = "Bigger hand  -  maxed"
		hand_btn.disabled = true
	hand_title.text = "YOUR HAND  %d / %d   (click a die to swap it in or out)" % [run.hand.size(), run.hand_size]
	for c in hand_box.get_children():
		c.queue_free()
	for i in range(run.library.size()):
		var in_hand := run.hand.has(i)
		var b := _button("%d" % (i + 1), GOLD if in_hand else GREY)
		b.custom_minimum_size = Vector2(44, 36)
		b.tooltip_text = run.library[i]
		var idx := i
		b.pressed.connect(func() -> void: hand_toggled.emit(idx))
		hand_box.add_child(b)

func _locked(text: String) -> Label:
	return _label("%s  (not built yet)" % text, 14, Color(0.35, 0.35, 0.35))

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
	btn.custom_minimum_size = Vector2(200, 40)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = color
	normal.set_border_width_all(2)
	var hover := normal.duplicate()
	hover.bg_color = Color(color.r, color.g, color.b, 0.15)
	var disabled := normal.duplicate()
	disabled.border_color = Color(color.r, color.g, color.b, 0.3)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", color)
	btn.add_theme_color_override("font_disabled_color", Color(color.r, color.g, color.b, 0.4))
	return btn
