class_name DieItem
extends MerchantItem

## Sells a die. `die` is its layout; leave it empty for the standard die. Each
## purchase adds the player's own independent copy to their library.

@export var die: DieDef

func apply(run: RunState) -> void:
	run.add_die((die if die != null else DieDef.standard()).copy())
