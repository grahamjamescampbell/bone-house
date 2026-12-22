extends Control

## One sitting at a Table: roll / bank / push / stick against an AI opponent
## who rolls its own five dice. The run around it (tables, winnings, the boss,
## the Merchant, the away-from-the-table screen) lives in RunState, AwayScreen
## and MerchantScreen, following design-docs/design-reset.md. A blade that
## isn't blocked by a ward takes DAGGER_DAMAGE off the other side's health; one
## ward blocks one blade.

const DEALER_DICE_COUNT := 5
const BUST_LIMIT := 3
const DEALER_BUST_LIMIT := 3
const DEALER_TARGET := 4          # banked Blades + Wards at which the dealer sticks
const DEALER_STICK_SKULLS := 2    # skulls at which the dealer sticks
const DEALER_PUSH_LIMIT := 5
const BUST_DAMAGE := 2
const DAGGER_DAMAGE := 2          # an unblocked blade takes off 2 health

## Order the dealer's banked dice are laid out in when revealed.
const DEALER_DISPLAY_ORDER: Array[int] = [Sym.Kind.BLADE, Sym.Kind.WARD, Sym.Kind.COIN, Sym.Kind.FAVOR]

const PLAYER_COLOR := UIStyle.GOOD
const DEALER_COLOR := UIStyle.GOLD

## Battlefield clash choreography. The real banked Blade/Ward dice (not
## copies) leave their row: attackers travel to the centre battlefield,
## defenders travel out to their own side's HP bar — all at once. Then each
## attacker resolves in sequence, one at a time with a beat between: if a
## defender is still waiting, the two meet and cancel; if not, the attacker
## reaches the HP bar and lands a hit. Player's attacks resolve fully before
## the House's reply, exactly as described. Every die fades once it is done
## and is quietly returned to its row, reset to empty, for the next hand.
const MOVE_TIME := 0.4
const SETTLE_TIME := MOVE_TIME + 0.1   # time for dice to reach their clash positions
const BEAT := 0.5
const STRIKE_TIME := 0.38
const FADE_TIME := 0.22
const FLASH_TIME := 0.08
const BET_RESULT_PAUSE := 1.0          # how long a bet's result stays up before the round resolves
const RAIL_TIME := 0.35                # how long a die takes to slide onto the tray's rail (DiceTray)
const FLOW_TIME := MOVE_TIME + 0.1     # a currency die travelling to its counter
const FLOW_STAGGER := 0.15
const AWAY_SCREEN_DELAY := 1.4         # how long the final message stays up

## Same gap used everywhere a row of dice is spaced out: between dice within
## a row, and between a defence row and the HP bar it sits against.
const ROW_GAP := 10.0

var rng := RandomNumberGenerator.new()
var dealer_rng := RandomNumberGenerator.new()

var run := RunState.new()

var player_hp := 0
var player_max_hp := 1
var dealer_hp := 0
var dealer_max_hp := 1

var player_skulls := 0
var dealer_skulls := 0

var player_dice: Array[DieVisual] = []
var dealer_dice: Array[DieVisual] = []
var player_banked := {}
## Rows of the Critical Hit panel that are full this table session (0 to CRIT_ROWS).
var crit_rows := 0

## Debug only: every die the player throws comes up Blade (see DebugPanel).
var debug_force_blades := false

var hand_rolled := false
var game_over := false
var awaiting_continue := false
var animating := false

var message_label: Label
var player_hp_bar: HPBar
var dealer_hp_bar: HPBar
var coin_label: Label
var favor_label: Label
var player_skulls_label: Label
var dealer_skulls_label: Label
var dealer_title: Label
var battlefield: Control
var tray: DiceTray
var crit_panel: CriticalHitPanel
var debug_panel: DebugPanel
## Holds the player's DieVisuals while they aren't in play. They are never shown
## in the table: the 3D dice in the tray are the player's dice. A DieVisual only
## appears during the clash, flying out from where its 3D die was.
var player_holder: Control

var roll_btn: Button
var bet_btn: Button
var bet_picker: BetPicker
var stick_btn: Button

var away: AwayScreen
var merchant: MerchantScreen

func _ready() -> void:
	rng.randomize()
	anchor_right = 1.0
	anchor_bottom = 1.0
	_build_ui()
	_build_overlays()
	_begin_sitting()

