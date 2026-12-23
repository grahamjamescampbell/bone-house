class_name TableController
extends Control

## One sitting at a Table: roll / keep / bet / stick against the House
## who rolls its own five dice. The run around it (tables, winnings, the boss,
## the Merchant, the lobby between tables) lives in RunState, LobbyScreen
## and MerchantScreen, following design-docs/design-reset.md. A blade that
## isn't blocked by a ward takes DAGGER_DAMAGE off the other side's health; one
## ward blocks one blade.


## Order the House's kept dice are laid out in when revealed.
const HOUSE_DISPLAY_ORDER: Array[int] = TableRules.TALLY_ORDER

const PLAYER_COLOR := UIStyle.GOOD
const HOUSE_COLOR := UIStyle.GOLD

## Battlefield clash choreography. The real kept Blade/Ward dice (not
## copies) leave their row: attackers travel to the centre battlefield,
## defenders travel out to their own side's health bar — all at once. Then each
## attacker resolves in sequence, one at a time with a beat between: if a
## defender is still waiting, the two meet and cancel; if not, the attacker
## reaches the health bar and lands a hit. Player's attacks resolve fully before
## the House's reply, exactly as described. Every die fades once it is done
## and is quietly returned to its row, reset to empty, for the next round.
const MOVE_TIME := 0.4
const SETTLE_TIME := MOVE_TIME + 0.1   # time for dice to reach their clash positions
const BEAT := 0.5
const STRIKE_TIME := 0.38
const FADE_TIME := 0.22
const FLASH_TIME := 0.08
const SKULL_HIGHLIGHT_TIME := 0.5       # a skulled die glows red this long before it flies to the skull tray
const SKULL_BEAT := 0.3                # pause after a skull lands, before the next one
const BET_RESULT_PAUSE := 1.0          # how long a bet's result stays up before the round resolves
const RAIL_TIME := 0.35                # how long a die takes to slide onto the tray's rail (DiceTray)
const FLOW_TIME := MOVE_TIME + 0.1     # a currency die travelling to its counter
const FLOW_STAGGER := 0.15
const AWAY_SCREEN_DELAY := 1.4         # how long the final message stays up

## Same gap used everywhere a row of dice is spaced out: between dice within
## a row, and between a defence row and the health bar it sits against.
const ROW_GAP := 10.0

var rng := RandomNumberGenerator.new()
var house_rng := RandomNumberGenerator.new()

var run := RunState.new()
var rules := TableRules.new()   # health, skulls, damage, the House's round: no nodes in it



var player_dice: Array[DieIcon] = []
var house_dice: Array[DieIcon] = []
var player_tally := {}

## Debug only: every die the player throws comes up Blade (see DebugPanel).
var debug_force_blades := false

var round_rolled := false
var game_over := false
var awaiting_continue := false
var animating := false

var message_label: Label
var player_health_bar: HealthBar
var house_health_bar: HealthBar
var coin_label: Label
var favor_label: Label
var house_title: Label
var battlefield: Control
var tray: DiceTray
var critical_hit_panel: CriticalHitPanel
var debug_panel: DebugPanel
## Holds the player's DieVisuals while they aren't in play. They are never shown
## in the table: the 3D dice in the tray are the player's dice. A DieIcon only
## appears during the clash, flying out from where its 3D die was.
var player_holder: Control
## The key of the skulled die currently being dealt with (it glows), or -1.
var skull_focus := -1
var side_layer: MarginContainer
## Keys of the skulled dice already slammed into the skull tray this round.
var skulls_dealt := {}

var roll_btn: Button
var bet_btn: Button
var bet_picker: BetPicker
var stick_btn: Button

var lobby: LobbyScreen
var merchant: MerchantScreen

func _ready() -> void:
	rng.randomize()
	anchor_right = 1.0
	anchor_bottom = 1.0
	_build_ui()
	_build_overlays()
	_begin_sitting()

func _build_overlays() -> void:
	lobby = LobbyScreen.new()
	lobby.sit_pressed.connect(_on_sit_pressed)
	lobby.pay_debt_pressed.connect(_pay_debt)
	lobby.restart_pressed.connect(_restart_run)
	lobby.merchant_pressed.connect(_open_merchant)
	add_child(lobby)

	merchant = MerchantScreen.new()
	merchant.item_pressed.connect(_buy_item)
	merchant.hand_toggled.connect(_toggle_hand)
	merchant.leave_pressed.connect(merchant.hide)
	add_child(merchant)

# ------------------------------------------------------------ run and sitting --

## Sits the player down at the current table: fresh health on both sides, the
## current House (freshly seeded), and the first round.
## The player chose to sit down. After a loss that costs a borrowed buy-in, added
## to the debt.
func _on_sit_pressed() -> void:
	run.borrow_buy_in()
	_begin_sitting()

