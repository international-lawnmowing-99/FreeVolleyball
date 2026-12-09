extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E1–E3, first version: wages, contracts, signings, transfers, releases and the season's
## accounts.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_the_season_end_pays_wages_and_ends_contracts"]

var _world: SimulationWorldState
var _loop: CareerLoop
var _club: ClubData

func before_each() -> void:
	_world = NewCareerScreen.make_world(77, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	_club = _world.leagues_by_nation["ITA"][0].clubs[1]
	_loop = CareerLoop.new()
	_loop.detailed_human_leagues = false
	_loop.start(_world, [_club.id], 2026, 77)

func test_everyone_starts_on_a_contract_the_club_can_afford() -> void:
	for club in _world.clubs:
		check(club.balance > 0.0, "%s has money in the bank" % club.name)
		for athlete in club.team.match_players:
			check(athlete.wage > 0.0 and athlete.contract_until >= 2026, "%s is on a contract" % athlete.last_name)
	var bills: Array = _world.clubs.map(func(c: ClubData) -> float: return Economy.wage_bill(c) / c.budget)
	bills.sort()
	var median: float = bills[bills.size() / 2]
	check(median > 0.4 and median < 1.0, "the median club spends a sensible share of its budget on wages (%.2f)" % median)
	for athlete in _world.free_agent_players:
		check_eq(athlete.contract_until, 0, "free agents have no contract")

func test_better_players_ask_for_more() -> void:
	var a := AthleteData.new()
	a.birth_date = GameDate.from_ymd(2000, 1, 1)
	var b := AthleteData.new()
	b.birth_date = GameDate.from_ymd(2000, 1, 1)
	for field in ["serve", "reception", "set", "spike", "block", "game_read"]:
		a.set_indexed(NodePath(field), 50.0 if field != "game_read" else 0.5)
		b.set_indexed(NodePath(field), 70.0 if field != "game_read" else 0.7)
	check(Economy.wage_demand(b, 2026) > Economy.wage_demand(a, 2026), "a better player wants more")

func test_signing_a_free_agent() -> void:
	_make_room()
	var target := _best_free_agent()
	var demand := Economy.wage_demand(target, 2026)
	check(_loop.submit(_command("sign", target, demand - 1000.0)).contains("wants at least"), "not for less than they ask")
	check_eq(_loop.submit(_command("sign", target, demand)), "", "signed at their demand")
	check(_club.team.match_players.has(target), "in the squad")
	check_false(_world.free_agent_players.has(target), "no longer a free agent")
	check_eq(target.contract_until, 2027, "for two seasons")

func test_buying_a_player_costs_a_fee() -> void:
	_make_room()
	_club.balance = 50000000.0
	var seller: ClubData = _world.leagues_by_nation["ITA"][0].clubs[3]
	var players := seller.team.match_players.duplicate()
	players.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() < b.overall())
	var target: AthleteData = players[0]
	var value := Economy.value(target, 2026)
	var before := seller.balance
	var command := _command("buy", target, Economy.wage_demand(target, 2026))
	command["fee"] = value - 1000.0
	check(_loop.submit(command).contains("want"), "not below their value")
	command["fee"] = value
	_club.budget = 100000000.0
	check_eq(_loop.submit(command), "", "bought at their value")
	check(_club.team.match_players.has(target) and not seller.team.match_players.has(target), "moved clubs")
	check(is_equal_approx(seller.balance, before + value), "the seller is paid")

func test_releasing_a_player() -> void:
	var target: AthleteData = _club.team.match_players[0]
	var before := _club.balance
	check_eq(_loop.submit({"type": "release", "club": _club.id, "athlete": target.athlete_id}), "", "released")
	check(_world.free_agent_players.has(target), "a free agent now")
	check(_club.balance < before, "it cost something")

