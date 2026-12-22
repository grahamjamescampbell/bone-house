class_name RunState
extends RefCounted

## The run: everything that survives from one sitting at a Table to the next
## (wallet, debt, progress, dice owned, what has been bought), following
## design-docs/design-reset.md and the-merchant.md. Numbers marked PLACEHOLDER
## are not yet decided in the design docs; they are here only so the loop runs
## end to end. What The Merchant sells, and its prices, live in data/merchant/.

# Floor and Houses
const TABLES_PER_FLOOR := 3   # PLACEHOLDER: Houses to beat before the boss
const PLAYER_HEALTH := 20         # PLACEHOLDER
const HOUSE_HEALTH := 20       # PLACEHOLDER
const BOSS_HEALTH := 30           # PLACEHOLDER: a "more powerful opponent"

# Money
const STARTING_DEBT := 1000   # PLACEHOLDER: "a huge amount of debt"
const WIN_BONUS_BASE := 3     # PLACEHOLDER: small bonus for beating a House, rising each table
const BOSS_WINNINGS := 30     # PLACEHOLDER: "significant winnings"
## Debt borrowed to sit at a lost table again, by floor, table and how many
## retries that table has had (see BuyInScale; tune it in
## data/economy/retry_buy_in.tres).
const RETRY_SCALE: BuyInScale = preload("res://data/economy/retry_buy_in.tres")

const HAND_SIZE := 5          # starting hand size, and the number of starter dice

# Modifier ids (see ModifierItem).
const MOD_CRITICAL_HIT := &"critical_hit"

# Critical Hit modifier (design-docs/modifier-damage-critical-hit.txt). These
# will move onto the modifier itself once modifiers are their own classes.
const CRITICAL_HIT_ROWS := 3                # rows in the panel
const CRITICAL_HIT_SET_SIZE := 3            # Blades per row, all from a single throw
const CRITICAL_HIT_DAMAGE_FRACTION := 0.5   # of the House's max health, unblockable
const CRITICAL_HIT_BANK_PAYOUT_WIN := 100   # PLACEHOLDER: Coin for full rows when the table is won
const CRITICAL_HIT_BANK_PAYOUT_LOSS := 25   # PLACEHOLDER: Coin for full rows when the table is lost

var coin := 0
var favor := 0
var debt := STARTING_DEBT
var floor_index := 0              # 0-based; only the first floor exists so far
var table_index := 0              # 0-based; equal to TABLES_PER_FLOOR means the boss table
var floor_complete := false
var matches_played := 0           # the Merchant unlocks after the first match
var retry_pending := false        # the last table was lost: sitting again costs a borrowed buy-in
var retries_this_table := 0       # buy-ins already borrowed for the current table

var library: Array[DieDef] = []   # every die the player owns, each its own DieDef
var hand_size := HAND_SIZE        # how many dice the hand can hold
var hand: Array[int] = []         # library indices of the dice in the hand

var materials := {}               # material id -> count, for the dice-building mechanic
var modifiers: Array[StringName] = []   # ids of the modifiers the player owns
var _purchases := {}              # merchant item id -> times bought

func _init() -> void:
	for i in range(HAND_SIZE):
		add_die(DieDef.standard())

func merchant_unlocked() -> bool:
	return matches_played >= 1

# -------------------------------------------------------------------- Houses --

func is_boss() -> bool:
	return table_index >= TABLES_PER_FLOOR

func house_name() -> String:
	return "THE BOSS" if is_boss() else "DEALER %d" % (table_index + 1)

func house_health() -> int:
	return BOSS_HEALTH if is_boss() else HOUSE_HEALTH

func table_label() -> String:
	if is_boss():
		return "the Boss table"
	return "table %d of %d" % [table_index + 1, TABLES_PER_FLOOR]

## Winnings for beating the current House; beating successive Houses pays more.
func win_bonus() -> int:
	return BOSS_WINNINGS if is_boss() else WIN_BONUS_BASE * (table_index + 1)

