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
const HAND_SIZE := 5          # starting hand size
const DIE_PRICE := 10         # PLACEHOLDER: Coin for one default die
const HAND_UPGRADE_BASE := 5  # PLACEHOLDER: Favour for the first hand extension
const HAND_UPGRADE_STEP := 5  # PLACEHOLDER: each further extension costs this much more
const HAND_SIZE_MAX := 10     # PLACEHOLDER
# The library is deliberately not capped (the library-extension upgrade is dropped).

var debt := STARTING_DEBT
var table_index := 0          # 0-based; equal to TABLES_PER_FLOOR means the boss table
var floor_complete := false
var library: Array[String] = []   # every die the player owns
var hand_size := HAND_SIZE        # how many dice are rolled at a table
var hand: Array[int] = []         # library indices of the dice in the hand
var matches_played := 0           # the Merchant unlocks after the first match

func _init() -> void:
	for i in range(HAND_SIZE):
		library.append("Standard die")
		hand.append(i)

func merchant_unlocked() -> bool:
	return matches_played >= 1

func hand_upgrade_price() -> int:
	return HAND_UPGRADE_BASE + HAND_UPGRADE_STEP * (hand_size - HAND_SIZE)

func can_extend_hand() -> bool:
	return hand_size < HAND_SIZE_MAX

## Adds a default die to the library, and to the hand if there is room.
func add_die(die_name: String) -> void:
	library.append(die_name)
	if hand.size() < hand_size:
		hand.append(library.size() - 1)

func extend_hand() -> void:
	hand_size += 1
	# Fill the new slot with the first library die not already in the hand.
	for i in range(library.size()):
		if not hand.has(i):
			hand.append(i)
			return

func toggle_in_hand(index: int) -> void:
	if hand.has(index):
		hand.erase(index)
	elif hand.size() < hand_size:
		hand.append(index)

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
	add_die(die_name)
	return die_name

## Tops the hand up from the library so it is always full when sitting down.
func fill_hand() -> void:
	for i in range(library.size()):
		if hand.size() >= hand_size:
			return
		if not hand.has(i):
			hand.append(i)
