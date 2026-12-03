extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G2: the hub shows the career (date, club, next match, inbox, table) and its continue
## button moves the career on.

func test_the_hub_shows_the_career_and_continues_it() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	SimulationDirector.new().generate_game_world(world, rng)
	var club_id: String = world.leagues_by_nation["ITA"][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [club_id], 2026, 2)
	var hub := CareerHub.new()
	hub.show_career(loop, club_id)
	check(hub._date.text.contains("1 July 2026"), "starts on 1 July (%s)" % hub._date.text)
	check(hub._next.text.begins_with("Next: Saturday"), "shows the next match (%s)" % hub._next.text)
	var inbox_before := loop.inbox.size()
	hub.continue_career()
	check(loop.inbox.size() > inbox_before, "continue brings news")
	check(GameDate.weekday(loop.current_day()) in [SeasonSchedule.LEAGUE_WEEKDAY, SeasonSchedule.CUP_WEEKDAY], "and stops on a match day")
	check(hub._date.text == GameDate.describe(loop.current_day()), "which the hub shows")
	check(hub._table.get_child_count() > 6, "with the league table filled in")
	var club: ClubData = world.clubs.filter(func(c: ClubData) -> bool: return c.id == club_id)[0]
	var rows := hub._squad._list.get_root().get_children()
	check_eq(rows.size(), club.team.match_players.size(), "the squad tab lists every player")
	var starters := rows.filter(func(row: TreeItem) -> bool: return row.get_text(0) != "")
	check_eq(starters.size(), club.team.court_players.size(), "and marks the starting six")
	var profile := SquadView.profile_text(club.team.match_players[0], loop.current_day())
	check(not profile.contains("temper") and not profile.contains("potential"), "hidden traits stay hidden")
	check_eq(CompetitionsView.competition_name("vnl"), "Volleyball Nations League", "competition names")
	hub.free()
