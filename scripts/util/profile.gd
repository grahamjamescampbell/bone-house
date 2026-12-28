class_name Profile
extends RefCounted

## What the game remembers between launches (not between runs): at the moment, the highest
## floor the player has reached. It lives in a small text file in Godot's per-user folder
## (user://profile.cfg).

const PATH := "user://profile.cfg"
const SECTION := "progress"

## The highest floor (1 to 9) the player has ever reached. Starts at 1.
static func highest_floor() -> int:
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return 1
	return config.get_value(SECTION, "highest_floor", 1)

## Remembers floor number `floor_number` (1 is the first floor) if it is higher than any reached before.
static func record_floor(floor_number: int) -> void:
	if floor_number <= highest_floor():
		return
	var config := ConfigFile.new()
	config.load(PATH)
	config.set_value(SECTION, "highest_floor", floor_number)
	config.save(PATH)
