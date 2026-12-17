extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G2: the hub shows the career (date, club, next match, inbox, table) and its continue
## button moves the career on.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := [
	"test_match_day_play_and_watch",
	"test_the_match_plan_sets_the_rotation_and_libero",
	"test_a_match_day_can_be_watched_live",
	"test_the_hub_shows_the_board_and_the_job_offers",
]

func test_the_hub_shows_the_career_and_continues_it() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	SimulationDirector.new().generate_game_world(world, rng)
	# Five clubs: the first one rests in the first round (tested below), the second one plays.
	var club_id: String = world.leagues_by_nation["ITA"][0].clubs[1].id
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [club_id], 2026, 2)
	var hub := CareerHub.new()
	hub.show_career(loop, club_id)
	check(hub._date.text.contains("1 July 2026"), "starts on 1 July (%s)" % hub._date.text)
	check(hub._home.next_line.text.begins_with("Next: Sunday"), "shows the next match (%s)" % hub._home.next_line.text)
	var inbox_before := loop.inbox.size()
	hub.continue_career()
	check(loop.inbox.size() > inbox_before, "continue brings news")
	check(GameDate.weekday(loop.current_day()) in [SeasonSchedule.LEAGUE_WEEKDAY, SeasonSchedule.MIDWEEK_WEEKDAY, SeasonSchedule.CUP_FINALS_WEEKDAY], "and stops on a match day")
	check(hub._date.text == GameDate.describe(loop.current_day()), "which the hub shows")
	check(hub._home.league_rows.get_child_count() >= 4, "with the league snippet filled in (a header and a row per club)")
	var club: ClubData = world.clubs.filter(func(c: ClubData) -> bool: return c.id == club_id)[0]
	var table: DataTable = hub._squad.table
	check_eq(table.row_count(), club.team.match_players.size(), "the squad tab lists every player")
	var starters := range(table.row_count()).filter(func(i: int) -> bool: return table.cell_text(i, &"six") != "")
	check_eq(starters.size(), club.team.court_players.size(), "and marks the starting six")
	var profile := SquadView.profile_text(club.team.match_players[0], loop.current_day())
	check(not profile.contains("temper") and not profile.contains("potential"), "hidden traits stay hidden")
	check_eq(CompetitionsView.competition_name("vnl"), "Volleyball Nations League", "competition names")
	hub.free()

func test_the_hub_says_when_the_club_rests() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	SimulationDirector.new().generate_game_world(world, rng)
	check_eq(world.leagues_by_nation["ITA"][0].clubs.size() % 2, 1, "an odd league, so one club rests each round")
	var club_id: String = world.leagues_by_nation["ITA"][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [club_id], 2026, 2)
	var hub := CareerHub.new()
	hub.show_career(loop, club_id)
	check(hub._home.next_line.text.contains("rests"), "not just that no match is scheduled (%s)" % hub._home.next_line.text)
	hub.free()

func test_tactics_go_through_the_career_as_a_command() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 92
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["ITA"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [club.id], 2026, 3)
	var view := TacticsView.new()
	view.show_career(loop, club.id)
	(view._sliders["block_commit"] as HSlider).value = 1.6
	view.apply_tactics()
	check_eq(view._status.text.begins_with("Applied"), true, "applied (%s)" % view._status.text)
	check(is_equal_approx(club.team.team_strategy.block_commit_tendency, 1.6), "the team now commits on the block")
	check_eq(loop.command_journal.size(), 1, "journaled")
	check(loop.submit({"type": "tactics", "club": club.id, "values": {"block_commit": 9.0}}).contains("between"), "out of range is refused")
	check(loop.submit({"type": "tactics", "club": world.clubs[1].id, "values": {}}).contains("don't manage"), "only your own club")
	check(loop.submit({"type": "tactics", "club": club.id, "values": {"libero_style": "goalkeeper"}}) != "", "only real choices")
	view.free()