## Beating the current table: the player takes the winnings and one of the
## House's dice, and moves on. Returns {"bonus": Coin won, "die": name of the die taken}.
func beat_table() -> Dictionary:
	var bonus := win_bonus()
	var die := DieDef.standard()
	if is_boss():
		die.display_name = "Boss die (unique, still to be designed)"
		floor_complete = true
	else:
		die.display_name = "Die from %s" % house_name().capitalize()
		table_index += 1
	retry_pending = false
	retries_this_table = 0
	coin += bonus
	add_die(die)
	return {"bonus": bonus, "die": die.display_name}

## The player lost the table and left it. Sitting down at it again means
## borrowing the buy-in (see borrow_buy_in()).
func lose_table() -> void:
	retry_pending = true

## What the next retry of the current table costs.
func buy_in_cost() -> int:
	return RETRY_SCALE.cost(retries_this_table, table_index, floor_index)

## Takes the buy-in for another go at a lost table: the House lends it, so it is
## added to the debt (no Coin changes hands). Does nothing if no buy-in is owed.
func borrow_buy_in() -> void:
	if retry_pending:
		debt += buy_in_cost()
		retries_this_table += 1
		retry_pending = false

# ------------------------------------------------------------------- wallet --

func pay_debt() -> void:
	var paid := mini(coin, debt)
	coin -= paid
	debt -= paid

## Whether the wallet holds `amount` of the given MerchantItem.Currency.
func can_afford(currency: MerchantItem.Currency, amount: int) -> bool:
	return (coin if currency == MerchantItem.Currency.COIN else favor) >= amount

func _spend(currency: MerchantItem.Currency, amount: int) -> void:
	if currency == MerchantItem.Currency.COIN:
		coin -= amount
	else:
		favor -= amount

# ----------------------------------------------------------------- purchases --

func times_bought(item_id: StringName) -> int:
	return _purchases.get(item_id, 0)

## Whether the item could be bought right now: for sale, not at its purchase
## limit, applicable to this run, and affordable.
func can_buy(item: MerchantItem) -> bool:
	return item.available and not item.is_maxed(self) and item.can_apply(self) \
			and can_afford(item.currency, item.price_for(self))

## Buys an item from The Merchant: pays, applies it, and counts the purchase.
## Returns whether it was bought.
func buy(item: MerchantItem) -> bool:
	if not can_buy(item):
		return false
	_spend(item.currency, item.price_for(self))
	item.apply(self)
	_purchases[item.id] = times_bought(item.id) + 1
	return true

# --------------------------------------------------------------------- dice --

## Adds a die to the library, and to the hand if there is room.
func add_die(die: DieDef) -> void:
	library.append(die)
	if hand.size() < hand_size:
		hand.append(library.size() - 1)

## The layout of the die in hand slot `slot`.
func hand_def(slot: int) -> DieDef:
	return library[hand[slot]]

func toggle_in_hand(index: int) -> void:
	if hand.has(index):
		hand.erase(index)
	elif hand.size() < hand_size:
		hand.append(index)

## Tops the hand up from the library, as far as the player owns dice to do it.
func fill_hand() -> void:
	for i in range(library.size()):
		if hand.size() >= hand_size:
			return
		if not hand.has(i):
			hand.append(i)

# ---------------------------------------------------------------- materials --

func add_material(material_id: StringName, amount: int = 1) -> void:
	materials[material_id] = material_count(material_id) + amount

func material_count(material_id: StringName) -> int:
	return materials.get(material_id, 0)

# ---------------------------------------------------------------- modifiers --

func has_modifier(modifier_id: StringName) -> bool:
	return modifiers.has(modifier_id)

func add_modifier(modifier_id: StringName) -> void:
	if not modifiers.has(modifier_id):
		modifiers.append(modifier_id)

func remove_modifier(modifier_id: StringName) -> void:
	modifiers.erase(modifier_id)
