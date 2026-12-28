class_name BoneDie3D
extends RigidBody3D

## The Bone House physics die: a plain box body with a separate image
## on each side, so any face can be changed at any time.
##
## Scene layout (scenes/dice/bone_die.tscn):
##   BoneDie3D (this)
##     CollisionShape3D      the die's collision shape, built from die_size
##     Body                  MeshInstance3D with the rounded cube, built from die_size
##     Sides                 six DieSide markers, Side_1 .. Side_6
##       Side_N
##         Face              Sprite3D showing side N's Face
##
## Each marker's local Y axis points out of its face (that is how the die knows which
## face is up), so only the markers' rotations live in the scene. Positions and sizes are
## set here from die_size, which makes resizing the die a one-number change.

enum State {
	FREE,      ## ordinary physics body
	ROLLING,   ## thrown, and watched until it comes to rest flat
	LOCKED,    ## frozen in place: the roll result can be read
}

@export var allow_cocked := false   ## accept a die that has stopped leaning on something
@export_group("Limits")
@export_range(0.0, 20, 0.1, "or_greater") var linear_velocity_limit := 5.0
@export_range(0.0, 20, 0.1, "or_greater") var angular_velocity_limit := 10.0
@export_group("Look")
@export var die_size: float = 0.16
## Corner and edge rounding, as a fraction of die_size (0 = sharp cube).
@export_range(0.0, 0.3) var corner_radius: float = 0.12
@export var body_color: Color = Color(0.74, 0.68, 0.56)
## How much of a side the Face image covers (0-1).
@export_range(0.1, 1.0) var face_scale: float = 0.7
## Gap between a side and its Face image, as a fraction of die_size, to stop the
## two flickering against each other.
@export var face_lift: float = 0.01

@onready var _body: MeshInstance3D = $Body
@onready var _shape: CollisionShape3D = $CollisionShape3D

var state := State.FREE
## The six sides, in scene order.
var sides: Array[DieSide] = []

var _mark := Color(0, 0, 0, 0)
var _pulsing := false
var _pulse_time := 0.0

func _init() -> void:
	continuous_cd = true

func _ready() -> void:
	for side in $Sides.get_children():
		sides.append(side as DieSide)
	set_process(false)   # only needed while pulsing
	_fit_to_size()

func _physics_process(_delta: float) -> void:
	if state == State.ROLLING and is_stable():
		set_locked()

func _integrate_forces(p_state: PhysicsDirectBodyState3D) -> void:
	if linear_velocity_limit:
		p_state.linear_velocity = p_state.linear_velocity.clampf(-linear_velocity_limit, linear_velocity_limit)
	if angular_velocity_limit:
		p_state.angular_velocity = p_state.angular_velocity.clampf(-angular_velocity_limit, angular_velocity_limit)

# ------------------------------------------------------------------- rolling --

## Throws the die: a push in `direction` and a spin.
func throw(direction: Vector3, strength: float, angular_impulse: Vector3) -> void:
	can_sleep = true
	sleeping = false
	apply_central_impulse(direction * strength * mass)
	apply_torque_impulse(angular_impulse * mass)

## Starts watching the die for it to come to rest, after a few frames so it has left the hand.
func set_rolling(wait_frames := 5) -> void:
	for i in wait_frames:
		await get_tree().physics_frame
		if not is_inside_tree():
			return
	state = State.ROLLING
	freeze = false

## Freezes the die where it is: its result can be read.
func set_locked() -> void:
	state = State.LOCKED
	freeze = true

func is_moving(tolerance := 0.01) -> bool:
	return linear_velocity.length() + angular_velocity.length() > tolerance

## Whether the die has come to rest flat (or, if allow_cocked, simply come to rest).
func is_stable() -> bool:
	if is_moving():
		return false
	if allow_cocked:
		return true
	return not sides.is_empty() and top_side().is_flat()

## The side facing up: the roll result.
func top_side() -> DieSide:
	var top: DieSide = sides[0]
	for side in sides:
		if side.global_position.y > top.global_position.y:
			top = side
	return top

# ---------------------------------------------------------------------- look --

## Shows `faces[n - 1]` on face n, for n = 1..6.
func apply_faces(faces: Array) -> void:
	for side in sides:
		var sprite := side.get_node("Face") as Sprite3D
		sprite.texture = Face.texture(faces[side.number - 1])
		sprite.pixel_size = die_size * face_scale / float(sprite.texture.get_width())

## Lights the die's body from within in `color` so the player can see what state
## it is in (kept, skulled...). An alpha of 0 turns the light off.
func set_mark(color: Color) -> void:
	_mark = color
	_apply_look()

## Pulses the die red: it is one of the dice that can go into the Critical Hit bank right now.
func set_pulse(on: bool) -> void:
	if on == _pulsing:
		return
	_pulsing = on
	_pulse_time = 0.0
	set_process(on)
	_apply_look()

func _process(delta: float) -> void:
	_pulse_time += delta
	_apply_look()

func _apply_look() -> void:
	var mat := _body.material_override as StandardMaterial3D
	var tint := _mark
	var amount := 0.65
	if _pulsing:
		tint = UIStyle.ALERT_RED
		amount = 0.2 + 0.4 * (0.5 + 0.5 * sin(_pulse_time * 6.0))
	var lit := tint.a > 0.0
	mat.albedo_color = body_color.lerp(tint, amount) if lit else body_color
	mat.emission_enabled = lit
	mat.emission = Color(tint.r, tint.g, tint.b)
	mat.emission_energy_multiplier = 0.25

## Rounded meshes and their collision shapes are built once per size/radius
## and shared by every die, because building them takes a moment.
static var _mesh_cache := {}

func _fit_to_size() -> void:
	var key := "%s|%s" % [die_size, corner_radius]
	if not _mesh_cache.has(key):
		var mesh := _rounded_box(die_size, die_size * corner_radius)
		_mesh_cache[key] = [mesh, mesh.create_convex_shape(true, true)]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = body_color
	mat.roughness = 0.65
	_body.mesh = _mesh_cache[key][0]
	_body.material_override = mat
	# Convex hull of the rounded mesh, so the dice tumble on their soft edges.
	_shape.shape = _mesh_cache[key][1]

	var half := die_size * 0.5
	for side in sides:
		side.position = side.basis.y * half
		var sprite := side.get_node("Face") as Sprite3D
		sprite.position = Vector3(0.0, die_size * face_lift, 0.0)

## A cube with rounded edges and corners: start from a finely subdivided
## BoxMesh and pull every vertex onto a smaller inner box plus a sphere of
## `radius` around it. Flat face centres stay where they are.
static func _rounded_box(size: float, radius: float) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	box.subdivide_width = 24
	box.subdivide_height = 24
	box.subdivide_depth = 24
	var arrays := box.get_mesh_arrays()
	if radius <= 0.0:
		var flat := ArrayMesh.new()
		flat.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return flat

	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var inner := Vector3.ONE * (size * 0.5 - radius)
	for i in range(verts.size()):
		var core := verts[i].clamp(-inner, inner)
		var n := (verts[i] - core).normalized()
		verts[i] = core + n * radius
		normals[i] = n
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null   # no normal map, so tangents aren't needed

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
