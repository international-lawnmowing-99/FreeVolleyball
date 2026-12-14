extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C3.1: clash checks between the domestic, club and international calendars
## (CalendarClashes), and the domestic calendar keeping off its own cup days.

var _world: SimulationWorldState
var _outcomes: Dictionary

func before_each() -> void:
	if _world != null:
		return
	_world = SimulationWorldState.new()
	_world.generation_settings = WorldGenerationSettings.new()
	_world.generation_settings.nation_ids.assign(["ITA", "BRA", "CHN", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	SimulationDirector.new().generate_game_world(_world, rng)
	_outcomes = SeasonRunner.new().run(_world, SeasonRunner.quick_play(_world, 62)).duplicate(true)

func test_spans_follow_the_real_editions() -> void:
	var club := ClubCircuit.competitions_in(2026)
	var world_champs: Dictionary = club[0]
	check_eq(world_champs["id"], "club_world_championship", "the Club World Championship comes first")
	check_eq(CalendarClashes.span_of(world_champs), Vector2i(GameDate.from_ymd(2026, 12, 16), GameDate.from_ymd(2026, 12, 21)),
		"16 to 21 December")
	var cev: Dictionary = club.filter(func(c: Dictionary) -> bool: return c["id"] == "club_CEV")[0]
	check_eq(CalendarClashes.span_of(cev), Vector2i(GameDate.from_ymd(2027, 5, 16), GameDate.from_ymd(2027, 5, 17)),
		"the CEV Final Four ends on its day")
	var vnl_2027: Dictionary = InternationalCircuit.competitions_in(2027)[0]
	var vnl_2028: Dictionary = InternationalCircuit.competition_in(2028, "vnl")
	var span_2027 := CalendarClashes.span_of(vnl_2027)
	var span_2028 := CalendarClashes.span_of(vnl_2028)
	check_eq(span_2027.y - span_2027.x + 1, CalendarClashes.SPANS["vnl"], "a VNL runs into August")
	check_eq(span_2028.y - span_2028.x + 1, CalendarClashes.SPANS["vnl_olympic"], "and is shorter in an Olympic year")
	check(span_2028.y < CalendarClashes.span_of(InternationalCircuit.competition_in(2028, "olympics")).x,
		"the Olympic-year VNL is over before the Olympics")

## C5.3: a played VNL is busy in its weeks and, for its top eight, the Final Eight; not between.
func test_a_vnl_clashes_only_in_its_weeks() -> void:
	var circuit := InternationalCircuit.new()
	var schedule := InternationalCircuit.vnl_schedule(2027)
	var weeks: Array = []
	for span in schedule["weeks"]:
		weeks.append({"start_day": span.x, "end_day": span.y, "pools": []})
	var entrants: Array = []
	for i in range(18):
		entrants.append("N%02d" % i)
	circuit.history["2027|vnl"] = {"id": "vnl", "entrants": entrants, "ranking": entrants, "weeks": weeks,
		"finals": {"start_day": schedule["finals"].x, "end_day": schedule["finals"].y}}
	var entries := CalendarClashes.international_entries(circuit, 2027)
	check_eq(entries.size(), 4, "three weeks and the Final Eight")
	check_eq((entries[3]["teams"] as Array).size(), 8, "the Final Eight's eight")
	var between: int = (schedule["weeks"][0] as Vector2i).y + 1
	var domestic := [{"day": between, "home": "C1", "away": "C2", "competition": "L"},
		{"day": (schedule["weeks"][1] as Vector2i).x, "home": "C1", "away": "C2", "competition": "L"},
		{"day": (schedule["finals"] as Vector2i).x, "home": "C3", "away": "C4", "competition": "L"}]
	var clashes := CalendarClashes.find(domestic, [], entries, {"N00": {"C1": 2}, "N17": {"C3": 1}})
	check_eq(clashes.size(), 1, "only the match in a week clashes: %s" % [clashes])
	check_eq(int(clashes[0]["day"]) if not clashes.is_empty() else -1, (schedule["weeks"][1] as Vector2i).x, "in week 2")

## C5.2: the continental Olympic qualifiers in January are in the club season, so the clubs of
## the players called up have league matches during them.
func test_qualifiers_show_as_national_team_clashes() -> void:
	InternationalCircuit.olympic_qualifiers = true
	var circuit := InternationalCircuit.new()
	circuit.olympic_hosts["2028"] = "BRA"
	_world.international_circuit = circuit
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var europe := circuit.play_competition(_world, 2028, InternationalCircuit.competition_in(2028, "olympic_qualifier_CEV"),
		InternationalCircuit.quick_play(_world, 4), rng)
	_world.international_circuit = null
	check(not europe.is_empty(), "Italy and the Vatican play the European qualifier")
	var entries := CalendarClashes.international_entries(circuit, 2028)
	var clashes := CalendarClashes.find(CalendarClashes.domestic_matches(_outcomes, 2027), [], entries,
		CalendarClashes.squad_clubs(_world)).filter(func(c: Dictionary) -> bool: return c["kind"] == "national_team")
	check(not clashes.is_empty(), "the qualifier's players are wanted by their clubs")
	check(clashes.all(func(c: Dictionary) -> bool: return c["competition"] == "olympic_qualifier_CEV"), "all in the qualifier")
	var span := CalendarClashes.span_of(InternationalCircuit.competition_in(2028, "olympic_qualifier_CEV"))
	check(clashes.all(func(c: Dictionary) -> bool: return int(c["day"]) >= span.x and int(c["day"]) <= span.y), "within its days")

func test_every_kind_of_clash_is_found() -> void:
	var domestic := [
		{"day": 100, "home": "A", "away": "B", "competition": "L1"},
		{"day": 100, "home": "A", "away": "C", "competition": "CUP"},
		{"day": 200, "home": "C", "away": "D", "competition": "L1"},
		{"day": 300, "home": "E", "away": "F", "competition": "L1"},
	]
	var club_entries := [{"id": "club_X", "span": Vector2i(198, 203), "teams": ["C", "Z"]}]
	var international := [
		{"id": "vnl", "span": Vector2i(290, 320), "teams": ["N1", "N2"]},
		{"id": "games", "span": Vector2i(315, 330), "teams": ["N2", "N3"]},
	]
	var squads := {"N1": {"F": 2, "Q": 1}, "N3": {"E": 1}}
	var clashes := CalendarClashes.find(domestic, club_entries, international, squads)
	check_eq(CalendarClashes.count_by_kind(clashes),
		{"same_day": 1, "club_competition": 1, "national_team": 1, "international_overlap": 1}, "one of each")
	check_eq(clashes[0], {"kind": "same_day", "team": "A", "day": 100, "competition": "L1", "other": "CUP"},
		"club A plays twice on day 100")
	check_eq(clashes[1], {"kind": "club_competition", "team": "C", "day": 200, "competition": "club_X", "other": "L1"},
		"club C has a league match during its club competition")
	check_eq(clashes[2], {"kind": "national_team", "team": "N1", "day": 300, "competition": "vnl", "other": "F"},
		"N1's players at F are wanted by both")
	check_eq(clashes[3]["kind"], "international_overlap", "N2 is in two competitions at once")
	check_eq(clashes[3]["team"], "N2", "and it is N2")
	check_eq(clashes[3]["day"], 315, "from the day they overlap")
	check(CalendarClashes.find([], [], [], {}).is_empty(), "nothing to check, no clashes")

func test_the_domestic_calendar_does_not_clash_with_itself() -> void:
	for year in [2026, 2027, 2028]:
		var matches := CalendarClashes.domestic_matches(_outcomes, year)
		check(not matches.is_empty(), "the season has matches")
		var clashes := CalendarClashes.find(matches, [], [], {})
		check(clashes.is_empty(), "no club plays twice on a day in %d/%02d (%s)" % [year, (year + 1) % 100,
			str(clashes.slice(0, 3))])
		for match in matches:
			if not str(match["competition"]).ends_with("-CUP"):
				check(not SeasonSchedule.is_cup_day(year, int(match["day"])),
					"the league keeps off the cup's days (%s)" % GameDate.iso(int(match["day"])))

func test_the_cup_cadence_stops_at_the_final_four() -> void:
	var finals := SeasonSchedule.cup_finals_day(2026)
	var first := SeasonSchedule.first_weekday_on_or_after(GameDate.from_ymd(2026, SeasonSchedule.CUP_START.x,
		SeasonSchedule.CUP_START.y), SeasonSchedule.CUP_WEEKDAY)
	check(SeasonSchedule.is_cup_midweek(2026, first), "the first cup Wednesday")
	var after := first
	while after < finals:
		after += SeasonSchedule.CUP_DAYS_BETWEEN
	check(not SeasonSchedule.is_cup_midweek(2026, after), "no cup Wednesday after the Final Four")
	check(SeasonSchedule.is_cup_finals_weekend(2026, finals) and SeasonSchedule.is_cup_finals_weekend(2026, finals + 1),
		"the Final Four is a weekend")

func test_squad_clubs_count_national_team_players() -> void:
	var squads := CalendarClashes.squad_clubs(_world)
	var italy: Dictionary = squads.get("ITA", {})
	var total := 0
	for club in italy:
		total += int(italy[club])
	check(total > 0, "Italy's national team players play for clubs")
	check(total <= (_world.national_team_by_nation["ITA"] as TeamData).match_players.size(), "no more than its squad")

## C3.2, decision 53: a league pauses for the Club World Championship when one of its clubs
## plays in it, and the championship drawn at the season's start is the one played.
func test_leagues_pause_for_the_club_world_championship() -> void:
	var span := CalendarClashes.span_of(ClubCircuit.competitions_in(2026)[0])
	var sunday_in_span := SeasonSchedule.first_weekday_on_or_after(span.x, SeasonSchedule.LEAGUE_WEEKDAY)
	check(sunday_in_span <= span.y, "a league Sunday falls in the championship")
	var moved := SeasonSchedule.skip_pauses(sunday_in_span, [span], 2026, 0, 5)
	check(moved > span.y, "a paused league plays after it (%s)" % GameDate.iso(moved))
	check_eq(SeasonSchedule.skip_pauses(sunday_in_span, [], 2026, 0, 5), sunday_in_span, "an unpaused one doesn't move")
	var circuit := ClubCircuit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var club_world := circuit.draw_club_world(_world, 2026, _outcomes, rng)
	check(not (club_world["entrants"] as Array).is_empty(), "the championship is drawn at the season's start")
	check(not (club_world["nations"] as Array).is_empty(), "with the nations taking part")
	var paused := {}
	for nation in club_world["nations"]:
		paused[nation] = [club_world["span"]]
	for match in CalendarClashes.domestic_matches(_outcomes, 2026, paused):
		var nation := str(match["competition"]).get_slice("-", 0)
		var in_span := int(match["day"]) >= span.x and int(match["day"]) <= span.y
		if paused.has(nation) and not str(match["competition"]).ends_with("-CUP"):
			check(not in_span, "%s's league keeps off the championship (%s)" % [nation, GameDate.iso(int(match["day"]))])
	var played := circuit.play_competition(_world, 2026, ClubCircuit.competitions_in(2026)[0], _outcomes,
		SeasonRunner.quick_play(_world, 4), rng)
	check_eq(played["entrants"], club_world["entrants"], "the drawn clubs play it")
	check_eq(played["host"], club_world["host"], "hosted where it was drawn")
	check(not circuit.drawn.has("2026|club_world_championship"), "and its draw is used up")
	check(circuit.drawn.has("2027|club_CEV"), "the later ones wait for their days")
	var saved := ClubCircuit.from_dict(circuit.to_dict())
	check_eq(saved.drawn, circuit.drawn, "saved with the circuit")

## C3.3, decision 57: every club competition pauses its entrants' leagues, and the Club
## World Championship their cups too; with the pauses the calendars don't clash.
func test_club_competitions_pause_leagues_and_cups() -> void:
	var circuit := ClubCircuit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var drawn := circuit.draw(_world, 2026, _outcomes, rng)
	check_eq(drawn.size(), ClubCircuit.competitions_in(2026).size(), "every club competition is drawn")
	var season := LiveSeason.new()
	season.pause_for(drawn)
	var club_world: Dictionary = drawn[0]
	for nation in club_world["nations"]:
		check((season.cup_paused[nation] as Array).has(club_world["span"]), "%s's cup pauses for the Club World Championship" % nation)
	var cup_day := SeasonSchedule.first_weekday_on_or_after((club_world["span"] as Vector2i).x, SeasonSchedule.CUP_WEEKDAY)
	var moved := SeasonSchedule.skip_cup_pauses(cup_day, [club_world["span"]])
	check(moved > (club_world["span"] as Vector2i).y and GameDate.weekday(moved) == SeasonSchedule.CUP_WEEKDAY,
		"a cup round in it moves to the next Wednesday after (%s)" % GameDate.iso(moved))
	var matches := CalendarClashes.domestic_matches(_outcomes, 2026, season.paused, season.cup_paused)
	var entries: Array = drawn.map(func(c: Dictionary) -> Dictionary:
		return {"id": c["id"], "span": c["span"], "teams": c["entrants"]})
	var clashes := CalendarClashes.find(matches, entries, [], {})
	check(clashes.is_empty(), "no club clashes with its club competitions (%s)" % str(clashes.slice(0, 3)))
	var saved := LiveSeason.new()
	saved.paused = LiveSeason._spans_from_data(LiveSeason._spans_to_data(season.paused))
	check_eq(saved.paused, season.paused, "the pauses survive the save")

## The continental Olympic qualifiers are off by default (LA28 has none); these tests keep
## C5.2 and C5.4.1 working for a cycle that brings them back.
func after_each() -> void:
	InternationalCircuit.olympic_qualifiers = false
