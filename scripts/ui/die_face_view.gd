class_name DieFaceView
extends SubViewportContainer

## A small live picture of one side of the real bone die: it renders the same
## die scene the table uses (scenes/dice/bone_die.tscn) from straight above, with
## the table's lighting, showing `face` on every side. Used by the bet picker so
## its buttons look exactly like a side of the dice.

const DIE_SCENE := preload("res://scenes/dice/bone_die.tscn")
## Default for how much wider the picture is than the die, so rounded corners are not clipped.
const MARGIN := 1.3

var _face: int
var _pixels: int
var _margin: float
var _mark := Color(0, 0, 0, 0)
var _icon_scale := 1.0
var _die: BoneDie3D
var _sprites: Array[Sprite3D] = []
var _base_pixel_sizes: Array[float] = []

func _init(face: int = Face.Kind.COIN, pixels := 76, margin := MARGIN) -> void:
	_face = face
	_pixels = pixels
	_margin = margin
	custom_minimum_size = Vector2(pixels, pixels)
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## The die needs to be in the scene tree before its sides exist, so it is built here.
func _ready() -> void:
	if _die != null:
		return   # already built (the node was moved in the tree)
	var pixels := _pixels
	var face := _face
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.size = Vector2i(pixels, pixels)
	add_child(viewport)

	# Same lighting as the dice tray (see DiceTray._build_world).
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.75)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	viewport.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60.0, 35.0, 0.0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	viewport.add_child(sun)

	var die: BoneDie3D = DIE_SCENE.instantiate()
	die.freeze = true
	viewport.add_child(die)
	die.apply_faces([face, face, face, face, face, face])
	_die = die
	for side in die.sides:
		var sprite := side.get_node("Face") as Sprite3D
		_sprites.append(sprite)
		_base_pixel_sizes.append(sprite.pixel_size)
	set_mark(_mark)
	set_icon_scale(_icon_scale)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = die.die_size * _margin
	camera.position = Vector3(0.0, 5.0, 0.0)
	camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	camera.current = true
	viewport.add_child(camera)

## Lights the die's body from within, as the tray does (alpha 0 turns it off).
func set_mark(color: Color) -> void:
	_mark = color
	if _die != null:
		_die.set_mark(color)

## Sizes the picture on the die: 1.0 is normal, 2.0 twice as big.
func set_icon_scale(factor: float) -> void:
	_icon_scale = factor
	for i in range(_sprites.size()):
		_sprites[i].pixel_size = _base_pixel_sizes[i] * factor

## The turn of the picture on the die as seen on screen, in radians the same way
## a Control's rotation counts (clockwise is positive).
func icon_angle() -> float:
	var sprite := _die.top_side().get_node("Face") as Sprite3D
	return atan2(sprite.global_basis.x.z, sprite.global_basis.x.x)