func _build_overlays() -> void:
	away = AwayScreen.new()
	away.sit_pressed.connect(_on_sit_pressed)
	away.pay_debt_pressed.connect(_pay_debt)
	away.restart_pressed.connect(_restart_run)
	away.merchant_pressed.connect(_open_merchant)
	add_child(away)

	merchant = MerchantScreen.new()
	merchant.item_pressed.connect(_buy_item)
	merchant.hand_toggled.connect(_toggle_hand)
	merchant.leave_pressed.connect(merchant.hide)
	add_child(merchant)

# ------------------------------------------------------------ run and sitting --

## Sits the player down at the current table: fresh health on both sides, the
## current opponent (freshly seeded), and the first hand.
## The player chose to sit down. After a loss that costs a borrowed buy-in, added
## to the debt.
func _on_sit_pressed() -> void:
	run.borrow_buy_in()
	_begin_sitting()

func _begin_sitting() -> void:
	away.hide()
	merchant.hide()
	game_over = false
	crit_rows = 0
	run.fill_hand()
	if player_dice.size() != run.hand.size():
		_fill_row(player_holder, player_dice, run.hand.size(), PLAYER_COLOR)
	player_max_hp = RunState.PLAYER_HP
	dealer_max_hp = run.opponent_hp()
	player_hp = player_max_hp
	dealer_hp = dealer_max_hp
	dealer_title.text = run.opponent_name()
	dealer_rng.randomize()
	_start_hand()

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
	_update_away_screen()

func _update_away_screen() -> void:
	away.update_wallet(run.coin, run.favor, run.debt)
	away.update_library(run.library.size(), run.hand.size())

## The sitting is over: the opponent is out of health (the player wins the
## table) or the player is (they leave the table). The run does not end here.
func _end_game(won: bool) -> void:
	game_over = true
	run.matches_played += 1
	var lines: Array[String] = []
	var payout := _settle_crit_bank(won)
	if won:
		var reward := run.beat_table()
		message_label.text = "%s folds." % dealer_title.text.capitalize()
		lines = ["Winnings: +%d coin" % reward.bonus, "You take a die from your opponent: %s" % reward.die]
	else:
		run.lose_table()
		message_label.text = "Out of health. You leave the table."
		lines = ["You keep the coin and favour you banked."]
	if payout > 0:
		lines.append("Your banked Critical Hit pays out: +%d coin" % payout)
	_refresh_all()
	await get_tree().create_timer(AWAY_SCREEN_DELAY).timeout
	_show_away(won, lines)

func _show_away(won: bool, lines: Array[String]) -> void:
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
	_update_away_screen()
	away.present(title, lines, next_text, not run.floor_complete, run.merchant_unlocked(), sit_text)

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

	# Dealer area
	var dealer_header := _make_header(root)
	dealer_title = UIStyle.label("THE HOUSE", 22, DEALER_COLOR, false)
	dealer_header.add_child(dealer_title)
	dealer_skulls_label = _make_skulls_label(dealer_header)
	dealer_header.add_child(UIStyle.spacer())
	dealer_hp_bar = _make_hp_bar(dealer_header, DEALER_COLOR)

	var dealer_row := _make_dice_row(root)
	_fill_row(dealer_row, dealer_dice, DEALER_DICE_COUNT, DEALER_COLOR)

	root.add_child(HSeparator.new())

	# Battlefield: the centre strip where banked Blade/Ward dice meet. The 3D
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
	player_header.add_child(UIStyle.label("YOU", 22, PLAYER_COLOR, false))
	player_skulls_label = _make_skulls_label(player_header)
	coin_label = UIStyle.label("", 16, Sym.symbol_color(Sym.Kind.COIN), false)
	player_header.add_child(coin_label)
	favor_label = UIStyle.label("", 16, Sym.symbol_color(Sym.Kind.FAVOR), false)
	player_header.add_child(favor_label)
	player_header.add_child(UIStyle.spacer())
	player_hp_bar = _make_hp_bar(player_header, PLAYER_COLOR)

	root.add_child(HSeparator.new())

	var button_row := HBoxContainer.new()
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	button_row.add_theme_constant_override("separation", 16)
	root.add_child(button_row)
	roll_btn = _add_action_button(button_row, "ROLL", PLAYER_COLOR, _on_roll_pressed)
	bet_btn = _add_action_button(button_row, "BET", Sym.symbol_color(Sym.Kind.WARD), _on_bet_pressed)
	stick_btn = _add_action_button(button_row, "STICK", DEALER_COLOR, _on_stick_pressed)
	_add_action_button(button_row, "EXIT", Color(0.65, 0.65, 0.6), get_tree().quit)

	crit_panel = CriticalHitPanel.new()
	crit_panel.bank_pressed.connect(_on_crit_bank_pressed)
	crit_panel.use_pressed.connect(_on_crit_use_pressed)
	_add_side_panel(crit_panel)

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
		crit_rows = 0
	_refresh_all()

