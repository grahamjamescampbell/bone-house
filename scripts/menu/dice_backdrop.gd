class_name DiceBackdrop
extends Control

## Dice rolling in the background of the title screen, for show: a real throw of the
## standard dice in a DiceTray (the same physics and dice as the table), from a
## random edge each time. The dice sit with whatever they landed on, fade away, and a
## fresh throw comes in. Nothing is resolved and nothing is clickable.

const DICE_COUNT := 5
## Seconds the dice stay on screen, results showing, before they fade.
const REST_TIME := 0.6
const FADE_TIME := 0.8
## A short pause on an empty screen before the next throw.
const GAP_TIME := 0.4

## Sent once the dice have been drawn off-screen for a few frames, so the first real
## throw won't stall.
signal warmed_up
## Sent when `begin()` has been called and the first throw is about to start.
signal released

## If true, the backdrop gets ready but waits for `begin()` before the first throw. The
## splash screen uses this to start the throws just as it fades away.
var hold_start := false
var is_warmed_up := false

var _tray: DiceTray
var _keys: Array[int] = []
var _running := true
var _released := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_right = 1.0
	anchor_bottom = 1.0

	_tray = DiceTray.new()
	_tray.rail_depth = 0.0                    # no rail for kept dice: the whole floor is used
	_tray.show_felt = false                   # just the dice, on the screen's own colour
	_tray.background_color = UIStyle.TITLE_BACKGROUND
	_tray.anchor_right = 1.0
	_tray.anchor_bottom = 1.0
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tray)

	for i in range(DICE_COUNT):
		_keys.append(i)
	_start()

func _exit_tree() -> void:
	_running = false

## Lets the first throw go (only needed if `hold_start` was set).
func begin() -> void:
	if _released:
		return
	_released = true
	released.emit()

func _start() -> void:
	# Almost invisible while the dice are warmed up (see the note on fading in _loop).
	_tray.modulate.a = 0.02
	var warm_defs: Array[DieDef] = []
	for i in range(DICE_COUNT):
		warm_defs.append(DieDef.standard())
	await _tray.warm_up(warm_defs)
	if not _running:
		return
	is_warmed_up = true
	warmed_up.emit()
	if not hold_start:
		_released = true
	elif not _released:
		await released
	if _running:
		_loop()

func _loop() -> void:
	while _running:
		var defs: Array[DieDef] = []
		for i in range(DICE_COUNT):
			defs.append(DieDef.standard())
		_tray.modulate.a = 1.0
		var side := randi() % 4   # a DiceTray.Side: left, right, top or bottom
		await _tray.roll(defs, _keys, side)
		if not _running:
			return
		await get_tree().create_timer(REST_TIME).timeout
		if not _running:
			return
		# Fade to just short of invisible, not to nothing: Godot doesn't draw anything that
		# is almost fully transparent (under about 0.007), and a tray that isn't drawn isn't
		# updated either, so it would still hold the old dice when it was shown again.
		var fade := create_tween()
		fade.tween_property(_tray, "modulate:a", 0.02, FADE_TIME)
		await fade.finished
		if not _running:
			return
		for key in _keys:
			_tray.set_die_visible(key, false)
		await get_tree().process_frame
		await get_tree().process_frame
		_tray.clear()
		await get_tree().create_timer(GAP_TIME).timeout
