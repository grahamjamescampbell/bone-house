class_name Profile
extends RefCounted

## What the game remembers between launches (not between runs): whether the player has
## been through the opening tutorial, and the highest level (floor) they have reached. It lives in a
## small text file in Godot's per-user folder (user://profile.cfg).

const PATH := "user://profile.cfg"
const SECTION := "progress"

static func tutorial_done() -> bool:
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return false
	return config.get_value(SECTION, "tutorial_done", false)

static func set_tutorial_done(done: bool) -> void:
	var config := ConfigFile.new()
	config.load(PATH)   # keep anything else already saved; a missing file is fine
	config.set_value(SECTION, "tutorial_done", done)
	config.save(PATH)

## The highest level (1 to 9) the player has ever reached. Starts at 1.
static func highest_level() -> int:
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return 1
	return config.get_value(SECTION, "highest_level", 1)

## Remembers `level` if it is higher than any reached before.
static func record_level(level: int) -> void:
	if level <= highest_level():
		return
	var config := ConfigFile.new()
	config.load(PATH)
	config.set_value(SECTION, "highest_level", level)
	config.save(PATH)
