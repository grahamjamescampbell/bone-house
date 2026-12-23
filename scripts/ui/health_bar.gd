class_name HealthBar
extends Control

## A health bar drawn in code: a dark frame, a dark red track and a red fill.
## Both sides' bars look and size the same. When health drops, the bar shakes
## and the fill flashes white for a moment; healing and resets do neither.
##
## The shake follows the maths from SpriteCook's health bar article: it lasts
## shake_time seconds, sways 12 times a second sideways and 9 up and down,
## and dies away as (1 - t / shake_time) ^ 1.5. The sideways swing is 28 px on
## a 1160 px wide bar, scaled here to this bar's width.

const BAR_SIZE := Vector2(300.0, 30.0)
const FRAME_THICKNESS := 3.0

const FILL_COLOR := Color8(228, 52, 60)
const FRAME_COLOR := Color8(22, 14, 26)
const TRACK_COLOR := Color8(58, 28, 40)
const FLASH_COLOR := Color.WHITE

## Seconds the bar shakes after taking damage.
@export var shake_time := 0.3
## Seconds the fill stays white after taking damage.
@export var flash_time := 0.07
## 1.0 is the article's proportions (the sideways swing is 2.4% of the bar's width).
@export var shake_strength := 1.0

const SWAYS_ACROSS := 12.0
const SWAYS_UP := 9.0
const SWING_FRACTION := 28.0 / 1160.0

var value := 1.0
var _since_hit := 1000.0

func _init() -> void:
	custom_minimum_size = BAR_SIZE
	size_flags_horizontal = Control.SIZE_SHRINK_END
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	set_process(false)

## Shows `r` (0 to 1) of full health. A lower value than before counts as a hit.
func set_ratio(r: float) -> void:
	r = clampf(r, 0.0, 1.0)
	if r < value:
		_since_hit = 0.0
		set_process(true)
	value = r
	queue_redraw()

func _process(delta: float) -> void:
	_since_hit += delta
	if _since_hit >= maxf(shake_time, flash_time):
		set_process(false)
	queue_redraw()

func _draw() -> void:
	var shake := Vector2.ZERO
	if shake_time > 0.0 and _since_hit < shake_time:
		var decay := pow(1.0 - _since_hit / shake_time, 1.5)
		var angle := _since_hit * TAU
		var swing := size.x * SWING_FRACTION * shake_strength
		shake = Vector2(swing * decay * cos(angle * SWAYS_ACROSS), swing / 3.0 * decay * sin(angle * SWAYS_UP))
	draw_set_transform(shake, 0.0, Vector2.ONE)

	var frame := Rect2(Vector2.ZERO, size)
	draw_rect(frame, FRAME_COLOR, true)
	var track := frame.grow(-FRAME_THICKNESS)
	draw_rect(track, TRACK_COLOR, true)

	if value > 0.0:
		var fill := Rect2(track.position, Vector2(track.size.x * value, track.size.y))
		var flashing := _since_hit < flash_time
		draw_rect(fill, FLASH_COLOR if flashing else FILL_COLOR, true)
