extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E5's rest rotation and A3.2 (RestRotation): before a match an AI manager rests tired and
## niggled starters by their rest_policy and how much the match matters (MatchImportance),
## never below a floor; a final rests nobody; the human's six is his own.

const SLOW_TESTS := ["test_resting_managers_rest_more_and_keep_loads_lower"]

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

## The AI club's squad with a twin of a starter on the bench; returns the starter.
func _with_twin(team: TeamData) -> AthleteData:
	team.select_starting_lineup()
	var starter: AthleteData = team.court_players[1]
	var twin := starter.duplicate() as AthleteData
	twin.athlete_id = starter.athlete_id + "-twin"
	team.match_players.append(twin)
	team.select_starting_lineup()
	return starter if team.court_players.has(starter) else twin

func _tire(athlete: AthleteData, day: int) -> void:
	athlete.usual_match_share = 1.0
	athlete.recent_load = 3.0
	athlete.load_day = day

func test_policy_and_importance_decide() -> void:
	var team := _ai().team
	var day := _loop.calendar.today
	var tired := _with_twin(team)
	_tire(tired, day)
	check(RestRotation.need(tired, day) > 0.5, "tired: %.2f" % RestRotation.need(tired, day))
	team.rest_context = {"day": day, "importance": 0.4, "policy": 1.0}
	team.select_starting_lineup()
	check_false(team.court_players.has(tired), "a resting manager rests him for an equal replacement")
	check_eq(team.rested, [tired.athlete_id] as Array[String], "noted as rested")
	team.rest_context = {"day": day, "importance": 0.4, "policy": 0.0}
	team.select_starting_lineup()
	check(team.court_players.has(tired), "a manager who never rests plays him")
	team.rest_context = {"day": day, "importance": 1.0, "policy": 1.0}
	team.select_starting_lineup()
	check(team.court_players.has(tired), "a final rests nobody")
	team.rest_context = {}
	team.select_starting_lineup()
	check(team.court_players.has(tired), "without a match, tiredness alone doesn't rest him")
	# A much weaker replacement: the cost is too high, even for a resting manager.
	var star := team.court_players[2]
	for field in ["serve", "reception", "set", "spike", "block"]:
		star[field] = 200.0
	team.select_starting_lineup()
	_tire(star, day)
	team.rest_context = {"day": day, "importance": 0.0, "policy": 1.0}
	team.select_starting_lineup()
	check(team.court_players.has(star), "nobody near his level: he plays")
	# The human's six is his own.
	var human := _human().team
	var mine: AthleteData = human.court_players[1]
	_tire(mine, day)
	human.rest_context = {"day": day, "importance": 0.0, "policy": 1.0}
	human.select_starting_lineup()
	check(human.court_players.has(mine), "a human manager's six stands")

func test_the_floor_holds() -> void:
	var team := _ai().team
	var day := _loop.calendar.today
	team.select_starting_lineup()
	var best := RestRotation.total(team.court_players)
	# Everyone tired and niggled: the six never falls below the floor.
	for athlete in team.match_players:
		_tire(athlete, day)
		athlete.niggle_until = day + 5
	team.rest_context = {"day": day, "importance": 0.0, "policy": 1.0}
	team.select_starting_lineup()
	check(RestRotation.total(team.court_players) >= best * RestRotation.FLOOR - 0.001, "at least %.0f%% of the best six" % (RestRotation.FLOOR * 100.0))
	check_eq(team.court_players.size(), 6, "six")

