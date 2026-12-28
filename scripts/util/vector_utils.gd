class_name VectorUtils
extends RefCounted

## Small helpers for random vectors.

## A vector with each component picked at random between the matching components of
## `from` and `to`; with `rand_sign`, each component also gets a random sign.
static func randv3_range(from: Vector3, to := Vector3.ZERO, rand_sign := false) -> Vector3:
	var res := Vector3(
		randf_range(from.x, to.x),
		randf_range(from.y, to.y),
		randf_range(from.z, to.z),
	)
	if rand_sign:
		res.x *= _random_sign()
		res.y *= _random_sign()
		res.z *= _random_sign()
	return res

## The same range on all three axes.
static func randv3_range_simple(from: float, to := 0.0, rand_sign := false) -> Vector3:
	return randv3_range(Vector3(from, from, from), Vector3(to, to, to), rand_sign)

static func _random_sign() -> float:
	return -1.0 if randf() < 0.5 else 1.0