func _begin_sitting() -> void:
	lobby.hide()
	merchant.hide()
	game_over = false
	run.fill_hand()
	if player_dice.size() != run.hand.size():
		_fill_row(player_holder, player_dice, run.hand.size(), PLAYER_COLOR)
	rules.begin_table(RunState.PLAYER_HEALTH, run.house_health())
	house_title.text = run.house_name()
	house_rng.randomize()
	_start_round()

func _restart_run() -> void:
	run = RunState.new()
	_begin_sitting()

func _pay_debt() -> void:
	run.pay_debt()
	_after_wallet_change()

func _open_merchant() -> void:
	merchant.refresh(run)
	merchant.show()

func _buy_item(item: MerchantItem) -> void:
	if run.buy(item):
		_after_wallet_change()

func _toggle_hand(index: int) -> void:
	run.toggle_in_hand(index)
	_after_wallet_change()

## Brings every screen that shows the wallet, debt or dice back in step.
func _after_wallet_change() -> void:
	_refresh_all()
	merchant.refresh(run)
	_update_lobby_screen()

func _update_lobby_screen() -> void:
	lobby.update_wallet(run.coin, run.favor, run.debt)
	lobby.update_library(run.library.size(), run.hand.size())

## The sitting is over: the House is out of health (the player wins the
## table) or the player is (they leave the table). The run does not end here.
func _end_game(won: bool) -> void:
	game_over = true
	run.matches_played += 1
	var lines: Array[String] = []
	var payout := _settle_critical_hit_bank(won)
	if won:
		var reward := run.beat_table()
		message_label.text = "%s folds." % house_title.text.capitalize()
		lines = ["Winnings: +%d coin" % reward.bonus, "You take a die from the House: %s" % reward.die]
	else:
		run.lose_table()
		message_label.text = "Out of health. You leave the table."
		lines = ["You keep the coin and favor you banked."]
	if payout > 0:
		lines.append("Your banked Critical Hit pays out: +%d coin" % payout)
	_refresh_all()
	await get_tree().create_timer(AWAY_SCREEN_DELAY).timeout
	_show_lobby(won, lines)

func _show_lobby(won: bool, lines: Array[String]) -> void:
	var title := "YOU LEAVE THE TABLE"
	var next_text := "Try again: %s" % run.table_label()
	var sit_text := "SIT AT THE TABLE"
	if run.retry_pending:
		var buy_in := run.buy_in_cost()
		next_text = "Try again: %s. The House will lend you the %d buy-in, added to your debt. Or start the run again." % [run.table_label(), buy_in]
		sit_text = "BORROW %d AND SIT" % buy_in
	if run.floor_complete:
		title = "FLOOR 1 COMPLETE"
		next_text = "The next floor isn't built yet."
	elif won:
		title = "TABLE BEATEN"
		next_text = "Next: %s" % run.table_label()
	_update_lobby_screen()
	lobby.present(title, lines, next_text, not run.floor_complete, run.merchant_unlocked(), sit_text)

