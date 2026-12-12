extends "res://_newhierarchy/tests/framework/TestCase.gd"

## A3 (decision 74, docs/injuries.md): brittleness and its hidden ageing rate are drawn at
## generation, aged at each year end and saved; a save from before A3 draws them from the
## athlete's id, the same every time.

func _athletes(count: int, age: int, seed_value: int) -> Array[AthleteData]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var list: Array[AthleteData] = []
	for _i in range(count):
		list.append(AthleteGenerator.generate_athlete(rng, [], [], 25.0, age))
	return list

func test_the_spread_and_ageing_match_the_document() -> void:
	var young := _athletes(3000, 17, 5)
	var total := 0.0
	var squares := 0.0
	var log_rates := 0.0
	var log_squares := 0.0
	for athlete in young:
		total += athlete.brittleness
		squares += athlete.brittleness * athlete.brittleness
		var l := log(athlete.brittleness_ageing_rate)
		log_rates += l
		log_squares += l * l
		if not check(athlete.brittleness >= InjuryModel.START_MIN and athlete.brittleness <= InjuryModel.START_MAX,
				"at 17 within 20–80, got %.1f" % athlete.brittleness):
			return
	var mean := total / young.size()
	var spread := sqrt(squares / young.size() - mean * mean)
	check(absf(mean - 48.0) < 1.0, "mean 48 at 17, got %.2f" % mean)
	check(spread > 9.0 and spread < 10.5, "spread about 10 (a little less, clamped), got %.2f" % spread)
	var log_mean := log_rates / young.size()
	var log_spread := sqrt(log_squares / young.size() - log_mean * log_mean)
	check(absf(log_mean) < 0.03, "the ageing rate is log-normal around 1, log mean %.3f" % log_mean)
	check(absf(log_spread - 0.35) < 0.03, "with spread 0.35, got %.3f" % log_spread)
	# Ageing at the average rate: +3 by 30, about +9 by 35, +16 by 38.
	var athlete := young[0]
	var start := 40.0
	athlete.brittleness = start
	athlete.brittleness_ageing_rate = 1.0
	var by_age := {}
	for age in range(17, 38):
		InjuryModel.age_one_year(athlete, age)
		by_age[age + 1] = athlete.brittleness - start
	check(is_equal_approx(by_age[24], 0.0), "nothing before 24")
	check(is_equal_approx(by_age[30], 3.0), "+3 by 30, got %.2f" % by_age[30])
	check(absf(by_age[35] - 9.0) < 0.5, "about +9 by 35, got %.2f" % by_age[35])
	check(is_equal_approx(by_age[38], 16.0), "+16 by 38, got %.2f" % by_age[38])
	check(athlete.brittleness_changes.all(func(change: Dictionary) -> bool: return change["reason"] == "age"), "each noted as age")
	# Generated older, an athlete carries the ageing he would have had; never above 100.
	var old := _athletes(500, 35, 6)
	var old_mean := 0.0
	for veteran in old:
		old_mean += veteran.brittleness / old.size()
		check(veteran.brittleness <= InjuryModel.MAX, "never above 100")
	check(old_mean > 54.0 and old_mean < 62.0, "a 35-year-old is about 9 above a 17-year-old, mean %.1f" % old_mean)
	athlete.brittleness = 99.0
	InjuryModel.age_one_year(athlete, 37)
	check_eq(athlete.brittleness, 100.0, "capped at 100")
	# Aged at the year end and saved.
	var world := NewCareerScreen.make_world(3, RulesProfile.Gender.MEN, ["VAT"] as Array[String], 0.3)
	var first: AthleteData = world.players.filter(func(a: AthleteData) -> bool: return a.age_on(GameDate.from_ymd(2023, 12, 31)) >= 28)[0]
	var before := first.brittleness
	var year_rng := RandomNumberGenerator.new()
	year_rng.seed = 24
	AthleteLifecycle.run_year(world, 2024, year_rng)
	check(first.brittleness > before, "the year end ages it (%.1f → %.1f)" % [before, first.brittleness])
	var path := "user://a3_brittleness_test.res"
	check_eq(WorldSave.save_to(world, path), OK, "saved")
	var loaded := WorldSave.load_from(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var again: AthleteData = loaded.players.filter(func(a: AthleteData) -> bool: return a.athlete_id == first.athlete_id)[0]
	check_eq(again.brittleness, first.brittleness, "brittleness saved")
	check_eq(again.brittleness_ageing_rate, first.brittleness_ageing_rate, "and the hidden rate")

func test_an_old_save_gets_the_same_numbers_twice() -> void:
	var athlete := _athletes(1, 30, 9)[0]
	var drawn := athlete.brittleness
	var rate := athlete.brittleness_ageing_rate
	var day := GameDate.from_ymd(AthleteGenerator.REFERENCE_YEAR, 12, 31)
	for _i in range(2):
		athlete.brittleness = -1.0
		athlete.brittleness_ageing_rate = 1.0
		var world := SimulationWorldState.new()
		world.players.append(athlete)
		Injuries.ensure(world, day)
		check_eq(athlete.brittleness, drawn, "the same brittleness from the id")
		check_eq(athlete.brittleness_ageing_rate, rate, "and the same hidden rate")
	# One already drawn is left alone.
	athlete.brittleness = 70.0
	InjuryModel.ensure(athlete, 30)
	check_eq(athlete.brittleness, 70.0, "an athlete who has it keeps it")
