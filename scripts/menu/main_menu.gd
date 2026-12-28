class_name MainMenu
extends Control

## The title screen: dice rolling in the background, the game's name near the top, and
## the four menu buttons in a row, in a dark box in the bottom third of the screen.
## Play goes to the table; Dice Bag opens a placeholder pop-up; Options does
## nothing yet; Quit exits the game.

const TITLE_FONT := preload("res://assets/fonts/Quicksand-Bold.ttf")
## The table is read from disk in the background while the title screen is up, so
## pressing Play has nothing to wait for.
const TABLE_SCENE := "res://scenes/table.tscn"

const TITLE_SIZE := 128
const TITLE_TOP := 40
const PLAY_COLOR := UIStyle.BUTTON_GREEN
const DICE_BAG_COLOR := UIStyle.BUTTON_BLUE
const QUIT_COLOR := UIStyle.BUTTON_RED
const OPTIONS_COLOR := UIStyle.BUTTON_ORANGE

## Play and Dice Bag are the big buttons; Options and Quit are a little shorter,
## with smaller text.
const BIG_BUTTON := Vector2(203, 63)
const BIG_FONT := 26
const SMALL_BUTTON := Vector2(158, 48)
const SMALL_FONT := 20

## The box round the buttons: how far it stands off them, and the gap between buttons.
const BOX_PADDING := 10
const BUTTON_GAP := 12
const BOX_COLOR := Color(0.16, 0.16, 0.17)

## Set before the menu is added to the tree. True keeps the background dice from
## throwing until `backdrop.begin()` is called (the splash screen does this).
var hold_dice := false
var backdrop: DiceBackdrop

var _dice_bag_popup: NoticePopup
var _table_scene: PackedScene

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ResourceLoader.load_threaded_request(TABLE_SCENE)
	anchor_right = 1.0
	anchor_bottom = 1.0

	var bg := ColorRect.new()
	bg.color = UIStyle.TITLE_BACKGROUND
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	backdrop = DiceBackdrop.new()
	backdrop.hold_start = hold_dice
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_top", TITLE_TOP)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var title := UIStyle.label("BONE HOUSE", TITLE_SIZE, UIStyle.TITLE_BLUE)
	title.add_theme_font_override("font", TITLE_FONT)
	vbox.add_child(title)
	vbox.add_child(UIStyle.label("you don't leave the table until the house says so", 20, UIStyle.MUTED))

	# The buttons: one row, centred across the screen and down the bottom third, in a
	# rounded dark grey box.
	var bottom_third := Control.new()
	bottom_third.anchor_top = 2.0 / 3.0
	bottom_third.anchor_right = 1.0
	bottom_third.anchor_bottom = 1.0
	bottom_third.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_third)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_third.add_child(center)

	var box := PanelContainer.new()
	var box_style := StyleBoxFlat.new()
	box_style.bg_color = BOX_COLOR
	box_style.set_corner_radius_all(24)
	box_style.set_content_margin_all(BOX_PADDING)
	box.add_theme_stylebox_override("panel", box_style)
	center.add_child(box)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", BUTTON_GAP)
	box.add_child(row)

	_add_button(row, "PLAY", PLAY_COLOR, BIG_BUTTON, BIG_FONT, _on_play_pressed)
	_add_button(row, "OPTIONS", OPTIONS_COLOR, SMALL_BUTTON, SMALL_FONT, _on_options_pressed)
	_add_button(row, "QUIT", QUIT_COLOR, SMALL_BUTTON, SMALL_FONT, _on_quit_pressed)
	_add_button(row, "DICE BAG", DICE_BAG_COLOR, BIG_BUTTON, BIG_FONT, _on_dice_bag_pressed)

	_dice_bag_popup = NoticePopup.new("This will be where you review all your dice and manage your hand.")
	add_child(_dice_bag_popup)

func _add_button(parent: Control, text: String, color: Color, button_size: Vector2, font_size: int, on_pressed: Callable) -> void:
	var btn := UIStyle.button(text, color, button_size, font_size)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER   # the shorter buttons sit in the middle of the row
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)

func _on_play_pressed() -> void:
	get_tree().change_scene_to_packed(table_scene())

## The table scene, read in the background since _ready(). Normally it is already loaded;
## if not, this waits for it.
func table_scene() -> PackedScene:
	if _table_scene == null:
		_table_scene = ResourceLoader.load_threaded_get(TABLE_SCENE) as PackedScene
	return _table_scene

func _on_dice_bag_pressed() -> void:
	_dice_bag_popup.open()

## Options has nothing behind it yet.
func _on_options_pressed() -> void:
	pass

func _on_quit_pressed() -> void:
	get_tree().quit()
