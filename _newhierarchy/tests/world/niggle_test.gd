extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false): these tests read ratings,
# rolls and lineups, never per-touch player snapshots.

## A3.1 (decision 81): a niggle. A minor injury he plays on with, at lower jump and speed and
## higher effective brittleness in matches; it clears on its day, each match he plays adds
## days, a further knock puts him out; an AI club rests him when a fit replacement is near his
## level, and an AI coach leaves out of the next set a player whose niggle got worse.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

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

func _ai() -> ClubData:
	return _world.leagues_by_nation["ITA"][0].clubs[1]

func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return rng

func _copy_of(data: TeamMatchData, athlete: AthleteData) -> AthleteData:
	return data.find_athlete(athlete.athlete_id)

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES, AthleteGenerator.DEFAULT_SQUAD_SIZE)
	return team

func test_a_niggle_costs_jump_and_speed_and_raises_the_risk() -> void:
	var club := _human()
	var other: ClubData = _world.leagues_by_nation["VAT"][0].clubs[1]
	var niggled: AthleteData = club.team.court_players[1]
	var fit: AthleteData = club.team.court_players[2]
	var stored := [niggled.vertical_jump, niggled.speed, niggled.spike_height]
	var entry := Injuries.knock(club, niggled, _loop.calendar.today, 1, _rng())
	check(entry.get("niggle", false), "a one-day knock is a niggle")
	check_false(Injuries.is_injured(niggled), "he stays available")
	check(club.team.court_players.has(niggled), "and in the human's six")
	var sim := MatchSimulation.new(club.team, other.team, 3, null, RulesProfile.for_gender(RulesProfile.Gender.MEN))
	sim.record_detail = false
	sim.condition_tracker.apply_fatigue_only()
	var copy := _copy_of(sim.team_a_match_data, niggled)
	check(absf(copy.vertical_jump - stored[0] * (1.0 - InjuryModel.NIGGLE_JUMP_LOSS)) < 1e-4, "the match's jump is lower")
	check(absf(copy.speed - stored[1] * (1.0 - InjuryModel.NIGGLE_SPEED_LOSS)) < 1e-4, "and the speed")
	check(absf(copy.spike_height - (stored[2] - stored[0] * InjuryModel.NIGGLE_JUMP_LOSS)) < 1e-4, "and the reach with the jump")
	var fit_copy := _copy_of(sim.team_a_match_data, fit)
	check(absf(fit_copy.vertical_jump - fit.vertical_jump) < 1e-4 and absf(fit_copy.speed - fit.speed) < 1e-4, "a fit player's are as stored")
	sim.play_match()
	check_eq([niggled.vertical_jump, niggled.speed, niggled.spike_height], stored, "his stored ratings never change")
	# The injury chance: in a point, in the quick model's match and in a session (squad tab).
	var plain := niggled.duplicate() as AthleteData
	plain.niggle_until = 0
	check(absf(MatchInjuries.point_chance(niggled, 1.0) - InjuryModel.NIGGLE_BRITTLENESS * MatchInjuries.point_chance(plain, 1.0)) < 1e-12,
		"a point's chance is NIGGLE_BRITTLENESS times higher")
	var day := _loop.calendar.today
	check(MatchInjuries.match_chance(niggled, day, 180) > MatchInjuries.match_chance(plain, day, 180), "so is a quick match's")
	check(InjuryModel.effective_on(niggled, day) > InjuryModel.effective_on(plain, day), "and his effective brittleness")
	# The quick model plays him at his match ratings, on a copy.
	var six := QuickMatchModel._six(club.team)
	var quick: AthleteData = six[club.team.court_players.find(niggled)]
	check(quick != niggled and quick.athlete_id == niggled.athlete_id, "the quick model plays a copy")
	check(quick.spike_height < niggled.spike_height and quick.speed < niggled.speed, "with lower reach and speed")
	check(six[club.team.court_players.find(fit)] == fit, "and a fit player as he is")

