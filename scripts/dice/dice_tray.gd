class_name DiceTray
extends SubViewportContainer

## A 3D dice tray that sits inside the 2D table UI. It owns its own 3D world
## (a SubViewport), a felt floor, invisible walls and a top-down camera, and
## throws pawsgineer's physics d6 into it.
##
## roll(defs) throws one die per DieDef, waits until every one has come to
## rest flat on a face, and returns the face numbers (1-6) in throw order.
## What a number MEANS is that die's DieDef (def.symbol_for(number)). Dice
## that can show faces (BoneDie) are painted from their DieDef before the throw.
##
## The tray stretches to fill whatever Control it is placed in: its depth is
## fixed (tray_depth) and its width follows the container's aspect ratio, so
## the floor always fills the view exactly.

## The die thrown for every DieDef. Switch back to res://scenes/dice/d6.tscn
## to compare with pawsgineer's die (it shows pips, not symbols).
@export var die_scene: PackedScene = preload("res://scenes/dice/bone_d6.tscn")

@export_group("Tray")
## Front-to-back size of the floor in world units. Smaller = bigger dice on screen.
@export var tray_depth: float = 1.0
@export var felt_color: Color = Color(0.07, 0.14, 0.10)

@export_group("Throw")
@export var throw_strength: float = 4.0
@export var gravity_scale: float = 0.8
@export var spawn_height: float = 0.35
## Seconds before a die that has stopped on an edge or corner gets nudged.
@export var nudge_after: float = 1.5
## Seconds before a stubborn die is accepted as-is (highest face wins).
@export var give_up_after: float = 6.0

var _viewport: SubViewport
var _world: Node3D
var _camera: Camera3D
var _floor_mesh: PlaneMesh
var _floor_shape: BoxShape3D
var _walls: Array[CollisionShape3D] = []
var _ceiling: CollisionShape3D
var _dice: Array[DiceRigidBody3D] = []

var _half_w := 1.0
var _half_d := 0.5

func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	_build_world()
	resized.connect(_layout)
	_layout()

## Removes every die from the tray.
func clear() -> void:
	for d in _dice:
		if is_instance_valid(d):
			d.queue_free()
	_dice.clear()

## Takes the die thrown at position `index` in the latest roll() out of the
## tray (used when that die's result has been banked elsewhere).
func remove_die(index: int) -> void:
	if index >= 0 and index < _dice.size() and is_instance_valid(_dice[index]):
		_dice[index].queue_free()

## Throws one die per DieDef and waits for all of them to settle. Returns the
## face number each die landed on, in the order they were thrown.
func roll(defs: Array[DieDef]) -> Array[int]:
	clear()
	var count := defs.size()
	var thrown: Array[DiceRigidBody3D] = []
	for i in range(count):
		var d: DiceRigidBody3D = die_scene.instantiate()
		d.rotation = VectorUtils.randv3_range_simple(0.0, TAU, true)
		_world.add_child(d)
		if d is BoneDie:
			(d as BoneDie).apply_faces(defs[i].faces)
		# Lined up along the left edge, spread front to back so they don't overlap.
		var t := (float(i) + 0.5) / float(count)
		d.global_position = Vector3(-_half_w + 0.25, spawn_height, lerpf(-_half_d * 0.7, _half_d * 0.7, t))
		d.gravity_scale = gravity_scale
		_dice.append(d)
		thrown.append(d)

	# Same two-frame wait the template uses before throwing.
	await get_tree().physics_frame
	await get_tree().physics_frame

	for d in thrown:
		var dir := Vector3(1.0, 0.25, randf_range(-0.35, 0.35)).normalized()
		d.throw(dir, throw_strength * randf_range(0.8, 1.2),
			VectorUtils.randv3_range_simple(0.3, 0.7, false) * Vector3(-1, -1, 1))
		d.set_rolling()

	await _wait_until_settled(thrown)

	var results: Array[int] = []
	for d in thrown:
		results.append(d.sides.get_highest_side().number)
	return results

# ------------------------------------------------------------------ internals --

