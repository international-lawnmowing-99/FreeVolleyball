extends "res://_newhierarchy/tests/framework/TestCase.gd"

## A4: youth intake and retirement. A 20-season soak must keep the population size and
## age pyramid stable; the pyramid maths must be self-consistent; squads stay legal.

## Each test builds its own world or matches, so the runner may run them in parallel.
const PARALLEL_TESTS := true

const NATIONS: Array[String] = ["ITA", "NZL", "VAT"]
const BANDS: Array[int] = [17, 21, 25, 29, 33]

func test_twenty_seasons_keep_population_and_pyramid_stable() -> void:
	var world := _world(3)
	var start := _profile(world, AthleteGenerator.REFERENCE_YEAR)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var retired := 0
	var entered := 0
	var last_year := AthleteGenerator.REFERENCE_YEAR + 20
	for year in range(AthleteGenerator.REFERENCE_YEAR + 1, last_year + 1):
		var summary := AthleteLifecycle.run_year(world, year, rng)
		retired += int(summary["retired"])
		entered += int(summary["entered"])
		var size_ratio := float(world.players.size()) / float(start["players"])
		check(size_ratio > 0.9 and size_ratio < 1.1, "%d: population %d vs %d at the start" % [
			year, world.players.size(), start["players"]])
	var end := _profile(world, last_year)
	check(retired > 0 and entered > 0, "athletes retire and arrive")
	check(absf(float(end["mean_age"]) - float(start["mean_age"])) < 1.0, "mean age %.1f vs %.1f" % [end["mean_age"], start["mean_age"]])
	for i in range(BANDS.size()):
		var drift := absf(float(end["bands"][i]) - float(start["bands"][i]))
		# About 300 athletes: the sampling error of a band's change is 0.04, so seeds reach 0.08.
		check(drift < 0.08, "age band from %d: %.2f vs %.2f" % [BANDS[i], end["bands"][i], start["bands"][i]])
	check(absf(float(end["overall"]) - float(start["overall"])) < 3.0, "mean overall %.1f vs %.1f" % [end["overall"], start["overall"]])
	check(int(end["oldest"]) <= AthleteGenerator.PYRAMID_MAX_AGE, "nobody plays past %d" % AthleteGenerator.PYRAMID_MAX_AGE)
	_check_world_consistent(world)

func test_pyramid_maths_is_consistent() -> void:
	var total := 0.0
	var entries := 0.0
	for age in range(AthleteGenerator.MIN_AGE - 2, AthleteGenerator.PYRAMID_MAX_AGE + 3):
		total += AthleteLifecycle.pyramid_share(age)
		entries += AthleteLifecycle.entry_share(age)
	check(is_equal_approx(total, 1.0), "shares sum to 1")
	var peak := roundi(AthleteGenerator.PYRAMID_PEAK_AGE)
	check(is_equal_approx(entries, AthleteLifecycle.pyramid_share(peak)), "entries per year fill the peak age")
	check_eq(AthleteLifecycle.base_retirement_chance(22), 0.0, "nobody retires on age alone before the peak")
	check_eq(AthleteLifecycle.base_retirement_chance(AthleteGenerator.PYRAMID_MAX_AGE), 1.0, "everyone retires at the oldest age")
	check(AthleteLifecycle.base_retirement_chance(34) > AthleteLifecycle.base_retirement_chance(29), "retiring grows likelier with age")