## Floats a panel at the left edge of the table, vertically centred, drawn over
## the table without taking space from the dice field or blocking clicks around it.
func _add_side_panel(panel: Control) -> void:
	var layer := MarginContainer.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_theme_constant_override("margin_left", 12)
	add_child(layer)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(column)
	column.add_child(panel)

func _make_header(parent: Control) -> HBoxContainer:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 24)
	parent.add_child(header)
	return header

func _make_skulls_label(header: Control) -> Label:
	var l := UIStyle.label("", 14, UIStyle.DANGER, false)
	header.add_child(l)
	return l

func _make_hp_bar(header: Control, color: Color) -> HPBar:
	var bar := HPBar.new()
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
func _fill_row(row: Control, dice: Array[DieVisual], count: int, color: Color, on_click := Callable()) -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	dice.clear()
	for i in range(count):
		var dv := DieVisual.new()
		dv.setup(i, color)
		if on_click.is_valid():
			dv.clicked.connect(on_click)
		row.add_child(dv)
		dice.append(dv)

func _add_action_button(row: Control, text: String, color: Color, on_pressed: Callable) -> Button:
	var btn := UIStyle.button(text, color, Vector2(140, 44))
	btn.pressed.connect(on_pressed)
	row.add_child(btn)
	return btn

# ---------------------------------------------------------------- game logic --

func _reset_banked(d: Dictionary) -> void:
	for kind in DEALER_DISPLAY_ORDER:
		d[kind] = 0

func _start_hand() -> void:
	player_skulls = 0
	dealer_skulls = 0
	hand_rolled = false
	awaiting_continue = false
	animating = false
	_reset_banked(player_banked)
	tray.clear()
	for dv in player_dice:
		dv.set_empty()
	for dv in dealer_dice:
		dv.set_empty()
	message_label.text = "Your move. Roll the bones."
	_refresh_all()

## Throws one physical die per DieVisual in `dice` and waits for the tray to
## settle. Each die's face number (1-6) is read through that die's own DieDef.
func _roll_player_dice(dice: Array[DieVisual]) -> void:
	animating = true
	for dv in dice:
		dv.set_empty()
	message_label.text = "The bones are cast..."
	_refresh_all()
	var defs: Array[DieDef] = []
	var keys: Array[int] = []
	for dv in dice:
		var def := run.hand_def(dv.id)
		if debug_force_blades:
			def = def.copy()
			def.faces.fill(Sym.Kind.BLADE)    # a fake throw that still rolls real dice
		defs.append(def)
		keys.append(dv.id)
	var numbers: Array[int] = await tray.roll(defs, keys)
	for i in range(dice.size()):
		var face: int = defs[i].symbol_for(numbers[i])
		dice[i].roll(face)
		if face == Sym.Kind.SKULL:
			player_skulls += 1
	animating = false

func _on_roll_pressed() -> void:
	if game_over:
		return
	if awaiting_continue:
		_start_hand()
		return
	if hand_rolled or animating:
		return
	hand_rolled = true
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
	return hand_rolled and not (game_over or animating or awaiting_continue) and _has_live_die()

func _live_dice() -> Array[DieVisual]:
	var live: Array[DieVisual] = []
	for dv in player_dice:
		if dv.is_live():
			live.append(dv)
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

