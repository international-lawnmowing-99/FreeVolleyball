extends "res://_newhierarchy/tests/framework/TestCase.gd"

## A3 (decision 72, docs/injuries.md): the roll and the days-out curve, load and fatigue,
## lasting damage, and whole seasons against the document's table.

const SLOW_TESTS := ["test_seasons_match_the_table"]

func test_depth_gives_the_documented_days() -> void:
	var expected := {0.0: 1, 0.54: 3, 0.76: 8, 0.93: 29, 0.979: 180, 1.0: 365}
	for depth in expected:
		check_eq(InjuryModel.days_out(depth), expected[depth], "depth %.3f" % depth)
	check_eq(InjuryModel.days_out(0.27), 1, "halfway to 3 days on the logarithm is 1.7: one day")
	# The depth is evenly spread, so the bands are the FIVB's split.
	var bands := [0, 0, 0, 0, 0]
	var steps := 100000
	for i in range(steps):
		var days := InjuryModel.days_out((i + 0.5) / steps)
		bands[_band(days)] += 1
	var shares := [0.54, 0.22, 0.17, 0.049, 0.021]
	for b in range(5):
		check(absf(float(bands[b]) / steps - shares[b]) < 0.002, "band %d: %.3f against %.3f" % [b, float(bands[b]) / steps, shares[b]])
	check_eq(InjuryModel.depth(0.5, 0.1), -1.0, "a roll over the chance is no injury")
	check(is_equal_approx(InjuryModel.depth(0.025, 0.1), 0.75), "a quarter of the way under is depth 0.75")

func _band(days: int) -> int:
	if days <= 2:
		return 0
	if days <= 7:
		return 1
	if days <= 28:
		return 2
	if days <= 179:
		return 3
	return 4

func test_brittle_means_oftener_not_worse() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 72
	var results := {}
	for brittleness in [25.0, 100.0]:
		var chance := InjuryModel.chance(InjuryModel.BASE_PER_SESSION, brittleness)
		var count := 0
		var majors := 0
		var total_days := 0
		for _i in range(400000):
			var depth := InjuryModel.depth(rng.randf(), chance)
			if depth >= 0.0:
				count += 1
				var days := InjuryModel.days_out(depth)
				total_days += days
				majors += 1 if days >= InjuryModel.MAJOR_DAYS else 0
		results[brittleness] = {"count": count, "major_share": float(majors) / count, "mean_days": float(total_days) / count}
	check(is_equal_approx(InjuryModel.chance(0.004, 50.0), 0.004), "50 is the base chance")
	var ratio := float(results[100.0]["count"]) / float(results[25.0]["count"])
	check(ratio > 3.5 and ratio < 4.5, "100 is four times as often as 25, got %.2f" % ratio)
	check(absf(float(results[100.0]["major_share"]) - float(results[25.0]["major_share"])) < 0.03,
		"but the share of major injuries is the same (%.3f, %.3f)" % [results[100.0]["major_share"], results[25.0]["major_share"]])
	check(absf(float(results[100.0]["major_share"]) - 0.07) < 0.025, "about 7 % major")

## Five sessions a week (Monday to Friday, none on a match day), `matches` a week on these
## weekdays, the athlete usually playing one whole match a week: the mean fatigue factor
## over the session days after a few weeks.
func _mean_factor(match_days: Array) -> float:
	var athlete := AthleteData.new()
	athlete.brittleness = 50.0
	athlete.usual_match_share = 1.0
	var total := 0.0
	var counted := 0
	for day in range(0, 7 * 20):
		var weekday := day % 7
		if match_days.has(weekday):
			InjuryModel.add_load(athlete, day, 1.0)
		elif weekday <= 4:
			if day >= 7 * 6:
				total += InjuryModel.effective_on(athlete, day) / 50.0
				counted += 1
			InjuryModel.add_load(athlete, day, InjuryModel.SESSION_LOAD)
	return total / counted

func test_three_matches_a_week_give_about_1_35() -> void:
	var one := _mean_factor([6])
	var two := _mean_factor([2, 6])
	var three := _mean_factor([1, 3, 6])
	check(one < 1.05, "a usual week leaves it about as it is, got %.3f" % one)
	check(absf(two - 1.20) < 0.06, "two matches a week about 1.20, got %.3f" % two)
	check(absf(three - 1.35) < 0.07, "three matches a week about 1.35, got %.3f" % three)
	# It fades: a fortnight's rest after a heavy spell brings it back.
	var athlete := AthleteData.new()
	athlete.brittleness = 50.0
	athlete.usual_match_share = 1.0
	for day in range(21):
		InjuryModel.add_load(athlete, day, 0.6)
	check(InjuryModel.effective_on(athlete, 21) > 70.0, "raised after three heavy weeks")
	check(InjuryModel.effective_on(athlete, 21 + 21) < 51.0, "back after three quiet ones")
	check(is_equal_approx(InjuryModel.effective(50.0, 0.0, 1.0), 62.5), "in-match tiredness adds up to a quarter")
	check(is_equal_approx(InjuryModel.match_term(0.85), 1.0) and is_equal_approx(InjuryModel.match_term(1.0), 0.0),
		"tiredness from 1 to 0.85 jump capacity")

