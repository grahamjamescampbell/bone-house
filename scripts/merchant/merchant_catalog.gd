class_name MerchantCatalog
extends RefCounted

## Everything The Merchant could sell: every item resource in CATALOG_DIR,
## sorted by sort_order. Which items are for sale at a given moment (stock that
## refreshes, items that unlock later) will filter this list.

const CATALOG_DIR := "res://data/merchant/"

static var _items: Array[MerchantItem] = []

static func items() -> Array[MerchantItem]:
	if _items.is_empty():
		_load()
	return _items

static func _load() -> void:
	for file in DirAccess.get_files_at(CATALOG_DIR):
		# Exported games rename resources to "<name>.tres.remap".
		var name := file.trim_suffix(".remap")
		if not name.ends_with(".tres"):
			continue
		var item := load(CATALOG_DIR + name) as MerchantItem
		if item != null:
			_items.append(item)
	_items.sort_custom(func(a: MerchantItem, b: MerchantItem) -> bool:
		return a.sort_order < b.sort_order)
