class_name TableController
extends Control

## One sitting at a Table: roll, keep, bet or stick against the House, who rolls its own
## five dice. This is the conductor: it builds the screen, takes the player's clicks, and
## runs a round step by step. The numbers live in TableRules (health, skulls, damage) and
## RunState (the run around the table: wallet, debt, hand, which table is next), and the
## clash animation lives in ClashAnimator. See design-docs/design-reset.md.

const PLAYER_COLOR := UIStyle.GOOD
const HOUSE_COLOR := UIStyle.GOLD

## How long things pause between the steps of a round, in seconds.
const SKULL_HIGHLIGHT_TIME := 0.5   # a skulled die glows red this long before it flies to the skull tray
const SKULL_BEAT := 0.3             # pause after a skull lands, before the next one
const HOUSE_BUST_PAUSE := 1.2       # how long the House's bust stays up before the round resolves
const BET_RESULT_PAUSE := 1.0       # how long a bet's result stays up before the round resolves
const RAIL_TIME := 0.35             # how long a die takes to slide onto the tray's rail (DiceTray)
const AWAY_SCREEN_DELAY := 1.4      # how long the final message stays up
const FLASH_TIME := 0.08            # the House's health bar flashing when a Critical Hit lands

## Layout: the sidebar's inset from the screen edge (px) and its share of the width.
const SIDEBAR_INSET := 24
const SIDEBAR_SHARE := 0.25

## The sidebar's colours. Swap in another SidebarTheme for a new floor or a boss table.
@export var sidebar_theme: SidebarTheme = preload("res://data/ui/sidebar_default.tres")

# --- The game ---
var run := RunState.new()
var rules := TableRules.new()   # health, skulls, damage, the House's round: no nodes in it
var house_rng := RandomNumberGenerator.new()

## The player's and the House's dice, as read-outs of this round's results.
## They are held out of sight in the two holders and only appear during the clash, flying
## out from where their 3D die was (the 3D dice in the tray are what the player sees).
var player_dice: Array[DieIcon] = []
var house_dice: Array[DieIcon] = []
var player_tally := {}          # face -> how many the player kept this round

var round_rolled := false       # the player has thrown this round
var game_over := false          # the sitting is over (won, lost or left)
var awaiting_continue := false  # the round is over; ROLL starts the next
var animating := false          # something is playing out: clicks are ignored

## The key of the skulled die currently being dealt with (it glows), or -1.
var skull_focus := -1
## Keys of the skulled dice already slammed into the skull tracker this round.
var skulls_dealt := {}

## Debug only: every die the player throws comes up Blade (see DebugPanel).
var debug_force_blades := false

## The opening tutorial (see Tutorial): the first game ever is scripted and cannot be won.
## `tutorial_round` counts the rounds played in it so far.
var tutorial_active := not Profile.tutorial_done()
var tutorial_round := 0

# --- The screen ---
var sidebar: Sidebar
var roll_btn: Button
var bet_btn: Button
var stick_btn: Button
var message_box: MessageBox
var player_health_bar: HealthBar
var house_health_bar: HealthBar
var battlefield: Control
var tray: DiceTray
var critical_hit_panel: CriticalHitPanel
var bet_picker: BetPicker
var debug_panel: DebugPanel
var player_holder: Control
var house_holder: Control
var clash: ClashAnimator
var lobby: LobbyScreen
var merchant: MerchantScreen
var escape_menu: EscapeMenu
var merchant_intro: MerchantIntro
var side_layer: MarginContainer

func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	_build_ui()
	_build_clash()
	_build_overlays()
	_begin_sitting()

func _build_clash() -> void:
	clash = ClashAnimator.new()
	clash.setup(self, tray, battlefield, player_dice, house_dice, player_health_bar, house_health_bar,
		sidebar.coin_value, sidebar.favor_value, func() -> bool: return rules.house_health <= 0)
	clash.message.connect(message_box.set_text)
	clash.currency_landed.connect(_on_currency_landed)
	clash.blade_landed.connect(_on_blade_landed)
	add_child(clash)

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

	merchant_intro = MerchantIntro.new()
	add_child(merchant_intro)

	# Last, so it is drawn over everything else.
	escape_menu = EscapeMenu.new()
	escape_menu.leave_table_confirmed.connect(_leave_table)
	escape_menu.quit_to_menu_confirmed.connect(_quit_to_menu)
	add_child(escape_menu)