func test_weaker_athletes_retire_sooner() -> void:
	# Over eight year ends, the athletes who retired at 29–32 should on average be weaker,
	# relative to their own nation, than those of the same ages who stayed.
	var world := _world(5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var retired_z := 0.0
	var retired_n := 0
	var stayed_z := 0.0
	var stayed_n := 0
	for year in range(AthleteGenerator.REFERENCE_YEAR + 1, AthleteGenerator.REFERENCE_YEAR + 9):
		var day := GameDate.from_ymd(year - 1, 12, 31)
		var stats := {}
		for nation_id in NATIONS:
			stats[nation_id] = _overall_stats(world.players.filter(
				func(a: AthleteData) -> bool: return a.nationality_id == nation_id))
		var before := {}
		for athlete in world.players:
			var age := athlete.age_on(day)
			if age >= 29 and age <= 32:
				var own: Array[float] = stats[athlete.nationality_id]
				before[athlete] = (athlete.overall() - own[0]) / own[1]
		AthleteLifecycle.run_year(world, year, rng)
		var remaining := {}
		for athlete in world.players:
			remaining[athlete] = true
		for athlete in before:
			if not remaining.has(athlete):
				retired_z += float(before[athlete])
				retired_n += 1
			else:
				stayed_z += float(before[athlete])
				stayed_n += 1
	check(retired_n > 20, "enough retirements to compare (%d)" % retired_n)
	var retired_mean := retired_z / maxf(retired_n, 1)
	var stayed_mean := stayed_z / maxf(stayed_n, 1)
	check(retired_mean < stayed_mean, "those who retire are weaker than those who stay (%.2f vs %.2f)" % [retired_mean, stayed_mean])

func test_year_ends_are_repeatable() -> void:
	var results: Array = []
	for _run in range(2):
		var world := _world(8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 8
		var summaries: Array = []
		for year in range(AthleteGenerator.REFERENCE_YEAR + 1, AthleteGenerator.REFERENCE_YEAR + 4):
			summaries.append(AthleteLifecycle.run_year(world, year, rng))
		var ids: Array = world.players.map(func(a: AthleteData) -> String: return a.athlete_id)
		results.append([summaries, ids])
	check_eq(results[1], results[0], "same seed, same years")

func _check_world_consistent(world: SimulationWorldState) -> void:
	var ids := {}
	var in_world := {}
	for athlete in world.players:
		check(not ids.has(athlete.athlete_id), "unique id %s" % athlete.athlete_id)
		ids[athlete.athlete_id] = true
		in_world[athlete] = true
	var on_rosters := {}
	for club in world.clubs:
		check(club.team.match_players.size() <= world.generation_settings.squad_size, "%s's squad fits" % club.name)
		check(club.team.match_players.size() >= 6, "%s can field a team" % club.name)
		for athlete in club.team.match_players:
			check(in_world.has(athlete), "%s's players are active" % club.name)
			check(not on_rosters.has(athlete), "one club per athlete")
			on_rosters[athlete] = true
		for athlete in club.team.court_players:
			check(club.team.match_players.has(athlete), "%s's starters are in its squad" % club.name)
	for athlete in world.free_agent_players:
		check(in_world.has(athlete) and not on_rosters.has(athlete), "free agents are active and clubless")
	check_eq(world.national_teams.size(), NATIONS.size(), "a national team per nation")
	for team in world.national_teams:
		check_eq(team.match_players.size(), world.generation_settings.national_squad_size, "%s has a full squad" % team.team_name)
		for athlete in team.match_players:
			check(in_world.has(athlete), "national players are active")

func _world(seed_value: int) -> SimulationWorldState:
	var settings := WorldGenerationSettings.new()
	settings.scale = 0.3
	settings.nation_ids.assign(NATIONS)
	var world := SimulationWorldState.new()
	world.nations = NationCatalogue.load_default()
	world.generation_settings = settings
	WorldGenerator.new().generate(world, settings, seed_value)
	return world

func _profile(world: SimulationWorldState, year: int) -> Dictionary:
	var day := GameDate.from_ymd(year, 12, 31)
	var bands := [0.0, 0.0, 0.0, 0.0, 0.0]
	var age_total := 0.0
	var overall_total := 0.0
	var oldest := 0
	for athlete in world.players:
		var age := athlete.age_on(day)
		age_total += age
		oldest = maxi(oldest, age)
		overall_total += athlete.overall()
		var band := 0
		for i in range(BANDS.size()):
			if age >= BANDS[i]:
				band = i
		bands[band] += 1.0
	var n := float(world.players.size())
	for i in range(bands.size()):
		bands[i] /= n
	return {"players": world.players.size(), "mean_age": age_total / n, "bands": bands,
		"overall": overall_total / n, "oldest": oldest}

func _overall_stats(athletes: Array) -> Array[float]:
	var total := 0.0
	for athlete in athletes:
		total += athlete.overall()
	var mean := total / athletes.size()
	var squares := 0.0
	for athlete in athletes:
		squares += pow(athlete.overall() - mean, 2.0)
	return [mean, maxf(sqrt(squares / athletes.size()), 1.0)]

func test_each_year_end_adds_to_the_athletes_history() -> void:
	# G3: the profile's attribute history.
	var world := _world(5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var year := AthleteGenerator.REFERENCE_YEAR
	var veteran: AthleteData = null
	for athlete in world.players:
		if athlete.age_on(GameDate.from_ymd(year, 12, 31)) == 24:
			veteran = athlete
			break
	AthleteLifecycle.run_year(world, year + 1, rng)
	AthleteLifecycle.run_year(world, year + 2, rng)
	check_eq(veteran.history.size(), 2, "one entry a year end")
	check_eq(int(veteran.history[0]["year"]), year, "for the year just ended")
	check_eq(int(veteran.history[1]["age"]), int(veteran.history[0]["age"]) + 1, "a year older each time")
	check(is_equal_approx(float(veteran.history[1]["serve"]), snappedf(veteran.serve, 0.01)), "the latest is today's rating")
	check(SquadView.history_text(veteran).contains(str(year + 1)), "and the profile shows it")
