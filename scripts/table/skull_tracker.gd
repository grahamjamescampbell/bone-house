class_name SkullTracker
extends HBoxContainer

## The skull tracker in the sidebar: one slot per skull that busts you. A skulled
## die flies here from the dice tray (receive), turns so its skull is the right
## way up, and slams into the next slot (a real die model, scaled to fit the
## slot). Once landed, its skull picture grows with each skull, swells in a slow
## loop, and shakes and pops in when a skull lands. TableController decides when
## a skull is dealt with; this only animates and displays.

## A skull has slammed into a slot (the caller shakes the table).
signal slammed(slot: int)

## Each die is drawn in a picture this many pixels square, then scaled to fit its slot.
const VIEW_PIXELS := 128
## How much wider that picture is than the die: room for the skull picture to grow.
const VIEW_MARGIN := 1.7
## How much of its slot a die fills.
const FILL := 0.78

@export_group("Flight")
## Seconds for a skulled die to fly to its slot, and for the final slam down.
@export var travel_time := 0.38
@export var slam_time := 0.09
## How much bigger than its final size the die is when it lifts off the table.
@export var lift_scale := 1.3
## The little bounce as it settles: pixels, and seconds.
@export var bounce_pixels := 5.0
@export var bounce_time := 0.16

@export_group("Skull icons")
## Size of the skull picture on the dice with 1, 2 and 3 skulls in the tracker.
@export var level_scale: Array[float] = [1.0, 1.25, 2.0]
## Seconds for one slow swell and return, and how far it swells (0.2 = 1.2x).
@export var pulse_period := 1.6
@export var pulse_growth := 0.2
## A skull picture grows in over this long when its die lands.
@export var pop_time := 0.32
## Left-right shaking when a skull lands: pixels at the start, seconds, and shakes per second.
@export var shake_pixels := 4.0
@export var shake_time := 0.45
@export var shake_hz := 16.0

var _slots: Array[Control] = []
var _views: Array[DieFaceView] = []
var _landed_at: Array[float] = []
var _bounce: Array[float] = []
var _clock := 0.0
var _outline := Color(0.7, 0.22, 0.2)
var _mark := UIStyle.ALERT_RED

func _init() -> void:
	add_theme_constant_override("separation", 6)
	for i in range(TableRules.BUST_LIMIT):
		var slot := Control.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(60, 56)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.draw.connect(_draw_slot.bind(slot))
		add_child(slot)
		_slots.append(slot)
		_views.append(null)
		_landed_at.append(-1.0)
		_bounce.append(0.0)
	set_process(false)

## `outline` colours the empty slots; `mark` lights the skulled dice.
func apply_colors(outline: Color, mark: Color) -> void:
	_outline = outline
	_mark = mark
	for slot in _slots:
		slot.queue_redraw()
	for view in _views:
		if view != null:
			view.set_mark(mark)

## How many skulls have landed.
func landed_count() -> int:
	var count := 0
	for view in _views:
		if view != null:
			count += 1
	return count

## Empties the tracker.
func clear() -> void:
	for i in range(_views.size()):
		if _views[i] != null:
			_views[i].queue_free()
		_views[i] = null
		_landed_at[i] = -1.0
	set_process(false)

## The middle of a slot on screen.
func slot_center(slot: int) -> Vector2:
	var s := _slots[slot]
	return s.global_position + s.size * 0.5