## G4: the Tactics tab saves a system from the editor to the playbook, chooses it and
## deletes it, all as commands; the Squad tab's match plan picks a system for one match.
func test_systems_from_the_tactics_and_squad_tabs() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 93
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [club.id], 2026, 3)
	var view := TacticsView.new()
	view.show_career(loop, club.id)
	check_eq(view._system.item_count, 3, "the three built-in systems")
	check(view._delete_system.disabled, "built-ins can't be deleted")
	var ours := RoleTemplates.four_two_system()
	ours.display_name = "Our 4-2"
	check_eq(view.save_system(ours.to_dict()), "", "saved from the editor")
	check_eq(view._system.item_count, 4, "and listed")
	view._system.select(3)
	view._refresh_delete()
	check_eq(view.selected_system_id(), "custom-1", "chosen")
	check(not view._delete_system.disabled, "a playbook system can be deleted")
	view.apply_tactics()
	check_eq(club.team.team_strategy.playing_system().display_name, "Our 4-2", "the team plays it")
	var squad := SquadView.new()
	squad.loop = loop
	squad.club_id = club.id
	squad.show_team(club.team, loop.current_day())
	check(str(squad._system_choice.get_item_text(0)).contains("Our 4-2"), "the usual system named in the match plan")
	squad._system_choice.select(1)
	check_eq(str(squad.match_plan_command()["system"]), "five_one", "a 5-1 for the next match")
	squad.send_match_plan()
	check_eq(club.team.team_strategy.playing_system().id, RoleTemplates.FIVE_ONE_ID, "planned")
	check_eq(squad._slot_labels[0].text, club.team.team_strategy.playing_system().role_for_slot(0).display_name, "the lineup's slots follow")
	view._system.select(3)
	view.delete_selected_system()
	check_eq(loop.human_manager().systems.size(), 0, "deleted")
	check_eq(view._system.item_count, 3, "and gone from the list")
	view.free()
	squad.free()

func test_match_day_play_and_watch() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 93
	SimulationDirector.new().generate_game_world(world, rng)
	var club_id: String = world.leagues_by_nation["VAT"][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.start(world, [club_id], 2026, 4)
	var hub := CareerHub.new()
	hub.show_career(loop, club_id)
	check_false(hub._watch.visible, "no match to watch before the match day")
	hub.continue_career()
	while not loop.has_match_day() and loop.current_day() < GameDate.from_ymd(2027, 1, 1):
		hub.continue_career()
	check(loop.has_match_day() and hub._watch.visible, "on the match day the match waits, with a button to watch it")
	check(hub._match_day.text.begins_with("Match day"), "and says so (%s)" % hub._match_day.text)
	hub.play_and_watch()
	check(hub.last_match != null and hub.last_match.match_over, "the match is played in full")
	check(hub._replay != null and hub._replay.get_parent().get_parent() == hub._tabs, "and opened in the Match tab to watch")
	check_eq(hub.current_destination(), &"match", "which the rail calls Match")
	var teams := hub._box_score.table.get_root().get_children()
	check_eq(teams.size(), 2, "with a box score for both teams")
	var result := hub.last_match.build_match_result()
	check(teams[0].get_text(0).contains(str(result.team("a").points_won)), "showing their points (%s)" % teams[0].get_text(0))
	check_false(loop.has_match_day(), "nothing waits any more")
	hub.free()

func test_the_starting_six_is_a_command() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 94
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [club.id], 2026, 6)
	var hub := CareerHub.new()
	hub.show_career(loop, club.id)
	var bench_player: AthleteData = club.team.bench_players[0]
	var squad := hub._squad
	var choice: OptionButton = squad._slot_choices[1]
	choice.select(club.team.match_players.find(bench_player))
	squad.send_lineup()
	check_eq(club.team.court_players[1], bench_player, "the bench player starts in slot 1")
	check_false(club.team.bench_players.has(bench_player), "and is off the bench")
	check_eq(club.team.court_players.size(), 6, "still six")
	var twice := squad.lineup_command()
	twice["six"][2] = twice["six"][1]
	check(loop.submit(twice).contains("twice"), "nobody twice")
	hub.free()

func test_the_match_plan_sets_the_rotation_and_libero() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 95
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.start(world, [club.id], 2026, 7)
	var server: AthleteData = club.team.court_players[3]
	var libero: AthleteData = club.team.bench_players.back()
	check_eq(loop.submit({"type": "match_plan", "club": club.id, "server": server.athlete_id, "libero": libero.athlete_id}), "", "accepted")
	check(loop.submit({"type": "match_plan", "club": club.id, "server": libero.athlete_id, "libero": ""}).contains("starting six"), "the server must start")
	loop.advance_to_match_day()
	var sim := loop.play_match_day()
	var slot := "a" if sim.team_a == club.team else "b"
	var lineups := sim.timeline.of_type("lineup").filter(func(e: TimelineEvent) -> bool: return str(e.team) == slot)
	check(not lineups.is_empty(), "a lineup was recorded")
	check_eq(str(lineups[0].details.get("positions", [])[0]), MatchStatsRecorder.athlete_key(server), "the chosen player serves first")
	var replacements := sim.timeline.of_type("libero_replacement").filter(func(e: TimelineEvent) -> bool: return str(e.team) == slot)
	check(not replacements.is_empty() and str(replacements[0].details.get("libero", "")) == MatchStatsRecorder.athlete_key(libero),
		"and the chosen libero plays")

