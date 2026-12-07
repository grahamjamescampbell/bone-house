class_name ModifierItem
extends MerchantItem

## Sells a player modifier. The run keeps a list of the modifiers it owns;
## what each one does is up to that modifier.

@export var modifier_id: StringName = &""

func can_apply(run: RunState) -> bool:
	return not run.has_modifier(modifier_id)

func apply(run: RunState) -> void:
	run.add_modifier(modifier_id)
