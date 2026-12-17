extends SceneTree

## Opens the management hub (G2) on a new career: a generated world and the given club
## (the top club of the first nation by default). Needs a display. With --stops=N it
## presses "continue" N times first; with --screenshot it saves the view and quits:
##
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=ITA,VAT
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=6 --screenshot=/tmp/hub.png
## Any of them at another window size (U0; e.g. 1280x800 for a Steam Deck, 844x390 for a phone
## in landscape): --size=WxH
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=30 --tab=2 --screenshot=/tmp/competitions.png
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=40 --tab=3 --page=4 --screenshot=/tmp/circuits.png
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=2 --watch --screenshot=/tmp/match.png  # match day, watched
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=2 --live=8 --screenshot=/tmp/live.png  # live, 8 rallies in, between rallies
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=2 --live=8 --full-time --screenshot=/tmp/ft.png  # U4: the assistant finishes it
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=2 --live=8 --panel=subs --screenshot=/tmp/subs.png  # R6.1 panels:
##       lineup (the default), subs (a player picked to come off) or tactics (--page=N: its Nth page)
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=2 --live=1 --set-break --panel=next --screenshot=/tmp/next.png  # R6.2:
##       at the end of a set, the next set's six rotated on and called; --panel=double: one pair held, a second chosen
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=2 --live=70 --stats-set=2 --screenshot=/tmp/stats.png  # set 2's box score (M9.1)
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --systems --screenshot=/tmp/systems.png  # the system editor (G4)
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --systems --formation --screenshot=/tmp/formation.png  # positions (G4.2)
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --opponents --screenshot=/tmp/opponents.png  # a system kept for an opponent (G4.3)
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --loan --screenshot=/tmp/loans.png  # a player loaned out (E2)
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --suspend --screenshot=/tmp/suspended.png  # a suspended player (P6.2)
##   godot -s res://_newhierarchy/tools/career/hub.gd -- --injure --screenshot=/tmp/injured.png  # injured players (A3)

var _screenshot := ""
var _frames := 0
var _tab := 0
## --page=N: the page of the Competitions tab to show (G6: 4 is "Club and international").
var _page := -1
## --until-bid: press "continue" (up to 60 times) until an AI club has bid for the club's players (E2).
var _until_bid := false
var _watch := false
## --live=N: watch the match day live and play N rallies before the screenshot.
var _live := -1
## --panel=lineup|subs|tactics (with --live): the side panel to show (R6.1). With subs, the
## first player on court who may come off is picked, so the bench shows who may replace them.
var _panel := ""
## --set-break (with --live): after the N rallies, play on until a set has just ended (R6.2).
var _set_break := false
## --full-time (with --live): after the N rallies, Finish: the full-time screen (U4).
var _full_time := false
## --point (with --live): show the last point's graphic again after the panel opens (U12; the
## panel counts as the manager acting, which hides it), drawn at once as under reduced motion.
var _point := false
## --stats-set=N (with --live or --watch): show the box score filtered to set N (M9.1; 0 for All).
var _stats_set := -1
## --systems: open the Tactics tab's system editor (G4).
var _systems := false
## --formation (with --systems): edit the 5-1's serving formation into one that screens, try
## an illegal move and press Check, on the editor's Positions tab (G4.2).
var _formation := false
## --opponents: keep the 6-2 for the first opponent in the Tactics tab's list and show the tab (G4.3).
var _opponents := false
## --loan: loan the club's most promising spare player out, with an option to buy, and show
## the Transfers tab's own squad (E2 loans).
var _loan := false
## --suspend: suspend the club's best bench player for its league's next match, as a
## disqualification would (P6.1), and show the Squad tab (P6.2); with --live, the live screen.
var _suspend := false
## --injure: injure the club's best starter for six weeks and a bench player for a few days,
## as a training session's roll would (A3), and show the Squad tab.
var _injure := false

