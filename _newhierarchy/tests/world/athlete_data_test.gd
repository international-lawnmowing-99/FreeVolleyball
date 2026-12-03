extends "res://_newhierarchy/tests/framework/TestCase.gd"

## F4: the sim's own athlete model. Generated athletes carry a birth date, potential and
## hidden temperament; the traits are repeatable; and a match never writes to the
## world's athletes, only to its own copies.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]

func test_generated_athletes_have_f4_fields() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var reference_day := GameDate.from_ymd(AthleteGenerator.REFERENCE_YEAR, 12, 31)
	for age in [17, 22, 27, 33]:
		var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, 30.0, age)
		check(athlete is AthleteData, "an AthleteData")
		check_eq(athlete.age_on(reference_day), age, "aged %d at the end of the reference year" % age)
		check(athlete.temperament >= 0.0 and athlete.temperament <= 1.0, "temperament in 0–1")
		if age >= AthleteGenerator.DEVELOPMENT_END_AGE:
			check(is_equal_approx(athlete.potential, athlete.overall()), "no headroom at %d" % age)
		else:
			check(athlete.potential > athlete.overall(), "a %d-year-old can still improve" % age)

func test_traits_are_repeatable() -> void:
	var first := _squad(9)
	var second := _squad(9)
	for i in range(first.size()):
		check_eq(second[i].athlete_id, first[i].athlete_id, "same id")
		check_eq(second[i].birth_date, first[i].birth_date, "same birth date")
		check_eq(second[i].potential, first[i].potential, "same potential")
		check_eq(second[i].temperament, first[i].temperament, "same temperament")

func test_temperament_varies() -> void:
	var values := {}
	for athlete in _squad(3):
		values[snappedf(athlete.temperament, 0.001)] = true
	check(values.size() > 6, "temperament differs between athletes")

func test_age_counts_whole_years_to_the_birthday() -> void:
	var athlete := AthleteData.new()
	athlete.birth_date = GameDate.from_ymd(2000, 6, 15)
	check_eq(athlete.age_on(GameDate.from_ymd(2025, 6, 14)), 24, "the day before the birthday")
	check_eq(athlete.age_on(GameDate.from_ymd(2025, 6, 15)), 25, "on the birthday")
	check_eq(athlete.age_on(GameDate.from_ymd(2026, 1, 1)), 25, "later that year")

func test_custom_athlete_class_through_the_factory() -> void:
	# The legacy scenes pass their own subclass's constructor; any subclass works.
	var team := TeamData.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	team.populate_squad(rng, NAMES, NAMES, 12, func() -> AthleteData: return _MarkedAthlete.new())
	check_eq(team.match_players.size(), 12, "a full squad")
	for athlete in team.match_players:
		check(athlete is _MarkedAthlete, "built by the factory")

func test_a_match_leaves_the_world_athletes_untouched() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var team_a := TeamData.new()
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.populate_squad(rng, NAMES, NAMES)
	var before := _saved_fields(team_a.match_players + team_b.match_players)
	var sim := MatchSimulation.new(team_a, team_b, 22)
	sim.record_detail = false
	for _i in range(40):
		if sim.match_over:
			break
		sim.play_point()
	check_eq(_saved_fields(team_a.match_players + team_b.match_players), before, "no exported field changed")

func _squad(seed_value: int) -> Array[AthleteData]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return AthleteGenerator.generate_squad(rng, NAMES, NAMES)

## Every saved (exported) field of each athlete, in order.
func _saved_fields(athletes: Array) -> Array:
	var rows: Array = []
	for athlete: AthleteData in athletes:
		var row := {}
		for property in athlete.get_property_list():
			if int(property["usage"]) & PROPERTY_USAGE_STORAGE and property["name"] != "script":
				row[property["name"]] = athlete.get(property["name"])
		rows.append(row)
	return rows

class _MarkedAthlete extends AthleteData:
	pass
