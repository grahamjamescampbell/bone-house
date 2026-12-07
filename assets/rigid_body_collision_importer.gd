@tool
extends EditorScenePostImport
# Godot exports collision shapes as child of StaticBody3D, to use it with
# RigidBody3D we only import CollisionShape3D

func _post_import(scene: Node) -> Object:
    print_rich("Looking for collision to export...")
    var col_shape := find_col_shape(scene)
    prints("col_shape: %s" % col_shape)

    col_shape.owner = null
    return col_shape

func find_col_shape(node: Node) -> CollisionShape3D:
    prints("find_col_shape: %s" % node)
    if node == null:
        return node
    if node.is_class("CollisionShape3D"):
        return node

    for child in node.get_children():
        prints("child: %s" % child)
        var collision_shape := find_col_shape(child) as CollisionShape3D
        if collision_shape:
            prints("CollisionShape found: %s" % collision_shape)
            node.owner = null
            collision_shape.owner = null
            return collision_shape
        else:
            child.owner = null
            child.queue_free()

    return null