func test_a_match_day_can_be_watched_live() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 96
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.start(world, [club.id], 2026, 7)
	loop.advance_to_match_day()
	var hub := CareerHub.new()
	hub.show_career(loop, club.id)
	check_eq(hub._continue.text, "Go to the match", "the primary action goes to the match on match day (U3)")
	check(hub._assistant.visible, "with the assistant's result beside it")
	var match_key := str(loop.match_day()["key"])
	hub.primary_action()
	check(hub.live != null and hub.live.sim != null, "the match is set up, unplayed")
	check_eq(hub.live.sim.rally_number, 0, "no rally yet")
	check(hub.in_match_day() and not hub._office.visible, "the match day is full screen: the office is hidden (U4)")
	check_eq(hub.current_destination(), &"match", "which the hub calls Match")
	check_eq(hub.live.stage, LiveMatchView.Stage.PRE_MATCH, "it opens on the pre-match")
	check(hub.live.opponent_report().contains("scouts"), "with what the club knows of the opponent (%s)" % hub.live.opponent_report())
	hub.live.next_rally()
	hub.live.next_rally()
	check_eq(hub.live.sim.rally_number, 2, "a rally at a time")
	hub.live.call_timeout()
	hub.live.next_rally()
	check(hub.live.sim.match_events().any(func(e: Dictionary) -> bool: return e.get("type") == "timeout" and e.get("team") == hub.live.slot),
		"the manager's timeout was taken")
	check_eq(hub._continue.text, "Let the assistant finish it", "no second way into the match while it is live")
	hub.live._stats.button_pressed = true
	check(hub.live.box_score.visible and hub.live.box_score.table.get_root() != null, "the box score so far, mid-match")
	hub.live._stats.button_pressed = false
	var key := "block_commit_tendency"
	hub.live.tactics.set_slider(key, 1.6)
	hub.live.tactics.apply_page("Block")
	hub.live.next_rally()
	check(is_equal_approx(float(hub.live.sim.match_data_for_slot(hub.live.slot).strategy.get(key)), 1.6), "a tactic changed for the match")
	check(not is_equal_approx(float(club.team.team_strategy.get(key)), 1.6), "but not the club's saved tactics")
	hub.continue_career()
	check(hub.live.sim.match_over, "continuing lets the assistant finish it")
	check(hub.live.box_score.visible, "with the box score")
	check(not loop.has_match_day() or str(loop.match_day()["key"]) != match_key, "and the result is in the season (on to the next)")
	check_eq(hub.live.stage, LiveMatchView.Stage.FULL_TIME, "full time")
	var meaning := "\n".join(hub.live.what_it_means())
	check(meaning.contains("in the league") and meaning.contains("Board:"), "what it means: the table and the board (%s)" % meaning)
	check_eq(hub.live._next.text, "Back to the club", "and the way back")
	hub.live.primary_action()
	check(hub._office.visible and not hub.in_match_day(), "back to the office")
	check_eq(hub.current_destination(), &"home", "at Home")
	hub.free()

