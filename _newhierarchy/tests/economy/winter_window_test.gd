extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E2: AI clubs buy in the winter windows too, only in leagues whose window opens and from
## clubs whose window is open; players on loan stay where they are and squads keep a place
## for their loaned-out players.

func test_ai_clubs_buy_in_the_winter_window() -> void:
	var world := NewCareerScreen.make_world(12, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	var human: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [human.id], 2026, 12)
	var events: Array = loop.calendar.pending_of("ai_winter_window")
	if not check(not events.is_empty(), "winter windows are on the calendar"):
		return
	var italy := events.filter(func(e: Dictionary) -> bool: return (e["data"]["nations"] as Array).has("ITA"))
	if not check(not italy.is_empty(), "Italy's among them"):
		return
	check(int(italy[0]["day"]) >= GameDate.from_ymd(2027, 1, 1), "in the new year")
	# A loan in force when the window opens.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var loans := Loans.ai_loans(world, 2026, [human.id], rng)
	var loaned := {}
	for loan in loans:
		loaned[loan["athlete"]] = loan["borrower"]
	# Make every Italian club keen, so the market moves.
	for club in world.clubs:
		club.balance += 5000000.0
		club.budget *= 3.0
	loop.calendar.today = int(italy[0]["day"])
	var moves: Array = []
	for _try in range(5):
		moves = Economy.ai_transfers(world, 2026, [human.id], rng, {"ITA": true}, {"ITA": true}, 1.0)
		if not moves.is_empty():
			break
	if not check(not moves.is_empty(), "Italian clubs buy in the winter"):
		return
	var squad_size := world.generation_settings.squad_size
	for move in moves:
		check_eq((move["to"] as ClubData).nation_id, "ITA", "only the window's league buys")
		check_eq((move["from"] as ClubData).nation_id, "ITA", "from clubs whose window is open")
		check_false(loaned.has((move["athlete"] as AthleteData).athlete_id), "a player on loan isn't sold")
	for athlete_id in loaned:
		check_eq(Loans.loan_of(world, athlete_id).get("borrower", ""), loaned[athlete_id], "loans stand")
	for club in world.clubs:
		check(Loans.squad_places(world, club) <= squad_size + 1, "%s keeps room for its loans" % club.name)
	# The career's handler runs the same market and throws away what was played ahead.
	# (When it moves anyone; a window where nobody buys keeps them.)
	var cleared := false
	for _try in range(10):
		loop.season.presimulated["x"] = []
		CareerTransfers.on_ai_winter_window(loop, italy[0])
		if not loop.season.presimulated.has("x"):
			cleared = true
			break
	check(cleared, "played-ahead results go when the squads change")
