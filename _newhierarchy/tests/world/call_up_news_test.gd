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

## C5.4.1: the manager hears who is away on national duty in the season and until when, and
## sees it on the Squad tab; a lineup with him in it is refused; he is news again when back.
func test_the_club_is_told_the_dates() -> void:
	InternationalCircuit.olympic_qualifiers = true
	var world := NewCareerScreen.make_world(5, RulesProfile.Gender.MEN, ["ITA", "FRA", "VAT"] as Array[String], 0.3)
	# The club with most of a national squad's players.
	var best: ClubData = null
	var nation := ""
	var most := 0
	for candidate in world.clubs:
		for nation_id in world.national_team_by_nation:
			var squad: TeamData = world.national_team_by_nation[nation_id]
			var count := candidate.team.match_players.filter(func(a: AthleteData) -> bool: return squad.match_players.has(a)).size()
			if count > most:
				most = count
				best = candidate
				nation = nation_id
	if not check(best != null, "some club has national-team players"):
		return
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [best.id], 2027, 5)
	var qualifier := InternationalCircuit.competition_in(2028, "olympic_qualifier_CEV")
	var until := CalendarClashes.span_of(qualifier).y
	var before := loop.inbox.size()
	loop._send_on_national_duty({"id": qualifier["id"], "year": 2028, "entrants": [nation]}, qualifier)
	var away: Array = best.team.match_players.filter(func(a: AthleteData) -> bool: return NationalDuty.is_away(world, a))
	if not check(not away.is_empty(), "some of the club's players are away"):
		return
	var lines: Array = loop.inbox.slice(before).map(func(item: Dictionary) -> String: return str(item["text"]))
	check(lines.any(func(text: String) -> bool:
		return text.contains("until %s" % GameDate.describe(until)) and text.contains((away[0] as AthleteData).last_name)),
		"the news names him and the date: %s" % [lines])
	var squad_line := SquadView.away_text(world, best.team)
	check(squad_line.contains((away[0] as AthleteData).last_name) and squad_line.contains(GameDate.describe(until)),
		"the Squad tab says so: %s" % squad_line)
	var six: Array = best.team.court_players.map(func(a: AthleteData) -> String: return a.athlete_id)
	six[0] = (away[0] as AthleteData).athlete_id
	check(loop.submit({"type": "lineup", "club": best.id, "six": six}).contains("away with the national team"),
		"a lineup with him is refused")
	before = loop.inbox.size()
	loop.continue_to_next_stop()
	while loop.calendar.today <= until + 1:
		loop.continue_to_next_stop()
	check(world.national_duty.is_empty(), "everyone is back after the qualifier")
	check(loop.inbox.slice(before).any(func(item: Dictionary) -> bool: return str(item["text"]).begins_with("Back from national duty")),
		"and the manager hears it")

## The continental Olympic qualifiers are off by default (LA28 has none); these tests keep
## C5.2 and C5.4.1 working for a cycle that brings them back.
func after_each() -> void:
	InternationalCircuit.olympic_qualifiers = false
