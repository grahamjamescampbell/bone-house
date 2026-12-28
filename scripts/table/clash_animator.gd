class_name ClashAnimator
extends Node

## Plays out a round's results on the table once the player has stuck: the House's dice
## are revealed, Coin and Favor dice fly to their counters, then the Blades and Wards clash.
## It only animates. Everything that changes the game (health, coin, favor) is reported
## through signals and TableController does it, so this never touches the rules.
##
## The real kept dice (their DieIcons, not copies) leave their rows: attackers travel to the
## centre battlefield, defenders travel out to their own side's health bar, all at once.
## Then the player's attacks resolve one at a time against whatever defence is waiting (a
## beat between each), and only once that is done does the House's reply resolve the same
## way. If a defender is still waiting the two meet and cancel; if not, the attacker reaches
## the health bar and lands a hit. Every die fades once it is done and is quietly returned
## to its row, reset to empty, for the next round.

## A line of status text for the message box.
signal message(text: String)
## A Coin or Favor die has arrived at its counter (`face` is Face.Kind.COIN or FAVOR).
signal currency_landed(face: int)
## A Blade has got past every defender and hit a health bar.
signal blade_landed(hits_house: bool)

const MOVE_TIME := 0.4
const SETTLE_TIME := MOVE_TIME + 0.1   # time for dice to reach their clash positions
const BEAT := 0.5
const STRIKE_TIME := 0.38
const FADE_TIME := 0.22
const FLASH_TIME := 0.08
const FLOW_TIME := MOVE_TIME + 0.1     # a currency die travelling to its counter
const FLOW_STAGGER := 0.04             # the currency dice leave almost together

## Same gap used everywhere a row of dice is spaced out: between dice within
## a row, and between a defence row and the health bar it sits against.
const ROW_GAP := 6.0
## Where attacking Blades gather: half the gap between the two groups, and how far each
## group sits off the table's middle towards its own end.
const ATTACK_GAP := 12.0
const ATTACK_OFFSET := 10.0

var _stage: Control                 # the table: flying dice are parented here, so they draw above it
var _tray: DiceTray
var _battlefield: Control
var _player_dice: Array[DieIcon]
var _house_dice: Array[DieIcon]
var _player_bar: HealthBar
var _house_bar: HealthBar
var _coin_counter: Control
var _favor_counter: Control
var _house_beaten: Callable         # () -> bool: the House is out of health

## Where each die currently out on the field came from (die -> its row), so it can go back.
var _homes := {}

## `stage` is the Control the dice fly over. The dice arrays are the rows' contents (the same
## arrays TableController keeps), the counters are where Coin and Favor dice fly to, and
## `house_beaten` says when the table has been won, which ends the clash early.
func setup(stage: Control, tray: DiceTray, battlefield: Control, player_dice: Array[DieIcon], house_dice: Array[DieIcon],
		player_bar: HealthBar, house_bar: HealthBar, coin_counter: Control, favor_counter: Control, house_beaten: Callable) -> void:
	_stage = stage
	_tray = tray
	_battlefield = battlefield
	_player_dice = player_dice
	_house_dice = house_dice
	_player_bar = player_bar
	_house_bar = house_bar
	_coin_counter = coin_counter
	_favor_counter = favor_counter
	_house_beaten = house_beaten

## Plays the whole thing: currency first, then the clash. Returns when everything is back home.
func play() -> void:
	var mine := _kept_by_face(_player_dice)
	var theirs := _kept_by_face(_house_dice)
	var coins: Array = mine[Face.Kind.COIN]
	var favors: Array = mine[Face.Kind.FAVOR]

	# Dice that take no part (Skulls) leave the tray now; the rest are taken one
	# by one as their icons fly out.
	for die_icon in _player_dice:
		if not die_icon.is_kept():
			_tray.remove_die(die_icon.id)

	var has_combat := false
	for face in [Face.Kind.BLADE, Face.Kind.WARD]:
		has_combat = has_combat or not mine[face].is_empty() or not theirs[face].is_empty()
	if _house_beaten.call():
		has_combat = false   # the House's bust finished it: no clash to play
	if not has_combat and coins.is_empty() and favors.is_empty():
		_tray.clear()
		return

	# Coin and Favor are settled first, all together; then the clash.
	if not coins.is_empty() or not favors.is_empty():
		message.emit("The House pays out.")
		await _flow_currency(coins, favors)
	if has_combat:
		await _run_combat(mine[Face.Kind.BLADE], mine[Face.Kind.WARD], theirs[Face.Kind.BLADE], theirs[Face.Kind.WARD])
	_resync_row_order()
	_tray.clear()

## Kept dice of each face, so each face can be sent where it belongs.
func _kept_by_face(dice: Array[DieIcon]) -> Dictionary:
	var groups := {Face.Kind.BLADE: [], Face.Kind.WARD: [], Face.Kind.COIN: [], Face.Kind.FAVOR: []}
	for die_icon in dice:
		if die_icon.is_kept() and groups.has(die_icon.face):
			groups[die_icon.face].append(die_icon)
	return groups