## One option per face the hand can show (bar Skull, which can't be called): how
## many of the dice that would be rerolled carry it, how many hits to expect and
## the chance of at least one.
func _bet_options() -> Array[Dictionary]:
	var live := _live_dice()
	var kinds: Array[int] = []
	for i in range(player_dice.size()):
		for face in run.hand_def(i).faces:
			if face != Sym.Kind.SKULL and not kinds.has(face):
				kinds.append(face)
	kinds.sort()
	var options: Array[Dictionary] = []
	for kind in kinds:
		var dice := 0
		var expected := 0.0
		var miss := 1.0
		for dv in live:
			var def := run.hand_def(dv.id)
			var p := float(def.faces.count(kind)) / float(def.faces.size())
			if p > 0.0:
				dice += 1
			expected += p
			miss *= 1.0 - p
		options.append({"kind": kind, "dice": dice, "expected": expected, "chance": 1.0 - miss})
	return options

## The player called `kind`: throw every unkept die. A die that lands on the
## called face is kept and scores; any other die (bar Skulls, which still count
## against the player) is a dud. The round then resolves by itself.
func _on_bet_face_chosen(kind: int) -> void:
	bet_picker.hide()
	var live := _live_dice()
	if live.is_empty() or not _can_bet():
		return
	await _roll_player_dice(live)
	var hits := 0
	for dv in live:
		if not dv.is_live():
			continue        # a Skull
		if dv.symbol == kind:
			dv.toggle_bank()
			tray.move_to_rail(dv.id)
			hits += 1
		else:
			dv.mark_dud()
	_refresh_all()
	if _check_player_bust():
		return
	message_label.text = "You called %s: %d hit. The round resolves." % [Sym.display_name(kind), hits]
	animating = true
	_refresh_all()
	await get_tree().create_timer(BET_RESULT_PAUSE).timeout
	_stick()

func _check_player_bust() -> bool:
	if player_skulls < BUST_LIMIT:
		return false
	player_hp -= BUST_DAMAGE
	message_label.text = "BUST. Three skulls — you flinched and it cost you %d." % BUST_DAMAGE
	if player_hp <= 0:
		_end_game(false)
	else:
		awaiting_continue = true
		_refresh_all()
	return true

## Whether clicking player die `id` in the tray would keep it right now. Only a
## live die can be kept; skulled and already-kept dice can't be clicked.
func _can_keep_die(id: int) -> bool:
	if game_over or awaiting_continue or animating or not hand_rolled:
		return false
	return id < player_dice.size() and player_dice[id].is_live()

## The player clicked a die in the tray: keep it. It slides onto the rail and is
## locked there for the rest of the hand: it isn't pushed again and can't come
## back (so a Blade can only reach the Critical Hit bank while it is live).
func _on_player_die_clicked(id: int) -> void:
	if not _can_keep_die(id):
		return
	player_dice[id].toggle_bank()
	tray.move_to_rail(id)
	_refresh_all()

## Lights each die in the tray to match its state: green once kept, red if it
## came up a Skull.
func _refresh_tray_marks() -> void:
	for dv in player_dice:
		var mark := Color(0, 0, 0, 0)
		if dv.is_banked():
			mark = Color(0.2, 1.0, 0.4)
		elif dv.state == DieVisual.State.SKULLED:
			mark = Color(1.0, 0.15, 0.15)
		elif dv.is_dud():
			mark = Color(0.25, 0.25, 0.3)
		tray.set_die_mark(dv.id, mark)

func _on_stick_pressed() -> void:
	if game_over or not hand_rolled or animating:
		return
	_stick()

## Ends the player's turn (also what resolves the round after a bet).
func _stick() -> void:
	bet_picker.hide()
	# Sticking ends the turn, so anything still live is banked automatically
	# (a live die can't help you any other way once you've stopped pushing) and
	# slides onto the rail with the dice already kept.
	for dv in player_dice:
		if dv.is_live():
			dv.toggle_bank()
			tray.move_to_rail(dv.id)
		if dv.is_banked():
			player_banked[dv.symbol] += 1
	animating = true
	_refresh_all()
	await get_tree().create_timer(RAIL_TIME + 0.15).timeout   # let the dice finish sliding onto the rail
	_run_dealer_turn()

func _run_dealer_turn() -> void:
	var hand := _simulate_dealer_hand()
	dealer_skulls = hand.skulls
	_show_dealer_dice(hand.banked)
	await _animate_clash()
	animating = false
	_resolve_hand(hand.banked, hand.busted)

