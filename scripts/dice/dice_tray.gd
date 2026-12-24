class_name DiceTray
extends SubViewportContainer

## A 3D dice tray that sits inside the 2D table UI. It owns its own 3D world
## (a SubViewport), a felt floor, invisible walls and a top-down camera, and
## throws pawsgineer's physics d6 into it.
##
## roll(defs, keys) throws one die per DieDef, waits until every one has come
## to rest flat on a face, and returns the side numbers (1-6) in throw order.
## What a number MEANS is that die's DieDef (def.face_for(number)). Dice
## that can show faces (BoneDie3D) are painted from their DieDef before the throw.
##
## Every die in the tray has a key (the caller's own id for it). Throwing a key
## again replaces that die; dice with other keys stay exactly where they are, so
## a round's kept dice sit still while the rest are rerolled. The player clicks dice
## in the tray: die_clicked(key) is emitted, and set_pick_filter() says which
## dice may be clicked (for the pointing-hand cursor).
##
## Skulls get their own tray at the left end of the front edge, the mirror of
## the kept dice on the right. slam_skull(key) lifts a skulled die, turns it so
## the skull picture is the right way up, and slams it into the next slot. Once
## there, its skull picture gets bigger with each skull, swells in a slow loop,
## and shakes when a skull lands (see the Skull icons settings).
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

@export_group("Skull tray")
## Seconds for a skulled die to fly to its slot.
@export var skull_travel_time: float = 0.38
## Seconds for the final slam down onto the tray.
@export var skull_slam_time: float = 0.09
## How high above the tray the die lifts before slamming down.
@export var skull_lift: float = 0.2
## Camera shake when a skull lands: world units at the start, and seconds.
@export var slam_shake_amount: float = 0.012
@export var slam_shake_time: float = 0.25

@export_group("Skull icons")
## Size of the skull picture on the dice in the skull tray with 1, 2 and 3 skulls there.
@export var skull_level_scale: Array[float] = [1.0, 1.25, 2.0]
## Seconds for one slow swell and return, and how far it swells (0.2 = 1.2x).
@export var skull_pulse_period: float = 1.6
@export var skull_pulse_growth: float = 0.2
## A skull picture grows in over this long when its die lands.
@export var skull_pop_time: float = 0.32
## Left-right shaking when a skull lands: pixels at the start, seconds, and shakes per second.
@export var skull_shake_pixels: float = 7.0
@export var skull_shake_time: float = 0.45
@export var skull_shake_hz: float = 16.0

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
var _skull_rail: Array[int] = []   # keys of the skulled dice, in the order they landed
var _skull_rest := {}              # key -> where that die rests in the skull tray
var _skull_landed := {}            # key -> tray clock time when it landed
var _skull_sprite := {}            # key -> its skull Sprite3D
var _skull_pixel_size := {}        # key -> that sprite's normal pixel_size
var _clock := 0.0
var _shake_started := -100.0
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
	_forget_skulls()

## Takes the die with this key out of the tray (used when its result has been
## banked into the Critical Hit panel).
func remove_die(key: int) -> void:
	var d: DiceRigidBody3D = _dice.get(key)
	if d and is_instance_valid(d):
		d.queue_free()
	_dice.erase(key)
	if _rail.has(key):
		_rail.erase(key)
		_arrange_rail()
	if _skull_rail.has(key):
		_skull_rail.erase(key)
		_skull_rest.erase(key)
		_skull_landed.erase(key)
		_skull_sprite.erase(key)
		_skull_pixel_size.erase(key)

## Slides the die with this key onto the rail at the front of the tray, after
## the dice already there. A die on the rail is locked: it stays there until the
## tray is cleared.
func move_to_rail(key: int) -> void:
	if not _dice.has(key) or _rail.has(key):
		return
	_rail.append(key)
	_arrange_rail()

