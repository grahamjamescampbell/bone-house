class_name DiceSideManager extends Node3D

var sides: Array[DiceSide]

func _ready() -> void:
    for side: DiceSide in get_children():
        sides.append(side)

func higher_side(a: DiceSide, b: DiceSide) -> DiceSide:
    return a if a.global_position.y > b.global_position.y else b

func get_highest_side() -> DiceSide:
    return sides.reduce(higher_side)