func test_the_career_rests_before_matches_and_the_view_follows() -> void:
	var club := _ai()
	var team := club.team
	var tired := _with_twin(team)
	var manager := _loop._manager_for(club.id)
	manager.rest_policy = 1.0
	# Run to the club's first league match day (advance_day plays today), tiring him first.
	var match_day := -1
	for i in range(200):
		var day := _loop.calendar.today
		for event in _loop.calendar.events_on(day):
			if event["kind"] == LiveSeason.EVENT_KIND and (event["data"]["home"] == club.id or event["data"]["away"] == club.id):
				match_day = day
		if match_day >= 0:
			break
		_loop.calendar.advance_day()
	check(match_day >= 0, "a match day comes")
	_tire(tired, match_day)
	tired.niggle_until = 0
	team.select_starting_lineup()
	check(team.court_players.has(tired), "a starter the day before")
	var rested_before := int(_loop.rests.get(club.id, 0))
	_loop.calendar.advance_day()
	check(int(_loop.rests.get(club.id, 0)) > rested_before, "rested before the match")
	check(team.rest_context.is_empty(), "the match is over: no plan left")
	check(team.court_players.has(tired) or team.unavailable.has(tired), "back in the best six after it")

## The world's AI managers all at `policy`, from the same seed, to `until`: how many starters
## they rested; the load-driven risk the AI sixes carry into their matches (the mean of
## effective over plain brittleness, InjuryModel.effective_on: recent load above the usual
## and niggles), sampled after each match day's start, when the rests are planned; and the
## injuries to AI clubs' players.
func _run(policy: float, until: int) -> Dictionary:
	var world := NewCareerScreen.make_world(5, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	var human: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	loop.start(world, [human.id], 2026, 5)
	var totals := {"risk": 0.0, "samples": 0}
	var teams := {}
	for club in world.clubs:
		if club != human:
			teams[club.id] = club.team
	loop.calendar.on_day_start(func(day: int, calendar: Calendar) -> void:
		for event in calendar.events_on(day):
			if event["kind"] != LiveSeason.EVENT_KIND:
				continue
			for club_id in [event["data"]["home"], event["data"]["away"]]:
				if not teams.has(club_id):
					continue
				for athlete in (teams[club_id] as TeamData).court_players:
					totals["risk"] += InjuryModel.effective_on(athlete, day) / maxf(athlete.brittleness, 1.0)
					totals["samples"] += 1)
	var injuries := 0
	var seen := {}
	while loop.calendar.today < until:
		# Every AI manager, also those hired during the run (E6).
		for manager in world.managers:
			if not manager.is_human:
				manager.rest_policy = policy
		loop.calendar.advance_day()
		for club_id in teams:
			for athlete in (teams[club_id] as TeamData).match_players:
				if athlete.injured_on > int(seen.get(athlete.athlete_id, -1)) and Injuries.is_injured(athlete):
					seen[athlete.athlete_id] = athlete.injured_on
					injuries += 1
	var rests := 0
	for club_id in loop.rests:
		rests += int(loop.rests[club_id])
	return {"rests": rests, "risk": float(totals["risk"]) / maxf(int(totals["samples"]), 1), "injuries": injuries}

## Two seeded seasons with every AI manager resting readily (1), a little (0.25) or never (0):
## the more a manager's policy rests, the more starters rested, and resting sends sixes into
## their matches with less load-driven risk than never resting.
func test_resting_managers_rest_more_and_keep_loads_lower() -> void:
	var until := GameDate.from_ymd(2028, 5, 31)
	var high := _run(1.0, until)
	var low := _run(0.25, until)
	var never := _run(0.0, until)
	print("rests %d / %d / %d; sixes' load risk %.4f / %.4f / %.4f; injuries %d / %d / %d" % [high["rests"], low["rests"], never["rests"],
		high["risk"], low["risk"], never["risk"], high["injuries"], low["injuries"], never["injuries"]])
	check(int(high["rests"]) > int(low["rests"]), "a high rest policy rests more (%d vs %d)" % [high["rests"], low["rests"]])
	check(int(low["rests"]) > 0 and int(never["rests"]) == 0, "a policy of 0 never rests")
	check(float(high["risk"]) < float(never["risk"]), "resting lowers the sixes' load risk (%.4f vs %.4f)" % [high["risk"], never["risk"]])
