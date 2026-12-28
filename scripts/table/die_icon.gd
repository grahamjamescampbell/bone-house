class_name DieIcon
extends Control

## A single die's result for this round, and how it is drawn on the 2D table: as vector
## line-art in its row, or as the real die model while it flies out in the clash.
## The player clicks the 3D dice in the tray, not these.

enum State { EMPTY, LIVE, KEPT, SKULLED, REMOVED, DUD }

## How big a die is on screen, in pixels.
const DIE_SIZE := 38.0

var id := 0                     # which of the hand's dice this is
var face := -1                  # a Face.Kind, or -1 before it has been rolled
var state := State.EMPTY
var pool_color := UIStyle.GOOD  # the outline colour: the player's or the House's

## While a die is out in the clash it is drawn as the real die (see show_as_model).
var _model: DieFaceView

func _init() -> void:
	custom_minimum_size = Vector2(DIE_SIZE, DIE_SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(die_id: int, base_color: Color) -> void:
	id = die_id
	pool_color = base_color
	queue_redraw()

func set_empty() -> void:
	face = -1
	state = State.EMPTY
	queue_redraw()

## Shows a die that is already kept with the given face (used for the House,
## whose result is decided before it is revealed).
func show_kept(new_face: int) -> void:
	face = new_face
	state = State.KEPT
	queue_redraw()

## Takes the die out of this round's results (it went into the Critical Hit bank). It looks
## like an empty slot until the next round restores it.
func remove_from_results() -> void:
	state = State.REMOVED
	queue_redraw()

func roll(new_face: int) -> void:
	face = new_face
	state = State.SKULLED if new_face == Face.Kind.SKULL else State.LIVE
	queue_redraw()

func toggle_keep() -> void:
	if state == State.LIVE:
		state = State.KEPT
	elif state == State.KEPT:
		state = State.LIVE
	queue_redraw()

## A die that missed the called face in a bet-reroll: it counts for nothing.
func mark_dud() -> void:
	state = State.DUD
	queue_redraw()

func is_dud() -> bool:
	return state == State.DUD

func is_live() -> bool:
	return state == State.LIVE

func is_kept() -> bool:
	return state == State.KEPT

## Draws this die as the real bone die model showing its face, instead of the line
## drawing. Call it once the die is in the scene tree, with its face set.
func show_as_model() -> void:
	if _model != null or face < 0:
		return
	# Drawn at twice the size and shrunk to fit, so the small die stays sharp.
	var width := int(maxf(size.x, custom_minimum_size.x))
	_model = DieFaceView.new(face, width * 2, 1.15)
	_model.size = Vector2(width * 2, width * 2)
	_model.scale = Vector2(0.5, 0.5)
	add_child(_model)
	queue_redraw()

## Back to the line drawing (the die has gone home to its row).
func show_as_icon() -> void:
	if _model == null:
		return
	_model.queue_free()
	_model = null
	queue_redraw()

func _draw() -> void:
	if _model != null:
		return
	var box_size := get_size()
	var pad := 4.0
	var rect := Rect2(Vector2(pad, pad), box_size - Vector2(pad * 2.0, pad * 2.0))

	var outline_color: Color = pool_color
	var line_width := 2.0

	match state:
		State.EMPTY, State.REMOVED, State.DUD:
			outline_color = Color(pool_color, 0.25)
		State.SKULLED:
			outline_color = Face.color_of(Face.Kind.SKULL)
			line_width = 2.5
		State.KEPT:
			outline_color = Color.WHITE
			line_width = 3.0

	draw_rect(rect, outline_color, false, line_width)


	if state == State.EMPTY or state == State.REMOVED or state == State.DUD:
		return

	var center := box_size / 2.0
	var r: float = min(box_size.x, box_size.y) * 0.26
	var face_color := Face.color_of(face)
	_draw_face(face, center, r, face_color)

func _draw_face(shown_face: int, center: Vector2, r: float, color: Color) -> void:
	match shown_face:
		Face.Kind.COIN:
			draw_arc(center, r, 0.0, TAU, 24, color, 2.0, true)
			draw_line(center - Vector2(r * 0.55, 0.0), center + Vector2(r * 0.55, 0.0), color, 2.0)
		Face.Kind.BLADE:
			var tip := center + Vector2(-r, -r)
			var hilt := center + Vector2(r * 0.6, r * 0.6)
			draw_line(tip, hilt, color, 3.0)
			var guard_dir := (hilt - tip).normalized().rotated(PI / 2.0) * (r * 0.35)
			var guard_center := center + Vector2(r * 0.15, r * 0.15)
			draw_line(guard_center - guard_dir, guard_center + guard_dir, color, 2.5)
		Face.Kind.WARD:
			var pts := PackedVector2Array()
			for i in range(6):
				var a := TAU / 6.0 * i - PI / 2.0
				pts.append(center + Vector2(cos(a), sin(a)) * r)
			pts.append(pts[0])
			draw_polyline(pts, color, 2.2)
		Face.Kind.FAVOR:
			var pts2 := PackedVector2Array()
			for i in range(10):
				var a2 := TAU / 10.0 * i - PI / 2.0
				var rad := r if i % 2 == 0 else r * 0.42
				pts2.append(center + Vector2(cos(a2), sin(a2)) * rad)
			pts2.append(pts2[0])
			draw_polyline(pts2, color, 2.0)
		Face.Kind.SKULL:
			draw_arc(center + Vector2(0.0, -r * 0.15), r * 0.8, 0.0, TAU, 20, color, 2.0, true)
			draw_circle(center + Vector2(-r * 0.3, -r * 0.2), r * 0.12, color)
			draw_circle(center + Vector2(r * 0.3, -r * 0.2), r * 0.12, color)
			draw_line(center + Vector2(-r * 0.25, r * 0.35), center + Vector2(r * 0.25, r * 0.35), color, 2.0)