# ---------------------------------------------------------------- Escape menu --

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not escape_menu.visible:
		get_viewport().set_input_as_handled()
		escape_menu.open(_can_leave_table())   # this also pauses everything else

## Leaving is not offered while something is playing out (a roll, a clash, the House's turn):
## that would pull the rug from under it. Quit to Main Menu is always offered.
func _can_leave_table() -> bool:
	return not game_over and not animating and not tutorial_active and not lobby.visible and not merchant.visible

## Escape menu > Leave the table (confirmed): the sit ends as a loss, with the buy-in not
## refunded, and the player is back in the lobby. It does not count as a match played.
func _leave_table() -> void:
	game_over = true
	bet_picker.hide()
	var payout := _settle_critical_hit_bank(false)
	run.lose_table()
	message_box.set_text("You leave the table.")
	var lines: Array[String] = ["You keep the coin and favor you banked.", "Your buy-in is not refunded."]
	if payout > 0:
		lines.append("Your banked Critical Hit pays out: +%d coin" % payout)
	_refresh_all()
	_show_lobby(false, lines)

## Escape menu > Quit to Main Menu (confirmed): the run is abandoned.
func _quit_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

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
	house_rng.randomize()
	tutorial_round = 0
	Profile.record_level(run.floor_index + 1)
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
	var tutorial_loss := tutorial_active and not won
	var beaten := run.house_name()   # asked now: beating the table moves the run on to the next House
	if won:
		var reward := run.beat_table()
		message_box.set_text("%s folds." % beaten.capitalize())
		lines = ["Winnings: +%d coin" % reward.bonus, "You take a die from the House: %s" % reward.die]
	elif tutorial_loss:
		message_box.set_text("Out of health. The House wins.")
		lines = ["That wasn't a fair fight. The table is yours to try again, and this time it's free.", "You keep the coin and favor you banked."]
	else:
		run.lose_table()
		message_box.set_text("Out of health. You leave the table.")
		lines = ["You keep the coin and favor you banked."]
	if payout > 0:
		lines.append("Your banked Critical Hit pays out: +%d coin" % payout)
	_refresh_all()
	await Timing.wait(self, AWAY_SCREEN_DELAY)
	if tutorial_loss:
		_finish_tutorial(lines)
	else:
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

	# The screen: a sidebar on the left (about a quarter of the width, brought in from the
	# edge) and the play area filling the rest.
	var shell := MarginContainer.new()
	shell.anchor_right = 1.0
	shell.anchor_bottom = 1.0
	shell.add_theme_constant_override("margin_left", SIDEBAR_INSET)
	shell.add_theme_constant_override("margin_top", SIDEBAR_INSET)
	shell.add_theme_constant_override("margin_bottom", SIDEBAR_INSET)
	add_child(shell)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", SIDEBAR_INSET)
	shell.add_child(columns)

	sidebar = Sidebar.new()
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar.size_flags_stretch_ratio = SIDEBAR_SHARE
	sidebar.roll_pressed.connect(_on_roll_pressed)
	sidebar.bet_pressed.connect(_on_bet_pressed)
	sidebar.stick_pressed.connect(_on_stick_pressed)
	sidebar.apply_theme(sidebar_theme)
	columns.add_child(sidebar)
	roll_btn = sidebar.roll_button
	bet_btn = sidebar.bet_button
	sidebar.skull_tracker.slammed.connect(func(_slot: int) -> void: tray.jolt())
	stick_btn = sidebar.stick_button

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_stretch_ratio = 1.0 - SIDEBAR_SHARE
	margin.add_theme_constant_override("margin_right", SIDEBAR_INSET)
	columns.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	# House area
	var house_header := _make_header(root)
	house_health_bar = _make_health_bar(house_header)

	# The House's dice have no row on screen: they wait here, out of sight, and only
	# appear when they come out into the clash (see _take_die).
	house_holder = Control.new()
	house_holder.visible = false
	add_child(house_holder)
	_fill_row(house_holder, house_dice, TableRules.HOUSE_DICE_COUNT, HOUSE_COLOR)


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

	# Player area
	player_holder = Control.new()
	player_holder.visible = false
	add_child(player_holder)
	_fill_row(player_holder, player_dice, run.hand.size(), PLAYER_COLOR)

	var player_header := _make_header(root)
	player_health_bar = _make_health_bar(player_header)

	message_box = MessageBox.new()
	message_box.apply_theme(sidebar_theme)
	message_box.set_text("The House is waiting. Roll to begin.")
	root.add_child(message_box)

	critical_hit_panel = CriticalHitPanel.new()
	critical_hit_panel.bank_pressed.connect(_on_critical_hit_bank_pressed)
	critical_hit_panel.use_pressed.connect(_on_critical_hit_use_pressed)
	_add_side_panel(critical_hit_panel)

	bet_picker = BetPicker.new()
	bet_picker.face_chosen.connect(_on_bet_face_chosen)
	add_child(bet_picker)

	if OS.is_debug_build():
		_build_debug_panel()

