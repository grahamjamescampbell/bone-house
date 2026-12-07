class_name DiceRigidBody3D extends RigidBody3D

enum State {
    # Default rigid body behaviour
    FREE,
    # Rolling and trying to transit to LOCKED
    ROLLING,
    # Static and roll result is available
    LOCKED,
}

@export var allow_cocked: bool = false
@export var show_label: bool = false:
    set(val):
        show_label = val
        if num_lbl:
            num_lbl.visible = show_label

@export_group("Limits")
@export_range(0.0, 20, 0.1, "or_greater") var linear_velocity_limit: float = 5
@export_range(0.0, 20, 0.1, "or_greater") var angular_velocity_limit: float = 10
@export_group("")

@onready var sides: DiceSideManager = %DiceSideManager

@onready var num_lbl: Label3D = %NumberLabel3D

var _num_lbl_stable_clr: Color = Color("#caffbf", 1.0)
var _num_lbl_wrong_clr: Color = Color("#ffadad", 1.0)

var state: State = State.FREE

func _init() -> void:
    continuous_cd = true

func _ready() -> void:
    num_lbl.visible = show_label

func _physics_process(_delta: float) -> void:
    if num_lbl:
        num_lbl.text = str(sides.get_highest_side().number) if sides else "?"
        num_lbl.modulate = _num_lbl_stable_clr if is_stable() else _num_lbl_wrong_clr

    if state == State.ROLLING:
        if is_stable():
            set_locked()

func _integrate_forces(p_state: PhysicsDirectBodyState3D) -> void:
    if linear_velocity_limit:
        p_state.linear_velocity = p_state.linear_velocity.clampf(
            - linear_velocity_limit, linear_velocity_limit)

    if angular_velocity_limit:
        p_state.angular_velocity = p_state.angular_velocity.clampf(
            - angular_velocity_limit, angular_velocity_limit)

func is_moving(tolerance: float = 0.01) -> bool:
    return (
        abs(linear_velocity.length())
        + abs(angular_velocity.length())
        > tolerance
    )

func is_stable() -> bool:
    if is_moving():
        return false

    if allow_cocked:
        return true

    if sides:
        return sides.get_highest_side().is_stable()

    return false

func set_free() -> void:
    state = State.FREE
    freeze = false

func set_rolling(wait_frames: int = 5) -> void:
    for i in wait_frames:
        # FIXME: exception when removed from tree
        # TODO: add one more state between free and rolling?
        await get_tree().physics_frame
    state = State.ROLLING
    freeze = false

func set_locked() -> void:
    state = State.LOCKED
    freeze = true

func collision_enable() -> void:
    collision_mask = 1

func collision_disable() -> void:
    collision_mask = 0

func throw(direction: Vector3, strength: float, angular_impulse: Vector3) -> void:
    can_sleep = true
    sleeping = false

    apply_central_impulse(direction * strength * mass)
    # await get_tree().physics_frame
    apply_torque_impulse(angular_impulse * mass)
