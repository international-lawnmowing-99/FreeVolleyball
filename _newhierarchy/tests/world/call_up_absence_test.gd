extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C5.4.1 (decision 66): a player called up for a national-team competition in the club season
## misses his club's matches for its span and is back the day after; one who declined plays
## for his club; a club always keeps six.

var _world: SimulationWorldState
var _loop: CareerLoop

func before_each() -> void:
	InternationalCircuit.olympic_qualifiers = true
	_world = NewCareerScreen.make_world(5, RulesProfile.Gender.MEN, ["ITA", "FRA", "VAT"] as Array[String], 0.3)
	_loop = CareerLoop.new()
	_loop.detailed_human_leagues = false
	_loop.hold_match_days = false
	_loop.start(_world, [_world.leagues_by_nation["VAT"][0].clubs[0].id], 2027, 5)

func test_he_misses_the_club_match_and_returns() -> void:
	var pick := _club_starter()
	if not check(not pick.is_empty(), "a national-team player starts for a club"):
		return
	var club: ClubData = pick["club"]
	var athlete: AthleteData = pick["athlete"]
	var qualifier := InternationalCircuit.competition_in(2028, "olympic_qualifier_CEV")
	var span := CalendarClashes.span_of(qualifier)
	_loop._send_on_national_duty({"id": qualifier["id"], "year": 2028, "entrants": [pick["nation"]]}, qualifier)
	check(NationalDuty.is_away(_world, athlete), "he is away")
	check_eq(NationalDuty.duty_of(_world, athlete).get("until", -1), span.y, "until the qualifier's last day")
	check_false(club.team.court_players.has(athlete) or club.team.bench_players.has(athlete), "out of the club's six and bench")
	check_eq(club.team.court_players.size(), 6, "the club still fields six")
	# Quick matches read the six (QuickMatchModel), detailed ones the six and the bench.
	var opponent: ClubData = _world.clubs.filter(func(c: ClubData) -> bool: return c != club)[0]
	check_eq(SeasonRunner.quick_play(_world, 1).call(club.id, opponent.id, "test").size() >= 3, true, "the club plays without him")
	# A save keeps him away.
	var restored := WorldSave.restore(WorldSave.create(_world))
	var restored_club: ClubData = restored.clubs.filter(func(c: ClubData) -> bool: return c.id == club.id)[0]
	var restored_athlete: AthleteData = restored_club.team.match_players.filter(func(a: AthleteData) -> bool:
		return a.athlete_id == athlete.athlete_id)[0]
	check(restored_club.team.unavailable.has(restored_athlete), "a save keeps him away")
	var ends: Array = _loop.calendar.events_on(span.y + 1).filter(func(e: Dictionary) -> bool:
		return e["kind"] == CareerLoop.NATIONAL_DUTY_END)
	check_eq(ends.size(), 1, "he is due back the day after")
	check(NationalDuty.end_before(_world, span.y).is_empty(), "not before it ends")
	NationalDuty.end_before(_world, span.y + 1)
	check_false(NationalDuty.is_away(_world, athlete), "back the day after")
	check_false(club.team.unavailable.has(athlete), "and available to his club")
	check(club.team.court_players.has(athlete) or club.team.bench_players.has(athlete), "in the squad's six or on the bench")

func test_a_refusal_keeps_him_at_the_club() -> void:
	var pick := _club_starter()
	if not check(not pick.is_empty(), "a national-team player starts for a club"):
		return
	var athlete: AthleteData = pick["athlete"]
	# He declined: the squad called up is without him.
	var national: TeamData = _world.national_team_by_nation[pick["nation"]]
	national.match_players.erase(athlete)
	var qualifier := InternationalCircuit.competition_in(2028, "olympic_qualifier_CEV")
	_loop._send_on_national_duty({"id": qualifier["id"], "year": 2028, "entrants": [pick["nation"]]}, qualifier)
	check_false(NationalDuty.is_away(_world, athlete), "who declined isn't away")
	check((pick["club"] as ClubData).team.court_players.has(athlete), "and still starts for his club")
	check(not _world.national_duty.is_empty(), "his team-mates who accepted are")

func test_every_club_can_field_six() -> void:
	var club: ClubData = _world.leagues_by_nation["ITA"][0].clubs[1]
	var nation: String = club.team.match_players[0].nationality_id
	# A national squad of the whole club (as if it had called up every one of them).
	var national: TeamData = _world.national_team_by_nation[nation]
	var before := national.match_players.duplicate()
	national.match_players.assign(club.team.match_players)
	var qualifier := InternationalCircuit.competition_in(2028, "olympic_qualifier_CEV")
	_loop._send_on_national_duty({"id": qualifier["id"], "year": 2028, "entrants": [nation]}, qualifier)
	var staying := club.team.match_players.filter(func(a: AthleteData) -> bool: return not club.team.unavailable.has(a))
	check_eq(staying.size(), 6, "six stay with the club")
	check_eq(staying, club.team.match_players.slice(club.team.match_players.size() - 6), "the latest called up stay")
	check_eq(club.team.court_players.size(), 6, "and play")
	national.match_players.assign(before)

func test_not_in_the_summer() -> void:
	var pick := _club_starter()
	if not check(not pick.is_empty(), "a national-team player starts for a club"):
		return
	var euro := InternationalCircuit.competition_in(2028, "continental_CEV")
	_loop._send_on_national_duty({"id": euro["id"], "year": 2028, "entrants": [pick["nation"]]}, euro)
	check(_world.national_duty.is_empty(), "September's championship is before the league starts: nobody misses a match")

## A club's starter who is in his nation's national squad: {"club", "athlete", "nation"}.
func _club_starter() -> Dictionary:
	for club in _world.clubs:
		if _loop.human_clubs.has(club.id):
			continue
		for athlete in club.team.court_players:
			var national: TeamData = _world.national_team_by_nation.get(athlete.nationality_id)
			if national != null and national.match_players.has(athlete):
				return {"club": club, "athlete": athlete, "nation": athlete.nationality_id}
	return {}

## The continental Olympic qualifiers are off by default (LA28 has none); these tests keep
## C5.2 and C5.4.1 working for a cycle that brings them back.
func after_each() -> void:
	InternationalCircuit.olympic_qualifiers = false
