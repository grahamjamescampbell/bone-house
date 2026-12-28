class_name MerchantScreen
extends OverlayScreen

## The Merchant (design-docs/the-merchant.md). Its stock comes from the
## MerchantCatalog: wares (dice and materials) on the left, upgrades and
## modifiers on the right, built from whatever items exist. It also holds the
## hand-swap row, since swapping dice in and out of the hand is done here. The
## screen only shows things and reports clicks; buying is the run's job.

signal item_pressed(item: MerchantItem)
signal hand_toggled(index: int)
signal leave_pressed

const LOCKED_COLOR := Color(0.35, 0.35, 0.35)

var _wallet: Label
var _materials: Label
var _buttons: Dictionary = {}   # MerchantItem -> Button
var _hand_title: Label
var _hand_box: HFlowContainer

func _ready() -> void:
	var box := _build_column(Color(0.02, 0, 0.04, 0.97), 12, 760.0)

	box.add_child(UIStyle.label("THE MERCHANT", 36, UIStyle.FAVOR))
	box.add_child(UIStyle.label("\"Mind the coat. Look at what's inside it.\"", 16, UIStyle.DIM))
	_wallet = UIStyle.label("", 22, UIStyle.TEXT)
	box.add_child(_wallet)
	_materials = UIStyle.label("", 14, UIStyle.MUTED)
	box.add_child(_materials)
	box.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	box.add_child(cols)
	var wares := _add_column(cols, "WARES", UIStyle.GOLD)
	var upgrades := _add_column(cols, "UPGRADES", UIStyle.FAVOR)
	for item in MerchantCatalog.items():
		_add_item(wares if item.is_ware() else upgrades, item)

	box.add_child(HSeparator.new())
	_hand_title = UIStyle.label("", 16, UIStyle.TEXT)
	box.add_child(_hand_title)
	_hand_box = HFlowContainer.new()
	_hand_box.alignment = FlowContainer.ALIGNMENT_CENTER
	_hand_box.add_theme_constant_override("h_separation", 8)
	_hand_box.add_theme_constant_override("v_separation", 8)
	box.add_child(_hand_box)

	var leave := UIStyle.button("LEAVE", UIStyle.BUTTON_GREEN, Vector2(200, 40))
	leave.pressed.connect(func() -> void: leave_pressed.emit())
	var centered := CenterContainer.new()
	centered.add_child(leave)
	box.add_child(centered)

func _add_column(parent: Control, heading: String, color: Color) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(UIStyle.label(heading, 16, color))
	parent.add_child(col)
	return col

## Items that aren't available yet are listed as a dim "not built yet" line.
func _add_item(column: Control, item: MerchantItem) -> void:
	if not item.available:
		column.add_child(UIStyle.label("%s  (not built yet)" % item.display_name, 14, LOCKED_COLOR))
		return
	var color := UIStyle.BUTTON_ORANGE if item.currency == MerchantItem.Currency.COIN else UIStyle.BUTTON_BLUE
	var btn := UIStyle.button("", color, Vector2(200, 40))
	btn.tooltip_text = item.description
	btn.pressed.connect(func() -> void: item_pressed.emit(item))
	column.add_child(btn)
	_buttons[item] = btn

func refresh(run: RunState) -> void:
	_wallet.text = "COIN %d     FAVOR %d" % [run.coin, run.favor]
	_materials.visible = not run.materials.is_empty()
	var parts := PackedStringArray()
	for material_id in run.materials:
		parts.append("%s %d" % [material_id, run.materials[material_id]])
	_materials.text = "Materials:  " + "   ".join(parts)

	for item: MerchantItem in _buttons:
		var btn: Button = _buttons[item]
		btn.text = item.button_text(run)
		btn.disabled = not run.can_buy(item)

	_hand_title.text = "YOUR HAND  %d / %d   (click a die to swap it in or out)" % [run.hand.size(), run.hand_size]
	# Removed immediately (not just queue_free'd) so a second refresh in the
	# same frame never sees the old buttons alongside the new ones.
	for child in _hand_box.get_children():
		_hand_box.remove_child(child)
		child.queue_free()
	for i in range(run.library.size()):
		var btn := UIStyle.button(str(i + 1), UIStyle.BUTTON_GREEN if run.hand.has(i) else UIStyle.BUTTON_GREY, Vector2(44, 36))
		btn.tooltip_text = run.library[i].display_name
		btn.pressed.connect(func() -> void: hand_toggled.emit(i))
		_hand_box.add_child(btn)