## Plays out the dealer's whole hand at once (its dice are never shown live):
## it banks Blades and Wards, rerolls everything else, and sticks once it has
## enough or has picked up two skulls. Three skulls bust it and lose the lot.
## Returns {"banked": per-face counts, "skulls": count, "busted": bool}.
func _simulate_dealer_hand() -> Dictionary:
	var banked := {}
	_reset_banked(banked)
	var skulls := 0
	var active := DEALER_DICE_COUNT
	var pushes := 0
	var busted := false

	while active > 0 and pushes < DEALER_PUSH_LIMIT:
		var rerolling := 0
		for i in range(active):
			var face := Sym.roll(dealer_rng)
			if face == Sym.Kind.SKULL:
				skulls += 1
			elif face == Sym.Kind.BLADE or face == Sym.Kind.WARD:
				banked[face] += 1
			else:
				rerolling += 1
		active = rerolling
		pushes += 1
		if skulls >= DEALER_BUST_LIMIT:
			busted = true
			_reset_banked(banked)
			break
		if banked[Sym.Kind.BLADE] + banked[Sym.Kind.WARD] >= DEALER_TARGET or skulls >= DEALER_STICK_SKULLS:
			break
	return {"banked": banked, "skulls": skulls, "busted": busted}

func _show_dealer_dice(banked: Dictionary) -> void:
	var shown := 0
	for kind in DEALER_DISPLAY_ORDER:
		for n in range(banked[kind]):
			if shown < dealer_dice.size():
				dealer_dice[shown].show_banked(kind)
				shown += 1
	for i in range(shown, dealer_dice.size()):
		dealer_dice[i].set_empty()

func _resolve_hand(dealer_banked: Dictionary, dealer_busted: bool) -> void:
	var player_dmg: int = maxi(0, player_banked[Sym.Kind.BLADE] - dealer_banked[Sym.Kind.WARD]) * DAGGER_DAMAGE
	var dealer_dmg: int = maxi(0, dealer_banked[Sym.Kind.BLADE] - player_banked[Sym.Kind.WARD]) * DAGGER_DAMAGE

	var summary := "You dealt %d. The House dealt %d." % [player_dmg, dealer_dmg]
	if dealer_busted:
		summary = "The House busted on its own skulls. " + summary
	message_label.text = summary

	if dealer_hp <= 0:
		_end_game(true)
	elif player_hp <= 0:
		_end_game(false)
	else:
		awaiting_continue = true
		_refresh_all()

# ----------------------------------------------------------------- battlefield --

## Banked dice of each face, so each kind can be sent where it belongs.
func _banked_by_face(dice: Array[DieVisual]) -> Dictionary:
	var groups := {Sym.Kind.BLADE: [], Sym.Kind.WARD: [], Sym.Kind.COIN: [], Sym.Kind.FAVOR: []}
	for dv in dice:
		if dv.is_banked() and groups.has(dv.symbol):
			groups[dv.symbol].append(dv)
	return groups

## The real dice, not copies, leave their rows: attackers head to the centre
## battlefield, defenders head out to their own side's HP bar, all at the
## same moment. Then the player's attacks resolve one at a time against
## whatever defence is waiting (a beat between each), and only once that's
## done does the House's reply resolve the same way against the player.
func _animate_clash() -> void:
	var mine := _banked_by_face(player_dice)
	var theirs := _banked_by_face(dealer_dice)
	var coins: Array = mine[Sym.Kind.COIN]
	var favors: Array = mine[Sym.Kind.FAVOR]

	# Dice that take no part (Skulls) leave the tray now; the rest are taken one
	# by one as their icons fly out.
	for dv in player_dice:
		if not dv.is_banked():
			tray.remove_die(dv.id)

	var has_combat := false
	for kind in [Sym.Kind.BLADE, Sym.Kind.WARD]:
		has_combat = has_combat or not mine[kind].is_empty() or not theirs[kind].is_empty()
	if not has_combat and coins.is_empty() and favors.is_empty():
		tray.clear()
		return

	var homes := {}
	if has_combat:
		await _run_combat(mine[Sym.Kind.BLADE], mine[Sym.Kind.WARD], theirs[Sym.Kind.BLADE], theirs[Sym.Kind.WARD], homes)
	if not coins.is_empty() or not favors.is_empty():
		message_label.text = "The House pays out."
		await _flow_currency(coins, favors, homes)
	_resync_row_order()
	tray.clear()

