extends "res://_newhierarchy/tests/framework/TestCase.gd"

## P6.2 (display): a suspended player (P6.1) is marked on the squad screen with the matches
## he still misses and why, is marked in the pre-match lineup's choices and refused there
## with the reason, and the live screen's lineup panel names him as missing; a player removed
## in the match shows why on his bench card. The screens only read.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

var _loop: CareerLoop
var _club: ClubData

## A quick-model career (nothing played) with the club's best bench player suspended for
## its league's next match, as a disqualification leaves him.
func _career() -> CareerLoop:
	if _loop != null:
		return _loop
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 97
	SimulationDirector.new().generate_game_world(world, rng)
	var league: LeagueData = world.leagues_by_nation["VAT"][0]
	_club = league.clubs[0]
	_loop = CareerLoop.new()
	_loop.detailed_human_leagues = false
	_loop.start(world, [_club.id], 2026, 8)
	Suspensions.after_match(world, league.id, [], [{"club": _club.id, "athlete": _suspended().athlete_id}])
	return _loop

func _suspended() -> AthleteData:
	return _club.team.bench_players[0] if _loop.world.suspensions.is_empty() \
		else _loop.find_athlete(str(_loop.world.suspensions[0]["athlete"]))

func _squad() -> SquadView:
	var loop := _career()
	var squad := SquadView.new()
	squad.loop = loop
	squad.club_id = _club.id
	squad.show_team(_club.team, loop.current_day())
	return squad

func test_the_squad_screen_marks_a_suspended_player() -> void:
	var squad := _squad()
	var athlete := _suspended()
	check(Suspensions.is_suspended(_loop.world, athlete), "set up suspended")
	var marked := 0
	var item := squad._list.get_root().get_first_child()
	while item != null:
		var row_athlete: AthleteData = item.get_metadata(0)
		check_eq(item.get_text(0) == SquadView.SUSPENDED_MARK, row_athlete == athlete, "only the suspended player is marked")
		if row_athlete == athlete:
			marked += 1
			check(item.get_tooltip_text(0).contains("league's next match"), "his row says for how long")
		item = item.get_next()
	check_eq(marked, 1, "his row is in the list")
	check(squad._profile.text.contains("Suspended: %s. %s" % [athlete.first_name.left(1), athlete.last_name]), "the line under the list names him")
	check(squad._profile.text.contains("after a disqualification"), "and says why")
	check_eq(SquadView.suspension_note(_loop, athlete), "suspended for the league's next match, after a disqualification", "the note")
	check_eq(SquadView.suspension_note(_loop, _club.team.court_players[0]), "", "nobody else is suspended")
	check_eq(SquadView.suspension_note(null, athlete), "", "nothing without a career")
	squad._list.set_selected(_row_of(squad, athlete), 0)
	check(squad._profile.text.contains("Suspended for the league's next match"), "his profile says so")
	squad.free()

func test_the_lineup_marks_and_refuses_a_suspended_player() -> void:
	var squad := _squad()
	var athlete := _suspended()
	var index := _club.team.match_players.find(athlete)
	var choice: OptionButton = squad._slot_choices[2]
	check(choice.get_item_text(index).ends_with("(suspended)"), "his name in the slot choices says so")
	check_false(choice.get_item_text(_club.team.match_players.find(_club.team.court_players[0])).contains("suspended"),
		"a starter's doesn't")
	var six := _club.team.court_players.duplicate()
	choice.select(index)
	squad.send_lineup()
	check_eq(_club.team.court_players, six, "the six stands")
	check(squad._profile.text.contains("%s is suspended" % athlete.last_name), "the refusal says why")
	# The libero and first-server choices come from the six and the bench, which leave him out.
	for i in range(squad._libero_choice.item_count):
		check(str(squad._libero_choice.get_item_metadata(i)) != athlete.athlete_id, "not offered as libero")
	squad.free()

func test_the_live_lineup_panel_names_the_suspended() -> void:
	var loop := _career()
	var team := _club.team
	var names := SquadView.suspended_names(loop, team)
	check_eq(names, ["%s. %s" % [_suspended().first_name.left(1), _suspended().last_name]] as Array[String], "his short name")
	var panel := LiveLineupPanel.new()
	panel.absent = names
	var sim := MatchSimulation.new(team, _loop.world.leagues_by_nation["VAT"][0].clubs[1].team, 3, null,
		RulesProfile.for_gender(RulesProfile.Gender.MEN))
	sim.record_detail = false
	panel.show_match(sim, "a")
	check(panel._absent.visible and panel._absent.text.contains(names[0]), "the panel says he is missing")
	for card in panel._bench.get_children() + panel._court.get_children():
		check(str(card.get_meta("athlete_key", "")) != MatchStatsRecorder.athlete_key(_suspended()), "nowhere in the match")
	panel.absent = []
	panel.refresh()
	check_false(panel._absent.visible, "no line when nobody is suspended")
	panel.free()

func test_a_player_removed_in_the_match_shows_why() -> void:
	var team_a := _team("Alpha", 31)
	var sim := MatchSimulation.new(team_a, _team("Bravo", 131), 31, null, RulesProfile.for_gender(RulesProfile.Gender.MEN))
	sim.record_detail = false
	sim.play_point()
	var data := sim.match_data_for_slot("a")
	var starter: AthleteData = null
	for athlete in data.court_players:
		if not data.is_libero(athlete):
			starter = athlete
			break
	var key := MatchStatsRecorder.athlete_key(starter)
	sim.impose_sanction("a", key, Sanctions.AGGRESSION, "test")
	check(data.out_for_match.get(key, "") == Sanctions.DISQUALIFICATION, "disqualified")
	var panel := LiveLineupPanel.new()
	panel.show_match(sim, "a")
	var found := false
	for card in panel._bench.get_children():
		if str(card.get_meta("athlete_key", "")) == key:
			found = true
			check((card as Button).text.begins_with("disqualified"), "his card says disqualified")
			check((card as Button).tooltip_text.contains("rest of the match"), "and for how long")
	check(found, "he is on the bench, out")
	check_eq(LiveLineupPanel.out_note(data, data.court_players[0]), "out", "anyone else would just be out")
	panel.free()

func _row_of(squad: SquadView, athlete: AthleteData) -> TreeItem:
	var item := squad._list.get_root().get_first_child()
	while item != null and item.get_metadata(0) != athlete:
		item = item.get_next()
	return item

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
