class_name Splash
extends Control

## The first screen of the game: a studio card ("presents") on the title background colour. While it is up,
## the title screen is built and its background dice are drawn once off-screen, so the
## one-off start-up costs (building the dice's collision shape, the graphics driver
## compiling shaders) land here instead of in the first throw the player sees. When
## everything is ready, and the card has been up long enough to read, it fades to the
## title screen and the first dice throw comes in.

const STUDIO_NAME := "GrumJimGames"
const TAGLINE := "presents"
const STUDIO_SIZE := 72
const TAGLINE_SIZE := 28
const TITLE_FONT := preload("res://assets/fonts/Quicksand-Bold.ttf")

## The card stays up at least this long (seconds), longer if the title screen isn't
## ready yet. Any key or click skips the wait, but never the getting ready.
const MIN_HOLD := 2.0
const FADE_TIME := 0.7
## How many frames the throwaway table is drawn for, behind the card.
const TABLE_WARM_FRAMES := 4
const WARM_DICE := 5

const MENU_SCENE := "res://scenes/main_menu.tscn"

var _cover: Control
var _skip := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_right = 1.0
	anchor_bottom = 1.0

	_cover = _build_cover()
	add_child(_cover)
	_run()

func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
		_skip = true

func _build_cover() -> Control:
	var cover := Control.new()
	cover.anchor_right = 1.0
	cover.anchor_bottom = 1.0
	cover.mouse_filter = Control.MOUSE_FILTER_STOP   # nothing under the card can be clicked

	var backdrop := ColorRect.new()
	backdrop.color = UIStyle.TITLE_BACKGROUND
	backdrop.anchor_right = 1.0
	backdrop.anchor_bottom = 1.0
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(box)

	var studio := UIStyle.label(STUDIO_NAME, STUDIO_SIZE, UIStyle.GOLD)
	studio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(studio)
	var tag := UIStyle.label(TAGLINE, TAGLINE_SIZE, UIStyle.MUTED)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tag)
	return cover

func _run() -> void:
	# Get the card on screen first: the build below stalls the game for a moment, and
	# the card should already be showing (and still) while it does.
	await get_tree().process_frame
	await get_tree().process_frame
	var shown_at := Time.get_ticks_msec()

	var menu: MainMenu = load(MENU_SCENE).instantiate()
	menu.hold_dice = true
	add_child(menu)
	move_child(menu, 0)   # under the card

	var backdrop := menu.backdrop
	if not backdrop.is_warmed_up:
		await backdrop.warmed_up

	# Then the table itself: build one, behind the card, and let it be drawn for a few
	# frames (its panels, text, the 3D tray, and a set of dice). The first time anything
	# is drawn costs a noticeable hitch; this makes it the card's hitch, not the table's.
	#
	# This copy is then KEPT, hidden and switched off, rather than thrown away. The
	# graphics card's compiled shaders (the felt, the rail, the dice) are deleted as soon as
	# the last material using them is freed, so a thrown-away copy would only have made the
	# real table compile them all again, right when it first appears.
	var table: Control = menu.table_scene().instantiate()
	table.name = "WarmTable"
	add_child(table)
	move_child(table, 1)   # above the title screen, still under the card
	var warm_dice: Array[DieDef] = []
	for i in range(WARM_DICE):
		warm_dice.append(DieDef.standard())
	await table.tray.warm_up(warm_dice, TABLE_WARM_FRAMES, true)
	await get_tree().process_frame
	table.reparent(get_tree().root)   # outlives this scene, so it is still here after Play
	table.visible = false
	table.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	await get_tree().process_frame

	while not _skip and (Time.get_ticks_msec() - shown_at) < int(MIN_HOLD * 1000.0):
		await get_tree().process_frame

	backdrop.begin()
	var fade := create_tween()
	fade.tween_property(_cover, "modulate:a", 0.0, FADE_TIME)
	await fade.finished
	_cover.queue_free()