func _wait_until_settled(dice: Array[DiceRigidBody3D]) -> void:
	var elapsed := 0.0
	var next_nudge := nudge_after
	var gave_up := false
	while true:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()

		var all_locked := true
		for d in dice:
			if d.state != DiceRigidBody3D.State.LOCKED:
				all_locked = false
		if all_locked:
			return

		if elapsed >= give_up_after + 2.0:
			# Last resort: freeze whatever is left where it is.
			for d in dice:
				if d.state != DiceRigidBody3D.State.LOCKED:
					d.set_locked()
			return

		if elapsed >= give_up_after and not gave_up:
			# Accept a cocked die: it locks once still, reading its highest face.
			gave_up = true
			for d in dice:
				d.allow_cocked = true
		elif elapsed >= next_nudge and not gave_up:
			next_nudge += nudge_after
			for d in dice:
				if d.state == DiceRigidBody3D.State.ROLLING and not d.is_moving(0.05):
					_nudge(d)

## A small hop and twist for a die resting on an edge or corner.
func _nudge(d: DiceRigidBody3D) -> void:
	d.sleeping = false
	d.apply_central_impulse(Vector3(0.0, 0.8, 0.0) * d.mass)
	d.apply_torque_impulse(VectorUtils.randv3_range_simple(0.2, 0.4, true) * d.mass)

func _build_world() -> void:
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)

	_world = Node3D.new()
	_viewport.add_child(_world)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.75)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_world.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60.0, 35.0, 0.0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	_world.add_child(sun)

	# Straight down, orthographic, so faces read cleanly and the floor fills the view.
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position = Vector3(0.0, 5.0, 0.0)
	_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_camera.current = true
	_world.add_child(_camera)

	# Felt floor.
	var felt := StandardMaterial3D.new()
	felt.albedo_color = felt_color
	felt.roughness = 1.0
	_floor_mesh = PlaneMesh.new()
	_floor_mesh.material = felt
	var floor_vis := MeshInstance3D.new()
	floor_vis.mesh = _floor_mesh
	_world.add_child(floor_vis)

	var floor_body := StaticBody3D.new()
	floor_body.physics_material_override = load("res://assets/floor_physics_material.tres")
	_world.add_child(floor_body)
	_floor_shape = BoxShape3D.new()
	var floor_col := CollisionShape3D.new()
	floor_col.shape = _floor_shape
	floor_col.position = Vector3(0.0, -0.1, 0.0)
	floor_body.add_child(floor_col)

	# Invisible walls on all four sides, plus a lid so nothing escapes upward.
	var wall_body := StaticBody3D.new()
	wall_body.physics_material_override = load("res://assets/walls_physics_material.tres")
	_world.add_child(wall_body)
	for i in range(4):
		var col := CollisionShape3D.new()
		col.shape = BoxShape3D.new()
		wall_body.add_child(col)
		_walls.append(col)
	_ceiling = CollisionShape3D.new()
	_ceiling.shape = BoxShape3D.new()
	wall_body.add_child(_ceiling)

## Fits the floor, walls and camera to the container's current size.
func _layout() -> void:
	if size.x < 1.0 or size.y < 1.0 or _camera == null:
		return
	_half_d = tray_depth * 0.5
	_half_w = _half_d * size.x / size.y

	_camera.size = tray_depth
	_floor_mesh.size = Vector2(_half_w * 2.0, tray_depth)
	_floor_shape.size = Vector3(_half_w * 2.0 + 1.0, 0.2, tray_depth + 1.0)

	const T := 0.2      # wall thickness
	const H := 2.0      # wall height
	var long := _half_w * 2.0 + T * 2.0
	var short := tray_depth + T * 2.0
	var specs := [
		[Vector3(-_half_w - T * 0.5, H * 0.5, 0.0), Vector3(T, H, short)],
		[Vector3(_half_w + T * 0.5, H * 0.5, 0.0), Vector3(T, H, short)],
		[Vector3(0.0, H * 0.5, -_half_d - T * 0.5), Vector3(long, H, T)],
		[Vector3(0.0, H * 0.5, _half_d + T * 0.5), Vector3(long, H, T)],
	]
	for i in range(4):
		_walls[i].position = specs[i][0]
		(_walls[i].shape as BoxShape3D).size = specs[i][1]
	_ceiling.position = Vector3(0.0, 1.2, 0.0)
	(_ceiling.shape as BoxShape3D).size = Vector3(long, T, short)
