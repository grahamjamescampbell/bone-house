class_name DieSide
extends Marker3D

## One side of a BoneDie3D: a marker whose local Y axis points out of the face, numbered 1 to 6.
## The face that ends up pointing up is the one that was rolled.

## How close to straight up (or down) the side's axis must be to count as flat.
const FLAT_TOLERANCE := 0.001

@export var number: int

func _init() -> void:
	gizmo_extents = 0.02   # editor only: the size of the marker's arrows

## Whether this side is lying flat, facing straight up or straight down.
func is_flat() -> bool:
	return absf(global_basis.orthonormalized().tdoty(Vector3.UP)) > 1.0 - FLAT_TOLERANCE
