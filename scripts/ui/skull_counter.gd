class_name SkullCounter
extends Label

## The player's skull tally, which gets more nervous as it fills. Nothing at
## zero, a warm warning at one, then at two it turns red, swells, pulses and
## jitters. At the bust limit it stays big and solid red. Only the counter's
## look changes here; the rules for busting live in TableRules.

const CALM_COLOR := UIStyle.MUTED
const WARN_COLOR := UIStyle.GOLD
const DANGER_COLOR := UIStyle.DANGER

const PULSE_SPEED := 7.0       # radians per second
const PULSE_SIZE := 0.07       # how far the scale swings at two skulls
const SHAKE_ANGLE := 0.05      # radians of jitter at two skulls
const SHAKE_RATE := 28.0       # jitters per second

var caption := "Skulls"
var _count := 0
var _limit := 3
var _time := 0.0

func _init() -> void:
	add_theme_font_size_override("font_size", 14)
	add_theme_color_override("font_color", CALM_COLOR)

## Shows `count` of `limit` skulls and sets how worried it looks.
func set_skulls(count: int, limit: int) -> void:
	_count = count
	_limit = limit
	text = "%s: %s" % [caption, _pips()]
	set_process(_count > 0)
	_apply(0.0)

func _pips() -> String:
	var pips := PackedStringArray()
	for i in range(_limit):
		pips.append("X" if i < _count else ".")
	return " ".join(pips)

func _process(delta: float) -> void:
	_time += delta
	_apply(_time)

## `t` is the running time; 0.0 gives the resting pose for the current count.
func _apply(t: float) -> void:
	pivot_offset = size * 0.5
	var danger := _count >= _limit - 1          # one skull away from bust
	var busted := _count >= _limit
	var base_scale := 1.0 + 0.12 * _count
	var color := CALM_COLOR
	var swing := 0.0
	var jitter := 0.0
	if busted:
		color = DANGER_COLOR
		base_scale = 1.3
	elif danger:
		var wave := 0.5 + 0.5 * sin(t * PULSE_SPEED)
		color = WARN_COLOR.lerp(DANGER_COLOR, 0.5 + 0.5 * wave)
		swing = sin(t * PULSE_SPEED) * PULSE_SIZE
		jitter = sin(floorf(t * SHAKE_RATE) * 12.9898) * SHAKE_ANGLE
	elif _count > 0:
		color = WARN_COLOR
	scale = Vector2.ONE * (base_scale + swing)
	rotation = jitter
	add_theme_color_override("font_color", color)
