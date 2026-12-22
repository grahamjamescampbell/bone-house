class_name Face
extends RefCounted

## The set of faces a die can show, for the Bone House prototype.
## Coin / Blade / Ward / Favor / Skull is explicitly the FIRST PASS set from
## the design doc, flagged there as "under active reconsideration" — swap
## the Kind enum and the tables below once the real symbols are settled,
## nothing else in the project needs to change.
##
## These are genuine six-sided dice, not a flat 5-way randomizer: Coin
## takes two of the six faces (the House's cut runs a little in its own
## favor), everything else gets one. FACES is the physical face layout;
## roll() is what every die-rolling call site should use instead of
## reaching into FACES directly.

enum Kind { COIN, BLADE, WARD, FAVOR, SKULL }

const FACES: Array[int] = [Kind.COIN, Kind.COIN, Kind.BLADE, Kind.WARD, Kind.FAVOR, Kind.SKULL]

const COLORS := {
	Kind.COIN: Color(0.92, 0.78, 0.35),
	Kind.BLADE: Color(0.90, 0.30, 0.28),
	Kind.WARD: Color(0.35, 0.80, 0.72),
	Kind.FAVOR: Color(0.72, 0.52, 0.92),
	Kind.SKULL: Color(1.0, 0.22, 0.20),
}

const NAMES := {
	Kind.COIN: "Coin",
	Kind.BLADE: "Blade",
	Kind.WARD: "Ward",
	Kind.FAVOR: "Favor",
	Kind.SKULL: "Skull",
}

static func display_name(face: int) -> String:
	return NAMES.get(face, "?")

static func roll(rng: RandomNumberGenerator) -> int:
	return FACES[rng.randi_range(0, FACES.size() - 1)]

static func color_of(face: int) -> Color:
	return COLORS.get(face, Color.WHITE)

## Face art for the 3D dice: one image per Face, so any side on any die can
## show any Face. Swap a file in assets/symbols/ to restyle every die at once.
const TEXTURE_PATHS := {
	Kind.COIN: "res://assets/symbols/coin.png",
	Kind.BLADE: "res://assets/symbols/blade.png",
	Kind.WARD: "res://assets/symbols/ward.png",
	Kind.FAVOR: "res://assets/symbols/favor.png",
	Kind.SKULL: "res://assets/symbols/skull.png",
}

static func texture(face: int) -> Texture2D:
	return load(TEXTURE_PATHS[face]) as Texture2D
