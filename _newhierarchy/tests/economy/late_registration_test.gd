extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E2: Italy's late registrations. An Italian signed after the Volley Mercato (15 July) plays
## only from the league's fourth round: in the squad and paid, but out of every lineup until
## then; a foreign player new to the league plays at once.

func test_a_late_italian_signing_waits_for_round_four() -> void:
	var world := NewCareerScreen.make_world(8, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	var club: ClubData = world.leagues_by_nation["ITA"][0].clubs[2]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [club.id], 2026, 8)
	loop.calendar.today = GameDate.from_ymd(2026, 7, 20)
	club.balance = 50000000.0
	club.budget *= 4.0
	var spare: AthleteData = club.team.match_players.filter(func(a: AthleteData) -> bool: return not Economy.is_core(club, a))[0]
	check_eq(loop.submit({"type": "release", "club": club.id, "athlete": spare.athlete_id}), "", "room made")
	# The best Italian at another Italian club the club can buy.
	var seller: ClubData = world.leagues_by_nation["ITA"][0].clubs[5]
	var target: AthleteData = null
	for athlete in seller.team.match_players:
		if athlete.nationality_id == "ITA" and (target == null or athlete.overall() > target.overall()):
			target = athlete
	if not check(target != null, "an Italian to buy"):
		return
	var problem := loop.submit({"type": "buy", "club": club.id, "athlete": target.athlete_id,
		"fee": Economy.value(target, 2026) * 2.0, "wage": Economy.wage_demand(target, 2026) * 1.2, "seasons": 2})
	if not check_eq(problem, "", "bought after the Mercato"):
		return
	check(club.team.match_players.has(target), "in the squad")
	check(Registrations.waiting(world, target), "registered late")
	check_false(club.team.court_players.has(target) or club.team.bench_players.has(target), "out of the lineup and the bench")
	check(loop.inbox.any(func(item: Dictionary) -> bool: return str(item["text"]).contains("plays from round 4")), "and it's news")
	var six: Array = club.team.court_players.map(func(a: AthleteData) -> String: return a.athlete_id)
	six[0] = target.athlete_id
	check(loop.submit({"type": "lineup", "club": club.id, "six": six}).contains("registered late"), "he can't be picked")
	# Kept through a save.
	var restored := WorldSave.restore(WorldSave.create(world))
	var restored_club: ClubData = restored.clubs.filter(func(c: ClubData) -> bool: return c.id == club.id)[0]
	check(restored_club.team.unavailable.keys().any(func(a: AthleteData) -> bool: return a.athlete_id == target.athlete_id),
		"still waiting after a load")
	# The league's rounds: nothing changes before the fourth.
	var league := Economy.league_of(world, club)
	check_false(Registrations.release(world, league.id, 0, 3), "round 3: still waiting")
	check(Registrations.release(world, league.id, 0, 4), "round 4: he plays")
	check_false(Registrations.waiting(world, target), "registered")
	check(club.team.court_players.has(target) or club.team.bench_players.has(target), "and in the match squad")

func test_in_the_mercato_or_new_to_the_league_he_plays_at_once() -> void:
	var world := NewCareerScreen.make_world(9, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	var club: ClubData = world.leagues_by_nation["ITA"][0].clubs[2]
	var italian := AthleteData.new()
	italian.athlete_id = "test-it"
	italian.nationality_id = "ITA"
	var foreign := AthleteData.new()
	foreign.athlete_id = "test-fr"
	foreign.nationality_id = "FRA"
	club.team.match_players.append(italian)
	club.team.match_players.append(foreign)
	check_eq(Registrations.register(world, club, italian, "", GameDate.from_ymd(2026, 7, 10)), 0, "in the Mercato: at once")
	check_eq(Registrations.register(world, club, foreign, "FRA", GameDate.from_ymd(2026, 8, 10)), 0, "a foreigner new to the league: at once")
	check_eq(Registrations.register(world, club, foreign, "ITA", GameDate.from_ymd(2026, 8, 10)), 4, "one from the league: round 4")
	check_eq(Registrations.register(world, club, italian, "", GameDate.from_ymd(2026, 8, 10)), 4, "an Italian: round 4")
	Registrations.forget(world, italian)
	check_false(Registrations.waiting(world, italian), "a player who leaves drops his registration")

## Italy's one extra registration until 20 March: one signing, then the window is closed to
## the club; the AI market doesn't run in it.
func test_one_extra_registration_until_march_twenty() -> void:
	var world := NewCareerScreen.make_world(10, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	var club: ClubData = world.leagues_by_nation["ITA"][0].clubs[2]
	var day := GameDate.from_ymd(2027, 3, 5)
	check_eq(Registrations.limit_problem(world, club, day), "", "the first signing is allowed")
	var athlete := AthleteData.new()
	athlete.athlete_id = "test-x"
	athlete.nationality_id = "BRA"
	Registrations.register(world, club, athlete, "", day)
	check(Registrations.limit_problem(world, club, day).contains("allows 1 signing"), "a second isn't")
	check_eq(Registrations.limit_problem(world, club, GameDate.from_ymd(2027, 2, 10)), "", "the winter window has no limit")
	check(CareerTransfers.limited_window(Economy.league_of(world, club).transfer_windows, GameDate.from_ymd(2027, 2, 28)), "no AI market in it")
