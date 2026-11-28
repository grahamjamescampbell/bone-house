class_name RunState
extends RefCounted

## The run: everything that survives from one sitting at a Table to the next
## (wallet, debt, progress, dice owned), following design-docs/design-reset.md
## and the-merchant.md. Numbers marked PLACEHOLDER are not yet decided in the
## design docs; they are here only so the loop runs end to end.

const DEFAULT_DIE := "Default die"

# Floor and opponents
const TABLES_PER_FLOOR := 3   # PLACEHOLDER: opponents to beat before the boss
const PLAYER_HP := 20         # PLACEHOLDER
const OPPONENT_HP := 20       # PLACEHOLDER
const BOSS_HP := 30           # PLACEHOLDER: a "more powerful opponent"

# Money
const STARTING_DEBT := 1000   # PLACEHOLDER: "a huge amount of debt"
const WIN_BONUS_BASE := 3     # PLACEHOLDER: small bonus for beating an opponent, rising each table
const BOSS_WINNINGS := 30     # PLACEHOLDER: "significant winnings"

# The Merchant. Dice are sold for Coin by name; further kinds of die (special
# dice) go in DIE_PRICES later, at higher prices. The library is deliberately
# not capped, so there is no library-extension upgrade.
const DIE_PRICES := {DEFAULT_DIE: 10}   # PLACEHOLDER prices
const HAND_SIZE := 5                    # starting hand size
const HAND_SIZE_MAX := 10               # PLACEHOLDER
const HAND_UPGRADE_BASE := 5            # PLACEHOLDER: Favour for the first hand extension
const HAND_UPGRADE_STEP := 5            # PLACEHOLDER: each further extension costs this much more

var coin := 0
var favor := 0
var debt := STARTING_DEBT
var table_index := 0              # 0-based; equal to TABLES_PER_FLOOR means the boss table
var floor_complete := false
var matches_played := 0           # the Merchant unlocks after the first match
var library: Array[String] = []   # every die the player owns
var hand_size := HAND_SIZE        # how many dice are rolled at a table
var hand: Array[int] = []         # library indices of the dice in the hand

func _init() -> void:
	for i in range(HAND_SIZE):
		add_die(DEFAULT_DIE)

func merchant_unlocked() -> bool:
	return matches_played >= 1

# ---------------------------------------------------------------- opponents --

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
	return BOSS_WINNINGS if is_boss() else WIN_BONUS_BASE * (table_index + 1)

## Beating the current table: the player takes the winnings and one of the
## opponent's dice, and moves on. Returns {"bonus": Coin won, "die": die taken}.
func beat_table() -> Dictionary:
	var bonus := win_bonus()
	var die_name: String
	if is_boss():
		die_name = "Boss die (unique, still to be designed)"
		floor_complete = true
	else:
		die_name = "Die from %s" % opponent_name().capitalize()
		table_index += 1
	coin += bonus
	add_die(die_name)
	return {"bonus": bonus, "die": die_name}

# ------------------------------------------------------------------- wallet --

func pay_debt() -> void:
	var paid := mini(coin, debt)
	coin -= paid
	debt -= paid

## Spends Coin if the player can afford it. Returns whether it was spent.
func spend_coin(price: int) -> bool:
	if coin < price:
		return false
	coin -= price
	return true

# --------------------------------------------------------------------- dice --

func hand_upgrade_price() -> int:
	return HAND_UPGRADE_BASE + HAND_UPGRADE_STEP * (hand_size - HAND_SIZE)

func can_extend_hand() -> bool:
	return hand_size < HAND_SIZE_MAX

## Adds a die to the library, and to the hand if there is room.
func add_die(die_name: String) -> void:
	library.append(die_name)
	if hand.size() < hand_size:
		hand.append(library.size() - 1)

## Buys a die from the Merchant's list for Coin. Returns whether it was bought.
func buy_die(die_name: String) -> bool:
	if not DIE_PRICES.has(die_name) or not spend_coin(DIE_PRICES[die_name]):
		return false
	add_die(die_name)
	return true

## Spends Favour on one more hand slot, filled with the first die not already in
## the hand. Returns whether it was bought.
func buy_hand_slot() -> bool:
	var price := hand_upgrade_price()
	if not can_extend_hand() or favor < price:
		return false
	favor -= price
	hand_size += 1
	fill_hand()
	return true

func toggle_in_hand(index: int) -> void:
	if hand.has(index):
		hand.erase(index)
	elif hand.size() < hand_size:
		hand.append(index)

## Tops the hand up from the library so it is always full when sitting down.
func fill_hand() -> void:
	for i in range(library.size()):
		if hand.size() >= hand_size:
			return
		if not hand.has(i):
			hand.append(i)
