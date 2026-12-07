class_name DiceTray
extends SubViewportContainer

## A 3D dice tray that sits inside the 2D table UI. It owns its own 3D world
## (a SubViewport), a felt floor, invisible walls and a top-down camera, and
## throws pawsgineer's physics d6 into it.
##
## roll(defs, keys) throws one die per DieDef, waits until every one has come
## to rest flat on a face, and returns the face numbers (1-6) in throw order.
## What a number MEANS is that die's DieDef (def.symbol_for(number)). Dice
## that can show faces (BoneDie) are painted from their DieDef before the throw.
##
## Every die in the tray has a key (the caller's own id for it). Throwing a key
## again replaces that die; dice with other keys stay exactly where they are, so
## a hand's kept dice sit still while the rest are pushed. The player clicks dice
## in the tray: die_clicked(key) is emitted, and set_pick_filter() says which
## dice may be clicked (for the pointing-hand cursor).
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
## Depth of the strip along the front edge where kept dice sit. Thrown dice
## can't enter it (the front wall moves in to meet it).
@export var rail_depth: float = 0.2
## Distance between dice on the rail.
@export var rail_spacing: float = 0.2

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
var _dice := {}                    # key (int) -> DiceRigidBody3D
var _floor_body: StaticBody3D
var _rail_mesh: PlaneMesh
var _rail: Array[int] = []         # keys of the kept dice, in the order they were kept
var _off_rail := {}                # key -> Transform3D the die had before it went on the rail
var _wall_body: StaticBody3D
## Called with a die's key; true if clicking that die would do something now.
var _pick_filter := Callable()

## The player clicked the die with this key.
signal die_clicked(key: int)

var _half_w := 1.0
var _half_d := 0.5

func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	_build_world()
	resized.connect(_layout)
	_layout()

## Removes every die from the tray.
func clear() -> void:
	for d: DiceRigidBody3D in _dice.values():
		if is_instance_valid(d):
			d.queue_free()
	_dice.clear()
	_rail.clear()
	_off_rail.clear()

## Takes the die with this key out of the tray (used when its result has been
## banked elsewhere).
func remove_die(key: int) -> void:
	var d: DiceRigidBody3D = _dice.get(key)
	if d and is_instance_valid(d):
		d.queue_free()
	_dice.erase(key)
	_off_rail.erase(key)
	if _rail.has(key):
		_rail.erase(key)
		_arrange_rail()

## Slides the die with this key onto the rail at the front of the tray, after
## the dice already there. It stays there until release_from_rail() or the tray
## is cleared.
func move_to_rail(key: int) -> void:
	if not _dice.has(key) or _rail.has(key):
		return
	_off_rail[key] = (_dice[key] as DiceRigidBody3D).global_transform
	_rail.append(key)
	_arrange_rail()

## Takes a kept die back off the rail and puts it down on the table again, where
## it was before (or the nearest free spot if another die is there now).
func release_from_rail(key: int) -> void:
	if not _rail.has(key):
		return
	var d: DiceRigidBody3D = _dice[key]
	var back: Transform3D = _off_rail[key]
	back.origin = _free_spot(back.origin, key)
	_rail.erase(key)
	_off_rail.erase(key)
	_move_die(d, d.global_transform, back)
	_arrange_rail()

## The point nearest `wish` (on the table, off the rail) that is clear of every
## other die.
func _free_spot(wish: Vector3, key: int) -> Vector3:
	var gap := 0.2
	var best := wish
	var best_score := INF
	var steps := 24
	for ix in range(steps + 1):
		for iz in range(steps + 1):
			var p := Vector3(
				lerpf(-_half_w + 0.15, _half_w - 0.15, float(ix) / steps), wish.y,
				lerpf(-_half_d + 0.15, _half_d - rail_depth - 0.1, float(iz) / steps))
			var clear := true
			for other_key: int in _dice:
				if other_key != key and not _rail.has(other_key) \
						and (_dice[other_key] as Node3D).global_position.distance_to(p) < gap:
					clear = false
					break
			var score := p.distance_to(wish)
			if clear and score < best_score:
				best_score = score
				best = p
	return best

## Pulses a die red (it is one of the dice that can be banked now).
func set_die_pulse(key: int, on: bool) -> void:
	var d: DiceRigidBody3D = _dice.get(key)
	if d is BoneDie:
		(d as BoneDie).set_pulse(on)

## Sends every die on the rail to its slot: kept dice line up from the right (the
## left is under the Critical Hit panel), flat
## on the same face they landed on, turned square to the tray.
func _arrange_rail() -> void:
	for i in range(_rail.size()):
		var d: DiceRigidBody3D = _dice[_rail[i]]
		var target := Vector3(_half_w - 0.2 - i * rail_spacing, d.global_position.y, _half_d - rail_depth * 0.5)
		var from := d.global_transform
		_move_die(d, from, Transform3D(_squared(from.basis), target))

## Slides a resting die from one transform to another with a small hop.
func _move_die(d: DiceRigidBody3D, from: Transform3D, to: Transform3D) -> void:
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		if is_instance_valid(d):
			var lifted := from.interpolate_with(to, t)
			lifted.origin.y += sin(t * PI) * 0.08
			d.global_transform = lifted
	, 0.0, 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## `basis` turned about the vertical axis to the nearest quarter turn, so a die
## resting flat keeps the same face up but sits square.
func _squared(basis: Basis) -> Basis:
	var axis := basis.x if absf(basis.x.y) < 0.5 else basis.z
	var angle := atan2(axis.z, axis.x)
	var target_angle := roundf(angle / (PI * 0.5)) * (PI * 0.5)
	return Basis(Vector3.UP, angle - target_angle) * basis