func _run_combat(player_attack: Array, player_defence: Array, dealer_attack: Array, dealer_defence: Array, homes: Dictionary) -> void:
	message_label.text = "Clash!"

	for i in range(player_attack.size()):
		_send_attack_to_field(player_attack[i], i, player_attack.size(), true, homes)
	for i in range(dealer_attack.size()):
		_send_attack_to_field(dealer_attack[i], i, dealer_attack.size(), false, homes)
	for i in range(player_defence.size()):
		_send_defence_to_bar(player_defence[i], i, player_defence.size(), player_hp_bar, true, homes)
	for i in range(dealer_defence.size()):
		_send_defence_to_bar(dealer_defence[i], i, dealer_defence.size(), dealer_hp_bar, false, homes)

	await get_tree().create_timer(SETTLE_TIME).timeout
	await get_tree().create_timer(BEAT).timeout

	if not player_attack.is_empty():
		message_label.text = "Your attacks come in."
	await _resolve_attack_phase(player_attack, dealer_defence, dealer_hp_bar, true, homes)
	await _fade_leftovers(dealer_defence, homes)

	# The House is out of health: the table is won on the spot. Its dice never
	# get to strike back, so the rest of the clash is cleared away unplayed.
	if dealer_hp <= 0:
		await _clear_field(homes)
		return

	await get_tree().create_timer(BEAT).timeout

	if not dealer_attack.is_empty():
		message_label.text = "The House strikes back."
	await _resolve_attack_phase(dealer_attack, player_defence, player_hp_bar, false, homes)
	await _fade_leftovers(player_defence, homes)

## Fades out every die still out on the field (attackers and defenders of both
## sides that haven't resolved) and sends it home.
func _clear_field(homes: Dictionary) -> void:
	var out := homes.keys()
	if out.is_empty():
		return
	await _fade_out(out, FADE_TIME)
	for dv: DieVisual in out:
		_return_home(dv, homes)

## Banked Coin and Favor dice flow into their counters, which tick up as each
## die arrives; the die then fades and returns to its row.
func _flow_currency(coins: Array, favors: Array, homes: Dictionary) -> void:
	var delay := 0.0
	for dv in coins + favors:
		_flow_one(dv, delay, homes)
		delay += FLOW_STAGGER
	await get_tree().create_timer(delay + FLOW_TIME + FADE_TIME + 0.3).timeout

