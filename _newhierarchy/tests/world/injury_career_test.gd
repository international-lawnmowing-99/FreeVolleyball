extends "res://_newhierarchy/tests/framework/TestCase.gd"

## A3: an injured player misses his club's matches, quick or detailed, and is back on the
## day; the year end's summary gives the reasons; the hidden ageing rate is in no view.

var _world: SimulationWorldState
var _loop: CareerLoop

func before_each() -> void:
	_world = NewCareerScreen.make_world(5, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	_loop = CareerLoop.new()
	_loop.detailed_human_leagues = false
	_loop.hold_match_days = false
	_loop.start(_world, [_human().id], 2026, 5)

func _human() -> ClubData:
	return _world.leagues_by_nation["VAT"][0].clubs[0]

func _in_match(team: TeamMatchData, athlete: AthleteData) -> bool:
	for list in [team.court_players, team.bench_players]:
		for player in list:
			if player.athlete_id == athlete.athlete_id:
				return true
	return false

func test_he_is_out_and_returns_on_the_day() -> void:
	var rules := RulesProfile.for_gender(RulesProfile.Gender.MEN)
	for human in [true, false]:
		var club: ClubData = _human() if human else _world.leagues_by_nation["ITA"][0].clubs[1]
		var other: ClubData = _world.leagues_by_nation["ITA"][0].clubs[2]
		var athlete: AthleteData = club.team.court_players[1]
		var rng := RandomNumberGenerator.new(); rng.seed = 32
		var today := _loop.calendar.today
		var entry := Injuries.start(club, athlete, today, 5, rng)
		check_eq(int(entry["until"]), today + 5, "back on the day five days on")
		if human:
			_loop._injury_news({"started": [entry], "ended": []})
		check(club.team.unavailable.has(athlete), "unavailable")
		check_false(club.team.court_players.has(athlete) or club.team.bench_players.has(athlete), "out of the six and the bench")
		check_eq(club.team.court_players.size(), 6, "the club still fields six")
		# Quick matches read the six (QuickMatchModel); detailed ones the six and the bench.
		check(SeasonRunner.quick_play(_world, 1).call(club.id, other.id, "test").size() >= 3, "a quick match is played without him")
		var sim := MatchSimulation.new(club.team, other.team, 3, null, rules)
		check_false(_in_match(sim.team_a_match_data, athlete), "nowhere in a detailed match")
		var six: Array = club.team.court_players.map(func(a: AthleteData) -> String: return a.athlete_id)
		six[0] = athlete.athlete_id
		if human:
			check(_loop.submit({"type": "lineup", "club": club.id, "six": six}).contains("is injured"), "he can't be picked")
			# A save keeps him out.
			var restored := WorldSave.restore(WorldSave.create(_world))
			var restored_club: ClubData = restored.clubs.filter(func(c: ClubData) -> bool: return c.id == club.id)[0]
			var restored_athlete: AthleteData = restored_club.team.match_players.filter(func(a: AthleteData) -> bool:
				return a.athlete_id == athlete.athlete_id)[0]
			check(restored_club.team.unavailable.has(restored_athlete), "a save keeps him out")
			check_eq(restored_athlete.injured_until, today + 5, "with the day he is back")
		while _loop.calendar.today < today + 5:
			_loop.calendar.advance_day()
			check(Injuries.is_injured(athlete) and club.team.unavailable.has(athlete), "still out the days before")
		_loop.calendar.advance_day()
		check_false(Injuries.is_injured(athlete), "back on the day")
		check_false(club.team.unavailable.has(athlete), "available again")
		check(club.team.court_players.has(athlete) or club.team.bench_players.has(athlete), "in the six or on the bench")
		if human:
			check(_loop.inbox.any(func(item: Dictionary) -> bool: return str(item["text"]).contains("is injured")), "news of it")
			check(_loop.inbox.any(func(item: Dictionary) -> bool: return str(item["text"]).contains("is back from his")), "and of his return")

func test_the_summary_gives_reasons() -> void:
	var team := _human().team
	var athlete: AthleteData = team.match_players[0]
	var day := _loop.current_day()
	athlete.birth_date = GameDate.from_ymd(1993, 3, 1)
	athlete.brittleness = 58.0
	athlete.brittleness_ageing_rate = 1.0
	athlete.brittleness_changes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	Injuries.start(_human(), athlete, day, 60, rng)
	var injury := athlete.injury
	Injuries.finish(_world, _human(), athlete)
	var before := _loop._before_year_end()
	var year_rng := RandomNumberGenerator.new()
	year_rng.seed = 27
	AthleteLifecycle.run_year(_world, 2027, year_rng, _loop.human_clubs)
	_loop._year_end_summary(before)
	var news: Array = _loop.inbox.filter(func(item: Dictionary) -> bool: return item["kind"] == "year_end_stats")
	if not check_eq(news.size(), 1, "one summary message"):
		return
	var text := str(news[0]["text"])
	# 33 at the end of 2026: the year spent at 33 adds 1.5 at the average rate.
	check(text.contains("%s, 33: " % athlete.last_name), "names him with his age: " + text)
	check(text.contains("brittleness 58 → 66 (%s +6, age +2)" % injury) or text.contains("brittleness 58 → 66 (%s +6, age +1)" % injury),
		"the change with its reasons: " + text)
	check(athlete.brittleness_changes.is_empty(), "the year's changes are cleared once given")

func test_the_rate_is_in_no_view() -> void:
	var club := _human()
	var athlete: AthleteData = club.team.match_players[0]
	athlete.brittleness_ageing_rate = 0.0731
	var rng := RandomNumberGenerator.new(); rng.seed = 99
	Injuries.start(club, club.team.match_players[1], _loop.calendar.today, 12, rng)
	var texts: Array[String] = [JSON.stringify(_loop.athlete_view(athlete, club.id)),
		SquadView.profile_text(athlete, _loop.current_day()), SquadView.injured_text(club.team)]
	var view := SquadView.new()
	view.loop = _loop
	view.club_id = club.id
	view.show_team(club.team, _loop.current_day())
	var root: TreeItem = view._list.get_root()
	for row in root.get_children():
		for column in range(view._list.columns):
			texts.append(row.get_text(column) + " " + row.get_tooltip_text(column))
	texts.append(view._profile.text)
	view._list.set_selected(root.get_child(0), 0)
	texts.append(view._profile.text)
	var all := " ".join(texts)
	check(all.contains("Brittleness %d" % roundi(athlete.brittleness)), "brittleness shows")
	check(all.contains("✚ Injured"), "the injured player shows, with how long")
	for hidden in ["0.073", "0.07", "7.31", "ageing rate", "ageing_rate"]:
		check_false(all.contains(hidden), "the ageing rate is in no view (%s)" % hidden)
	view.free()
