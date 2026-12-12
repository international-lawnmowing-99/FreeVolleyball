extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E3 (a, h): every change to a club's balance is a ledger entry with a reason; the ledger
## saves with the world; ten seasons don't bankrupt the world.

const SLOW_TESTS := ["test_ten_seasons_without_mass_bankruptcy"]
## The share of clubs that may be in debt after any season (a first guess at "plausible").
const MAX_DEBT_SHARE := 0.1

var _world: SimulationWorldState
var _loop: CareerLoop
var _club: ClubData

func before_each() -> void:
	_world = NewCareerScreen.make_world(77, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	_club = _world.leagues_by_nation["ITA"][0].clubs[1]
	_loop = CareerLoop.new()
	_loop.detailed_human_leagues = false
	_loop.start(_world, [_club.id], 2026, 77)

func test_the_entries_add_up_to_the_balance() -> void:
	for _i in range(6):
		_loop.continue_to_next_stop()
	check(_world.clubs.any(func(c: ClubData) -> bool: return Ledger.totals(c).has(Ledger.GATE)), "home matches took gate money")
	# A release, a purchase and the season's accounts, all through the ledger.
	var weakest: AthleteData = Economy._weakest(_club, _world)
	check_eq(_loop.submit({"type": "release", "club": _club.id, "athlete": weakest.athlete_id}), "", "released")
	var seller: ClubData = _world.leagues_by_nation["ITA"][0].clubs[5]
	var target: AthleteData = seller.team.match_players.back()
	_club.budget = 100000000.0
	Ledger.post(_club, Ledger.INCOME, 50000000.0, "test")
	Economy.buy(_world, _club, target, Economy.asking_price(seller, target, 2026), Economy.wage_demand(target, 2026), 1, 2026)
	check(Ledger.totals(seller).has(Ledger.FEE_IN), "the seller's fee is written down")
	for club in _world.clubs:
		Economy.settle_accounts(_world, club, [club.tier, 1, 12])
	for club in _world.clubs:
		check(is_equal_approx(Ledger.reckoned(club), club.balance), "%s: the opening balance and entries make %f, not %f" % [
			club.name, Ledger.reckoned(club), club.balance])
		for entry in club.ledger:
			check(Ledger.NAMES.has(entry["reason"]), "%s is a known reason" % entry["reason"])
	var hosts := _world.clubs.filter(func(c: ClubData) -> bool: return Ledger.totals(c).has(Ledger.GATE))
	check(CareerHub.ledger_text(hosts[0]).contains("gate takings") and CareerHub.ledger_text(hosts[0]).contains("Venus Packaging"),
		"the hub shows the season by reason, and the sponsor")
	var closing := _club.balance
	Ledger.begin_season(_club, 2027)
	check_eq(_club.ledger_opening, closing, "the next season opens where the last closed (decision 89: no interest)")
	check(_club.ledger.is_empty() and _club.ledger_history.back()["closing"] == closing, "the old season is kept as a summary")

func test_the_ledger_and_stadium_save_and_load() -> void:
	_loop.continue_to_next_stop()
	Ledger.post(_club, Ledger.UPGRADE, -1000.0, "test")
	_club.form = [1, 0, 1]
	var loaded := WorldSave.restore(WorldSave.create(_world))
	var twin: ClubData = loaded.clubs.filter(func(c: ClubData) -> bool: return c.id == _club.id)[0]
	check_eq(twin.stadium_capacity, _club.stadium_capacity, "the stadium")
	check_eq(twin.sponsor, _club.sponsor, "the sponsor")
	check_eq(twin.form, _club.form, "the form")
	check_eq(twin.ledger, _club.ledger, "the entries")
	check_eq(twin.ledger_opening, _club.ledger_opening, "the opening balance")
	check_eq(twin.ledger_year, _club.ledger_year, "the ledger's season")
	check(is_equal_approx(Ledger.reckoned(twin), twin.balance), "and they still add up")

func test_ten_seasons_without_mass_bankruptcy() -> void:
	var world := NewCareerScreen.make_world(5, RulesProfile.Gender.MEN, ["ITA", "POL", "VAT"] as Array[String], 0.3)
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [], 2026, 5)
	var year := loop.season_year
	var worst := 0.0
	while loop.season_year < year + 10:
		var before := loop.season_year
		loop.continue_to_next_stop()
		if loop.season_year == before:
			continue
		var in_debt := world.clubs.filter(func(c: ClubData) -> bool: return c.balance < 0.0).size()
		worst = maxf(worst, float(in_debt) / world.clubs.size())
		for club in world.clubs:
			if not is_equal_approx(Ledger.reckoned(club), club.balance) and absf(Ledger.reckoned(club) - club.balance) > 1.0:
				check(false, "%s's ledger doesn't add up after %d" % [club.name, before])
	var ratios: Array = world.clubs.map(func(c: ClubData) -> float: return c.balance / maxf(c.budget, 1.0))
	ratios.sort()
	var median: float = ratios[ratios.size() / 2]
	check(worst <= MAX_DEBT_SHARE, "at most %d%% of clubs in debt after any season (worst %.0f%%)" % [MAX_DEBT_SHARE * 100, worst * 100])
	check(median > 0.0, "the median club still has money after ten seasons (%.1f budgets)" % median)
