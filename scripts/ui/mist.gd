class_name Mist
extends Control

## A full-screen drifting-fog background (scenes/mist.tscn). The look comes from the shader
## in shaders/backgrounds/mist.gdshader; this script feeds it the two things it can't know
## by itself: the screen's proportions (so the clouds are never stretched) and the colour
## of the floor (a dark tint of it for the background, a light tint for the fog).
##
## Ask for a floor's colours with set_color(); with `auto_color` on, it starts out in
## the colour of the highest floor the player has reached (see FloorColors).

## How dark the background is, as a fraction of the floor colour's brightness
## (0 = black, 1 = the colour itself).
@export_range(0.0, 1.0) var base_brightness := 0.12
## How far the fog is lightened towards white (0 = the floor colour, 1 = white).
@export_range(0.0, 1.0) var mist_lightness := 0.15
## Start in the colour of the highest floor reached. Turn it off to set colours by hand
## (or to call set_color() yourself).
@export var auto_color := true

@onready var _material := ($ColorRect as ColorRect).material as ShaderMaterial

func _ready() -> void:
	resized.connect(_update_aspect)
	_update_aspect()
	if auto_color:
		set_color(FloorColors.highest_reached())

## Colours the background and fog from one floor colour.
func set_color(floor_color: Color) -> void:
	_material.set_shader_parameter("base_color", Color.from_hsv(floor_color.h, floor_color.s, floor_color.v * base_brightness))
	_material.set_shader_parameter("mist_color", floor_color.lightened(mist_lightness))

## Keeps the clouds the right shape whatever the window's proportions are.
func _update_aspect() -> void:
	if size.y > 0.0:
		_material.set_shader_parameter("aspect", Vector2(size.x / size.y, 1.0))
