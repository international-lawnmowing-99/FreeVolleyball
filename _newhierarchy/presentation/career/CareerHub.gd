class_name CareerHub
extends Control

## The management hub (G2): today's date and the human club, the inbox, the club's league
## table so far, its next match, and the "continue" button, which advances the career to
## its next stop (CareerLoop). It reads the loop and never changes the world itself: the
## only thing it does is ask the loop to continue (AGENTS.md rule 4). Save writes the
## career (CareerSaves, G1); Menu asks the game to go back to the title screen.

signal menu_requested

const BACKGROUND := Color(0.07, 0.08, 0.1)
const PANEL := Color(0.12, 0.14, 0.18)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)
const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)

var loop: CareerLoop
var club_id: String = ""
var _date: Label
var _club: Label
var _next: Label
var _inbox: VBoxContainer
var _table: GridContainer
var _continue: Button
var _tabs: TabContainer
var _squad: SquadView
var _competitions: CompetitionsView
var _transfers: TransfersView
var _money: Label
## E3: the season's ledger by reason, the stadium and the sponsor.
var _ledger: Label
## E6: the board's target and confidence, and any job offers (a button each).
var _board: Label
var _offers: HBoxContainer
var _tactics: TacticsView
var _match_day: Label
var _watch: Button
var _replay: TimelinePlayer2D
var _box_score: BoxScoreView
var _live_button: Button
## The live match day screen (R6), made when first used.
var live: LiveMatchView
## The last match played from the match day screen, for watching.
var last_match: MatchSimulation

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_club = _label("", 22, TEXT)
	_club.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_club)
	_date = _label("", 18, HIGHLIGHT)
	header.add_child(_date)
	var save := Button.new()
	save.text = "Save"
	save.pressed.connect(save_career)
	header.add_child(save)
	var menu := Button.new()
	menu.text = "Menu"
	menu.tooltip_text = "Back to the title screen (save first)"
	menu.pressed.connect(func() -> void: menu_requested.emit())
	header.add_child(menu)
	_next = _label("", 15, DIM)
	column.add_child(_next)
	_money = _label("", 14, DIM)
	column.add_child(_money)
	_ledger = _label("", 13, DIM)
	_ledger.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_ledger)
	_board = _label("", 14, DIM)
	column.add_child(_board)
	_offers = HBoxContainer.new()
	_offers.add_theme_constant_override("separation", 10)
	column.add_child(_offers)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(tabs)
	var body := HBoxContainer.new()
	body.name = "Home"
	body.add_theme_constant_override("separation", 16)
	tabs.add_child(body)
	_squad = SquadView.new()
	_squad.name = "Squad"
	tabs.add_child(_squad)
	_tactics = TacticsView.new()
	_tactics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# U0: taller than a 720 px window, so it scrolls rather than push the footer off.
	var tactics_scroll := ScrollContainer.new()
	tactics_scroll.name = "Tactics"
	tactics_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tactics_scroll.add_child(_tactics)
	tabs.add_child(tactics_scroll)
	_competitions = CompetitionsView.new()
	_competitions.name = "Competitions"
	tabs.add_child(_competitions)
	_transfers = TransfersView.new()
	_transfers.name = "Transfers"
	tabs.add_child(_transfers)
	tabs.tab_changed.connect(func(_tab: int) -> void: refresh())
	_tabs = tabs
	_inbox = VBoxContainer.new()
	body.add_child(_panel("Inbox", _inbox, 3))
	_table = GridContainer.new()
	_table.columns = 6
	_table.add_theme_constant_override("h_separation", 14)
	body.add_child(_panel("League table", _table, 2))
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	_match_day = _label("", 16, HIGHLIGHT)
	_match_day.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_match_day)
	_live_button = Button.new()
	_live_button.text = "Watch live"
	_live_button.tooltip_text = "Play the match a rally at a time, with timeouts and substitutions between rallies"
	_live_button.custom_minimum_size = Vector2(160, 44)
	_live_button.pressed.connect(watch_live)
	footer.add_child(_live_button)
	_watch = Button.new()
	_watch.text = "Play and watch"
	_watch.custom_minimum_size = Vector2(180, 44)
	_watch.pressed.connect(play_and_watch)
	footer.add_child(_watch)
	_continue = Button.new()
	_continue.text = "Continue"
	_continue.custom_minimum_size = Vector2(200, 44)
	_continue.pressed.connect(continue_career)
	footer.add_child(_continue)