# --------------------------------------------------------------------- clash --

func _run_combat(player_attack: Array, player_defence: Array, house_attack: Array, house_defence: Array) -> void:
	message.emit("Clash!")

	for i in range(player_attack.size()):
		_send_attack_to_field(player_attack[i], i, player_attack.size(), true)
	for i in range(house_attack.size()):
		_send_attack_to_field(house_attack[i], i, house_attack.size(), false)
	for i in range(player_defence.size()):
		_send_defence_to_bar(player_defence[i], i, player_defence.size(), _player_bar, true)
	for i in range(house_defence.size()):
		_send_defence_to_bar(house_defence[i], i, house_defence.size(), _house_bar, false)

	await Timing.wait(self, SETTLE_TIME)
	await Timing.wait(self, BEAT)

	if not player_attack.is_empty():
		message.emit("Your attacks come in.")
	await _resolve_attack_phase(player_attack, house_defence, _house_bar, true)
	await _fade_leftovers(house_defence)

	# The House is out of health: the table is won on the spot. Its dice never
	# get to strike back, so the rest of the clash is cleared away unplayed.
	if _house_beaten.call():
		await _clear_field()
		return

	await Timing.wait(self, BEAT)

	if not house_attack.is_empty():
		message.emit("The House strikes back.")
	await _resolve_attack_phase(house_attack, player_defence, _player_bar, false)
	await _fade_leftovers(player_defence)

## Resolves attackers one at a time, in order, with a beat between each: a
## waiting defender meets this attack and both cancel; with no defender left
## the attack lands on the health bar instead.
func _resolve_attack_phase(attackers: Array, defenders: Array, health_bar: HealthBar, hits_house: bool) -> void:
	for attacker in attackers:
		if defenders.is_empty():
			await _strike_through(attacker, health_bar, hits_house)
		else:
			await _strike_blocked(attacker, defenders.pop_front())
		if hits_house and _house_beaten.call():
			return      # the House is beaten: no need to play out the remaining attacks
		await Timing.wait(self, BEAT)

func _strike_blocked(attacker: DieIcon, defender: DieIcon) -> void:
	await _move_to(attacker, defender.global_position, STRIKE_TIME, Tween.EASE_IN).finished

	var flash := create_tween().set_parallel(true)
	flash.tween_property(attacker, "modulate", Color(1.5, 1.5, 1.5), FLASH_TIME)
	flash.tween_property(defender, "modulate", Color(1.5, 1.5, 1.5), FLASH_TIME)
	await flash.finished

	await _fade_out([attacker, defender], FADE_TIME)
	_return_home(attacker)
	_return_home(defender)

func _strike_through(attacker: DieIcon, health_bar: HealthBar, hits_house: bool) -> void:
	var target := health_bar.global_position + (health_bar.size - attacker.size) * 0.5
	await _move_to(attacker, target, STRIKE_TIME, Tween.EASE_IN).finished
	blade_landed.emit(hits_house)
	await _fade_out([attacker], FADE_TIME)
	_return_home(attacker)

## Fades out whatever defenders were never struck, and sends them home.
func _fade_leftovers(list: Array) -> void:
	if list.is_empty():
		return
	await _fade_out(list, FADE_TIME)
	for die_icon in list:
		_return_home(die_icon)
	list.clear()

## Fades out every die still out on the field (attackers and defenders of both
## sides that haven't resolved) and sends it home.
func _clear_field() -> void:
	var out := _homes.keys()
	if out.is_empty():
		return
	await _fade_out(out, FADE_TIME)
	for die_icon: DieIcon in out:
		_return_home(die_icon)

# ------------------------------------------------------------------ currency --

## Kept Coin and Favor dice all fly to their counters together; each counter counts up
## as its dice arrive, then the die fades and returns to its row.
func _flow_currency(coins: Array, favors: Array) -> void:
	var delay := 0.0
	for die_icon in coins + favors:
		_flow_one(die_icon, delay)
		delay += FLOW_STAGGER
	await Timing.wait(self, delay + FLOW_TIME + FADE_TIME + 0.3)

