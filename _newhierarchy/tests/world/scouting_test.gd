extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G3: a manager sees other clubs' players' public facts and the touches counted in the
## matches their staff watch (their own club's and the scouted clubs'), not their ratings,
## unless the all-visible option is on.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_the_career_shows_what_the_staff_have_watched"]

const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

func test_a_match_gives_exact_counts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var names: Array[String] = ["Ana", "Bea", "Cleo"]
	var home := TeamData.new()
	home.populate_squad(rng, names, names)
	var away := TeamData.new()
	away.populate_squad(rng, names, names)
	var sim := MatchSimulation.new(home, away, 3, null, MatchFixtures.short_rules())
	sim.record_detail = false
	sim.play_match()
	var result := sim.build_match_result()
	var lines := Scouting.lines_from(result)
	check(lines.size() >= 12, "both sixes counted (%d)" % lines.size())
	for line in result.team("a").players:
		if lines.has(line.athlete_id):
			check_eq(int(lines[line.athlete_id]["kills"]), line.kills, "kills as the box score has them")
			check_eq(int(lines[line.athlete_id]["digs"]), line.digs, "and digs")
	var scouting := Scouting.new()
	scouting.record(lines, 10)
	scouting.record(lines, 14)
	var someone: String = lines.keys()[0]
	check_eq(int(scouting.report_for(someone)["matches"]), 2, "two matches watched")
	check_eq(int(scouting.report_for(someone)["serve_attempts"]), 2 * int(lines[someone]["serve_attempts"]), "counts add up")
	check(Scouting.summary(scouting.report_for(someone)).begins_with("2 matches watched"), "summarised")
	check_eq(Scouting.summary({}), "Not scouted yet.", "nothing known")

func test_the_career_shows_what_the_staff_have_watched() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var italian := world.clubs.filter(func(c: ClubData) -> bool: return c.nation_id == "ITA")
	var abroad: ClubData = world.leagues_by_nation["ITA"][0].clubs[1]
	var loop := CareerLoop.new()
	loop.hold_match_days = false
	loop.start(world, [club.id], 2026, 6)
	var stranger: AthleteData = abroad.team.match_players[0]
	var view := loop.athlete_view(stranger, club.id)
	check_false(view.has("ratings"), "another club's ratings are hidden")
	check(view["height"] > 1.0 and view["spike_reach"] > view["block_reach"] - 0.5, "the physical data shows")
	check(view["scouted"].is_empty(), "nothing scouted yet")
	check(loop.athlete_view(club.team.match_players[0], club.id).has("ratings"), "your own players' ratings show")
	# Scouts: one Italian club, not your own, and no more than SCOUTS.
	check_eq(loop.submit({"type": "scout", "club": club.id, "target": abroad.id}), "", "scouts sent abroad")
	check(loop.submit({"type": "scout", "club": club.id, "target": club.id}).contains("own club"), "not to your own club")
	check(loop.submit({"type": "scout", "club": club.id, "target": abroad.id}).contains("already"), "not twice")
	check_eq(loop.submit({"type": "scout", "club": club.id, "target": italian[italian.size() - 1].id}), "", "a second club")
	check(loop.submit({"type": "scout", "club": club.id, "target": italian[italian.size() - 2].id}).contains("busy"), "two scouts")
	check_eq(loop.submit({"type": "scout", "club": club.id, "target": italian[italian.size() - 1].id, "on": false}), "", "called back")
	var news: Array[Dictionary] = []
	while not news.any(func(item: Dictionary) -> bool: return item["kind"] == "result") and loop.current_day() < GameDate.from_ymd(2027, 1, 1):
		news.append_array(loop.continue_to_next_stop())
	check(club.team.match_players.any(func(a: AthleteData) -> bool: return not loop.scouting.report_for(a.athlete_id).is_empty()),
		"your own match is counted")
	check(abroad.team.match_players.any(func(a: AthleteData) -> bool: return not loop.scouting.report_for(a.athlete_id).is_empty()),
		"and the scouted club's, though its league plays the quick model")
	var unwatched := 0
	for other in world.leagues_by_nation["ITA"][0].clubs:
		if other.team.match_players.all(func(a: AthleteData) -> bool: return loop.scouting.report_for(a.athlete_id).is_empty()):
			unwatched += 1
	check(unwatched >= world.leagues_by_nation["ITA"][0].clubs.size() - 2, "other Italian clubs aren't watched (%d unwatched)" % unwatched)
	check_false(loop.athlete_view(stranger, club.id).has("ratings"), "counts, never ratings")
	var path := "user://scouting_test.res"
	check_eq(loop.save_to(path), OK, "saved")
	var loaded := CareerLoop.load_from(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check_eq(loaded.scouting.reports, loop.scouting.reports, "the reports are saved")
	check_eq(loaded.scouting.assignments, [abroad.id], "and the scouts' club")
	check_eq(loop.submit({"type": "ratings_visible", "on": true}), "", "the all-visible option")
	check(loop.athlete_view(stranger, club.id).has("ratings"), "shows every rating")

## M11b.1 (decision 71): a national-team competition counts for the scouts the matches a
## watched club's players play in, and nothing when nobody's players are there.
func test_national_team_matches_count_for_watched_clubs() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var italy: TeamData = world.national_team_by_nation["ITA"]
	var scouted: ClubData = null
	for athlete in italy.match_players:
		var home := Economy.club_of(world, athlete)
		if home != null and home.nation_id == "ITA":
			scouted = home
			break
	check(scouted != null, "an Italian international plays for an Italian club")
	if scouted == null:
		return
	var loop := CareerLoop.new()
	loop.hold_match_days = false
	loop.start(world, [club.id], 2026, 6)
	var vnl := InternationalCircuit.competitions_in(2027)[0]
	check_eq(loop.submit({"type": "scout", "club": club.id, "target": scouted.id}), "", "scouts on the Italian club")
	check(loop.scouting.reports.is_empty(), "nothing counted yet")
	loop._on_international({"data": vnl}, loop.calendar)
	var counted := scouted.team.match_players.filter(func(a: AthleteData) -> bool:
		return italy.match_players.has(a) and not loop.scouting.report_for(a.athlete_id).is_empty())
	check(not counted.is_empty(), "the scouted club's internationals are counted")
	var squads := {}
	for team in world.national_team_by_nation.values():
		for athlete in (team as TeamData).match_players:
			squads[athlete.athlete_id] = true
	check(loop.scouting.reports.keys().all(func(id: String) -> bool: return squads.has(id)),
		"only the national squads' players are counted")

func test_the_transfers_tab_hides_unknown_ratings() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [club.id], 2026, 6)
	var view := TransfersView.new()
	view.show_career(loop, club.id)
	view._scope.select(1)
	view.refresh()
	var first: TreeItem = view._list.get_root().get_first_child()
	check(first != null, "players listed")
	check_eq(first.get_text(8), "?", "overall unknown")
	check_false(view._min_overall.editable, "no overall filter")
	view.select(first.get_metadata(0))
	check(view._status.text.contains("spike reach"), "the physical data in the profile")
	check(view._scout.text.begins_with("Scout "), "a scout button for their club")
	check_eq(view.toggle_scouting(), "", "scouts sent")
	check(view._scout.text.begins_with("Stop scouting"), "and can be called back")
	view._all_visible.button_pressed = true
	first = view._list.get_root().get_first_child()
	check(first.get_text(8) != "?", "all visible: the overall shows")
	check(view._min_overall.editable, "and can be filtered")
	view.free()