## Debug-build only: the developer switches, at the bottom of the sidebar.
func _build_debug_panel() -> void:
	debug_panel = DebugPanel.new()
	debug_panel.critical_hit_toggled.connect(_on_debug_critical_hit)
	debug_panel.force_blades_toggled.connect(func(on: bool) -> void: debug_force_blades = on)
	debug_panel.replay_tutorial_pressed.connect(_replay_tutorial)
	sidebar.add_to_bottom(debug_panel)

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
	sidebar.item_rect_changed.connect(_place_side_panel)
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
	var left := sidebar.global_position.x - global_position.x + sidebar.size.x + 12.0
	side_layer.add_theme_constant_override("margin_left", roundi(left))

func _make_header(parent: Control) -> HBoxContainer:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 24)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(header)
	return header

func _make_health_bar(header: Control) -> HealthBar:
	var bar := HealthBar.new()
	header.add_child(bar)
	return bar

## (Re)fills a row with `count` fresh dice and records them in `dice`. The
## player's row is refilled whenever the hand size changes.
func _fill_row(row: Control, dice: Array[DieIcon], count: int, color: Color) -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	dice.clear()
	for i in range(count):
		var die_icon := DieIcon.new()
		die_icon.setup(i, color)
		row.add_child(die_icon)
		dice.append(die_icon)

# ---------------------------------------------------------------- game logic --

func _reset_tally(d: Dictionary) -> void:
	for face in TableRules.TALLY_ORDER:
		d[face] = 0

func _start_round() -> void:
	rules.begin_round()
	skulls_dealt.clear()
	sidebar.skull_tracker.clear()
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
	message_box.set_text(Tutorial.start_text(tutorial_round) if tutorial_active else "Your move. Roll the bones.")
	_refresh_all()

## Throws one physical die per DieIcon in `dice` and waits for the tray to
## settle. Each die's side number (1-6) is read through that die's own DieDef.
func _roll_player_dice(dice: Array[DieIcon]) -> void:
	animating = true
	for die_icon in dice:
		die_icon.set_empty()
	message_box.set_text("The bones are cast...")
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
	# Each skull is dealt with on its own: it lights up, flies to the skull tracker in the
	# sidebar and slams down, and the next one follows. The third skull busts the round
	# on the spot, so any skulls still left in the tray are never dealt.
	for i in range(dice.size()):
		if dice[i].face != Face.Kind.SKULL:
			continue
		skull_focus = dice[i].id
		_refresh_all()
		await Timing.wait(self, SKULL_HIGHLIGHT_TIME)
		await _send_skull_to_tracker(dice[i].id)
		skull_focus = -1
		skulls_dealt[dice[i].id] = true
		rules.player_skulls += 1
		if rules.player_busted():
			break
		await Timing.wait(self, SKULL_BEAT)
		_refresh_all()
	animating = false