func show_career(career: CareerLoop, human_club: String) -> void:
	loop = career
	club_id = human_club
	_autosave_day = career.current_day()
	if human_club != "":
		_tactics.show_career(career, human_club)
		_transfers.show_career(career, human_club)
	_squad.loop = career
	_squad.club_id = human_club
	refresh()
	if career.has_saved_match():
		# P1: the save held a match day half-played: back to the Live tab where it was.
		_open_live().resume(career)
		_show_tab(live)
		refresh()

## Saves the career under the club's name (G1). A live match still going is saved where
## it is (P1: its seed and the manager's commands), and a loaded save picks it up there.
func save_career() -> Error:
	if loop == null or busy():
		return ERR_BUSY if busy() else ERR_UNCONFIGURED
	var club: ClubData = null
	for each in loop.world.clubs:
		if each.id == club_id:
			club = each
	var error := CareerSaves.save(loop, club_id, CareerSaves.name_for(club.name if club != null else club_id))
	_match_day.text = "Saved." if error == OK else "Couldn't save (error %d)." % error
	refresh()
	if error == OK:
		_match_day.text = "Saved."
	return error

## G5: plays the waiting match in full and opens it in the Match tab to watch.
func play_and_watch() -> void:
	if loop == null or not loop.has_match_day():
		return
	last_match = loop.play_match_day()
	if last_match != null:
		if _replay == null:
			var match_tab := VSplitContainer.new()
			match_tab.name = "Match"
			_replay = TimelinePlayer2D.new()
			_replay.size_flags_vertical = Control.SIZE_EXPAND_FILL
			match_tab.add_child(_replay)
			_box_score = BoxScoreView.new()
			match_tab.add_child(_box_score)
			_tabs.add_child(match_tab)
		_replay.set_timeline(last_match.timeline)
		_box_score.show_match(last_match)
		_tabs.current_tab = _replay.get_parent().get_index()
	refresh()

## R6: opens the waiting match in the Live tab, to play a rally at a time.
func watch_live() -> void:
	if loop == null or not loop.has_match_day():
		return
	if _open_live().start(loop):
		_show_tab(live)
	refresh()

## Brings `page` to the front. A tab added this frame isn't on the tab bar until the
## container has updated, so the switch is made again once it has.
func _show_tab(page: Control) -> void:
	_tabs.current_tab = page.get_index()
	_tabs.set_deferred("current_tab", page.get_index())

## The Live tab, made the first time it is needed.
func _open_live() -> LiveMatchView:
	if live == null:
		live = LiveMatchView.new()
		live.name = "Live"
		live.finished.connect(func(_sim: MatchSimulation) -> void: refresh())
		_tabs.add_child(live)
	return live

## The "continue" button: on to the next stop, then redraw. A live match still going is
## finished by the assistant first, so it isn't played twice.
func continue_career() -> void:
	if loop == null or busy():
		return
	if _live_in_progress():
		live.finish()
	if not threaded:
		loop.continue_to_next_stop()
		_autosave_if_due()
		refresh()
		return
	# The round (and every other match in the world that day) is played on a thread, so the
	# window stays responsive; nothing on screen reads the career until it is done.
	_set_busy("Playing on to the next stop…")
	_worker = Thread.new()
	_worker.start(func() -> void: loop.continue_to_next_stop())

## Whether "continue" runs on a thread (the game) or right away (tests and tools).
var threaded: bool = false
## The game's settings (G0), for autosave; null (no autosave) in tests and tools.
var settings: GameSettings
## The game day of the last autosave (or of opening the career).
var _autosave_day := 0
var _worker: Thread

func busy() -> bool:
	return _worker != null

func _process(_delta: float) -> void:
	if _worker != null and not _worker.is_alive():
		_worker.wait_to_finish()
		_worker = null
		_set_busy("")
		_autosave_if_due()
		refresh()