## Lifts the skulled die with this key, turns it so its skull is the right way
## up, and slams it into the next slot of the skull tray. Returns the moment it
## lands (so the caller can add the skull to the tracker then). The die stays
## there, with its skull picture swelling and growing, until the tray is cleared.
func slam_skull(key: int) -> void:
	var d: DiceRigidBody3D = _dice.get(key)
	if d == null or not (d is BoneDie3D) or _skull_rail.has(key):
		return
	var slot := _skull_rail.size()
	_skull_rail.append(key)

	var side := d.sides.get_highest_side()
	var sprite := side.get_node("Face") as Sprite3D
	var from := d.global_transform
	var rest := Vector3(-_half_w + 0.2 + slot * rail_spacing, from.origin.y, _half_d - rail_depth * 0.5)
	# Turn the die so the skull lies flat, facing the camera, with its top toward
	# the top of the screen: work out where the picture is on the die, then place
	# the die so the picture ends up where we want it.
	var sprite_on_die := from.basis.inverse() * sprite.global_basis
	var wanted := Basis(Vector3.RIGHT, Vector3(0.0, 0.0, -1.0), Vector3.UP)
	var to_basis := (wanted * sprite_on_die.inverse()).orthonormalized()
	var lifted := Vector3(rest.x, rest.y + skull_lift, rest.z)

	_skull_rest[key] = rest
	_skull_sprite[key] = sprite
	_skull_pixel_size[key] = sprite.pixel_size

	var tween := d.create_tween()
	tween.tween_method(func(t: float) -> void:
		d.global_transform = Transform3D(from.basis.slerp(to_basis, t), from.origin.lerp(lifted, t) + Vector3(0.0, sin(t * PI) * 0.05, 0.0))
	, 0.0, 1.0, skull_travel_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(t: float) -> void:
		d.global_transform = Transform3D(to_basis, lifted.lerp(rest, t))
	, 0.0, 1.0, skull_slam_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# The tray's own timer, so the caller is never left waiting if the die is removed.
	await get_tree().create_timer(skull_travel_time + skull_slam_time).timeout
	if not is_instance_valid(d) or not _skull_rail.has(key):
		return
	_skull_landed[key] = _clock
	_shake_started = _clock
	set_process(true)
	# A little bounce as it settles.
	var bounce := d.create_tween()
	bounce.tween_method(func(h: float) -> void:
		d.global_position.y = rest.y + h
	, 0.03, 0.0, 0.16).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

func _forget_skulls() -> void:
	_skull_rail.clear()
	_skull_rest.clear()
	_skull_landed.clear()
	_skull_sprite.clear()
	_skull_pixel_size.clear()
	if _camera != null:
		_camera.position = Vector3(0.0, 5.0, 0.0)
	set_process(false)

func _process(delta: float) -> void:
	_clock += delta
	var units_per_px := tray_depth / maxf(size.y, 1.0)
	var level := clampi(_skull_landed.size(), 1, skull_level_scale.size())   # counts only dice that have landed
	var base := skull_level_scale[level - 1]
	var pulse := 1.0 + skull_pulse_growth * (0.5 - 0.5 * cos(TAU * _clock / skull_pulse_period))
	for key in _skull_landed:
		var d: DiceRigidBody3D = _dice.get(key)
		if d == null or not is_instance_valid(d):
			continue
		var age: float = _clock - _skull_landed[key]
		# Shaking left and right when a skull lands, dying away.
		var burst := skull_shake_pixels * maxf(0.0, 1.0 - age / skull_shake_time) * units_per_px
		d.global_position.x = _skull_rest[key].x + sin(_clock * TAU * skull_shake_hz) * burst
		# And the skull picture grows in, then swells and grows with the count.
		var pop := 0.4 + 0.6 * _pop_curve(age / skull_pop_time)
		var sprite: Sprite3D = _skull_sprite[key]
		sprite.pixel_size = _skull_pixel_size[key] * base * pulse * pop
	# Camera shake when a skull slams down.
	var shake := slam_shake_amount * maxf(0.0, 1.0 - (_clock - _shake_started) / slam_shake_time)
	_camera.position = Vector3(sin(_clock * 71.0) * shake, 5.0, cos(_clock * 53.0) * shake)

## Grow-in curve: 0 at the start, a little overshoot, then 1 (`p` runs 0 to 1).
static func _pop_curve(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return 1.0 + 2.70158 * pow(p - 1.0, 3.0) + 1.70158 * pow(p - 1.0, 2.0)

## Pulses a die red (it is one of the dice that can go into the Critical Hit bank now).
func set_die_pulse(key: int, on: bool) -> void:
	var d: DiceRigidBody3D = _dice.get(key)
	if d is BoneDie3D:
		(d as BoneDie3D).set_pulse(on)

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
	# Bound to the die, so the move simply stops if the die is removed meanwhile.
	var tween := d.create_tween()
	tween.tween_method(func(t: float) -> void:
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
	if d is BoneDie3D:
		(d as BoneDie3D).set_mark(color)

## Where the die with this key is on screen (the centre of its top, in global
## coordinates), or the centre of the tray if there is no such die.
func screen_position_of(key: int) -> Vector2:
	var d: DiceRigidBody3D = _dice.get(key)
	if d == null or _camera == null:
		return global_position + size * 0.5
	return global_position + _camera.unproject_position(d.global_position)

## `filter` is called with a die's key and returns whether it can be clicked now.
func set_pick_filter(filter: Callable) -> void:
	_pick_filter = filter

## Throws one die per DieDef (die i gets keys[i], replacing any die already in
## the tray with that key) and waits for them all to settle. Dice with other
## keys stay put. Returns the side number each thrown die landed on, in order.
func roll(defs: Array[DieDef], keys: Array[int]) -> Array[int]:
	var count := defs.size()
	var thrown: Array[DiceRigidBody3D] = []
	for i in range(count):
		remove_die(keys[i])
		var d: DiceRigidBody3D = die_scene.instantiate()
		d.rotation = VectorUtils.randv3_range_simple(0.0, TAU, true)
		_world.add_child(d)
		if d is BoneDie3D:
			(d as BoneDie3D).apply_faces(defs[i].faces)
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