## Hides a skulled die in the tray and flies a copy of it into the next slot of the
## sidebar's skull tracker, ending with the slam.
func _send_skull_to_tracker(key: int) -> void:
	var from := tray.screen_position_of(key)
	var width := tray.die_pixel_size(key)
	var angle := tray.icon_angle_of(key)
	tray.set_die_visible(key, false)
	await sidebar.skull_tracker.receive(rules.player_skulls, from, width, angle)

func _on_roll_pressed() -> void:
	if game_over:
		return
	if awaiting_continue:
		# The last round is over: ROLL clears the table and throws the next round's dice.
		if tutorial_active:
			tutorial_round += 1
		_start_round()
	if round_rolled or animating:
		return
	round_rolled = true
	await _roll_player_dice(player_dice.duplicate())
	if _check_player_bust():
		return
	message_box.set_text(Tutorial.after_roll_text(tutorial_round) if tutorial_active else "Click dice to keep them. BET calls a face and rerolls the rest, or stick.")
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

## Pops the picker out to the right of the BET button, centred on it and kept on screen.
func _place_bet_picker() -> void:
	var x := bet_btn.global_position.x + bet_btn.size.x + 16.0
	if critical_hit_panel.is_visible_in_tree():   # don't cover the Critical Hit panel
		x = maxf(x, critical_hit_panel.global_position.x + critical_hit_panel.size.x + 12.0)
	x = minf(x, size.x - bet_picker.size.x - 8.0)
	var y := bet_btn.global_position.y + bet_btn.size.y * 0.5 - bet_picker.size.y * 0.5
	y = clampf(y, 8.0, size.y - bet_picker.size.y - 8.0)
	bet_picker.global_position = Vector2(x, y)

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
	message_box.set_text("You called %s: %d hit. The round resolves." % [Face.display_name(face), hits])
	animating = true
	_refresh_all()
	await Timing.wait(self, BET_RESULT_PAUSE)
	_stick()

func _check_player_bust() -> bool:
	if not rules.player_busted():
		return false
	rules.apply_bust()
	message_box.set_text("BUST. Three skulls — you flinched and it cost you %d." % TableRules.BUST_DAMAGE)
	_tutorial_bleed()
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
			mark = UIStyle.MARK_KEPT
		elif die_icon.state == DieIcon.State.SKULLED and (die_icon.id == skull_focus or skulls_dealt.has(die_icon.id)):
			mark = UIStyle.ALERT_RED   # a skull lights up when its turn comes, and stays lit in the skull tracker
		elif die_icon.is_dud():
			mark = UIStyle.MARK_DUD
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
	await Timing.wait(self, RAIL_TIME + 0.15)   # let the dice finish sliding onto the rail
	_run_house_turn()

func _run_house_turn() -> void:
	var house_round := Tutorial.house_round(tutorial_round) if tutorial_active else TableRules.simulate_house_round(house_rng)
	_show_house_dice(house_round.tally)
	if house_round.busted:
		# The House threw three skulls: it loses its dice and takes a bust's damage, as the player would.
		rules.apply_house_bust()
		_refresh_all()
		message_box.set_text("The House busted on its own skulls! It takes %d damage." % TableRules.BUST_DAMAGE)
		await Timing.wait(self, HOUSE_BUST_PAUSE)
	await clash.play()
	animating = false
	_resolve_round(house_round.tally, house_round.busted)

func _show_house_dice(tally: Dictionary) -> void:
	var shown := 0
	for face in TableRules.TALLY_ORDER:
		for n in range(tally[face]):
			if shown < house_dice.size():
				house_dice[shown].show_kept(face)
				shown += 1
	for i in range(shown, house_dice.size()):
		house_dice[i].set_empty()