func test_competitions_can_be_browsed() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 97
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [club.id], 2026, 7)
	var names := {}
	for each in world.clubs:
		names[each.id] = each.name
	var saw_rounds := false
	while loop.honours.is_empty():
		loop.continue_to_next_stop()
		saw_rounds = saw_rounds or CompetitionsView.brackets_text(loop, "VAT", names).contains("Round 1")
	loop.continue_to_next_stop()
	var view := CompetitionsView.new()
	view.show_career(loop, "VAT", club.id)
	check(CompetitionsView.page_text(view._fixtures).contains(club.name), "the club's fixtures")
	check(view._tables.get_children().any(func(c: Node) -> bool: return c is DataTable), "the league tables are DataTables (U2)")
	check(saw_rounds, "knockout rounds during the season")
	check(CompetitionsView.page_text(view._brackets).contains("Cup"), "and the brackets tab")
	check(view._ranking.text.contains("1. "), "the world ranking")
	check(view._champions.text.contains("league: ") and view._champions.text.contains("cup: "), "domestic champions by season")
	# G6.1: the club and national-team competitions' own tables and brackets.
	var circuits := CompetitionsView.page_text(view._circuits)
	check(circuits.contains("Club World Championship"), "the club competitions (%s)" % circuits.left(200))
	check(circuits.contains("Volleyball Nations League"), "and the national teams'")
	check(circuits.contains("pts") and view._circuits.get_children().any(func(c: Node) -> bool: return c is BracketView),
		"with tables and drawn knockout rounds")
	check(CompetitionsView.circuits_text(view._loop, "ITA", {}).contains("Final"), "the text keeps its knockout rounds")
	var kept: Dictionary = ClubCircuit.from_dict(world.club_circuit.to_dict()).history.values()[0]
	check(not (kept.get("stages", []) as Array).is_empty(), "kept in the circuit's save")
	# Other nations can be browsed too, and the choice stays while the career goes on.
	var italian: ClubData = world.leagues_by_nation["ITA"][0].clubs[2]
	view.browse("ITA", italian.id)
	check(CompetitionsView.page_text(view._tables).contains(world.leagues_by_nation["ITA"][0].clubs[0].name), "another nation's tables")
	var fixtures := CompetitionsView.page_text(view._fixtures)
	check(fixtures.contains(italian.name) and not fixtures.contains(club.name + " "), "another club's fixtures")
	check_eq(view._nations.get_item_metadata(view._nations.selected), "ITA", "the nation chosen")
	check(view._champions.text.begins_with("[b]ITA[/b]"), "its champions")
	check(view._ranking.text.contains("1. "), "the ranking stays")
	view.show_career(loop, "VAT", club.id)
	check_eq(view.browsed_club, italian.id, "a refresh keeps the choice")
	view.browse("ITA")
	check_eq(view.browsed_club, world.leagues_by_nation["ITA"][0].clubs[0].id, "a nation alone shows its first club")
	var honour: Dictionary = loop.honours.filter(func(h: Dictionary) -> bool: return h["nation"] == "VAT")[0]
	check_eq(int(honour["year"]), 2026, "the 2026/27 season's honours")
	var saved := CareerLoop.from_dict(world, loop.to_dict())
	check_eq(saved.honours.size(), loop.honours.size(), "honours are saved")
	view.free()

## E6: the board's line is shown; a sacked manager sees the offers, can't continue, and
## the hub follows them to the club they choose.
func test_the_hub_shows_the_board_and_the_job_offers() -> void:
	var world := NewCareerScreen.make_world(93, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	var club: ClubData = world.leagues_by_nation["ITA"][0].clubs[2]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [club.id], 2026, 3)
	var hub := CareerHub.new()
	hub.show_career(loop, club.id)
	check(hub._club_view.board.text.begins_with("Board: "), "the board's target in Club (%s)" % hub._club_view.board.text)
	check(hub._home.board_link.accessibility_name.begins_with("Board: "), "and its line on Home")
	check(hub._inbox.decisions.get_child_count() == 0, "no offers yet")
	loop.board_confidence[club.id] = 0.0
	var year := loop.season_year
	while loop.season_year == year:
		loop.continue_to_next_stop()
	hub.refresh()
	check_eq(hub._club.text, "Out of work", "sacked")
	hub._inbox.refresh()
	check(hub._inbox.decisions.get_child_count() > 1, "with the offers pinned in the inbox")
	check_eq(hub._continue.text, "%d items need you" % loop.job_offers.size() if loop.job_offers.size() != 1 else "1 item needs you",
		"the primary action says a choice waits (U3)")
	hub.primary_action()
	check_eq(hub.current_destination(), &"inbox", "and takes the manager to it")
	var offer := str(loop.job_offers[0])
	check_eq(hub.take_job(offer), "", "takes the first offer")
	check_eq(hub.club_id, offer, "the hub follows the manager")
	check(hub._continue.text.begins_with("Continue") or hub._continue.text.begins_with("Go to"), "and the career can go on (%s)" % hub._continue.text)
	hub.free()
