extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C5.4 (decision 66): the manager hears which of their players were called up for a
## national-team competition, and who declined.

func test_the_manager_hears_of_call_ups() -> void:
	var world := NewCareerScreen.make_world(5, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	var club: ClubData = world.leagues_by_nation["ITA"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [club.id], 2026, 5)
	var circuit := world.international_circuit
	var competition: Dictionary = InternationalCircuit.competitions_in(2027)[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var entry := circuit.play_competition(world, 2027, competition, InternationalCircuit.quick_play(world, 2027), rng)
	if not check(not entry.is_empty() and (entry["entrants"] as Array).has("ITA"), "Italy plays the VNL"):
		return
	var italians: Array = world.national_team_by_nation["ITA"].match_players.filter(func(a: AthleteData) -> bool:
		return club.team.match_players.has(a))
	# Pretend one of the club's Italians declined, to see both lines.
	var refuser: AthleteData = club.team.match_players.filter(func(a: AthleteData) -> bool:
		return a.nationality_id == "ITA" and not italians.has(a))[0]
	entry["declined"]["ITA"] = [refuser.athlete_id]
	var before := loop.inbox.size()
	loop._call_up_news(entry, circuit)
	var lines: Array = loop.inbox.slice(before).map(func(item: Dictionary) -> String: return str(item["text"]))
	if not italians.is_empty():
		check(lines.any(func(text: String) -> bool: return text.begins_with("Called up") and text.contains((italians[0] as AthleteData).last_name)),
			"the call-ups are news: %s" % [lines])
	check(lines.any(func(text: String) -> bool: return text.begins_with("Declined") and text.contains(refuser.last_name)),
		"and so is a refusal: %s" % [lines])
