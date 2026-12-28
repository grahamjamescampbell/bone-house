class_name FloorColors
extends Resource

## The colour of each of the nine floors, in order: floor 1 is the first colour. The values
## live in data/ui/floor_colors.tres, so they can be edited in the Inspector. The title
## screen and main menu show the colour of the highest floor the player has ever reached
## (see Profile), so a new player sees floor 1's colour.
##
## Floors are numbered from 1 here (floor 1 is the first floor the player sees).
## RunState.floor_index counts from 0, so floor number = floor_index + 1.

const DEFAULT_PATH := "res://data/ui/floor_colors.tres"

@export var colors: Array[Color] = []

static var _default: FloorColors

## The shared palette loaded from DEFAULT_PATH (loaded once).
static func palette() -> FloorColors:
	if _default == null:
		_default = load(DEFAULT_PATH)
	return _default

## The colour for floor `floor_number` (1 to 9). A number outside that range uses the nearest end.
func color_for_floor(floor_number: int) -> Color:
	return colors[clampi(floor_number, 1, colors.size()) - 1]

## The colour of the highest floor this player has ever reached.
static func highest_reached() -> Color:
	return palette().color_for_floor(Profile.highest_floor())
