@tool
extends EditorScenePostImport
# Parses imported model for objects with name matching *REGEX_PATTERN* and
# replaces it with DiceSide

var REGEX_PATTERN := ".*_origin_(?<number>[0-9]+)"

func _post_import(scene: Node) -> Object:
    var origin_regex := RegEx.new()
    origin_regex.compile(REGEX_PATTERN)

    var sides: DiceSideManager = DiceSideManager.new()
    sides.name = "DiceSideManager"
    scene.replace_by(sides)

    print_rich("Looking for sides to export...")
    assert(sides)
    for node: Node3D in sides.get_children():
        var result := origin_regex.search(node.name)

        if not result:
            continue

        print_rich("Post-import: found side [b]%s[/b]" % [node.name])

        var number_str: String = result.get_string("number")
        assert(number_str, "Number not found")
        var number: int = int(number_str)

        var marker := DiceSide.create(
            node.position, node.rotation, number)

        sides.add_child(marker)
        marker.owner = sides

        node.queue_free()

    return sides