# ----------------------------------------------------------------- UI build --

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	# House area
	var house_header := _make_header(root)
	house_title = UIStyle.label("THE HOUSE", 22, HOUSE_COLOR, false)
	house_header.add_child(house_title)
	house_header.add_child(UIStyle.spacer())
	house_health_bar = _make_health_bar(house_header, HOUSE_COLOR)

	var house_row := _make_dice_row(root)
	_fill_row(house_row, house_dice, TableRules.HOUSE_DICE_COUNT, HOUSE_COLOR)

	root.add_child(HSeparator.new())

	# Battlefield: the centre strip where kept Blade/Ward dice meet. The 3D
	# dice tray fills it while dice are being thrown, and is cleared before
	# the clash plays out over the same space.
	battlefield = Control.new()
	battlefield.custom_minimum_size = Vector2(0, 220)
	battlefield.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battlefield.size_flags_vertical = Control.SIZE_EXPAND_FILL
	battlefield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battlefield.clip_contents = true
	root.add_child(battlefield)

	tray = DiceTray.new()
	tray.set_anchors_preset(Control.PRESET_FULL_RECT)
	tray.die_clicked.connect(_on_player_die_clicked)
	tray.set_pick_filter(_can_keep_die)
	battlefield.add_child(tray)

	root.add_child(HSeparator.new())

	message_label = UIStyle.label("The House is waiting. Roll to begin.", 18, UIStyle.TEXT)
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	message_label.custom_minimum_size = Vector2(0, 30)
	root.add_child(message_label)

	root.add_child(HSeparator.new())

	# Player area
	player_holder = Control.new()
	player_holder.visible = false
	add_child(player_holder)
	_fill_row(player_holder, player_dice, run.hand.size(), PLAYER_COLOR)

	var player_header := _make_header(root)
	coin_label = UIStyle.label("", 16, Face.color_of(Face.Kind.COIN), false)
	player_header.add_child(coin_label)
	favor_label = UIStyle.label("", 16, Face.color_of(Face.Kind.FAVOR), false)
	player_header.add_child(favor_label)
	player_header.add_child(UIStyle.spacer())
	player_health_bar = _make_health_bar(player_header, PLAYER_COLOR)

	root.add_child(HSeparator.new())

	var button_row := HBoxContainer.new()
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	button_row.add_theme_constant_override("separation", 16)
	root.add_child(button_row)
	roll_btn = _add_action_button(button_row, "ROLL", PLAYER_COLOR, _on_roll_pressed)
	bet_btn = _add_action_button(button_row, "BET", Face.color_of(Face.Kind.WARD), _on_bet_pressed)
	stick_btn = _add_action_button(button_row, "STICK", HOUSE_COLOR, _on_stick_pressed)
	_add_action_button(button_row, "EXIT", Color(0.65, 0.65, 0.6), get_tree().quit)

	critical_hit_panel = CriticalHitPanel.new()
	critical_hit_panel.bank_pressed.connect(_on_critical_hit_bank_pressed)
	critical_hit_panel.use_pressed.connect(_on_critical_hit_use_pressed)
	_add_side_panel(critical_hit_panel)

	bet_picker = BetPicker.new()
	bet_picker.face_chosen.connect(_on_bet_face_chosen)
	add_child(bet_picker)

	if OS.is_debug_build():
		_build_debug_panel()

## Debug-build only: the developer switches in the top-right corner.
func _build_debug_panel() -> void:
	debug_panel = DebugPanel.new()
	debug_panel.critical_hit_toggled.connect(_on_debug_critical_hit)
	debug_panel.force_blades_toggled.connect(func(on: bool) -> void: debug_force_blades = on)
	var layer := MarginContainer.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_theme_constant_override("margin_top", 12)
	layer.add_theme_constant_override("margin_right", 12)
	add_child(layer)
	debug_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	debug_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	layer.add_child(debug_panel)

func _on_debug_critical_hit(enabled: bool) -> void:
	if enabled:
		run.add_modifier(RunState.MOD_CRITICAL_HIT)
	else:
		run.remove_modifier(RunState.MOD_CRITICAL_HIT)
		rules.critical_hit_rows = 0
	_refresh_all()

## Floats a panel at the left edge of the table, vertically centred, drawn over
## the table without taking space from the dice field or blocking clicks around it.
func _add_side_panel(panel: Control) -> void:
	side_layer = MarginContainer.new()
	side_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	side_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side_layer.add_theme_constant_override("margin_left", 12)
	add_child(side_layer)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side_layer.add_child(column)
	column.add_child(panel)
	# Hang the panel from the top of the dice tray, so the bottom-left of the
	# tray (the skull tray) stays clear of it.
	battlefield.item_rect_changed.connect(_place_side_panel)
	_place_side_panel.call_deferred()

func _place_side_panel() -> void:
	if side_layer == null or battlefield == null:
		return
	var top := battlefield.global_position.y - global_position.y + 6.0
	side_layer.add_theme_constant_override("margin_top", maxi(0, roundi(top)))

func _make_header(parent: Control) -> HBoxContainer:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 24)
	parent.add_child(header)
	return header

func _make_health_bar(header: Control, color: Color) -> HealthBar:
	var bar := HealthBar.new()
	bar.bar_color = color
	header.add_child(bar)
	return bar

func _make_dice_row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(ROW_GAP))
	parent.add_child(row)
	return row

## (Re)fills a row with `count` fresh dice and records them in `dice`. The
## player's row is refilled whenever the hand size changes.
func _fill_row(row: Control, dice: Array[DieIcon], count: int, color: Color, on_click := Callable()) -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	dice.clear()
	for i in range(count):
		var die_icon := DieIcon.new()
		die_icon.setup(i, color)
		if on_click.is_valid():
			die_icon.clicked.connect(on_click)
		row.add_child(die_icon)
		dice.append(die_icon)

func _add_action_button(row: Control, text: String, color: Color, on_pressed: Callable) -> Button:
	var btn := UIStyle.button(text, color, Vector2(140, 44))
	btn.pressed.connect(on_pressed)
	row.add_child(btn)
	return btn

# ---------------------------------------------------------------- game logic --

func _reset_tally(d: Dictionary) -> void:
	for face in TableRules.TALLY_ORDER:
		d[face] = 0

