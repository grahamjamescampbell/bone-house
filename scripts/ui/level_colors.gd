class_name LevelColors
extends Resource

## The colour of each of the nine levels (floors), in order: level 1 is the first colour.
## The values live in data/ui/level_colors.tres, so they can be edited in the Inspector.
## The title screen and main menu show the colour of the highest level the player has
## ever reached (see Profile), so a new player sees level 1's colour.

const DEFAULT_PATH := "res://data/ui/level_colors.tres"

@export var colors: Array[Color] = []

static var _default: LevelColors

## The shared palette loaded from DEFAULT_PATH (loaded once).
static func palette() -> LevelColors:
	if _default == null:
		_default = load(DEFAULT_PATH)
	return _default

## The colour for `level` (1 to 9). A level outside that range uses the nearest end.
func color_for_level(level: int) -> Color:
	return colors[clampi(level, 1, colors.size()) - 1]

## The colour of the highest level this player has ever reached.
static func highest_reached() -> Color:
	return palette().color_for_level(Profile.highest_level())
