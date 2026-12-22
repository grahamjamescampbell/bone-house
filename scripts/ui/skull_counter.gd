class_name SkullCounter
extends Control

## The player's skull tracker: one slot per skull before a bust, each showing
## the same skull picture the dice carry. A skull joins the tracker when the
## player throws it (add_skull), with a pop and a burst of shaking. From the
## first skull on, the skulls swell to 1.2x and back in a slow loop. Each extra
## skull makes them bigger, and from the second the whole counter shudders
## left and right. Only the look lives here; busting is decided by TableRules.
##
## Every effect is worked out from one running clock in _process, so nothing
## else on screen (tweens, refreshes) can cut it short. set_skulls() only
## matters when the count really changes.

const ICON_SIZE := 20.0
const SLOT_WIDTH := 34.0
const CAPTION_WIDTH := 56.0
const HEIGHT := 36.0

## Icon size at 1, 2 and 3 skulls.
const LEVEL_SCALE: Array[float] = [1.0, 1.25, 2.0]

const PULSE_PERIOD := 1.6      # seconds for one slow swell and return
const PULSE_GROWTH := 0.2      # swells to 1.2x
const POP_TIME := 0.32         # a new skull grows in over this long
const BURST_TIME := 0.45       # shaking after a skull is added
const BURST_AMPLITUDE := 7.0   # pixels left and right at the start of a burst
const SHUDDER_AMPLITUDE: Array[float] = [0.0, 0.0, 0.0]   # constant vibration at 1, 2, 3 skulls
const SHAKE_HZ := 16.0

const EMPTY_TINT := Color(1, 1, 1, 0.16)
const CALM_COLOR := UIStyle.MUTED
const DANGER_COLOR := UIStyle.DANGER

var caption := "Skulls"

var _limit := 3
var _count := 0
var _clock := 0.0
var _burst_at := -100.0
var _added_at: Array[float] = []
var _shaker: Control
var _caption_label: Label
var _icons: Array[TextureRect] = []

func _init() -> void:
	custom_minimum_size = Vector2(CAPTION_WIDTH + SLOT_WIDTH * _limit, HEIGHT)
	_shaker = Control.new()
	_shaker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shaker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shaker)

	_caption_label = UIStyle.label(caption, 14, CALM_COLOR, false)
	_caption_label.position = Vector2(0, (HEIGHT - 22.0) * 0.5)
	_shaker.add_child(_caption_label)

	var texture := Face.texture(Face.Kind.SKULL)
	for i in range(_limit):
		var icon := TextureRect.new()
		icon.texture = texture
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.size = Vector2(ICON_SIZE, ICON_SIZE)
		_shaker.add_child(icon)
		_icons.append(icon)
		_added_at.append(-100.0)
	_apply()
	set_process(false)

## Matches the display to `count` without any animation. Does nothing when the
## count already matches, so routine screen refreshes never disturb a running
## effect. Use it for resets (a new round clears the tracker).
func set_skulls(count: int, limit: int) -> void:
	if mini(count, limit) == _count:
		return
	_limit = limit
	_count = mini(count, limit)
	_burst_at = -100.0
	for i in range(_added_at.size()):
		_added_at[i] = -100.0
	set_process(_count > 0)
	_apply()

## One more skull has been thrown: it pops into its slot and the counter shakes.
func add_skull() -> void:
	if _count >= _limit:
		return
	_added_at[_count] = _clock
	_burst_at = _clock
	_count += 1
	set_process(true)
	_apply()

func _process(delta: float) -> void:
	_clock += delta
	_apply()

func _apply() -> void:
	var level := clampi(_count, 0, LEVEL_SCALE.size())
	var base := LEVEL_SCALE[level - 1] if level > 0 else 1.0
	var pulse := 1.0 + PULSE_GROWTH * (0.5 - 0.5 * cos(TAU * _clock / PULSE_PERIOD)) if _count > 0 else 1.0

	for i in range(_icons.size()):
		var icon := _icons[i]
		var filled := i < _count
		var pop := _pop(_clock - _added_at[i]) if filled else 1.0
		var side := ICON_SIZE * base * pulse * pop if filled else ICON_SIZE
		icon.size = Vector2(side, side)
		var slot_center := Vector2(CAPTION_WIDTH + SLOT_WIDTH * (i + 0.5), HEIGHT * 0.5)
		icon.position = slot_center - icon.size * 0.5
		icon.modulate = Color.WHITE if filled else EMPTY_TINT

	_caption_label.add_theme_color_override("font_color", DANGER_COLOR if _count > 0 else CALM_COLOR)

	var steady := SHUDDER_AMPLITUDE[level - 1] if level > 0 else 0.0
	var burst := BURST_AMPLITUDE * maxf(0.0, 1.0 - (_clock - _burst_at) / BURST_TIME)
	_shaker.position.x = sin(_clock * TAU * SHAKE_HZ) * (steady + burst)

## Grow-in curve: 0 at the start, a little overshoot, then 1.
static func _pop(age: float) -> float:
	var p := clampf(age / POP_TIME, 0.0, 1.0)
	return 1.0 + 2.70158 * pow(p - 1.0, 3.0) + 1.70158 * pow(p - 1.0, 2.0)
