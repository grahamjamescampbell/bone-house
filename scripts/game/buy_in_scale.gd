class_name BuyInScale
extends Resource

## How much the House charges to sit at a lost table again.
##
##   cost = base * floor_multiplier * table_multiplier
##               * (1 + linear * n + quadratic * n^2)
##
## where n is how many times that table has already been retried, rounded.
## `linear` sets how fast the early retries climb and `quadratic` how much the
## climb speeds up after that (0 for both: the price never changes). The two
## multiplier lists let every floor and every table have its own price level off
## the one `base`. Edit data/economy/retry_buy_in.tres in the inspector.

## The price of the first retry at the first table of the first floor.
@export var base := 50
## Fraction of the table's price added per retry already taken.
@export_range(0.0, 1.0, 0.01) var linear := 0.15
## Extra fraction added per retry squared: what makes the climb accelerate.
@export_range(0.0, 0.5, 0.005) var quadratic := 0.05
## Multiplier for each table of a floor, in order: table 1, table 2, ... and the
## boss table last. A floor with more tables than entries uses the last entry.
@export var table_multipliers := PackedFloat32Array([1.0, 1.5, 2.0, 3.0])
## Multiplier for each floor, in order. Floors beyond the list use the last entry.
@export var floor_multipliers := PackedFloat32Array([1.0, 2.0, 3.0])
## Prices are rounded to a multiple of this.
@export var rounding := 5

## The price of a retry after `retries` earlier retries at table `table_index`
## (0-based; the boss table follows the last ordinary one) of floor `floor_index`
## (0-based).
func cost(retries: int, table_index: int, floor_index: int) -> int:
	var n := float(retries)
	var level := _pick(floor_multipliers, floor_index) * _pick(table_multipliers, table_index)
	return snappedi(roundi(base * level * (1.0 + linear * n + quadratic * n * n)), rounding)

## list[index], or the last entry when the list is shorter (1.0 for an empty list).
func _pick(list: PackedFloat32Array, index: int) -> float:
	if list.is_empty():
		return 1.0
	return list[clampi(index, 0, list.size() - 1)]
