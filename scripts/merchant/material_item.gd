class_name MaterialItem
extends MerchantItem

## Sells a crafting material for the dice-building mechanic. Materials are just
## named counts in the run's inventory.

@export var material_id: StringName = &""
@export var amount := 1

func apply(run: RunState) -> void:
	run.add_material(material_id, amount)