func _flow_one(die_icon: DieIcon, delay: float) -> void:
	var counter := _coin_counter if die_icon.face == Face.Kind.COIN else _favor_counter
	var face := die_icon.face
	_take_die(die_icon)
	die_icon.pivot_offset = die_icon.size * 0.5
	if delay > 0.0:
		await Timing.wait(self, delay)
	var target := counter.global_position + counter.size * 0.5 - die_icon.size * 0.5
	var move := create_tween().set_parallel(true)
	move.tween_property(die_icon, "global_position", target, FLOW_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	move.tween_property(die_icon, "scale", Vector2(0.3, 0.3), FLOW_TIME)
	await move.finished
	currency_landed.emit(face)
	await _fade_out([die_icon], FADE_TIME * 0.5)
	_return_home(die_icon)

# ---------------------------------------------------------- moving the dice --

## Lifts a die out of its row onto the stage, where it can fly. A player's die takes over
## right where its 3D die was in the tray; the House's come out from its health bar.
func _take_die(die_icon: DieIcon) -> void:
	_homes[die_icon] = die_icon.get_parent()
	die_icon.size = die_icon.get_combined_minimum_size()
	var pos: Vector2
	if _player_dice.has(die_icon):
		pos = _tray.screen_position_of(die_icon.id) - die_icon.size * 0.5
		_tray.remove_die(die_icon.id)
	else:
		# The House's dice come out from its health bar, fanned out a little.
		var fan := float(_house_dice.find(die_icon) - _house_dice.size() / 2) * 24.0
		pos = _house_bar.global_position + (_house_bar.size - die_icon.size) * 0.5 + Vector2(fan, 0.0)
	die_icon.get_parent().remove_child(die_icon)
	_stage.add_child(die_icon)
	die_icon.global_position = pos
	die_icon.show_as_model()   # out in the clash a die is drawn as the real die

func _return_home(die_icon: DieIcon) -> void:
	if not _homes.has(die_icon):
		return
	var parent: Node = _homes[die_icon]
	die_icon.show_as_icon()
	if die_icon.get_parent() != null:
		die_icon.get_parent().remove_child(die_icon)
	die_icon.modulate = Color.WHITE
	die_icon.scale = Vector2.ONE
	die_icon.position = Vector2.ZERO
	die_icon.set_empty()
	parent.add_child(die_icon)
	_homes.erase(die_icon)

## Removals during the clash can interleave (several dice leave the same row
## before any of them come back), so the index a die held at removal time
## isn't reliably its original slot. Rather than fight that, every returned
## die is just appended back to its own row, and once the whole clash is
## done this snaps both rows back to the canonical order in one pass.
func _resync_row_order() -> void:
	for dice in [_player_dice, _house_dice]:
		for i in range(dice.size()):
			var parent: Node = dice[i].get_parent()
			if parent != null:
				parent.move_child(dice[i], i)

## Blades going into an attack gather in the middle of the table: the player's on the
## left of the centre line and a little towards the player's end, the House's on the
## right and a little towards the House's end.
func _send_attack_to_field(die_icon: DieIcon, i: int, n: int, player_side: bool) -> void:
	_take_die(die_icon)
	var field_size := _battlefield.size
	if field_size.x <= 0.0:
		field_size = Vector2(600, 140)
	var centre := _battlefield.global_position + field_size * 0.5
	var step := die_icon.size.x + ROW_GAP
	var room := field_size.x * 0.5 - ATTACK_GAP
	if n > 1:
		step = minf(step, (room - die_icon.size.x) / float(n - 1))
	var width := die_icon.size.x + step * float(maxi(n - 1, 0))
	var left := (centre.x - ATTACK_GAP - width) if player_side else (centre.x + ATTACK_GAP)
	var y := centre.y + (ATTACK_OFFSET if player_side else -ATTACK_OFFSET) - die_icon.size.y * 0.5
	_move_to(die_icon, Vector2(left + float(i) * step, y), MOVE_TIME, Tween.EASE_OUT)

## Defence dice form a row against their own health bar, spaced exactly like a
## dice row (the same ROW_GAP between each other), and sitting that same ROW_GAP
## distance off the bar itself: above it for the player, below it for the House.
func _send_defence_to_bar(die_icon: DieIcon, i: int, n: int, health_bar: HealthBar, above: bool) -> void:
	_take_die(die_icon)
	var bar_pos := health_bar.global_position
	var bar_size := health_bar.size
	var total_w := float(n) * die_icon.size.x + float(maxi(n - 1, 0)) * ROW_GAP
	var x := bar_pos.x + bar_size.x * 0.5 - total_w * 0.5 + float(i) * (die_icon.size.x + ROW_GAP)
	var y := (bar_pos.y - ROW_GAP - die_icon.size.y) if above else (bar_pos.y + bar_size.y + ROW_GAP)
	_move_to(die_icon, Vector2(x, y), MOVE_TIME, Tween.EASE_OUT)

func _move_to(node: Control, target: Vector2, time: float, easing: Tween.EaseType) -> Tween:
	var tw := create_tween()
	tw.tween_property(node, "global_position", target, time).set_trans(Tween.TRANS_CUBIC).set_ease(easing)
	return tw

## Fades the given nodes out together and waits for it to finish.
func _fade_out(nodes: Array, time: float) -> void:
	var fade := create_tween().set_parallel(true)
	for node in nodes:
		fade.tween_property(node, "modulate:a", 0.0, time)
	await fade.finished