## Lights a die's body with `color` (alpha 0 turns the light off). Ignores keys
## that aren't in the tray.
func set_die_mark(key: int, color: Color) -> void:
	var d: DiceRigidBody3D = _dice.get(key)
	if d is BoneDie:
		(d as BoneDie).set_mark(color)

## `filter` is called with a die's key and returns whether it can be clicked now.
func set_pick_filter(filter: Callable) -> void:
	_pick_filter = filter

## Throws one die per DieDef (die i gets keys[i], replacing any die already in
## the tray with that key) and waits for them all to settle. Dice with other
## keys stay put. Returns the face number each thrown die landed on, in order.
func roll(defs: Array[DieDef], keys: Array[int]) -> Array[int]:
	var count := defs.size()
	var thrown: Array[DiceRigidBody3D] = []
	for i in range(count):
		remove_die(keys[i])
		var d: DiceRigidBody3D = die_scene.instantiate()
		d.rotation = VectorUtils.randv3_range_simple(0.0, TAU, true)
		_world.add_child(d)
		if d is BoneDie:
			(d as BoneDie).apply_faces(defs[i].faces)
		# Lined up along the left edge, spread front to back so they don't overlap.
		var t := (float(i) + 0.5) / float(count)
		d.global_position = Vector3(-_half_w + 0.25, spawn_height, lerpf(-_half_d * 0.7, _half_d * 0.7, t))
		d.gravity_scale = gravity_scale
		_dice[keys[i]] = d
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

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var key := _key_at((event as InputEventMouseMotion).position)
		var pickable: bool = key >= 0 and _pick_filter.is_valid() and _pick_filter.call(key)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if pickable else Control.CURSOR_ARROW
	elif event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			var key := _key_at(click.position)
			if key >= 0:
				die_clicked.emit(key)

## The key of the die under a point of this control, or -1. The tray stretches
## its viewport to its own size, so a control position is a viewport position.
func _key_at(point: Vector2) -> int:
	if _camera == null:
		return -1
	var from := _camera.project_ray_origin(point)
	var query := PhysicsRayQueryParameters3D.create(from, from + _camera.project_ray_normal(point) * 20.0)
	query.exclude = [_floor_body.get_rid(), _wall_body.get_rid()]   # only the dice
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return -1
	var key: Variant = _dice.find_key(hit["collider"])
	return -1 if key == null else key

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

	# A darker strip along the front edge: the rail where kept dice sit.
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = felt_color.darkened(0.45)
	rail_mat.roughness = 1.0
	_rail_mesh = PlaneMesh.new()
	_rail_mesh.material = rail_mat
	var rail_vis := MeshInstance3D.new()
	rail_vis.mesh = _rail_mesh
	rail_vis.name = "Rail"
	_world.add_child(rail_vis)

	_floor_body = StaticBody3D.new()
	_floor_body.physics_material_override = load("res://assets/floor_physics_material.tres")
	_world.add_child(_floor_body)
	_floor_shape = BoxShape3D.new()
	var floor_col := CollisionShape3D.new()
	floor_col.shape = _floor_shape
	floor_col.position = Vector3(0.0, -0.1, 0.0)
	_floor_body.add_child(floor_col)

	# Invisible walls on all four sides, plus a lid so nothing escapes upward.
	_wall_body = StaticBody3D.new()
	_wall_body.physics_material_override = load("res://assets/walls_physics_material.tres")
	_world.add_child(_wall_body)
	for i in range(4):
		var col := CollisionShape3D.new()
		col.shape = BoxShape3D.new()
		_wall_body.add_child(col)
		_walls.append(col)
	_ceiling = CollisionShape3D.new()
	_ceiling.shape = BoxShape3D.new()
	_wall_body.add_child(_ceiling)

## Fits the floor, walls and camera to the container's current size.
func _layout() -> void:
	if size.x < 1.0 or size.y < 1.0 or _camera == null:
		return
	_half_d = tray_depth * 0.5
	_half_w = _half_d * size.x / size.y

	_camera.size = tray_depth
	_floor_mesh.size = Vector2(_half_w * 2.0, tray_depth)
	_floor_shape.size = Vector3(_half_w * 2.0 + 1.0, 0.2, tray_depth + 1.0)
	_rail_mesh.size = Vector2(_half_w * 2.0, rail_depth)
	(_world.get_node("Rail") as MeshInstance3D).position = Vector3(0.0, 0.002, _half_d - rail_depth * 0.5)

	const T := 0.2      # wall thickness
	const H := 2.0      # wall height
	var long := _half_w * 2.0 + T * 2.0
	var short := tray_depth + T * 2.0
	var specs := [
		[Vector3(-_half_w - T * 0.5, H * 0.5, 0.0), Vector3(T, H, short)],
		[Vector3(_half_w + T * 0.5, H * 0.5, 0.0), Vector3(T, H, short)],
		[Vector3(0.0, H * 0.5, -_half_d - T * 0.5), Vector3(long, H, T)],
		[Vector3(0.0, H * 0.5, _half_d - rail_depth + T * 0.5), Vector3(long, H, T)],   # in front of the rail
	]
	for i in range(4):
		_walls[i].position = specs[i][0]
		(_walls[i].shape as BoxShape3D).size = specs[i][1]
	_ceiling.position = Vector3(0.0, 1.2, 0.0)
	(_ceiling.shape as BoxShape3D).size = Vector3(long, T, short)