func _start_round() -> void:
	rules.begin_round()
	skulls_dealt.clear()
	skull_focus = -1
	round_rolled = false
	awaiting_continue = false
	animating = false
	_reset_tally(player_tally)
	tray.clear()
	for die_icon in player_dice:
		die_icon.set_empty()
	for die_icon in house_dice:
		die_icon.set_empty()
	message_label.text = "Your move. Roll the bones."
	_refresh_all()

## Throws one physical die per DieIcon in `dice` and waits for the tray to
## settle. Each die's side number (1-6) is read through that die's own DieDef.
func _roll_player_dice(dice: Array[DieIcon]) -> void:
	animating = true
	for die_icon in dice:
		die_icon.set_empty()
	message_label.text = "The bones are cast..."
	_refresh_all()
	var defs: Array[DieDef] = []
	var keys: Array[int] = []
	for die_icon in dice:
		var def := run.hand_def(die_icon.id)
		if debug_force_blades:
			def = def.copy()
			def.faces.fill(Face.Kind.BLADE)    # a fake throw that still rolls real dice
		defs.append(def)
		keys.append(die_icon.id)
	var numbers: Array[int] = await tray.roll(defs, keys)
	for i in range(dice.size()):
		var face: int = defs[i].face_for(numbers[i])
		dice[i].roll(face)
	_refresh_all()
	# Each skull is dealt with on its own: it lights up, flies to the skull tray
	# on the left and slams down, and the next one follows.
	for i in range(dice.size()):
		if dice[i].face != Face.Kind.SKULL:
			continue
		var counts := not rules.player_busted()   # skulls past the bust limit still count, but get no pause
		skull_focus = dice[i].id
		_refresh_all()
		await get_tree().create_timer(SKULL_HIGHLIGHT_TIME).timeout
		await tray.slam_skull(dice[i].id)
		skull_focus = -1
		skulls_dealt[dice[i].id] = true
		rules.player_skulls += 1
		if counts:
			await get_tree().create_timer(SKULL_BEAT).timeout
		_refresh_all()
	animating = false

func _on_roll_pressed() -> void:
	if game_over:
		return
	if awaiting_continue:
		_start_round()
		return
	if round_rolled or animating:
		return
	round_rolled = true
	await _roll_player_dice(player_dice.duplicate())
	if _check_player_bust():
		return
	message_label.text = "Click dice to keep them. BET calls a face and rerolls the rest, or stick."
	_refresh_all()

## The bet: the player's only reroll. It rerolls every die that hasn't been kept
## (Skulls stay as they are), after the player calls the one face that will count.
func _on_bet_pressed() -> void:
	if not _can_bet():
		return
	if bet_picker.visible:
		bet_picker.hide()
		return
	_show_bet_picker()

func _can_bet() -> bool:
	return round_rolled and not (game_over or animating or awaiting_continue) and _has_live_die()

func _live_dice() -> Array[DieIcon]:
	var live: Array[DieIcon] = []
	for die_icon in player_dice:
		if die_icon.is_live():
			live.append(die_icon)
	return live

func _show_bet_picker() -> void:
	bet_picker.present(_bet_options())
	bet_picker.show()
	await get_tree().process_frame   # let the panel take its size before placing it
	_place_bet_picker()

## Centres the picker over the BET button, kept on screen.
func _place_bet_picker() -> void:
	var x := bet_btn.global_position.x + bet_btn.size.x * 0.5 - bet_picker.size.x * 0.5
	x = clampf(x, 8.0, size.x - bet_picker.size.x - 8.0)
	bet_picker.global_position = Vector2(x, bet_btn.global_position.y - bet_picker.size.y - 10.0)

## The picker's rows: the odds for each face the hand can show (see
## TableRules.bet_options).
func _bet_options() -> Array[Dictionary]:
	var defs: Array[DieDef] = []
	for i in range(player_dice.size()):
		defs.append(run.hand_def(i))
	var live_ids: Array[int] = []
	for die_icon in _live_dice():
		live_ids.append(die_icon.id)
	return TableRules.bet_options(defs, live_ids)

## The player called `face`: throw every unkept die. A die that lands on the
## called face is kept and scores; any other die (bar Skulls, which still count
## against the player) is a dud. The round then resolves by itself.
func _on_bet_face_chosen(face: int) -> void:
	bet_picker.hide()
	var live := _live_dice()
	if live.is_empty() or not _can_bet():
		return
	await _roll_player_dice(live)
	var hits := 0
	for die_icon in live:
		if not die_icon.is_live():
			continue        # a Skull
		if die_icon.face == face:
			die_icon.toggle_keep()
			tray.move_to_rail(die_icon.id)
			hits += 1
		else:
			die_icon.mark_dud()
	_refresh_all()
	if _check_player_bust():
		return
	message_label.text = "You called %s: %d hit. The round resolves." % [Face.display_name(face), hits]
	animating = true
	_refresh_all()
	await get_tree().create_timer(BET_RESULT_PAUSE).timeout
	_stick()

