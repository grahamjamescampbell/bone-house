class_name Tutorial
extends RefCounted

## The scripted first game, designed to be lost. The player really plays (roll, keep, bet,
## stick) while the House plays fixed hands, then the table cheats them out of the rest of
## their health so the loss cannot be avoided. The Merchant is introduced afterwards.
## All the numbers and wording are here, none of the screen. TableController asks it
## questions while a tutorial is running.

## The player's health at the end of tutorial round 0, 1, 2 ... never above this, however
## well they played. The last entry is 0, so the loss comes in round 4 at the latest.
const HEALTH_CEILINGS: Array[int] = [16, 10, 5, 0]

## Wording (PLACEHOLDER, to be rewritten). `START` is shown as a round begins, `AFTER_ROLL`
## once the dice have landed. A round past the end of a list uses its last entry.
const START: Array[String] = [
	"Welcome to the House. Press ROLL to throw your bones.",
	"Round two. Roll again.",
	"The House is pressing you. Roll.",
]
const AFTER_ROLL: Array[String] = [
	"Click dice to keep them. Blades hurt the House, Wards block its Blades, Coin and Favor are yours to bank. Three Skulls and you bust. Then press STICK.",
	"Keep what you like, then press BET: call a face and every other die is rerolled. Hit it and it counts.",
	"Click dice to keep them. BET calls a face and rerolls the rest, or stick.",
]
const BLEED_NOTE := "The House's dice are loaded: it takes %d more."

static func start_text(round_index: int) -> String:
	return START[mini(round_index, START.size() - 1)]

static func after_roll_text(round_index: int) -> String:
	return AFTER_ROLL[mini(round_index, AFTER_ROLL.size() - 1)]

static func health_ceiling(round_index: int) -> int:
	return HEALTH_CEILINGS[mini(round_index, HEALTH_CEILINGS.size() - 1)]

## The House's hand for tutorial round `round_index`, in the same shape as
## TableRules.simulate_house_round(): it looks dangerous, and never busts.
static func house_round(round_index: int) -> Dictionary:
	var hands := [
		{Face.Kind.BLADE: 2, Face.Kind.WARD: 1, Face.Kind.COIN: 1},
		{Face.Kind.BLADE: 3, Face.Kind.WARD: 1, Face.Kind.FAVOR: 1},
		{Face.Kind.BLADE: 3, Face.Kind.WARD: 2},
		{Face.Kind.BLADE: 4, Face.Kind.WARD: 1},
	]
	var tally := TableRules.new_tally()
	var hand: Dictionary = hands[mini(round_index, hands.size() - 1)]
	for face in hand:
		tally[face] = hand[face]
	return {"tally": tally, "skulls": 0, "busted": false}