func test_it_clears_on_its_day_and_playing_on_extends_it() -> void:
	var club := _human()
	var athlete: AthleteData = club.team.court_players[1]
	for player in club.team.match_players:
		player.brittleness = 0.0  # no session roll gets in the way
	var today := _loop.calendar.today
	var entry := Injuries.knock(club, athlete, today, 1, _rng())
	check_eq(athlete.niggle_until, today + InjuryModel.niggle_days(1), "three days for a one-day knock")
	_loop._injury_news({"started": [entry], "ended": []})
	check(_loop.inbox.any(func(item: Dictionary) -> bool: return str(item["text"]).contains("has a niggle")), "news of it")
	Injuries.after_match(club.team, today, club.team.court_players.duplicate())
	check_eq(athlete.niggle_until, today + 3, "the match it started in adds nothing")
	Injuries.after_match(club.team, today + 1, [club.team.court_players[0]])
	check_eq(athlete.niggle_until, today + 3, "a match he sat out adds nothing")
	Injuries.after_match(club.team, today + 1, club.team.court_players.duplicate())
	var until := today + 3 + InjuryModel.NIGGLE_DAYS_PER_MATCH
	check_eq(athlete.niggle_until, until, "a match he played on in adds days")
	# Through the career (his club's matches may add days, if he plays on in them).
	var guard := 0
	while InjuryModel.is_niggled(athlete) and guard < 60:
		var due := athlete.niggle_until
		var day := _loop.calendar.today
		_loop.calendar.advance_day()  # plays `day`, starting with Injuries.day_start
		guard += 1
		if InjuryModel.is_niggled(athlete):
			check(day < athlete.niggle_until, "niggled only before its day")
		else:
			check_eq(day, due, "cleared on its day")
	check_false(InjuryModel.is_niggled(athlete), "cleared")
	check_eq(athlete.niggle, "", "and forgotten")
	check(_loop.inbox.any(func(item: Dictionary) -> bool: return str(item["text"]).contains("has cleared")), "news of that")

func test_a_further_knock_puts_him_out() -> void:
	var club := _human()
	var athlete: AthleteData = club.team.court_players[1]
	var today := _loop.calendar.today
	Injuries.knock(club, athlete, today, 2, _rng())
	var entry := Injuries.knock(club, athlete, today + 1, 1, _rng())
	check_false(entry.get("niggle", false), "a knock while niggled is an injury")
	check(Injuries.is_injured(athlete), "he is out")
	check_eq(athlete.injured_until, today + InjuryModel.niggle_days(2), "for the rest of the niggle (longer than the knock)")
	check_false(InjuryModel.is_niggled(athlete), "the injury takes over from the niggle")
	# A match's knock does the same (apply_match).
	var other: AthleteData = club.team.court_players[2]
	Injuries.knock(club, other, today, 1, _rng())
	Injuries.apply_match(club, [{"club": club.id, "athlete": other.athlete_id, "days": 2, "injury": "knock"}], today + 1, 5)
	check(Injuries.is_injured(other) and not InjuryModel.is_niggled(other), "a knock in a match escalates it too")
	var third: AthleteData = club.team.court_players[3]
	var started := Injuries.apply_match(club, [{"club": club.id, "athlete": third.athlete_id, "days": 1, "injury": "knock"}], today, 5)
	check(InjuryModel.is_niggled(third) and not Injuries.is_injured(third), "a fit player's knock in a match is a niggle")
	check(started[0].get("niggle", false) and started[0].get("in_match", false), "reported as a niggle from the match")

func test_an_ai_club_rests_him_when_a_replacement_is_near() -> void:
	var club := _ai()
	var team := club.team
	team.select_starting_lineup()
	var starter: AthleteData = team.court_players[1]
	# A twin on the bench: the six without him is as strong.
	var twin := starter.duplicate() as AthleteData
	twin.athlete_id = starter.athlete_id + "-twin"
	team.match_players.append(twin)
	team.select_starting_lineup()
	var six_before := team.court_players.duplicate()
	var starter_in := team.court_players.has(starter)
	var niggled := starter if starter_in else twin
	Injuries.knock(club, niggled, _loop.calendar.today, 1, _rng())
	check_false(team.court_players.has(niggled), "rested: a fit replacement as good is there")
	check(team.bench_players.has(niggled), "on the bench")
	Injuries.end_niggle(club, niggled)
	check_eq(team.court_players, six_before, "back in the six once it clears")
	# Far better than anyone else: he plays on.
	for field in ["serve", "reception", "set", "spike", "block"]:
		niggled[field] = 200.0
	team.match_players.erase(starter if niggled == twin else twin)
	team.select_starting_lineup()
	check(team.court_players.has(niggled), "the star starts")
	Injuries.knock(club, niggled, _loop.calendar.today, 1, _rng())
	check(team.court_players.has(niggled), "and plays on with a niggle: nobody near his level")
	# A human's six is his own choice.
	var human := _human()
	var mine: AthleteData = human.team.court_players[1]
	Injuries.knock(human, mine, _loop.calendar.today, 1, _rng())
	check(human.team.court_players.has(mine), "a human manager's six stands")