func _resolve_round(house_tally: Dictionary, house_busted: bool) -> void:
	_tutorial_guard()
	var damage := TableRules.round_damage(player_tally, house_tally)
	var player_dmg: int = damage.player
	var house_dmg: int = damage.house

	var summary := "You dealt %d. The House dealt %d." % [player_dmg, house_dmg]
	if house_busted:
		summary = "The House busted on its own skulls and took %d. " % TableRules.BUST_DAMAGE + summary
	message_box.set_text(summary)
	_tutorial_bleed()

	if rules.house_health <= 0:
		_end_game(true)
	elif rules.player_health <= 0:
		_end_game(false)
	else:
		awaiting_continue = true
		_refresh_all()

## A Coin or Favor die has arrived at its counter.
func _on_currency_landed(face: int) -> void:
	if face == Face.Kind.COIN:
		run.coin += 1
	else:
		run.favor += 1
	_refresh_all()

## A Blade got past every defender and hit a health bar.
func _on_blade_landed(hits_house: bool) -> void:
	rules.land_blade(hits_house)
	_tutorial_guard()
	_refresh_all()

# ------------------------------------------------------------------ tutorial --

## In the tutorial the House can't be beaten: it always keeps at least 1 health.
func _tutorial_guard() -> void:
	if tutorial_active:
		rules.house_health = maxi(rules.house_health, 1)

## In the tutorial the player can't survive: this round's ceiling (see Tutorial) caps
## their health, however well they played, and the player is told when it bites.
func _tutorial_bleed() -> void:
	if not tutorial_active:
		return
	var take := rules.player_health - Tutorial.health_ceiling(tutorial_round)
	if take <= 0:
		return
	rules.player_health -= take
	message_box.set_text(message_box.label.text + " " + Tutorial.BLEED_NOTE % take)

## The tutorial button to pulse for the player's next step, or null.
func _tutorial_highlight() -> Button:
	if not tutorial_active or game_over or animating:
		return null
	if not roll_btn.disabled:
		return roll_btn
	if tutorial_round == 0 and not stick_btn.disabled:
		return stick_btn
	if tutorial_round == 1 and not bet_btn.disabled:
		return bet_btn
	return null

## The player has lost the tutorial game: it is done for good, with no buy-in owed,
## and the Merchant introduces himself before the lobby.
func _finish_tutorial(lines: Array[String]) -> void:
	Profile.set_tutorial_done(true)
	tutorial_active = false
	sidebar.set_highlight(null)
	merchant_intro.play()
	await merchant_intro.finished
	_show_lobby(false, lines)

## Debug only: forget that the tutorial was seen, and start the run over into it.
func _replay_tutorial() -> void:
	Profile.set_tutorial_done(false)
	tutorial_active = true
	bet_picker.hide()
	_restart_run()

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
	message_box.set_text("Three Blades banked for the Critical Hit (%d of %d rows)." % [rules.critical_hit_rows, RunState.CRITICAL_HIT_ROWS])
	_refresh_all()

## Spends all the rows on an unblockable hit worth half the House's max
## health. A free action: it doesn't use up the player's turn.
func _on_critical_hit_use_pressed() -> void:
	if game_over or animating or not rules.critical_hit_full():
		return
	var damage := rules.use_critical_hit()
	message_box.set_text("CRITICAL HIT! %d damage, and nothing can block it." % damage)
	var flash := create_tween()
	flash.tween_property(house_health_bar, "modulate", Color(1.8, 1.2, 0.6), FLASH_TIME)
	flash.tween_property(house_health_bar, "modulate", Color.WHITE, 0.25)
	_tutorial_guard()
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
	sidebar.set_coin(run.coin)
	sidebar.set_favor(run.favor)

	_refresh_critical_hit()
	_refresh_tray_marks()
	_refresh_bet_picker()

	var locked := game_over or animating
	roll_btn.disabled = locked or (round_rolled and not awaiting_continue)
	bet_btn.disabled = locked or awaiting_continue or not round_rolled or not _has_live_die()
	stick_btn.disabled = locked or awaiting_continue or not round_rolled
	sidebar.set_highlight(_tutorial_highlight())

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
