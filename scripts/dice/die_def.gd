class_name DieDef
extends Resource

## One six-sided die's layout: what each of its faces means. The physical die
## (BoneDie) reads face numbers 1-6; faces[n - 1] says which symbol face n is.
## Changing a face is just changing an entry here and calling
## BoneDie.apply_faces() again.
##
## Give each die the player owns its OWN DieDef (use duplicate() when a die
## joins the library), or upgrading one die would change every die that
## shares the resource.

@export var display_name: String = "Default die"
@export var faces: Array[Sym.Kind] = []

## The standard Bone House die: Sym.FACES (two Coins, then Blade, Ward,
## Favor, Skull).
static func standard() -> DieDef:
	var def := DieDef.new()
	for kind in Sym.FACES:
		def.faces.append(kind)
	return def

## An independent copy: the faces array is copied too, so changing a face on
## the copy never changes the original. Use this whenever a die joins the
## library (a plain duplicate() would still share the faces array).
func copy() -> DieDef:
	var def := DieDef.new()
	def.display_name = display_name
	def.faces = faces.duplicate()
	return def

## What face `number` (1-6) means on this die.
func symbol_for(number: int) -> int:
	return faces[number - 1]