func test_an_ai_coach_takes_off_a_worsened_niggle_between_sets() -> void:
	var rules := RulesProfile.for_gender(RulesProfile.Gender.MEN)
	# The match marks it: a knock played through by a niggled player.
	var marked := 0
	for seed_value in range(44, 54):
		var sim := MatchSimulation.new(_team("Alpha", seed_value), _team("Bravo", seed_value + 100), seed_value, null, rules)
		sim.record_detail = false
		sim.play_point()
		var data := sim.team_b_match_data
		var hurt: AthleteData = null
		for athlete in data.court_players:
			if not data.is_libero(athlete):
				hurt = athlete
				break
		hurt.niggle_until = 1
		hurt.brittleness = 50.0 / (InjuryModel.BASE_PER_POINT * 3.0)
		for _point in range(60):
			sim.play_point()
			var minor := sim.last_point_injuries.filter(func(i: Dictionary) -> bool:
				return str(i["athlete"]) == hurt.athlete_id and not bool(i["serious"]))
			if not minor.is_empty():
				marked += 1
				check(sim.niggle_worsened.has(hurt.athlete_id) and minor[0].get("niggle_worse", false), "his niggle got worse")
				break
			if not data.is_available(hurt) or sim.match_over:
				break
	check(marked > 0, "marked at least once (%d)" % marked)
	# Between sets the AI leaves him out, for the bench player who fits his role best.
	var sim := MatchSimulation.new(_team("Alpha", 61), _team("Bravo", 161), 61, null, rules)
	sim.record_detail = false
	sim.injury_scale = 0.0
	sim.play_point()
	var data := sim.team_a_match_data
	var worse: AthleteData = null
	for athlete in data.court_players:
		if not data.is_libero(athlete):
			worse = athlete
			break
	sim.niggle_worsened[worse.athlete_id] = true
	var start_set := sim.current_set_number()
	while sim.current_set_number() == start_set and not sim.match_over:
		sim.play_point()
	sim.play_point()
	check_false(data.court_players.has(worse), "off for the next set")
	check(data.bench_players.has(worse), "on the bench")
	var lineups := sim.command_queue.events.filter(func(e: Dictionary) -> bool:
		return str(e.get("type", "")) == "set_lineup" and str(e.get("team", e.get("team_slot", ""))) == "a")
	check_false(lineups.is_empty(), "through the set's lineup command")

func test_a_save_keeps_the_niggle() -> void:
	var club := _human()
	var athlete: AthleteData = club.team.court_players[1]
	Injuries.knock(club, athlete, _loop.calendar.today, 2, _rng())
	var restored := WorldSave.restore(WorldSave.create(_world))
	var restored_club: ClubData = restored.clubs.filter(func(c: ClubData) -> bool: return c.id == club.id)[0]
	var back: AthleteData = restored_club.team.match_players.filter(func(a: AthleteData) -> bool:
		return a.athlete_id == athlete.athlete_id)[0]
	check_eq([back.niggle_on, back.niggle_until, back.niggle], [athlete.niggle_on, athlete.niggle_until, athlete.niggle], "the niggle round-trips")
	check(restored_club.team.court_players.has(back), "and he is still in the six, not out")
	check_false(restored_club.team.unavailable.has(back), "available")

func test_the_squad_tab_shows_it() -> void:
	var club := _human()
	var athlete: AthleteData = club.team.court_players[1]
	Injuries.knock(club, athlete, _loop.calendar.today, 1, _rng())
	var view := SquadView.new()
	view.loop = _loop
	view.club_id = club.id
	view.show_team(club.team, _loop.current_day())
	check(view._profile.text.contains(SquadView.NIGGLE_MARK + " Niggles: "), "the list's note names the niggled")
	check(view._profile.text.contains(athlete.last_name + " (" + athlete.niggle + ", until "), "who, what and until when")
	check(view._profile.text.contains("less jump"), "and what it costs")
	var root: TreeItem = view._list.get_root()
	var found := false
	for row in root.get_children():
		if row.get_metadata(0) == athlete:
			found = row.get_text(0).contains(SquadView.NIGGLE_MARK) and row.get_tooltip_text(0).contains("Niggle")
			check(row.get_text(10).contains("("), "the Brittle column shows the higher figure")
	check(found, "his row is marked, with a tooltip")
	check(SquadView.brittleness_text(athlete, _loop.current_day()).contains("niggle"), "the profile says why")
	view.free()
