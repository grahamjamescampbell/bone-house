class_name DieDef
extends Resource

## One six-sided die's layout: what each of its faces means. The physical die
## (BoneDie3D) reads side numbers 1-6; faces[n - 1] says which Face side n shows.
## Changing a face is just changing an entry here and calling
## BoneDie3D.apply_faces() again.
##
## Give each die the player owns its OWN DieDef (use duplicate() when a die
## joins the library), or upgrading one die would change every die that
## shares the resource.

@export var display_name: String = "Default die"
@export var faces: Array[Face.Kind] = []

## The standard Bone House die: Face.FACES (two Coins, then Blade, Ward,
## Favor, Skull).
static func standard() -> DieDef:
	var def := DieDef.new()
	for face in Face.FACES:
		def.faces.append(face)
	return def

## An independent copy: the faces array is copied too, so changing a face on
## the copy never changes the original. Use this whenever a die joins the
## library (a plain duplicate() would still share the faces array).
func copy() -> DieDef:
	var def := DieDef.new()
	def.display_name = display_name
	def.faces = faces.duplicate()
	return def

## What Face side `number` (1-6) shows on this die.
func face_for(number: int) -> int:
	return faces[number - 1]