func _initialize() -> void:
	var settings := WorldGenerationSettings.new()
	settings.nation_ids.assign(["ITA", "VAT"])
	var club_id := ""
	var stops := 0
	var seed_value := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--nations="):
			settings.nation_ids.assign(arg.trim_prefix("--nations=").split(","))
		elif arg.begins_with("--club="):
			club_id = arg.trim_prefix("--club=")
		elif arg.begins_with("--stops="):
			stops = int(arg.trim_prefix("--stops="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg == "--watch":
			_watch = true
		elif arg.begins_with("--live="):
			_live = int(arg.trim_prefix("--live="))
		elif arg == "--set-break":
			_set_break = true
		elif arg == "--full-time":
			_full_time = true
		elif arg == "--point":
			_point = true
		elif arg.begins_with("--panel="):
			_panel = arg.trim_prefix("--panel=")
		elif arg.begins_with("--stats-set="):
			_stats_set = int(arg.trim_prefix("--stats-set="))
		elif arg == "--systems":
			_systems = true
		elif arg == "--formation":
			_formation = true
		elif arg == "--opponents":
			_opponents = true
		elif arg.begins_with("--page="):
			_page = int(arg.trim_prefix("--page="))
		elif arg == "--loan":
			_loan = true
		elif arg == "--suspend":
			_suspend = true
		elif arg == "--injure":
			_injure = true
		elif arg == "--until-bid":
			_until_bid = true
		elif arg.begins_with("--tab="):
			_tab = int(arg.trim_prefix("--tab="))
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
	var world := SimulationWorldState.new()
	world.generation_settings = settings
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	SimulationDirector.new().generate_game_world(world, rng)
	if club_id.is_empty():
		club_id = world.leagues_by_nation[settings.nation_ids[0]][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = _watch or _live >= 0
	loop.start(world, [club_id], 2026, seed_value)
	for _i in range(stops):
		loop.continue_to_next_stop()
	if _until_bid:
		for _i in range(60):
			if not loop.bids_for(club_id).is_empty():
				break
			loop.continue_to_next_stop()
	if _live >= 0:
		# Not every stop is a match day (transfer windows, news): go on to the next one that is.
		loop.advance_to_match_day()
	if _loan:
		var club: ClubData = world.clubs.filter(func(c: ClubData) -> bool: return c.id == club_id)[0]
		var spare: Array = club.team.match_players.filter(func(a: AthleteData) -> bool: return not Economy.is_core(club, a))
		spare.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.potential > b.potential)
		var athlete: AthleteData = spare[0]
		var option := snappedf(Economy.value(athlete, loop.season_year) * 1.5, 1000.0)
		print("loan out: ", loop.submit({"type": "loan_out", "club": club_id, "athlete": athlete.athlete_id,
			"fee": Loans.fee_for(athlete, loop.season_year, true), "option": option}))
	if _suspend:
		var club: ClubData = world.clubs.filter(func(c: ClubData) -> bool: return c.id == club_id)[0]
		var bench: Array = club.team.bench_players.duplicate()
		bench.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
		var league: LeagueData = null
		for leagues in world.leagues_by_nation.values():
			for candidate in leagues:
				if (candidate as LeagueData).clubs.has(club):
					league = candidate
		# A test hook: what CareerLoop._apply_suspensions does after a disqualification.
		loop._join_presimulation(true)
		Suspensions.after_match(world, league.id, [], [{"club": club_id, "athlete": (bench[0] as AthleteData).athlete_id}])
		loop.season.presimulated.clear()
		loop._presim_own = {}
		if _live < 0:
			_tab = 1
	if _injure:
		var club: ClubData = world.clubs.filter(func(c: ClubData) -> bool: return c.id == club_id)[0]
		var injury_rng := RandomNumberGenerator.new()
		injury_rng.seed = seed_value
		# A test hook: what Injuries.day_start does when a session's roll comes in under.
		loop._join_presimulation(true)
		var starter: AthleteData = club.team.court_players[0]
		var bench: AthleteData = club.team.bench_players[0]
		Injuries.start(club, starter, loop.current_day(), 45, injury_rng)
		Injuries.start(club, bench, loop.current_day(), 4, injury_rng)
		loop._drop_played_ahead({club_id: true})
		_tab = 1
	UiLayout.size_window(root, UiLayout.size_arg(Vector2i(1280, 820)))
	root.title = "FreeVolleyball: career hub"
	var hub := CareerHub.new()
	root.add_child(hub)
	hub.show_career(loop, club_id)
	hub._tabs.current_tab = _tab
	if _page >= 0:
		hub._competitions._pages.current_tab = _page
	if _live >= 0:
		hub.watch_live()
		for _i in range(_live):
			hub.live.next_rally()
		while _set_break and not hub.live.sim.match_over and not hub.live.sim.command_queue.at_set_break:
			hub.live.next_rally()
		# U4: between rallies (the rail lit), at the end of the last rally played.
		hub.live.skip_to_decision()
		if _full_time:
			hub.live.finish()
		_open_panel(hub.live)
		if _point:
			UiKit.reduced_motion = true
			hub.live._graphic_point = -1
			hub.live._on_playback()
		if _stats_set >= 0:
			hub.live._stats.button_pressed = true
			hub.live.box_score.select_set(_stats_set)
	elif _loan:
		hub._tabs.current_tab = hub._transfers.get_index()
		hub._transfers._scope.select(2)
		hub._transfers.refresh()
	elif _opponents:
		hub._tabs.current_tab = 2
		hub._tactics._opponent_system.select(2)
		hub._tactics.keep_opponent_system()
	elif _systems:
		hub._tabs.current_tab = 2
		hub._tactics.open_editor.call_deferred()
		if _formation:
			_edit_formation.bind(hub).call_deferred()
	elif _watch:
		hub.play_and_watch()
		hub._replay.controller.seek(40.0)
		hub._replay.refresh()
		if _stats_set >= 0:
			hub._box_score.select_set(_stats_set)

## R6.1: the live screen's side panel named by --panel.
func _open_panel(live: LiveMatchView) -> void:
	match _panel:
		"subs":
			live.open_panel("Substitutions")
			var data := live.sim.match_data_for_slot(live.slot)
			for athlete in data.court_players:
				if live.substitutions.can_come_off(athlete) == "":
					live.substitutions.choose_outgoing(MatchStatsRecorder.athlete_key(athlete))
					break
		"next":
			# R6.2: the next set's six, rotated one spot on and called.
			live.open_panel("Lineup")
			live.lineup.rotate_next_six(1)
			live.lineup.use_next_six()
		"double":
			# R6.2: one legal pair held, then a second player picked to come off.
			live.open_panel("Substitutions")
			var data := live.sim.match_data_for_slot(live.slot)
			var subs := live.substitutions
			for athlete in data.court_players:
				var out_key := MatchStatsRecorder.athlete_key(athlete)
				if subs.held.is_empty() and subs.can_come_off(athlete) == "":
					subs.choose_outgoing(out_key)
					for other in data.bench_players:
						var in_key := MatchStatsRecorder.athlete_key(other)
						if not data.is_libero(other) and subs.legality(out_key, in_key) == "":
							subs.choose_incoming(in_key)
							subs.hold_pair()
							break
				elif not subs.held.is_empty() and subs.can_come_off(athlete) == "":
					subs.choose_outgoing(out_key)
					break
		"tactics":
			live.open_panel("Tactics")
			live.tactics.pages.current_tab = maxi(_page, 0)
		_:
			live.open_panel("Lineup")

## G4.2: two players grouped in front of the server in rotation 1 (they screen an underarm
## serve), then a move out of rotation order, refused, and the editor's check.
func _edit_formation(hub: CareerHub) -> void:
	var editor: Node = hub._tactics.editor
	editor._on_default_system_selected(1)
	editor._edit_selected()
	editor.editor_tabs.current_tab = editor.POSITIONS_TAB
	editor._set_rotation(1)
	editor._try_edit(SystemPositionEdit.serving_spot(1, 2, Vector3(8.6, 0.0, -3.0)))
	editor._try_edit(SystemPositionEdit.serving_spot(1, 6, Vector3(8.6, 0.0, -2.5)))
	editor._check_system()
	editor._try_edit(SystemPositionEdit.serving_spot(1, 3, Vector3(8.8, 0.0, 0.0)))

func _process(_delta: float) -> bool:
	if _screenshot.is_empty():
		return false
	_frames += 1
	if _frames < 6:
		return false
	# U10: wait for the screen's staggered entrances to settle (at most about 4 s).
	if UiKit.entrances_running > 0 and _frames < 240:
		return false
	root.get_texture().get_image().save_png(_screenshot)
	print("saved ", _screenshot)
	return true
