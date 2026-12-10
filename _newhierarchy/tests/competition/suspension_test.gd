extends "res://_newhierarchy/tests/framework/TestCase.gd"

## P6.1: a player disqualified in a match misses his club's next match of the same
## competition (TeamData.unavailable, as for E2's late registrations); the career applies it
## with the result, it survives a save and lapses at the season's end.

var _world: SimulationWorldState

func _make_world() -> SimulationWorldState:
	if _world == null:
		_world = NewCareerScreen.make_world(8, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	return _world

func _league() -> LeagueData:
	return _make_world().leagues_by_nation["ITA"][0]

func _starter(club: ClubData) -> AthleteData:
	return club.team.court_players[1]

func _in_match_squad(team: TeamData, athlete: AthleteData) -> bool:
	return team.court_players.has(athlete) or team.bench_players.has(athlete)

func test_a_match_names_its_disqualified_athletes() -> void:
	var league := _league()
	var home: ClubData = league.clubs[0]
	var away: ClubData = league.clubs[1]
	var sim := MatchSimulation.new(home.team, away.team, 41, null, RulesProfile.for_gender(RulesProfile.Gender.MEN))
	sim.record_detail = false
	sim.play_point()
	var member := MatchStatsRecorder.athlete_key(sim.match_data_for_slot("b").court_players[1])
	sim.impose_sanction("b", member, Sanctions.AGGRESSION, "test")
	sim.impose_sanction("a", MatchSimulation.COACH_MEMBER, Sanctions.AGGRESSION, "coach temper")
	var found := Suspensions.disqualified(sim, home.id, away.id)
	check_eq(found.size(), 1, "the athlete, not the coach")
	if found.size() == 1:
		check_eq(found[0]["club"], away.id, "slot b is the away club")
		check_eq(found[0]["athlete"], member, "by athlete id")

func test_a_suspension_is_served_in_the_next_match_of_the_competition() -> void:
	var world := _make_world()
	var league := _league()
	var club: ClubData = league.clubs[2]
	var athlete := _starter(club)
	var changed := {}
	var added := Suspensions.after_match(world, league.id, [club.id, league.clubs[3].id],
		[{"club": club.id, "athlete": athlete.athlete_id}], changed)
	check_eq(added.size(), 1, "suspended")
	check(changed.has("changed"), "squads changed")
	check(Suspensions.is_suspended(world, athlete), "in force")
	check(club.team.unavailable.has(athlete), "unavailable")
	check_false(_in_match_squad(club.team, athlete), "out of the lineup and off the bench")
	check_eq(club.team.court_players.size(), 6, "a new six")
	# Unknown athletes (a coach's key, someone who left) are ignored.
	check(Suspensions.after_match(world, league.id, [], [{"club": club.id, "athlete": "nobody"}]).is_empty(), "no one to suspend")
	# A cup match doesn't count, nor does another club's league match.
	Suspensions.after_match(world, "ITA-CUP", [club.id, league.clubs[4].id], [])
	Suspensions.after_match(world, league.id, [league.clubs[4].id, league.clubs[5].id], [])
	check(Suspensions.is_suspended(world, athlete), "still to serve")
	changed = {}
	Suspensions.after_match(world, league.id, [league.clubs[4].id, club.id], [], changed)
	check_false(Suspensions.is_suspended(world, athlete), "served")
	check(changed.has("changed"), "squads changed again")
	check_false(club.team.unavailable.has(athlete), "available")
	check(_in_match_squad(club.team, athlete), "an AI club picks him again")

func test_a_human_six_stands_and_saves_keep_it() -> void:
	var world := _make_world()
	var league := _league()
	var club: ClubData = league.clubs[3]
	club.team.is_human = true
	var benched: AthleteData = club.team.bench_players[0]
	var six := club.team.court_players.duplicate()
	Suspensions.after_match(world, league.id, [club.id], [{"club": club.id, "athlete": benched.athlete_id}])
	check_eq(club.team.court_players, six, "a bench player's suspension leaves the six")
	check_false(club.team.bench_players.has(benched), "off the bench")
	var restored := WorldSave.restore(WorldSave.create(world))
	check_eq(restored.suspensions.size(), world.suspensions.size(), "saved")
	var restored_club: ClubData = restored.clubs.filter(func(c: ClubData) -> bool: return c.id == club.id)[0]
	check(restored_club.team.unavailable.keys().any(func(a: AthleteData) -> bool: return a.athlete_id == benched.athlete_id),
		"still out after a load")
	check_eq(Suspensions.end_season(world), 1, "lapses at the season's end")
	check(club.team.bench_players.has(benched), "back on the bench")
	check_eq(club.team.court_players, six, "the manager's six stands")
	club.team.is_human = false

func test_a_late_registration_and_a_suspension_both_hold() -> void:
	var world := _make_world()
	var league := _league()
	var club: ClubData = league.clubs[4]
	var athlete := _starter(club)
	Suspensions.after_match(world, league.id, [club.id], [{"club": club.id, "athlete": athlete.athlete_id}])
	world.late_registrations.append({"athlete": athlete.athlete_id, "club": club.id, "league": league.id, "from_round": 2})
	Registrations.release(world, league.id, 0, 2)
	check(club.team.unavailable.has(athlete), "registered, but still suspended")
	world.late_registrations.append({"athlete": athlete.athlete_id, "club": club.id, "league": league.id, "from_round": 9})
	Suspensions.after_match(world, league.id, [club.id], [])
	check(club.team.unavailable.has(athlete), "served, but still waiting for his round")
	Registrations.release(world, league.id, 0, 9)
	check_false(club.team.unavailable.has(athlete), "now he plays")

func test_a_player_who_leaves_drops_his_suspension() -> void:
	var world := _make_world()
	var league := _league()
	var club: ClubData = league.clubs[5]
	var athlete := _starter(club)
	Suspensions.after_match(world, league.id, [club.id], [{"club": club.id, "athlete": athlete.athlete_id}])
	Registrations.forget(world, athlete)
	check_false(Suspensions.is_suspended(world, athlete), "dropped")
	check_false(club.team.unavailable.has(athlete), "and not left unavailable")

func test_the_career_suspends_with_the_result() -> void:
	var world := NewCareerScreen.make_world(9, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	var league: LeagueData = world.leagues_by_nation["ITA"][0]
	var club: ClubData = league.clubs[2]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [club.id], 2026, 9)
	var athlete := _starter(club)
	loop.season.presimulated["some later game"] = []
	var data := {"key": "test-game", "competition": league.id, "home": club.id, "away": league.clubs[3].id}
	loop._note_disqualified("test-game", [{"club": club.id, "athlete": athlete.athlete_id}] as Array[Dictionary])
	loop._apply_suspensions(data)
	check(Suspensions.is_suspended(world, athlete), "suspended with the result")
	check(loop.season.presimulated.is_empty(), "what was played ahead goes")
	check(loop.inbox.any(func(item: Dictionary) -> bool: return str(item["text"]).contains("suspended for the league's next match")),
		"and it's news")
	var six: Array = club.team.court_players.map(func(a: AthleteData) -> String: return a.athlete_id)
	six[0] = athlete.athlete_id
	check(loop.submit({"type": "lineup", "club": club.id, "six": six}).contains("is suspended"), "he can't be picked")
	data["key"] = "next-game"
	loop._apply_suspensions(data)
	check_false(Suspensions.is_suspended(world, athlete), "served in the next league match")
