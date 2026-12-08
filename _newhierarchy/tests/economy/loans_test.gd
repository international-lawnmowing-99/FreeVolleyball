extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E2 (decision 61): loans out, loans in, AI loan requests, AI clubs lending down, the
## option to buy, and the season's end bringing players home.

var _world: SimulationWorldState
var _loop: CareerLoop
var _club: ClubData

func before_each() -> void:
	_world = NewCareerScreen.make_world(77, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	_club = _world.leagues_by_nation["ITA"][0].clubs[1]
	_loop = CareerLoop.new()
	_loop.detailed_human_leagues = false
	_loop.start(_world, [_club.id], 2026, 77)

## A club's most promising player outside its best six, made 21 (the small test world's top
## clubs have few youngsters).
func _youngster(club: ClubData = null) -> AthleteData:
	club = club if club != null else _club
	var spare: Array = club.team.match_players.filter(func(a: AthleteData) -> bool:
		return not Economy.is_core(club, a))
	spare.sort_custom(func(a: AthleteData, b: AthleteData) -> bool:
		return a.potential > b.potential if a.potential != b.potential else a.athlete_id < b.athlete_id)
	var athlete: AthleteData = spare[0]
	athlete.birth_date = GameDate.from_ymd(2005, 3, 1)
	return athlete

func test_loaning_a_player_out_and_home_again() -> void:
	var athlete := _youngster()
	var wage := athlete.wage
	var contract := athlete.contract_until
	# The best chance of a taker: a modest fee and an option to buy.
	var option := snappedf(Economy.value(athlete, 2026) * 1.5, 1000.0)
	var fee := Loans.fee_for(athlete, 2026, true)
	var keen := Loans.interested(_world, _club, athlete, fee, option, 2026, [_club.id])
	if not check(not keen.is_empty(), "some club would take a youngster on loan with an option to buy"):
		return
	var places := Loans.squad_places(_world, _club)
	var balance := _club.balance
	check_eq(_loop.submit({"type": "loan_out", "club": _club.id, "athlete": athlete.athlete_id, "fee": fee, "option": option}), "",
		"loaned out")
	var borrower := Economy.club_of(_world, athlete)
	check(borrower != _club and borrower == keen[0], "to the most reputable taker")
	check_eq(_club.balance, balance + fee, "the fee comes in")
	check_eq(Loans.squad_places(_world, _club), places, "his place waits for him")
	check_eq(athlete.wage, wage, "on the same wage, now on the borrower's bill")
	check(Economy.wage_bill(borrower) >= wage, "which the borrower pays")
	check(_loop.submit({"type": "release", "club": borrower.id, "athlete": athlete.athlete_id}) != "", "not the borrower's to release")
	check(Economy.release(_world, borrower, athlete, 2026) != "", "even for an AI club")
	check(_loop.submit({"type": "loan_out", "club": _club.id, "athlete": athlete.athlete_id, "fee": fee}) != "", "a loan at a time")
	# Saved and loaded with the world.
	var restored := WorldSave.restore(WorldSave.create(_world))
	check_eq(restored.loans.size(), _world.loans.size(), "the loans are saved")
	# The season's end: unless the borrower takes up the option, he comes home.
	borrower.balance = 0.0
	var ended := Loans.end_season(_world, 2026, [_club.id])
	check_eq((ended["returned"] as Array).size(), 1, "the loan ends")
	check(_club.team.match_players.has(athlete), "and he is back")
	check_eq(athlete.contract_until, contract, "on his old contract")
	check(_world.loans.is_empty(), "nothing left on loan")

func test_borrowing_a_player_needs_a_young_spare_or_a_fair_option() -> void:
	var parent: ClubData = _world.leagues_by_nation["ITA"][0].clubs[0]
	_club.balance = 50000000.0
	Economy.make_room(_world, _club, 2026)
	var best: Array = parent.team.match_players.duplicate()
	best.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
	var star: AthleteData = best[0]
	var fee := Loans.fee_for(star, 2026)
	var command := {"type": "loan_in", "club": _club.id, "athlete": star.athlete_id, "fee": fee, "option": 0.0}
	check(_loop.submit(command).contains("option to buy"), "a parent won't lend a star without an option")
	command["option"] = Loans.asking_price(parent, star, 2026)
	command["fee"] = fee * Loans.OPTION_FEE_DISCOUNT - 1000.0
	check(_loop.submit(command).contains("loan fee"), "nor for less than the fee")
	command["fee"] = fee * Loans.OPTION_FEE_DISCOUNT
	var problem := _loop.submit(command)
	if problem.contains("wage budget"):
		_club.budget *= 4.0
		problem = _loop.submit(command)
	check_eq(problem, "", "a fair option to buy changes its mind")
	check(_club.team.match_players.has(star), "he joins on loan")
	var balance := _club.balance
	check_eq(_loop.submit({"type": "exercise_option", "club": _club.id, "athlete": star.athlete_id}), "", "the option taken up")
	check_eq(_club.balance, balance - float(command["option"]), "at its price")
	check(_world.loans.is_empty(), "and he is the club's own")
	check(star.contract_until >= 2027, "on a contract that runs on")

func test_ai_clubs_ask_to_borrow_and_lend_down() -> void:
	_youngster()
	for club in _world.leagues_by_nation["ITA"][0].clubs.slice(0, 4):
		if club != _club:
			_youngster(club)
	var requests: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	for seed_value in range(1, 40):
		rng.seed = seed_value
		requests = Loans.ai_requests(_world, _club, 2026, [_club.id], rng)
		if not requests.is_empty():
			break
	if check(not requests.is_empty(), "some club asks to borrow within 40 tries"):
		for request in requests:
			var athlete := _loop.find_athlete(str(request["athlete"]))
			check(_club.team.match_players.has(athlete) and not Economy.is_core(_club, athlete), "a spare player of the club's")
			check(athlete.age_on(GameDate.from_ymd(2026, 7, 1)) <= Loans.LOAN_AGE, "and a young one")
	# Through the career: a request arrives as a bid of kind "loan" and can be accepted.
	var closes := GameDate.from_ymd(2026, 9, 30)
	var loan_requests: Array = []
	for _try in range(40):
		CareerTransfers.raise_bids(_loop, _club.nation_id, closes)
		loan_requests = _loop.bids_for(_club.id).filter(func(b: Dictionary) -> bool: return b.get("kind", "") == "loan")
		if not loan_requests.is_empty():
			break
	if check(not loan_requests.is_empty(), "loan requests arrive in the career"):
		var request: Dictionary = loan_requests[0]
		var athlete := _loop.find_athlete(str(request["athlete"]))
		check_eq(_loop.submit({"type": "accept_bid", "bid": request["id"]}), "", "accepted")
		check_eq(Loans.loan_of(_world, athlete.athlete_id).get("borrower", ""), request["buyer"], "and he goes on loan")
	# AI clubs lend their youngsters down at the season's start.
	var made: Array = []
	for seed_value in range(1, 10):
		rng.seed = seed_value
		made = Loans.ai_loans(_world, 2027, [_club.id], rng)
		if not made.is_empty():
			break
	if check(not made.is_empty(), "AI clubs lend youngsters"):
		for loan in made:
			var parent := Loans._club(_world, str(loan["parent"]))
			var borrower := Loans._club(_world, str(loan["borrower"]))
			check(parent.id != _club.id and borrower.id != _club.id, "between AI clubs")
			check(borrower.reputation <= parent.reputation, "down, not up")
			check(borrower.team.match_players.any(func(a: AthleteData) -> bool: return a.athlete_id == loan["athlete"]), "to play there")
		var athletes := {}
		for loan in _world.loans:
			check_false(athletes.has(loan["athlete"]), "never lent on again")
			athletes[loan["athlete"]] = true

## AI clubs offer the human club their spare youngsters on loan, as bids of kind "loan_offer";
## accepting one needs room in the squad.
func test_ai_clubs_offer_their_youngsters() -> void:
	for club in _world.leagues_by_nation["ITA"][0].clubs:
		if club != _club:
			_youngster(club)
	# Weaken the human club so other clubs' youngsters would start for it.
	for athlete in _club.team.court_players:
		athlete.spike *= 0.6
		athlete.serve *= 0.6
		athlete.block *= 0.6
	var rng := RandomNumberGenerator.new()
	var offers: Array[Dictionary] = []
	for seed_value in range(1, 40):
		rng.seed = seed_value
		offers = Loans.ai_offers(_world, _club, 2026, [_club.id], rng)
		if not offers.is_empty():
			break
	if not check(not offers.is_empty(), "some club offers a youngster within 40 tries"):
		return
	var offered := _loop.find_athlete(str(offers[0]["athlete"]))
	check(offered.overall() >= _club.team.court_players.map(func(a: AthleteData) -> float: return a.overall()).min(),
		"one who would start")
	var closes := GameDate.from_ymd(2026, 9, 30)
	var loan_offers: Array = []
	for _try in range(40):
		CareerTransfers.raise_bids(_loop, _club.nation_id, closes)
		loan_offers = _loop.bids_for(_club.id).filter(func(b: Dictionary) -> bool: return b.get("kind", "") == "loan_offer")
		if not loan_offers.is_empty():
			break
	if not check(not loan_offers.is_empty(), "offers arrive in the career"):
		return
	var offer: Dictionary = loan_offers[0]
	var athlete := _loop.find_athlete(str(offer["athlete"]))
	_club.balance = 50000000.0
	_club.budget *= 4.0
	var problem := _loop.submit({"type": "accept_bid", "bid": offer["id"]})
	if problem.contains("squad is full"):
		check(_loop.bids_for(_club.id).has(offer), "a full squad keeps the offer to make room for it")
		var spare: AthleteData = _club.team.match_players.filter(func(a: AthleteData) -> bool: return not Economy.is_core(_club, a))[0]
		check_eq(_loop.submit({"type": "release", "club": _club.id, "athlete": spare.athlete_id}), "", "room made")
		problem = _loop.submit({"type": "accept_bid", "bid": offer["id"]})
	check_eq(problem, "", "accepted")
	check(_club.team.match_players.has(athlete), "he joins on loan")
	check_eq(Loans.loan_of(_world, athlete.athlete_id).get("borrower", ""), _club.id, "a loan into the club")
