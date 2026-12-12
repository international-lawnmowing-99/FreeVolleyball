extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E3 (b, e): stadiums, gate takings, overheads and upgrades.

var _world: SimulationWorldState
var _home: ClubData
var _away: ClubData
## A Wednesday and a Saturday.
var _wednesday := GameDate.from_ymd(2026, 11, 4)
var _saturday := GameDate.from_ymd(2026, 11, 7)

func before_each() -> void:
	_world = NewCareerScreen.make_world(77, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.1)
	Stadium.ensure(_world)
	var league: LeagueData = _world.leagues_by_nation["ITA"][0]
	_home = league.clubs[3]
	_away = league.clubs[4]

func test_capacities_come_from_size_and_wealth() -> void:
	for club in _world.clubs:
		check(club.stadium_capacity > 0, "%s has a stadium" % club.name)
	var league: LeagueData = _world.leagues_by_nation["ITA"][0]
	check(league.clubs[0].stadium_capacity >= _world.leagues_by_nation["ITA"].back().clubs[0].stadium_capacity,
		"the top league's best club has at least the bottom league's seats")
	check_eq(Stadium.capacity_for(_world, _home), _home.stadium_capacity, "the same world gives the same stadium")

func test_form_stars_and_finals_fill_seats() -> void:
	check_eq(GameDate.weekday(_wednesday), 2, "a Wednesday")
	var crowd := func(day: int, final: bool) -> int: return int(Stadium.gate(_world, _home, _away, day, final)["attendance"])
	_home.form = [0, 0, 0, 0, 0]
	var losing: int = crowd.call(_wednesday, false)
	_home.form = [1, 1, 1, 1, 1]
	var winning: int = crowd.call(_wednesday, false)
	check(winning > losing, "a winning side draws more (%d against %d)" % [winning, losing])
	check(crowd.call(_saturday, false) > winning, "and more at the weekend")
	_home.form = [0, 0, 0, 0, 0]
	check(crowd.call(_wednesday, true) > losing, "a final draws more")
	var before := Stadium.stars(_home)
	for athlete in _home.team.match_players.slice(0, 3):
		for field in ["serve", "reception", "set", "spike", "block"]:
			athlete.set_indexed(NodePath(field), 95.0)
		athlete.game_read = 0.95
	check(Stadium.stars(_home) > before, "the home side has more stars")
	check(crowd.call(_wednesday, false) > losing, "stars draw a crowd")
	var gate: Dictionary = Stadium.gate(_world, _home, _away, _wednesday, false)
	check_eq(float(gate["takings"]), int(gate["attendance"]) * Stadium.ticket_price(_world, _home), "seats sold times the price")
	var vatican: ClubData = _world.leagues_by_nation["VAT"][0].clubs[0]
	check(Stadium.ticket_price(_world, _home) != Stadium.ticket_price(_world, vatican) or \
		_world.nations.get_nation("ITA").gdp_per_capita == _world.nations.get_nation("VAT").gdp_per_capita, "the local economy sets the price")

func test_never_over_capacity() -> void:
	_home.form = [1, 1, 1, 1, 1]
	for athlete in _home.team.match_players + _away.team.match_players:
		for field in ["serve", "reception", "set", "spike", "block"]:
			athlete.set_indexed(NodePath(field), 99.0)
	var gate: Dictionary = Stadium.gate(_world, _home, _away, _saturday, true)
	check_eq(int(gate["attendance"]), _home.stadium_capacity, "a sell-out, not more")
	for club in _world.clubs:
		for day in [_wednesday, _saturday]:
			check(int(Stadium.gate(_world, club, _away, day, true)["attendance"]) <= club.stadium_capacity, "%s holds its crowd" % club.name)

func test_an_upgrade_costs_and_adds_seats() -> void:
	var seats := _home.stadium_capacity
	var cost := Stadium.upgrade_cost(_world, _home, 1000)
	check(cost > 0.0, "seats cost money")
	_home.balance = cost - 1.0
	check(Stadium.upgrade(_world, _home, 1000).contains("cost"), "not without the money")
	_home.balance = cost + 10.0
	check(Stadium.upgrade(_world, _home, 700) != "", "only in steps")
	check_eq(Stadium.upgrade(_world, _home, 1000), "", "bought")
	check_eq(_home.stadium_capacity, seats + 1000, "the seats are there")
	check(is_equal_approx(_home.balance, 10.0), "and paid for")
	check_eq(_home.ledger.back()["reason"], Ledger.UPGRADE, "through the ledger")
	check(Stadium.overheads(_world, _home) > 0.0, "and they cost upkeep")

func test_the_upgrade_is_a_command() -> void:
	var command := CareerCommands.upgrade_stadium(_home.id, 500)
	check_eq(CareerCommands.upgrade_stadium_from_dict(JSON.parse_string(JSON.stringify(command))), command, "a round trip")
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(_world, [_home.id], 2026, 3)
	var seats := _home.stadium_capacity
	Ledger.post(_home, Ledger.INCOME, Stadium.upgrade_cost(_world, _home, 500), "test")
	check_eq(loop.submit(command), "", "accepted")
	check_eq(_home.stadium_capacity, seats + 500, "built")
	check(loop.submit(CareerCommands.upgrade_stadium(_away.id, 500)) != "", "not for another manager's club")
