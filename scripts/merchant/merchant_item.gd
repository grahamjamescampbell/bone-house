class_name MerchantItem
extends Resource

## One thing The Merchant can sell. Each item is a resource file in
## data/merchant/, so adding or retuning stock means adding or editing a file,
## not touching the Merchant screen. The subclasses (DieItem, MaterialItem,
## HandSlotItem, ModifierItem) each know how to apply themselves to the run.
##
## A plain MerchantItem does nothing when bought; with `available` off it is
## shown as "not built yet", which is how planned stock is listed.

enum Category { DIE, MATERIAL, UPGRADE, MODIFIER }
enum Currency { COIN, FAVOR }

@export var id: StringName = &""
@export var display_name := ""
@export_multiline var description := ""
@export var category := Category.DIE
@export var currency := Currency.COIN
@export var price := 0
## Extra cost for each time this item has already been bought (rising prices).
@export var price_step := 0
## How many times the item can be bought in a run. 0 means no limit.
@export var max_purchases := 0
## False lists the item as "not built yet" and makes it unbuyable.
@export var available := true
## Lower numbers are listed first.
@export var sort_order := 0

func price_for(run: RunState) -> int:
	return price + price_step * run.times_bought(id)

func is_maxed(run: RunState) -> bool:
	return max_purchases > 0 and run.times_bought(id) >= max_purchases

## Extra conditions beyond price and purchase limits (subclasses override).
func can_apply(_run: RunState) -> bool:
	return true

## What buying it does to the run (subclasses override).
func apply(_run: RunState) -> void:
	pass

## Wares are the physical goods (dice and materials, usually Coin); upgrades are
## everything that changes how the player plays (usually Favour).
func is_ware() -> bool:
	return category == Category.DIE or category == Category.MATERIAL

func currency_name() -> String:
	return "Coin" if currency == Currency.COIN else "Favour"

## The label for the item's button, given the run it would be bought in.
func button_text(run: RunState) -> String:
	if is_maxed(run) or not can_apply(run):
		return "%s  -  owned" % display_name if max_purchases == 1 else "%s  -  maxed" % display_name
	return "%s  -  %d %s" % [display_name, price_for(run), currency_name()]