## G0's autosave: after "continue", once the settings' interval has passed, the career is
## saved under the club's autosave name (one per club, overwritten each time).
func _autosave_if_due() -> void:
	if settings == null or loop == null or not settings.autosave_due(loop.current_day(), _autosave_day):
		return
	_autosave_day = loop.current_day()
	var error := CareerSaves.save(loop, club_id, GameSettings.autosave_name(_club_name(club_id)))
	if error != OK:
		push_warning("Autosave failed (error %d)." % error)

func _set_busy(message: String) -> void:
	for button in [_continue, _watch, _live_button]:
		button.disabled = message != ""
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE if message != "" else Control.MOUSE_FILTER_STOP
	if message != "":
		_match_day.text = message

func _exit_tree() -> void:
	if _worker != null:
		_worker.wait_to_finish()
		_worker = null
	if loop != null:
		loop.stop_presimulation()

func _live_in_progress() -> bool:
	return live != null and live.sim != null and not live.sim.match_over

func refresh() -> void:
	if loop == null:
		return
	if not loop.human_clubs.has(club_id):
		# E6: sacked, or moved to a new club.
		var now: String = str(loop.human_clubs[0]) if not loop.human_clubs.is_empty() else ""
		if now != "":
			show_career(loop, now)
			return
		club_id = ""
	var club := _club_data()
	_club.text = club.name if club != null else "Out of work"
	_show_board(club)
	_date.text = GameDate.describe(loop.current_day())
	_next.text = _next_match_text()
	if club != null:
		_money.text = "Balance %s   ·   wages %s a year (room for %s more)   ·   budget %s a year" % [Economy.money(club.balance),
			Economy.money(Economy.wage_bill(club)), Economy.money(maxf(Economy.wage_room(club), 0.0)), Economy.money(club.budget)]
		_ledger.text = ledger_text(club)
	# U0: a match tab gets the money, ledger and board lines' room, so the court fits a 720 px
	# window (U4 makes match day a full-screen mode).
	var current := _tabs.get_current_tab_control()
	var on_match := current != null and str(current.name) in ["Live", "Match"]
	_money.visible = not on_match
	_ledger.visible = club != null and not on_match
	_board.visible = not on_match
	var waiting := loop.match_day()
	var watching_live := _live_in_progress()
	_watch.visible = not waiting.is_empty() and not watching_live
	_live_button.visible = not waiting.is_empty() and loop.detailed_human_leagues and not watching_live
	_match_day.text = ""
	if not waiting.is_empty():
		var opponent: String = waiting["away"] if waiting["home"] == club_id else waiting["home"]
		_match_day.text = "Match day: %s against %s (%s). Watch it live, play and watch, or continue for the result." % [
			"home" if waiting["home"] == club_id else "away", _club_name(opponent), waiting["competition"]]
		if watching_live:
			_match_day.text = "Watching your match against %s live. Continue lets your assistant finish it." % _club_name(opponent)
	for child in _inbox.get_children():
		child.queue_free()
	var shown := 0
	for index in range(loop.inbox.size() - 1, -1, -1):
		if shown >= 14:
			break
		var item: Dictionary = loop.inbox[index]
		var row := HBoxContainer.new()
		row.add_child(_label(GameDate.iso(int(item["day"])), 13, DIM))
		var text := _label(str(item["text"]), 14, HIGHLIGHT if str(item["kind"]) in ["champions", "promotion"] else TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		_inbox.add_child(row)
		shown += 1
	for child in _table.get_children():
		child.queue_free()
	for heading in ["#", "Club", "P", "W", "L", "Pts"]:
		_table.add_child(_label(heading, 13, DIM))
	if club != null:
		_squad.show_team(club.team, loop.current_day())
		_competitions.show_career(loop, club.nation_id, club_id)
		if _tabs.get_current_tab_control() == _transfers:
			_transfers.refresh()
	var league := _league_of(club)
	if league != "":
		for row in loop.season.table(league):
			var colour := HIGHLIGHT if str(row["team"]) == club_id else TEXT
			for value in [row["rank"], _club_name(str(row["team"])), row["played"], row["wins"], row["losses"], row["match_points"]]:
				_table.add_child(_label(str(value), 14, colour))
	# P2 (decision 63): while the manager reads, the coming matches are played ahead.
	if threaded and not busy() and not _live_in_progress():
		loop.presimulate()

## The board's line and the job offers (E6).
func _show_board(club: ClubData) -> void:
	_board.text = ""
	if club != null:
		var expectation: Dictionary = loop.expectations.get(club.id, {})
		var manager := loop.human_manager()
		_board.text = "Board: %s   ·   confidence %d %%   ·   your reputation %d" % [
			str(expectation.get("text", "no goal yet")), roundi(float(loop.board_confidence.get(club.id, Board.START_CONFIDENCE)) * 100.0),
			roundi((manager.reputation if manager != null else 0.0) * 100.0)]
	for child in _offers.get_children():
		child.queue_free()
	if loop.job_offers.is_empty():
		_offers.visible = false
	else:
		_offers.visible = true
		_offers.add_child(_label("You must choose a new club:" if loop.job_offers_required else "Job offers:", 15, HIGHLIGHT))
		for offer in loop.job_offers:
			var button := Button.new()
			var target: Dictionary = loop.expectations.get(offer, {})
			button.text = "Take %s (%s)" % [_club_name(offer), str(target.get("text", "?"))]
			button.pressed.connect(take_job.bind(str(offer)))
			_offers.add_child(button)
	_continue.disabled = loop.job_offers_required or busy()

## Accepts a job offer (a career command) and moves the hub to the new club.
func take_job(offer: String) -> String:
	var problem := loop.submit({"type": "take_job", "club": offer})
	if problem == "":
		show_career(loop, offer)
	return problem

func _next_match_text() -> String:
	# A waiting match has left the calendar and holds up the next round: the match day line has it.
	if loop.has_match_day():
		return ""
	var day := loop.calendar.today
	var last := day + 400
	while day < last:
		for event in loop.calendar.events_on(day):
			if str(event["kind"]) != LiveSeason.EVENT_KIND:
				continue
			var data: Dictionary = event["data"]
			if data["home"] == club_id or data["away"] == club_id:
				var opponent: String = data["away"] if data["home"] == club_id else data["home"]
				return "Next: %s against %s (%s), %s" % [GameDate.describe(day), _club_name(opponent),
					"home" if data["home"] == club_id else "away", data["competition"]]
		day += 1
	# Only each competition's next round is on the calendar, so a club resting in a league with an
	# odd number of clubs has no match there yet. Nobody rests in the play-offs (later stages).
	var club := _club_data()
	var league := Economy.league_of(loop.world, club) if club != null else null
	for event in loop.calendar.pending_of(LiveSeason.EVENT_KIND):
		if league != null and str(event["data"]["competition"]) == league.id and int(event["data"].get("stage", 0)) == 0:
			return "Next: your club rests in the next league round"
	return "No match scheduled"

func _club_data() -> ClubData:
	for club in loop.world.clubs:
		if club.id == club_id:
			return club
	return null

func _league_of(club: ClubData) -> String:
	if club == null:
		return ""
	for league in loop.world.leagues_by_nation.get(club.nation_id, []):
		if league.tier == club.tier:
			return league.id
	return ""

func _club_name(id: String) -> String:
	for club in loop.world.clubs:
		if club.id == id:
			return club.name
	return id

func _panel(title: String, content: Control, stretch: float) -> Control:
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	box.add_theme_stylebox_override("panel", style)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = stretch
	var column := VBoxContainer.new()
	column.add_child(_label(title, 16, DIM))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	column.add_child(scroll)
	box.add_child(column)
	return box

## E3: "This season: In: …; Out: …" and the stadium and sponsor, read from the club.
static func ledger_text(club: ClubData) -> String:
	var sides := Ledger.describe(club)
	var text := "This season · %s   ·   %s" % [sides[0], sides[1]]
	if club.stadium_capacity > 0:
		text += "\nStadium %d seats   ·   sponsor %s, %s a season, %s more if they %s" % [club.stadium_capacity,
			str(club.sponsor.get("name", Sponsors.FALLBACK_NAME)), Economy.money(Sponsors.base(club)), Economy.money(Sponsors.bonus(club)),
			Sponsors.describe_clause(club)]
	return text

static func _label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label