func test_lasting_damage_stays_in_its_bands() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 74
	check(InjuryModel.lasting_damage(28, rng).is_empty(), "a minor injury does no lasting damage")
	for _i in range(200):
		var damage := InjuryModel.lasting_damage(60, rng)
		for field in InjuryModel.DAMAGED_FIELDS:
			if not check(float(damage[field]) >= 0.0 and float(damage[field]) <= 0.02, "29–179 days: 0–2 %"):
				return
	var worst := 0
	var runs := 2000
	for _i in range(runs):
		var damage := InjuryModel.lasting_damage(200, rng)
		var share := float(damage["vertical_jump"])
		if share >= 0.10:
			worst += 1
			for field in InjuryModel.DAMAGED_FIELDS:
				check(float(damage[field]) >= 0.10 and float(damage[field]) <= 0.20, "the Froome case: 10–20 %")
		else:
			for field in InjuryModel.DAMAGED_FIELDS:
				check(float(damage[field]) >= 0.02 and float(damage[field]) <= 0.08, "180 days or more: 2–8 %")
	check(absf(float(worst) / runs - 0.1) < 0.025, "one in ten the worst, got %.3f" % (float(worst) / runs))
	# On return the loss is taken for good and brittleness rises.
	var club := ClubData.new()
	club.id = "test"
	club.team = TeamData.new()
	var athlete := AthleteGenerator.generate_athlete(rng, [], [], 25.0, 26)
	club.team.match_players.append(athlete)
	athlete.brittleness = 50.0
	var jump := athlete.vertical_jump
	var reach := athlete.spike_height
	var speed := athlete.speed
	Injuries.start(club, athlete, 100, 200, rng)
	check(Injuries.is_injured(athlete), "injured")
	var back := Injuries.finish(SimulationWorldState.new(), club, athlete)
	check(athlete.vertical_jump < jump and athlete.speed < speed, "jump and speed lost for good")
	check(is_equal_approx(jump - athlete.vertical_jump, reach - athlete.spike_height), "the reach falls with the jump")
	check_eq(athlete.brittleness, 62.0, "+12 after 180 days or more")
	check_eq(int(back["days"]), 200, "the days out")
	check_false(Injuries.is_injured(athlete), "and he is fit")
	Injuries.start(club, athlete, 400, 40, rng)
	Injuries.finish(SimulationWorldState.new(), club, athlete)
	check_eq(athlete.brittleness, 68.0, "+6 after 29–179 days")
	check_eq(athlete.brittleness_changes.size(), 2, "each noted with its reason")
	athlete.brittleness = 97.0
	Injuries.start(club, athlete, 500, 40, rng)
	Injuries.finish(SimulationWorldState.new(), club, athlete)
	check_eq(athlete.brittleness, 100.0, "never above 100")

## Squads of 14 of every age through a season of the daily tick (sessions Monday to Friday
## outside June and July, a match each Sunday for the six), as Injuries.day_start runs it.
func test_seasons_match_the_table() -> void:
	var squads := 400
	var world := SimulationWorldState.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in range(squads):
		var club := ClubData.new()
		club.id = "club-%d" % i
		club.team = TeamData.new()
		for _p in range(14):
			club.team.match_players.append(AthleteGenerator.generate_athlete(rng, [], [], 25.0, AthleteGenerator.pyramid_age(rng)))
		club.team.select_starting_lineup()
		world.clubs.append(club)
	var first := GameDate.from_ymd(2026, 7, 1)
	var last := GameDate.from_ymd(2027, 6, 30)
	var injuries := 0
	var match_injuries := 0
	var bands := [0, 0, 0, 0, 0]
	var days_lost := 0
	var sessions := 0
	for day in range(first, last + 1):
		if Injuries.is_session_day(day):
			sessions += 1
		var report := Injuries.day_start(world, day, 7)
		for entry in report["started"]:
			injuries += 1
			bands[_band(int(entry["days"]))] += 1
			days_lost += int(entry["days"])
		if GameDate.weekday(day) == 6 and sessions > 10 and sessions < 200:
			for club in world.clubs:
				# A3b: the quick model's roll for the six, a four-set match of about 180 points.
				var six := club.team.court_players.duplicate()
				for entry in Injuries.apply_match(club, Injuries.quick_match(club, day, 180, 7), day, 7):
					match_injuries += 1
					bands[_band(int(entry["days"]))] += 1
					days_lost += int(entry["days"])
				Injuries.after_match(club.team, day, six)
	# The table's 13.7 a squad counts match injuries too; training alone is 88 % of it.
	var training_share := 1.95 * 440.0 / (1.95 * 440.0 + 4.5 * 25.0)
	var per_squad := float(injuries) / squads
	check(sessions >= 210 and sessions <= 225, "about 220 sessions, got %d" % sessions)
	check(absf(per_squad / (13.7 * training_share) - 1.0) < 0.2,
		"training injuries per squad within 20 %% of %.1f, got %.2f" % [13.7 * training_share, per_squad])
	var all_per_squad := float(injuries + match_injuries) / squads
	print("    A3b: %.2f injuries a squad (%.2f in training, %.2f in matches)" % [all_per_squad, per_squad, float(match_injuries) / squads])
	check(absf(all_per_squad / 13.7 - 1.0) < 0.2, "with the matches' within 20 %% of 13.7, got %.2f" % all_per_squad)
	var table := [7.4, 3.0, 2.4, 0.7, 0.3]
	for b in range(5):
		var model := float(bands[b]) / squads
		check(absf(model / table[b] - 1.0) < 0.2,
			"band %d within 20 %% of %.2f, got %.2f" % [b, table[b], model])
	var per_player := float(days_lost) / (squads * 14)
	check(absf(per_player / 12.0 - 1.0) < 0.2,
		"days lost per player within 20 %% of 12, got %.1f" % per_player)
	var per_thousand_hours := float(injuries) / (squads * 14 * sessions * 2.0) * 1000.0
	check(absf(per_thousand_hours / 1.95 - 1.0) < 0.2, "training per 1,000 hours about 1.95, got %.2f" % per_thousand_hours)