func _check_player_bust() -> bool:
	if not rules.player_busted():
		return false
	rules.apply_bust()
	message_label.text = "BUST. Three skulls — you flinched and it cost you %d." % TableRules.BUST_DAMAGE
	if rules.player_health <= 0:
		_end_game(false)
	else:
		awaiting_continue = true
		_refresh_all()
	return true

## Whether clicking player die `id` in the tray would keep it right now. Only a
## live die can be kept; skulled and already-kept dice can't be clicked.
func _can_keep_die(id: int) -> bool:
	if game_over or awaiting_continue or animating or not round_rolled:
		return false
	return id < player_dice.size() and player_dice[id].is_live()

## The player clicked a die in the tray: keep it. It slides onto the rail and is
## locked there for the rest of the round: it isn't rerolled again and can't come
## back (so a Blade can only reach the Critical Hit bank while it is live).
func _on_player_die_clicked(id: int) -> void:
	if not _can_keep_die(id):
		return
	player_dice[id].toggle_keep()
	tray.move_to_rail(id)
	_refresh_all()

## Lights each die in the tray to match its state: green once kept, red if it
## came up a Skull.
func _refresh_tray_marks() -> void:
	for die_icon in player_dice:
		var mark := Color(0, 0, 0, 0)
		if die_icon.is_kept():
			mark = Color(0.2, 1.0, 0.4)
		elif die_icon.state == DieIcon.State.SKULLED and (die_icon.id == skull_focus or skulls_dealt.has(die_icon.id)):
			mark = Color(1.0, 0.15, 0.15)   # a skull lights up when its turn comes, and stays lit in the skull tray
		elif die_icon.is_dud():
			mark = Color(0.25, 0.25, 0.3)
		tray.set_die_mark(die_icon.id, mark)

func _on_stick_pressed() -> void:
	if game_over or not round_rolled or animating:
		return
	_stick()

## Ends the player's turn (also what resolves the round after a bet).
func _stick() -> void:
	bet_picker.hide()
	# Sticking ends the turn, so anything still live is kept automatically
	# (a live die can't help you any other way once you've stopped rolling) and
	# slides onto the rail with the dice already kept.
	for die_icon in player_dice:
		if die_icon.is_live():
			die_icon.toggle_keep()
			tray.move_to_rail(die_icon.id)
		if die_icon.is_kept():
			player_tally[die_icon.face] += 1
	animating = true
	_refresh_all()
	await get_tree().create_timer(RAIL_TIME + 0.15).timeout   # let the dice finish sliding onto the rail
	_run_house_turn()

func _run_house_turn() -> void:
	var house_round := TableRules.simulate_house_round(house_rng)
	_show_house_dice(house_round.tally)
	await _animate_clash()
	animating = false
	_resolve_round(house_round.tally, house_round.busted)

func _show_house_dice(tally: Dictionary) -> void:
	var shown := 0
	for face in HOUSE_DISPLAY_ORDER:
		for n in range(tally[face]):
			if shown < house_dice.size():
				house_dice[shown].show_kept(face)
				shown += 1
	for i in range(shown, house_dice.size()):
		house_dice[i].set_empty()

func _resolve_round(house_tally: Dictionary, house_busted: bool) -> void:
	var damage := TableRules.round_damage(player_tally, house_tally)
	var player_dmg: int = damage.player
	var house_dmg: int = damage.house

	var summary := "You dealt %d. The House dealt %d." % [player_dmg, house_dmg]
	if house_busted:
		summary = "The House busted on its own skulls. " + summary
	message_label.text = summary

	if rules.house_health <= 0:
		_end_game(true)
	elif rules.player_health <= 0:
		_end_game(false)
	else:
		awaiting_continue = true
		_refresh_all()

# ----------------------------------------------------------------- battlefield --

## Kept dice of each face, so each face can be sent where it belongs.
func _kept_by_face(dice: Array[DieIcon]) -> Dictionary:
	var groups := {Face.Kind.BLADE: [], Face.Kind.WARD: [], Face.Kind.COIN: [], Face.Kind.FAVOR: []}
	for die_icon in dice:
		if die_icon.is_kept() and groups.has(die_icon.face):
			groups[die_icon.face].append(die_icon)
	return groups

