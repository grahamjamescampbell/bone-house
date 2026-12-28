class_name TableRules
extends RefCounted

## The rules of one sitting at a table, with no screen attached. It holds the
## health and skull counts, works out damage, plays the House's round and
## prices a bet. TableController asks it questions and shows the answers.
## Because nothing here touches a node, it can be tested without drawing
## anything.
##
## A blade that isn't blocked by a ward takes DAGGER_DAMAGE off the other
## side's health; one ward blocks one blade.

const BUST_LIMIT := 3             # skulls at which a round busts
const BUST_DAMAGE := 2            # health a bust costs the player
const DAGGER_DAMAGE := 2          # an unblocked blade takes off 2 health

const HOUSE_DICE_COUNT := 5
const HOUSE_BUST_LIMIT := 3
const HOUSE_TARGET := 4          # kept Blades + Wards at which the House sticks
const HOUSE_STICK_SKULLS := 2    # skulls at which the House sticks
const HOUSE_PUSH_LIMIT := 5

## The faces that are counted and carried into the clash, in display order.
const TALLY_ORDER: Array[int] = [Face.Kind.BLADE, Face.Kind.WARD, Face.Kind.COIN, Face.Kind.FAVOR]

var player_health := 0
var player_max_health := 1
var house_health := 0
var house_max_health := 1
var player_skulls := 0
## Rows of the Critical Hit panel that are full this table session (0 to RunState.CRITICAL_HIT_ROWS).
var critical_hit_rows := 0

# ------------------------------------------------------------------ the table --

## Starts a table: full health on both sides and an empty Critical Hit panel.
func begin_table(player_max: int, house_max: int) -> void:
	player_max_health = player_max
	house_max_health = house_max
	player_health = player_max_health
	house_health = house_max_health
	critical_hit_rows = 0

## Starts a round: nobody has any skulls yet.
func begin_round() -> void:
	player_skulls = 0

## Keeps both health totals between zero and their maximum.
func clamp_health() -> void:
	player_health = clampi(player_health, 0, player_max_health)
	house_health = clampi(house_health, 0, house_max_health)

func player_ratio() -> float:
	return float(player_health) / float(player_max_health)

func house_ratio() -> float:
	return float(house_health) / float(house_max_health)

# ------------------------------------------------------------------ the tally --

## A fresh count of kept dice, one entry per face in TALLY_ORDER, all zero.
static func new_tally() -> Dictionary:
	var tally := {}
	for face in TALLY_ORDER:
		tally[face] = 0
	return tally

# ----------------------------------------------------------------- the player --

## Whether the player has thrown enough skulls to bust.
func player_busted() -> bool:
	return player_skulls >= BUST_LIMIT

## The cost of a bust: the player loses BUST_DAMAGE health.
func apply_bust() -> void:
	player_health -= BUST_DAMAGE

## The House busting on its own skulls costs it the same as a bust costs the player.
func apply_house_bust() -> void:
	house_health -= BUST_DAMAGE

## An unblocked Blade lands on the House (or on the player when `on_house` is false).
func land_blade(on_house: bool) -> void:
	if on_house:
		house_health -= DAGGER_DAMAGE
	else:
		player_health -= DAGGER_DAMAGE

## What each side deals once both have stuck: its Blades minus the other
## side's Wards, times the damage of one Blade. Returns {"player": n, "house": n}.
static func round_damage(player_tally: Dictionary, house_tally: Dictionary) -> Dictionary:
	return {
		"player": maxi(0, player_tally[Face.Kind.BLADE] - house_tally[Face.Kind.WARD]) * DAGGER_DAMAGE,
		"house": maxi(0, house_tally[Face.Kind.BLADE] - player_tally[Face.Kind.WARD]) * DAGGER_DAMAGE,
	}

# ---------------------------------------------------------------- the House --

## Plays out the House's whole round at once (its dice are never shown live):
## it keeps Blades and Wards, rerolls everything else, and sticks once it has
## enough or has picked up two skulls. Three skulls bust it and lose the lot.
## Returns {"tally": per-face counts, "skulls": count, "busted": bool}.
static func simulate_house_round(rng: RandomNumberGenerator) -> Dictionary:
	var tally := new_tally()
	var skulls := 0
	var active := HOUSE_DICE_COUNT
	var pushes := 0
	var busted := false

	while active > 0 and pushes < HOUSE_PUSH_LIMIT:
		var rerolling := 0
		for i in range(active):
			var face := Face.roll(rng)
			if face == Face.Kind.SKULL:
				skulls += 1
			elif face == Face.Kind.BLADE or face == Face.Kind.WARD:
				tally[face] += 1
			else:
				rerolling += 1
		active = rerolling
		pushes += 1
		if skulls >= HOUSE_BUST_LIMIT:
			busted = true
			tally = new_tally()
			break
		if tally[Face.Kind.BLADE] + tally[Face.Kind.WARD] >= HOUSE_TARGET or skulls >= HOUSE_STICK_SKULLS:
			break
	return {"tally": tally, "skulls": skulls, "busted": busted}

# ------------------------------------------------------------------- betting --

## One option per face the hand can show (bar Skull, which can't be called).
## `hand_defs` is the hand's dice in order and `live_ids` are the positions of
## the dice a bet would reroll. Each option says how many of those dice carry
## the face, how many hits to expect and the chance of at least one:
## {"face", "dice", "expected", "chance"}.
static func bet_options(hand_defs: Array[DieDef], live_ids: Array[int]) -> Array[Dictionary]:
	var faces: Array[int] = []
	for def in hand_defs:
		for face in def.faces:
			if face != Face.Kind.SKULL and not faces.has(face):
				faces.append(face)
	faces.sort()
	var options: Array[Dictionary] = []
	for face in faces:
		var dice := 0
		var expected := 0.0
		var miss := 1.0
		for id in live_ids:
			var def := hand_defs[id]
			var p := float(def.faces.count(face)) / float(def.faces.size())
			if p > 0.0:
				dice += 1
			expected += p
			miss *= 1.0 - p
		options.append({"face": face, "dice": dice, "expected": expected, "chance": 1.0 - miss})
	return options

# --------------------------------------------------------------- Critical Hit --

func critical_hit_full() -> bool:
	return critical_hit_rows >= RunState.CRITICAL_HIT_ROWS

## Spends all the rows on an unblockable hit worth half the House's max
## health. Returns the damage dealt (0 if the rows aren't full).
func use_critical_hit() -> int:
	if not critical_hit_full():
		return 0
	var damage := roundi(house_max_health * RunState.CRITICAL_HIT_DAMAGE_FRACTION)
	house_health -= damage
	critical_hit_rows = 0
	return damage

## The table is over. Banked rows never carry on to another table: if all the
## rows are full they pay out Coin (less on a loss); either way the panel clears.
## Returns the Coin to pay.
func settle_critical_hit(won: bool) -> int:
	var payout := 0
	if critical_hit_full():
		payout = RunState.CRITICAL_HIT_BANK_PAYOUT_WIN if won else RunState.CRITICAL_HIT_BANK_PAYOUT_LOSS
	critical_hit_rows = 0
	return payout
