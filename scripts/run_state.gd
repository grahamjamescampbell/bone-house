class_name RunState
extends RefCounted

## The run: everything that survives from one sitting at a Table to the next,
## following design-docs/design-reset.md. Numbers marked PLACEHOLDER are not yet
## decided in the design doc; they are here only so the loop runs end to end.

const TABLES_PER_FLOOR := 3   # PLACEHOLDER: opponents to beat before the boss
const STARTING_DEBT := 1000   # PLACEHOLDER: "a huge amount of debt"
const PLAYER_HP := 20         # PLACEHOLDER
const OPPONENT_HP := 20       # PLACEHOLDER
const BOSS_HP := 30           # PLACEHOLDER: a "more powerful opponent"
const WIN_BONUS_BASE := 3     # PLACEHOLDER: small bonus for beating an opponent, rising each table
const BOSS_WINNINGS := 30     # PLACEHOLDER: "significant winnings"
const HAND_SIZE := 5

var debt := STARTING_DEBT
var table_index := 0          # 0-based; equal to TABLES_PER_FLOOR means the boss table
var floor_complete := false
var library: Array[String] = []   # every die the player owns; only HAND_SIZE are rolled

func _init() -> void:
	for i in range(HAND_SIZE):
		library.append("Standard die")

func is_boss() -> bool:
	return table_index >= TABLES_PER_FLOOR

func opponent_name() -> String:
	return "THE BOSS" if is_boss() else "DEALER %d" % (table_index + 1)

func opponent_hp() -> int:
	return BOSS_HP if is_boss() else OPPONENT_HP

func table_label() -> String:
	if is_boss():
		return "the Boss table"
	return "table %d of %d" % [table_index + 1, TABLES_PER_FLOOR]

## Winnings for beating the current opponent; beating successive opponents pays more.
func win_bonus() -> int:
	if is_boss():
		return BOSS_WINNINGS
	return WIN_BONUS_BASE * (table_index + 1)

## Beating the current table: the player takes one of the opponent's dice and
## moves on. Returns the name of the die taken.
func beat_table() -> String:
	var die_name: String
	if is_boss():
		die_name = "Boss die (unique, still to be designed)"
		floor_complete = true
	else:
		die_name = "Die from %s" % opponent_name().capitalize()
		table_index += 1
	library.append(die_name)
	return die_name