## The real dice, not copies, leave their rows: attackers head to the centre
## battlefield, defenders head out to their own side's health bar, all at the
## same moment. Then the player's attacks resolve one at a time against
## whatever defence is waiting (a beat between each), and only once that's
## done does the House's reply resolve the same way against the player.
func _animate_clash() -> void:
	var mine := _kept_by_face(player_dice)
	var theirs := _kept_by_face(house_dice)
	var coins: Array = mine[Face.Kind.COIN]
	var favors: Array = mine[Face.Kind.FAVOR]

	# Dice that take no part (Skulls) leave the tray now; the rest are taken one
	# by one as their icons fly out.
	for die_icon in player_dice:
		if not die_icon.is_kept():
			tray.remove_die(die_icon.id)

	var has_combat := false
	for face in [Face.Kind.BLADE, Face.Kind.WARD]:
		has_combat = has_combat or not mine[face].is_empty() or not theirs[face].is_empty()
	if not has_combat and coins.is_empty() and favors.is_empty():
		tray.clear()
		return

	var homes := {}
	if has_combat:
		await _run_combat(mine[Face.Kind.BLADE], mine[Face.Kind.WARD], theirs[Face.Kind.BLADE], theirs[Face.Kind.WARD], homes)
	if not coins.is_empty() or not favors.is_empty():
		message_label.text = "The House pays out."
		await _flow_currency(coins, favors, homes)
	_resync_row_order()
	tray.clear()

func _run_combat(player_attack: Array, player_defence: Array, house_attack: Array, house_defence: Array, homes: Dictionary) -> void:
	message_label.text = "Clash!"

	for i in range(player_attack.size()):
		_send_attack_to_field(player_attack[i], i, player_attack.size(), true, homes)
	for i in range(house_attack.size()):
		_send_attack_to_field(house_attack[i], i, house_attack.size(), false, homes)
	for i in range(player_defence.size()):
		_send_defence_to_bar(player_defence[i], i, player_defence.size(), player_health_bar, true, homes)
	for i in range(house_defence.size()):
		_send_defence_to_bar(house_defence[i], i, house_defence.size(), house_health_bar, false, homes)

	await get_tree().create_timer(SETTLE_TIME).timeout
	await get_tree().create_timer(BEAT).timeout

	if not player_attack.is_empty():
		message_label.text = "Your attacks come in."
	await _resolve_attack_phase(player_attack, house_defence, house_health_bar, true, homes)
	await _fade_leftovers(house_defence, homes)

	# The House is out of health: the table is won on the spot. Its dice never
	# get to strike back, so the rest of the clash is cleared away unplayed.
	if rules.house_health <= 0:
		await _clear_field(homes)
		return

	await get_tree().create_timer(BEAT).timeout

	if not house_attack.is_empty():
		message_label.text = "The House strikes back."
	await _resolve_attack_phase(house_attack, player_defence, player_health_bar, false, homes)
	await _fade_leftovers(player_defence, homes)

## Fades out every die still out on the field (attackers and defenders of both
## sides that haven't resolved) and sends it home.
func _clear_field(homes: Dictionary) -> void:
	var out := homes.keys()
	if out.is_empty():
		return
	await _fade_out(out, FADE_TIME)
	for die_icon: DieIcon in out:
		_return_home(die_icon, homes)

## Kept Coin and Favor dice flow into their counters, which tick up as each
## die arrives; the die then fades and returns to its row.
func _flow_currency(coins: Array, favors: Array, homes: Dictionary) -> void:
	var delay := 0.0
	for die_icon in coins + favors:
		_flow_one(die_icon, delay, homes)
		delay += FLOW_STAGGER
	await get_tree().create_timer(delay + FLOW_TIME + FADE_TIME + 0.3).timeout

