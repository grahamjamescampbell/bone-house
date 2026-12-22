class_name VectorUtils extends RefCounted

static func randv3_range(
    from: Vector3, to: Vector3 = Vector3.ZERO, rand_sign: bool = false,
) -> Vector3:
    var res: Vector3 = Vector3(
        randf_range(from.x, to.x),
        randf_range(from.y, to.y),
        randf_range(from.z, to.z),
    )
    var signs: Array[int] = [-1, 1]
    if rand_sign:
        res.x *= signs.pick_random()
        res.y *= signs.pick_random()
        res.z *= signs.pick_random()

    return res

static func randv3_range_simple(
    from: float, to: float = 0.0, rand_sign: bool = false
) -> Vector3:
    return randv3_range(
        Vector3(from, from, from),
        Vector3(to, to, to),
        rand_sign,
    )