func test_the_season_end_pays_wages_and_ends_contracts() -> void:
	var ending: Array = _club.team.match_players.filter(func(a: AthleteData) -> bool: return a.contract_until <= 2026)
	var renewed: AthleteData = null
	if not ending.is_empty():
		renewed = ending[0]
		_club.budget = 100000000.0
		check_eq(_loop.submit({"type": "renew", "club": _club.id, "athlete": renewed.athlete_id,
			"wage": Economy.wage_demand(renewed, 2026), "seasons": 2}), "", "renewed")
	var year := _loop.season_year
	while _loop.season_year == year:
		_loop.continue_to_next_stop()
	check(_loop.inbox.any(func(n: Dictionary) -> bool: return str(n["text"]).begins_with("Season accounts")), "the accounts are in the news")
	check(_loop.inbox.any(func(n: Dictionary) -> bool: return n["kind"] == "contracts") or ending.size() <= 1,
		"with a reminder about ending contracts first")
	# (unless the athletes' year retired them, which the random draws may do at any age)
	if renewed != null and not _world.retired_players.has(renewed):
		check(_club.team.match_players.has(renewed), "a renewed player stays")
	for athlete in ending.slice(1):
		check_false(_club.team.match_players.has(athlete), "%s's contract ran out" % athlete.last_name)
	check(_club.team.match_players.size() >= Economy.MIN_SQUAD, "the squad is still playable")
	for club in _world.clubs:
		check(club.team.match_players.size() >= 6, "%s can field a team" % club.name)

func _best_free_agent() -> AthleteData:
	var free := _world.free_agent_players.duplicate()
	free.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return Economy.wage_demand(a, 2026) < Economy.wage_demand(b, 2026))
	return free[0]

func _make_room() -> void:
	while _club.team.match_players.size() > 10:
		Economy.release(_world, _club, _club.team.match_players.back(), 2026)

func _command(type: String, athlete: AthleteData, wage: float) -> Dictionary:
	return {"type": type, "club": _club.id, "athlete": athlete.athlete_id, "wage": wage, "seasons": 2}

## E2: the AI clubs' summer market moves players up to better clubs, for a fee, and never
## touches the human club.
func test_ai_clubs_buy_from_weaker_clubs_in_the_summer() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	Economy.season_end(_world, 2026, {}, [_club.id], rng)
	var before := {}
	var money_before := 0.0
	for club in _world.clubs:
		before[club.id] = [club.balance, club.team.match_players.duplicate()]
		money_before += club.balance
	var transfers := Economy.ai_transfers(_world, 2027, [_club.id], rng)
	# Three on this seed since E5's preferences steer which players each buyer takes.
	check(transfers.size() >= 3, "a few transfers (%d)" % transfers.size())
	var squad_size: int = _world.generation_settings.squad_size
	for move in transfers:
		var athlete: AthleteData = move["athlete"]
		var from: ClubData = move["from"]
		var to: ClubData = move["to"]
		check(to.team.match_players.has(athlete) and not from.team.match_players.has(athlete), "%s moved" % athlete.last_name)
		check(to.reputation > from.reputation - Economy.AI_REPUTATION_SLACK - 0.0001, "to a club no smaller")
		check(from.id != _club.id and to.id != _club.id, "never the human club")
		check(float(move["fee"]) > 0.0, "for a fee")
		check(to.team.match_players.size() <= squad_size, "the buyer's squad isn't over the limit")
		check(from.team.match_players.size() >= Economy.MIN_SQUAD, "the seller can still field a squad")
		check(athlete.contract_until >= 2027, "on a new contract")
	var money_after := 0.0
	for club in _world.clubs:
		money_after += club.balance
	check(money_after <= money_before + 1.0, "fees only move money between clubs (releases cost some)")
	check_eq(_club.team.match_players, before[_club.id][1], "the human club's squad is untouched")
	if transfers.size() > 1:
		check(float(transfers[0]["fee"]) >= float(transfers[1]["fee"]), "biggest fee first")