## Flies a copy of a skulled die into `slot`: from `from_center` on screen, where
## it is `from_die_px` wide with its picture turned `from_angle` (as the tray
## reports them), turning upright as it goes. Returns once it has slammed down.
func receive(slot: int, from_center: Vector2, from_die_px: float, from_angle: float) -> void:
	slot = clampi(slot, 0, _slots.size() - 1)
	var flyer := DieFaceView.new(Face.Kind.SKULL, VIEW_PIXELS, VIEW_MARGIN)
	flyer.top_level = true   # its `position` is then screen coordinates; the die turns and scales about its middle, so middle = position + pivot_offset
	flyer.size = Vector2(VIEW_PIXELS, VIEW_PIXELS)
	flyer.pivot_offset = flyer.size * 0.5
	flyer.set_mark(_mark)
	add_child(flyer)
	var view_angle := flyer.icon_angle()

	var start_scale := from_die_px * VIEW_MARGIN / VIEW_PIXELS
	var end_scale := _fit_scale(slot)
	var end_center := slot_center(slot)
	var turn := wrapf(from_angle, -PI, PI)          # the turn still to undo, the short way round
	var final_rotation := -view_angle

	var tween := flyer.create_tween()
	tween.tween_method(func(t: float) -> void:
		var hop := sin(t * PI) * 0.15
		flyer.rotation = final_rotation + turn * (1.0 - t)
		flyer.scale = Vector2.ONE * (lerpf(start_scale, end_scale * lift_scale, t) * (1.0 + hop))
		flyer.position = from_center.lerp(end_center, t) - flyer.pivot_offset
	, 0.0, 1.0, travel_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(t: float) -> void:
		flyer.scale = Vector2.ONE * lerpf(end_scale * lift_scale, end_scale, t)
		flyer.position = end_center - flyer.pivot_offset
	, 0.0, 1.0, slam_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	flyer.queue_free()
	_land(slot)

func _land(slot: int) -> void:
	var view := DieFaceView.new(Face.Kind.SKULL, VIEW_PIXELS, VIEW_MARGIN)
	view.size = Vector2(VIEW_PIXELS, VIEW_PIXELS)
	view.pivot_offset = view.size * 0.5
	view.set_mark(_mark)
	_slots[slot].add_child(view)
	_views[slot] = view
	_landed_at[slot] = _clock
	_place(slot, 0.0, 0.0)
	set_process(true)
	# A little bounce as it settles.
	_bounce[slot] = bounce_pixels
	var bounce := create_tween()
	bounce.tween_method(func(h: float) -> void: _bounce[slot] = h, bounce_pixels, 0.0, bounce_time)\
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	slammed.emit(slot)

func _process(delta: float) -> void:
	_clock += delta
	var level := clampi(landed_count(), 1, level_scale.size())
	var base := level_scale[level - 1]
	var pulse := 1.0 + pulse_growth * (0.5 - 0.5 * cos(TAU * _clock / pulse_period))
	for slot in range(_views.size()):
		var view := _views[slot]
		if view == null:
			continue
		var age := _clock - _landed_at[slot]
		var burst := shake_pixels * maxf(0.0, 1.0 - age / shake_time)
		_place(slot, sin(_clock * TAU * shake_hz) * burst, -_bounce[slot])
		var pop := 0.4 + 0.6 * _pop_curve(age / pop_time)
		view.set_icon_scale(base * pulse * pop)

## Puts a landed die in the middle of its slot (plus a shake and bounce), scaled to fit.
func _place(slot: int, dx: float, dy: float) -> void:
	var view := _views[slot]
	view.scale = Vector2.ONE * _fit_scale(slot)
	view.position = _slots[slot].size * 0.5 - view.size * 0.5 + Vector2(dx, dy)

## The scale that makes a die fill its slot (the picture is VIEW_PIXELS wide, the die inside it less).
func _fit_scale(slot: int) -> float:
	var s := _slots[slot].size
	return minf(s.x, s.y) * FILL / (VIEW_PIXELS / VIEW_MARGIN)

func _draw_slot(slot: Control) -> void:
	var edge := minf(slot.size.x, slot.size.y) * FILL
	var rect := Rect2((slot.size - Vector2(edge, edge)) * 0.5, Vector2(edge, edge))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(_outline, 0.06)
	style.border_color = Color(_outline, 0.4)
	style.set_border_width_all(2)
	style.set_corner_radius_all(int(edge * 0.2))
	slot.draw_style_box(style, rect)

## Grow-in curve: 0 at the start, a little overshoot, then 1 (`p` runs 0 to 1).
static func _pop_curve(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return 1.0 + 2.70158 * pow(p - 1.0, 3.0) + 1.70158 * pow(p - 1.0, 2.0)
