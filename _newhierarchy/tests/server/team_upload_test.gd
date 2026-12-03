extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N7: points-budget teams. The public price rises in every attribute, a fair upload is
## accepted at the server's own price, and a doctored one is rejected or priced over budget.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

var _squad: Array

func before_each() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	var team := TeamData.new()
	team.populate_squad(rng, NAMES, NAMES)
	_squad = team.match_players.duplicate()

func test_the_price_rises_with_every_attribute() -> void:
	var athlete: AthleteData = _squad[0]
	var base := AthletePricing.price(athlete)
	for field in [&"serve", &"reception", &"set", &"dump", &"spike", &"block"]:
		var copy := athlete.duplicate() as AthleteData
		copy.set_indexed(NodePath(field), float(copy.get(field)) + 10.0)
		check(AthletePricing.price(copy) > base, "%s raises the price" % field)
	for field in [&"height", &"vertical_jump", &"speed", &"stamina", &"game_read"]:
		var copy := athlete.duplicate() as AthleteData
		copy.set_indexed(NodePath(field), float(copy.get(field)) + 0.05)
		check(AthletePricing.price(copy) > base, "%s raises the price" % field)
	var star := athlete.duplicate() as AthleteData
	star.spike = athlete.spike + 40.0
	var half := athlete.duplicate() as AthleteData
	half.spike = athlete.spike + 20.0
	check(AthletePricing.price(star) - AthletePricing.price(half) > AthletePricing.price(half) - base,
		"stars cost more than the sum of their parts")

func test_a_fair_upload_is_accepted_at_the_servers_price() -> void:
	var data := _squad.map(func(a: AthleteData) -> Dictionary: return TeamUpload.athlete_to_dict(a))
	var budget := AthletePricing.squad_price(_squad) + 1.0
	var accepted := TeamUpload.accept(data, budget)
	check(accepted.has("team"), "accepted (%s)" % str(accepted.get("error", "")))
	check(is_equal_approx(float(accepted["price"]), AthletePricing.squad_price(_squad)), "at the server's own price")
	check_eq((accepted["team"] as TeamData).court_players.size(), 6, "with a starting six")

func test_a_doctored_upload_is_rejected_or_over_budget() -> void:
	var budget := AthletePricing.squad_price(_squad) + 1.0
	var data := _squad.map(func(a: AthleteData) -> Dictionary: return TeamUpload.athlete_to_dict(a))
	var inflated := data.duplicate(true)
	inflated[0]["spike"] = float(inflated[0]["spike"]) + 30.0
	var result := TeamUpload.accept(inflated, budget)
	check(str(result.get("error", "")).contains("over the budget"), "an inflated skill is priced over budget (%s)" % str(result))
	var impossible := data.duplicate(true)
	impossible[1]["block"] = 400.0
	check(str(TeamUpload.accept(impossible, 1e9).get("error", "")).contains("out of range"), "an impossible value is refused")
	var reach := data.duplicate(true)
	reach[2]["spike_height"] = float(reach[2]["spike_height"]) + 0.4
	check(str(TeamUpload.accept(reach, 1e9).get("error", "")).contains("reach heights"), "a reach that doesn't follow is refused")
	var twice := data.duplicate(true)
	twice[3]["athlete_id"] = twice[4]["athlete_id"]
	check(str(TeamUpload.accept(twice, 1e9).get("error", "")).contains("twice"), "the same athlete twice is refused")
	var wrong_type := data.duplicate(true)
	wrong_type[5]["serve"] = "lots"
	check(str(TeamUpload.accept(wrong_type, 1e9).get("error", "")).contains("number"), "a wrong type is refused")
	check(TeamUpload.accept(data.slice(0, 4), 1e9).has("error"), "too few players is refused")

func test_the_builder_fits_the_budget() -> void:
	var budget := AthletePricing.squad_price(_squad) * 0.6
	var built := AthletePricing.build_within_budget(_squad, budget, 6)
	check_eq(built.size(), 6, "six picked")
	check(AthletePricing.squad_price(built) <= budget, "within the budget")

func test_every_athlete_of_an_aged_world_passes_the_checks() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["BRA", "VAT", "JPN"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 72
	SimulationDirector.new().generate_game_world(world, rng)
	for year in range(2026, 2031):
		AthleteLifecycle.run_year(world, year, rng)
	var problems: Array = []
	for athlete in world.players:
		var problem := AthletePricing.range_problem(athlete)
		if problem != "":
			problems.append(problem)
	check(problems.is_empty(), "%d of %d athletes fail: %s" % [problems.size(), world.players.size(), str(problems.slice(0, 3))])