## E2 (decision 60): AI clubs bid for the human club's players, within their means, and the
## manager accepts or rejects as career commands.
func test_ai_clubs_bid_for_the_human_clubs_players() -> void:
	var bids: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	for seed_value in range(1, 40):
		rng.seed = seed_value
		bids = Economy.ai_bids(_world, _club, 2026, [_club.id], rng)
		if not bids.is_empty():
			break
	if not check(not bids.is_empty(), "some club bids within 40 tries"):
		return
	var athletes := {}
	var buyers := {}
	for bid in bids:
		var athlete := _loop.find_athlete(str(bid["athlete"]))
		check(_club.team.match_players.has(athlete), "for one of the club's players")
		check(not athletes.has(bid["athlete"]) and not buyers.has(bid["buyer"]), "each bid a different player and club")
		athletes[bid["athlete"]] = true
		buyers[bid["buyer"]] = true
		var asking := Economy.value(athlete, 2026) * (2.0 if Economy.is_core(_club, athlete) else 1.0)
		check(float(bid["fee"]) >= asking, "at least the asking price")
		var buyer: ClubData = _world.clubs.filter(func(c: ClubData) -> bool: return c.id == bid["buyer"])[0]
		check(float(bid["fee"]) <= buyer.balance, "and one the buyer can pay")
	check(_club.team.match_players.has(_loop.find_athlete(str(bids[0]["athlete"]))), "asking changes nothing")

func test_a_bid_the_buyer_cannot_pay_costs_it_nobody() -> void:
	var athlete: AthleteData = _club.team.match_players[0]
	var buyer: ClubData = _world.clubs.filter(func(c: ClubData) -> bool: return c != _club)[0]
	var before := [buyer.balance, buyer.budget, buyer.reputation]
	buyer.budget = 100000000.0
	buyer.reputation = 1.0
	buyer.balance = 0.0
	var squad: Array = buyer.team.match_players.duplicate()
	var bid := {"id": "bid-broke", "club": _club.id, "buyer": buyer.id, "athlete": athlete.athlete_id,
		"fee": Economy.asking_price(_club, athlete, _loop.season_year), "wage": Economy.wage_demand(athlete, _loop.season_year)}
	_loop.pending_bids.append(bid)
	check(CareerCommands._sell(_loop, bid, _club, athlete).contains("can't pay"), "the bid falls through")
	check(squad.all(func(a: AthleteData) -> bool: return buyer.team.match_players.has(a)), "nobody was released for it")
	check_eq(buyer.balance, 0.0, "or paid off")
	check(not _loop.pending_bids.has(bid), "and it is gone")
	buyer.balance = before[0]
	buyer.budget = before[1]
	buyer.reputation = before[2]

func test_a_bid_is_accepted_or_rejected() -> void:
	var closes := GameDate.from_ymd(2026, 9, 30)
	for _try in range(40):
		CareerTransfers.raise_bids(_loop, _club.nation_id, closes)
		if _loop.bids_for(_club.id).size() >= 1:
			break
	var bids := _loop.bids_for(_club.id)
	if not check(not bids.is_empty(), "bids arrive"):
		return
	check(_loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "bid"), "as news")
	var saved := CareerLoop.from_dict(_world, _loop.to_dict())
	check_eq(saved.pending_bids.size(), _loop.pending_bids.size(), "and in the save")
	var bid: Dictionary = bids[0]
	var athlete := _loop.find_athlete(str(bid["athlete"]))
	var balance := _club.balance
	check_eq(_loop.submit({"type": "accept_bid", "bid": bid["id"]}), "", "accepted")
	check(not _club.team.match_players.has(athlete), "the player leaves")
	check(Economy.club_of(_world, athlete).id == str(bid["buyer"]), "for the bidding club")
	check_eq(_club.balance, balance + float(bid["fee"]), "and the fee comes in")
	check(_loop.bids_for(_club.id).all(func(b: Dictionary) -> bool: return b["athlete"] != bid["athlete"]), "other bids for them lapse")
	check(_loop.submit({"type": "accept_bid", "bid": bid["id"]}) != "", "a bid is answered once")
	for other in _loop.bids_for(_club.id):
		check_eq(_loop.submit({"type": "reject_bid", "bid": other["id"]}), "", "a rejection")
	check(_loop.bids_for(_club.id).is_empty(), "leaves nothing waiting")