func _flow_one(die_icon: DieIcon, delay: float, homes: Dictionary) -> void:
	var is_coin := die_icon.face == Face.Kind.COIN
	var counter := coin_label if is_coin else favor_label
	_take_die(die_icon, homes)
	die_icon.pivot_offset = die_icon.size * 0.5
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	var target: Vector2 = counter.global_position + counter.size * 0.5 - die_icon.size * 0.5
	var move := create_tween().set_parallel(true)
	move.tween_property(die_icon, "global_position", target, FLOW_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	move.tween_property(die_icon, "scale", Vector2(0.3, 0.3), FLOW_TIME)
	await move.finished
	if is_coin:
		run.coin += 1
	else:
		run.favor += 1
	_refresh_all()
	await _fade_out([die_icon], FADE_TIME * 0.5)
	_return_home(die_icon, homes)

## Removals during the clash can interleave (several dice leave the same row
## before any of them come back), so the index a die held at removal time
## isn't reliably its original slot. Rather than fight that, every returned
## die is just appended back to its own row, and once the whole clash is
## done this snaps both rows back to the canonical player_dice/house_dice
## order in one pass.
func _resync_row_order() -> void:
	for dice in [player_dice, house_dice]:
		for i in range(dice.size()):
			var parent: Node = dice[i].get_parent()
			if parent != null:
				parent.move_child(dice[i], i)

func _take_die(die_icon: DieIcon, homes: Dictionary) -> void:
	homes[die_icon] = die_icon.get_parent()
	var pos := die_icon.global_position
	if player_dice.has(die_icon):
		# A player's die leaves the 3D tray: its 2D icon takes over right where
		# the 3D die was.
		die_icon.size = die_icon.get_combined_minimum_size()
		pos = tray.screen_position_of(die_icon.id) - die_icon.size * 0.5
		tray.remove_die(die_icon.id)
	die_icon.get_parent().remove_child(die_icon)
	add_child(die_icon)
	die_icon.global_position = pos

func _return_home(die_icon: DieIcon, homes: Dictionary) -> void:
	if not homes.has(die_icon):
		return
	var parent: Node = homes[die_icon]
	if die_icon.get_parent() != null:
		die_icon.get_parent().remove_child(die_icon)
	die_icon.modulate = Color.WHITE
	die_icon.scale = Vector2.ONE
	die_icon.position = Vector2.ZERO
	die_icon.set_empty()
	parent.add_child(die_icon)
	homes.erase(die_icon)

func _send_attack_to_field(die_icon: DieIcon, i: int, n: int, player_side: bool, homes: Dictionary) -> void:
	_take_die(die_icon, homes)
	var bf_pos := battlefield.global_position
	var bf_size := battlefield.size
	if bf_size.x <= 0.0:
		bf_size = Vector2(600, 140)
	var half_w := bf_size.x * 0.46
	var x0 := bf_pos.x if player_side else bf_pos.x + bf_size.x * 0.54
	var cx := x0 + (float(i) + 0.5) / float(n) * half_w
	var cy := bf_pos.y + bf_size.y * 0.5 - die_icon.size.y * 0.5
	_move_to(die_icon, Vector2(cx - die_icon.size.x * 0.5, cy), MOVE_TIME, Tween.EASE_OUT)

## Defence dice form a row against their own health bar, spaced exactly like a
## dice row on the main playing field (same ROW_GAP between each other), and
## sitting that same ROW_GAP distance off the bar itself: above it for the
## player, below it for the House.
func _send_defence_to_bar(die_icon: DieIcon, i: int, n: int, hp_bar: HealthBar, above: bool, homes: Dictionary) -> void:
	_take_die(die_icon, homes)
	var bar_pos := hp_bar.global_position
	var bar_size := hp_bar.size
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

## Resolves attackers one at a time, in order, with a beat between each: a
## waiting defender meets this attack and both cancel; with no defender left
## the attack lands on the health bar instead.
func _resolve_attack_phase(attackers: Array, defenders: Array, hp_bar: HealthBar, hits_house: bool, homes: Dictionary) -> void:
	for attacker in attackers:
		if defenders.is_empty():
			await _strike_through(attacker, hp_bar, hits_house, homes)
		else:
			await _strike_blocked(attacker, defenders.pop_front(), homes)
		if hits_house and rules.house_health <= 0:
			return      # the House is beaten: no need to play out the remaining attacks
		await get_tree().create_timer(BEAT).timeout

func _strike_blocked(attacker: DieIcon, defender: DieIcon, homes: Dictionary) -> void:
	await _move_to(attacker, defender.global_position, STRIKE_TIME, Tween.EASE_IN).finished

	var flash := create_tween().set_parallel(true)
	flash.tween_property(attacker, "modulate", Color(1.5, 1.5, 1.5), FLASH_TIME)
	flash.tween_property(defender, "modulate", Color(1.5, 1.5, 1.5), FLASH_TIME)
	await flash.finished

	await _fade_out([attacker, defender], FADE_TIME)
	_return_home(attacker, homes)
	_return_home(defender, homes)

func _strike_through(attacker: DieIcon, hp_bar: HealthBar, hits_house: bool, homes: Dictionary) -> void:
	var target := hp_bar.global_position + (hp_bar.size - attacker.size) * 0.5
	await _move_to(attacker, target, STRIKE_TIME, Tween.EASE_IN).finished

	rules.land_blade(hits_house)
	_refresh_all()

	var flash := create_tween()
	flash.tween_property(hp_bar, "modulate", Color(1.6, 1.3, 1.3), FLASH_TIME)
	flash.tween_property(hp_bar, "modulate", Color.WHITE, 0.12)

	await _fade_out([attacker], FADE_TIME)
	_return_home(attacker, homes)

func _fade_leftovers(list: Array, homes: Dictionary) -> void:
	if list.is_empty():
		return
	await _fade_out(list, FADE_TIME)
	for die_icon in list:
		_return_home(die_icon, homes)
	list.clear()

# --------------------------------------------------------------- Critical Hit --

## The three Blades that can be banked right now, or an empty array. Only live
## Blades count, which means only Blades from the latest throw: a Blade the
## player has reserved by clicking it is no longer live. Not offered once the
## player has stuck, after a bust, or when every row is already full.
func _critical_hit_bank_candidates() -> Array[DieIcon]:
	var picked: Array[DieIcon] = []
	if not run.has_modifier(RunState.MOD_CRITICAL_HIT) or rules.critical_hit_full():
		return picked
	if not round_rolled or game_over or awaiting_continue or animating:
		return picked
	for die_icon in player_dice:
		if die_icon.is_live() and die_icon.face == Face.Kind.BLADE:
			picked.append(die_icon)
	if picked.size() < RunState.CRITICAL_HIT_SET_SIZE:
		picked.clear()
	else:
		picked.resize(RunState.CRITICAL_HIT_SET_SIZE)
	return picked

func _refresh_critical_hit() -> void:
	critical_hit_panel.visible = run.has_modifier(RunState.MOD_CRITICAL_HIT)
	if debug_panel:
		debug_panel.set_critical_hit(critical_hit_panel.visible)
	var candidates := _critical_hit_bank_candidates()
	for die_icon in player_dice:
		tray.set_die_pulse(die_icon.id, candidates.has(die_icon) or die_icon.id == skull_focus)
	critical_hit_panel.set_rows(rules.critical_hit_rows)
	critical_hit_panel.set_bank_enabled(not candidates.is_empty())
	critical_hit_panel.set_use_enabled(rules.critical_hit_full() and not game_over and not animating)

## Banks one row: the three Blades leave this round's results (and the tray) and
## go into the panel. They come back with the next round; the banked row stays.
func _on_critical_hit_bank_pressed() -> void:
	var candidates := _critical_hit_bank_candidates()
	if candidates.is_empty():
		return
	for die_icon in candidates:
		tray.remove_die(die_icon.id)
		die_icon.remove_from_results()
	rules.critical_hit_rows += 1
	message_label.text = "Three Blades banked for the Critical Hit (%d of %d rows)." % [rules.critical_hit_rows, RunState.CRITICAL_HIT_ROWS]
	_refresh_all()

## Spends all the rows on an unblockable hit worth half the House's max
## health. A free action: it doesn't use up the player's turn.
func _on_critical_hit_use_pressed() -> void:
	if game_over or animating or not rules.critical_hit_full():
		return
	var damage := rules.use_critical_hit()
	message_label.text = "CRITICAL HIT! %d damage, and nothing can block it." % damage
	var flash := create_tween()
	flash.tween_property(house_health_bar, "modulate", Color(1.8, 1.2, 0.6), FLASH_TIME)
	flash.tween_property(house_health_bar, "modulate", Color.WHITE, 0.25)
	_refresh_all()
	if rules.house_health <= 0:
		_end_game(true)

## The table is over. Banked rows never carry on to another table: if all the
## rows are full they pay out Coin (less on a loss); either way the panel clears.
## Returns the Coin paid.
func _settle_critical_hit_bank(won: bool) -> int:
	var payout := rules.settle_critical_hit(won)
	run.coin += payout
	return payout

# ----------------------------------------------------------------------- HUD --

func _refresh_all() -> void:
	rules.clamp_health()
	player_health_bar.set_ratio(rules.player_ratio())
	house_health_bar.set_ratio(rules.house_ratio())
	coin_label.text = "COIN %d" % run.coin
	favor_label.text = "FAVOR %d" % run.favor

	_refresh_critical_hit()
	_refresh_tray_marks()
	_refresh_bet_picker()

	var locked := game_over or animating
	roll_btn.text = "CONTINUE" if awaiting_continue else "ROLL"
	roll_btn.disabled = locked or (round_rolled and not awaiting_continue)
	bet_btn.disabled = locked or awaiting_continue or not round_rolled or not _has_live_die()
	stick_btn.disabled = locked or awaiting_continue or not round_rolled

## Keeps the open picker in step with the hand (keeping a die changes the odds).
## Closes it when a bet is no longer possible.
func _refresh_bet_picker() -> void:
	if not bet_picker.visible:
		return
	if _can_bet():
		bet_picker.present(_bet_options())
		_place_bet_picker()
	else:
		bet_picker.hide()

func _has_live_die() -> bool:
	for die_icon in player_dice:
		if die_icon.is_live():
			return true
	return false
