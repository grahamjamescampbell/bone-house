class_name HandSlotItem
extends MerchantItem

## Adds one slot to the hand (the number of dice rolled at a table). Price rises
## and the number of purchases is capped by the usual price_step / max_purchases.

func apply(run: RunState) -> void:
	run.hand_size += 1
	run.fill_hand()
