class_name MerchantScreen
extends OverlayScreen

## The Merchant (design-docs/the-merchant.md): wares for Coin, upgrades for
## Favour, and the place where the hand is swapped. Prices live in RunState and
## are placeholders. Items the doc lists but doesn't define yet are shown locked.

signal buy_die_pressed(die_name: String)
signal extend_hand_pressed
signal hand_toggled(index: int)
signal leave_pressed

const LOCKED_COLOR := Color(0.35, 0.35, 0.35)

var _wallet: Label
var _die_buttons: Dictionary = {}   # die name -> Button
var _hand_btn: Button
var _hand_title: Label
var _hand_box: HFlowContainer

func _ready() -> void:
	var box := _build_column(Color(0.02, 0, 0.04, 0.97), 12, 760.0)

	box.add_child(UIStyle.label("THE MERCHANT", 36, UIStyle.FAVOUR))
	box.add_child(UIStyle.label("\"Mind the coat. Look at what's inside it.\"", 16, UIStyle.DIM))
	_wallet = UIStyle.label("", 22, UIStyle.TEXT)
	box.add_child(_wallet)
	box.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	box.add_child(cols)
	var wares := _add_column(cols, "WARES  (Coin)", UIStyle.GOLD)
	for die_name: String in RunState.DIE_PRICES:
		var btn := UIStyle.button("", UIStyle.GOLD, Vector2(200, 40))
		btn.pressed.connect(func() -> void: buy_die_pressed.emit(die_name))
		wares.add_child(btn)
		_die_buttons[die_name] = btn
	wares.add_child(_locked("Special dice"))
	wares.add_child(_locked("Dice fragments"))

	var upgrades := _add_column(cols, "UPGRADES  (Favour)", UIStyle.FAVOUR)
	_hand_btn = UIStyle.button("", UIStyle.FAVOUR, Vector2(200, 40))
	_hand_btn.pressed.connect(func() -> void: extend_hand_pressed.emit())
	upgrades.add_child(_hand_btn)
	upgrades.add_child(_locked("Dice grinder"))
	upgrades.add_child(_locked("Face-swap device"))

	box.add_child(HSeparator.new())
	_hand_title = UIStyle.label("", 16, UIStyle.TEXT)
	box.add_child(_hand_title)
	_hand_box = HFlowContainer.new()
	_hand_box.alignment = FlowContainer.ALIGNMENT_CENTER
	_hand_box.add_theme_constant_override("h_separation", 8)
	_hand_box.add_theme_constant_override("v_separation", 8)
	box.add_child(_hand_box)

	var leave := UIStyle.button("LEAVE", UIStyle.GOOD, Vector2(200, 40))
	leave.pressed.connect(func() -> void: leave_pressed.emit())
	var wrap := CenterContainer.new()
	wrap.add_child(leave)
	box.add_child(wrap)

func _add_column(parent: Control, heading: String, color: Color) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(UIStyle.label(heading, 16, color))
	parent.add_child(col)
	return col

func _locked(text: String) -> Label:
	return UIStyle.label("%s  (not built yet)" % text, 14, LOCKED_COLOR)

func refresh(run: RunState) -> void:
	_wallet.text = "COIN %d     FAVOR %d" % [run.coin, run.favor]
	for die_name: String in _die_buttons:
		var price: int = RunState.DIE_PRICES[die_name]
		_die_buttons[die_name].text = "%s  -  %d Coin" % [die_name, price]
		_die_buttons[die_name].disabled = run.coin < price

	if run.can_extend_hand():
		_hand_btn.text = "Bigger hand (+1)  -  %d Favour" % run.hand_upgrade_price()
		_hand_btn.disabled = run.favor < run.hand_upgrade_price()
	else:
		_hand_btn.text = "Bigger hand  -  maxed"
		_hand_btn.disabled = true

	_hand_title.text = "YOUR HAND  %d / %d   (click a die to swap it in or out)" % [run.hand.size(), run.hand_size]
	# Removed immediately (not just queue_free'd) so a second refresh in the
	# same frame never sees the old buttons alongside the new ones.
	for child in _hand_box.get_children():
		_hand_box.remove_child(child)
		child.queue_free()
	for i in range(run.library.size()):
		var btn := UIStyle.button(str(i + 1), UIStyle.GOLD if run.hand.has(i) else UIStyle.DIM, Vector2(44, 36))
		btn.tooltip_text = run.library[i]
		btn.pressed.connect(func() -> void: hand_toggled.emit(i))
		_hand_box.add_child(btn)