func _flow_one(dv: DieVisual, delay: float, homes: Dictionary) -> void:
	var is_coin := dv.symbol == Sym.Kind.COIN
	var counter := coin_label if is_coin else favor_label
	_take_die(dv, homes)
	dv.pivot_offset = dv.size * 0.5
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	var target: Vector2 = counter.global_position + counter.size * 0.5 - dv.size * 0.5
	var move := create_tween().set_parallel(true)
	move.tween_property(dv, "global_position", target, FLOW_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	move.tween_property(dv, "scale", Vector2(0.3, 0.3), FLOW_TIME)
	await move.finished
	if is_coin:
		run.coin += 1
	else:
		run.favor += 1
	_refresh_all()
	await _fade_out([dv], FADE_TIME * 0.5)
	_return_home(dv, homes)

## Removals during the clash can interleave (several dice leave the same row
## before any of them come back), so the index a die held at removal time
## isn't reliably its original slot. Rather than fight that, every returned
## die is just appended back to its own row, and once the whole clash is
## done this snaps both rows back to the canonical player_dice/dealer_dice
## order in one pass.
func _resync_row_order() -> void:
	for dice in [player_dice, dealer_dice]:
		for i in range(dice.size()):
			var parent: Node = dice[i].get_parent()
			if parent != null:
				parent.move_child(dice[i], i)

func _take_die(dv: DieVisual, homes: Dictionary) -> void:
	homes[dv] = dv.get_parent()
	var pos := dv.global_position
	if player_dice.has(dv):
		# A player's die leaves the 3D tray: its 2D icon takes over right where
		# the 3D die was.
		dv.size = dv.get_combined_minimum_size()
		pos = tray.screen_position_of(dv.id) - dv.size * 0.5
		tray.remove_die(dv.id)
	dv.get_parent().remove_child(dv)
	add_child(dv)
	dv.global_position = pos

func _return_home(dv: DieVisual, homes: Dictionary) -> void:
	if not homes.has(dv):
		return
	var parent: Node = homes[dv]
	if dv.get_parent() != null:
		dv.get_parent().remove_child(dv)
	dv.modulate = Color.WHITE
	dv.scale = Vector2.ONE
	dv.position = Vector2.ZERO
	dv.set_empty()
	parent.add_child(dv)
	homes.erase(dv)

func _send_attack_to_field(dv: DieVisual, i: int, n: int, player_side: bool, homes: Dictionary) -> void:
	_take_die(dv, homes)
	var bf_pos := battlefield.global_position
	var bf_size := battlefield.size
	if bf_size.x <= 0.0:
		bf_size = Vector2(600, 140)
	var half_w := bf_size.x * 0.46
	var x0 := bf_pos.x if player_side else bf_pos.x + bf_size.x * 0.54
	var cx := x0 + (float(i) + 0.5) / float(n) * half_w
	var cy := bf_pos.y + bf_size.y * 0.5 - dv.size.y * 0.5
	_move_to(dv, Vector2(cx - dv.size.x * 0.5, cy), MOVE_TIME, Tween.EASE_OUT)

## Defence dice form a row against their own HP bar, spaced exactly like a
## dice row on the main playing field (same ROW_GAP between each other), and
## sitting that same ROW_GAP distance off the bar itself: above it for the
## player, below it for the House.
func _send_defence_to_bar(dv: DieVisual, i: int, n: int, hp_bar: HPBar, above: bool, homes: Dictionary) -> void:
	_take_die(dv, homes)
	var bar_pos := hp_bar.global_position
	var bar_size := hp_bar.size
	var total_w := float(n) * dv.size.x + float(maxi(n - 1, 0)) * ROW_GAP
	var x := bar_pos.x + bar_size.x * 0.5 - total_w * 0.5 + float(i) * (dv.size.x + ROW_GAP)
	var y := (bar_pos.y - ROW_GAP - dv.size.y) if above else (bar_pos.y + bar_size.y + ROW_GAP)
	_move_to(dv, Vector2(x, y), MOVE_TIME, Tween.EASE_OUT)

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
## the attack lands on the HP bar instead.
func _resolve_attack_phase(attackers: Array, defenders: Array, hp_bar: HPBar, hits_dealer: bool, homes: Dictionary) -> void:
	for attacker in attackers:
		if defenders.is_empty():
			await _strike_through(attacker, hp_bar, hits_dealer, homes)
		else:
			await _strike_blocked(attacker, defenders.pop_front(), homes)
		if hits_dealer and dealer_hp <= 0:
			return      # the House is beaten: no need to play out the remaining attacks
		await get_tree().create_timer(BEAT).timeout

func _strike_blocked(attacker: DieVisual, defender: DieVisual, homes: Dictionary) -> void:
	await _move_to(attacker, defender.global_position, STRIKE_TIME, Tween.EASE_IN).finished

	var flash := create_tween().set_parallel(true)
	flash.tween_property(attacker, "modulate", Color(1.5, 1.5, 1.5), FLASH_TIME)
	flash.tween_property(defender, "modulate", Color(1.5, 1.5, 1.5), FLASH_TIME)
	await flash.finished

	await _fade_out([attacker, defender], FADE_TIME)
	_return_home(attacker, homes)
	_return_home(defender, homes)

func _strike_through(attacker: DieVisual, hp_bar: HPBar, hits_dealer: bool, homes: Dictionary) -> void:
	var target := hp_bar.global_position + (hp_bar.size - attacker.size) * 0.5
	await _move_to(attacker, target, STRIKE_TIME, Tween.EASE_IN).finished

	if hits_dealer:
		dealer_hp -= DAGGER_DAMAGE
	else:
		player_hp -= DAGGER_DAMAGE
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
	for dv in list:
		_return_home(dv, homes)
	list.clear()

# --------------------------------------------------------------- Critical Hit --

## The three Blades that can be banked right now, or an empty array. Only live
## Blades count, which means only Blades from the latest throw: a Blade the
## player has reserved by clicking it is no longer live. Not offered once the
## player has stuck, after a bust, or when every row is already full.
func _crit_bank_candidates() -> Array[DieVisual]:
	var picked: Array[DieVisual] = []
	if not run.has_modifier(RunState.MOD_CRITICAL_HIT) or crit_rows >= RunState.CRIT_ROWS:
		return picked
	if not hand_rolled or game_over or awaiting_continue or animating:
		return picked
	for dv in player_dice:
		if dv.is_live() and dv.symbol == Sym.Kind.BLADE:
			picked.append(dv)
	if picked.size() < RunState.CRIT_SET_SIZE:
		picked.clear()
	else:
		picked.resize(RunState.CRIT_SET_SIZE)
	return picked

func _refresh_critical_hit() -> void:
	crit_panel.visible = run.has_modifier(RunState.MOD_CRITICAL_HIT)
	if debug_panel:
		debug_panel.set_critical_hit(crit_panel.visible)
	var candidates := _crit_bank_candidates()
	for dv in player_dice:
		tray.set_die_pulse(dv.id, candidates.has(dv))
	crit_panel.set_rows(crit_rows)
	crit_panel.set_bank_enabled(not candidates.is_empty())
	crit_panel.set_use_enabled(crit_rows >= RunState.CRIT_ROWS and not game_over and not animating)

## Banks one row: the three Blades leave this hand's results (and the tray) and
## go into the panel. They come back with the next hand; the banked row stays.
func _on_crit_bank_pressed() -> void:
	var candidates := _crit_bank_candidates()
	if candidates.is_empty():
		return
	for dv in candidates:
		tray.remove_die(dv.id)
		dv.remove_from_results()
	crit_rows += 1
	message_label.text = "Three Blades banked for the Critical Hit (%d of %d rows)." % [crit_rows, RunState.CRIT_ROWS]
	_refresh_all()

## Spends all the rows on an unblockable hit worth half the opponent's max
## health. A free action: it doesn't use up the player's turn.
func _on_crit_use_pressed() -> void:
	if game_over or animating or crit_rows < RunState.CRIT_ROWS:
		return
	var damage := roundi(dealer_max_hp * RunState.CRIT_DAMAGE_FRACTION)
	dealer_hp -= damage
	crit_rows = 0
	message_label.text = "CRITICAL HIT! %d damage, and nothing can block it." % damage
	var flash := create_tween()
	flash.tween_property(dealer_hp_bar, "modulate", Color(1.8, 1.2, 0.6), FLASH_TIME)
	flash.tween_property(dealer_hp_bar, "modulate", Color.WHITE, 0.25)
	_refresh_all()
	if dealer_hp <= 0:
		_end_game(true)

## The table is over. Banked rows never carry on to another table: if all the
## rows are full they pay out Coin (less on a loss); either way the panel clears.
## Returns the Coin paid.
func _settle_crit_bank(won: bool) -> int:
	var payout := 0
	if crit_rows >= RunState.CRIT_ROWS:
		payout = RunState.CRIT_BANK_PAYOUT_WIN if won else RunState.CRIT_BANK_PAYOUT_LOSS
		run.coin += payout
	crit_rows = 0
	return payout

# ----------------------------------------------------------------------- HUD --

func _refresh_all() -> void:
	player_hp = clampi(player_hp, 0, player_max_hp)
	dealer_hp = clampi(dealer_hp, 0, dealer_max_hp)
	player_hp_bar.set_ratio(float(player_hp) / float(player_max_hp))
	dealer_hp_bar.set_ratio(float(dealer_hp) / float(dealer_max_hp))
	coin_label.text = "COIN %d" % run.coin
	favor_label.text = "FAVOR %d" % run.favor
	player_skulls_label.text = "Skulls: %s" % _skull_pips(player_skulls)
	dealer_skulls_label.text = "House skulls: %s" % _skull_pips(dealer_skulls)

	_refresh_critical_hit()
	_refresh_tray_marks()
	_refresh_bet_picker()

	var locked := game_over or animating
	roll_btn.text = "CONTINUE" if awaiting_continue else "ROLL"
	roll_btn.disabled = locked or (hand_rolled and not awaiting_continue)
	bet_btn.disabled = locked or awaiting_continue or not hand_rolled or not _has_live_die()
	stick_btn.disabled = locked or awaiting_continue or not hand_rolled

## Keeps the open picker in step with the hand (locking a die changes the odds).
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
	for dv in player_dice:
		if dv.is_live():
			return true
	return false

func _skull_pips(count: int) -> String:
	var pips := PackedStringArray()
	for i in range(BUST_LIMIT):
		pips.append("X" if i < count else ".")
	return " ".join(pips)
