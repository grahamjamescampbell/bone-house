class_name DiceSide extends Marker3D

@export var number: int

const PARALLEL_TOLERANCE = 0.001

func _init() -> void:
    gizmo_extents = 0.02

static func create(
    p_position: Vector3,
    p_rotation: Vector3,
    p_number: int,
) -> DiceSide:
    var side := DiceSide.new()
    side.position = p_position
    side.rotation = p_rotation
    side.number = p_number
    side.name = "Side_" + str(p_number)
    return side

func is_parallel(vec: Vector3 = Vector3.UP) -> bool:
    return abs(global_basis.orthonormalized().tdoty(vec)) > 1 - PARALLEL_TOLERANCE

func is_stable() -> bool:
    # NOTE: You might also want to check if the dice is touching the ground plane, etc.
    return is_parallel()
