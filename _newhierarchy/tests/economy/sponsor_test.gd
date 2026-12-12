extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E3 (c): sponsors from W4b's injections, with a performance or composition clause.

var _world: SimulationWorldState

func before_each() -> void:
	_world = NewCareerScreen.make_world(77, RulesProfile.Gender.MEN, ["VAT", "ITA"] as Array[String], 0.1)
	Sponsors.ensure(_world)

func test_venus_packaging_is_the_default() -> void:
	for club in _world.clubs:
		check_eq(club.sponsor["name"], "Venus Packaging", "%s's sponsor" % club.name)
	var kinds := {}
	for club in _world.clubs:
		kinds[club.sponsor["clause"]["kind"]] = true
	check(kinds.has("finish") and kinds.has("home_players"), "both kinds of clause are dealt out")
	_world.sponsors.append({"name": "Elephant Haulage", "club": _world.clubs[0].id})
	check_eq(Sponsors.deal_for(_world, _world.clubs[0])["name"], "Elephant Haulage", "a sponsor named for a club takes it")

func test_a_clause_pays_only_when_met() -> void:
	var club: ClubData = _world.clubs[0]
	club.sponsor = {"name": "Venus Packaging", "clause": {"kind": "finish", "rank": 4}}
	var base := Sponsors.base(club)
	check(base > 0.0 and Sponsors.bonus(club) > 0.0, "the deal and its bonus are worth something")
	var paid := func(finish: Array) -> float:
		var before := club.balance
		Sponsors.settle(club, finish)
		return club.balance - before
	check_eq(paid.call([1, 5, 12]), base, "fifth: the deal only")
	check_eq(paid.call([1, 4, 12]), base + Sponsors.bonus(club), "fourth: the bonus too")
	club.sponsor = {"name": "Venus Packaging", "clause": {"kind": "home_players", "count": 3}}
	for athlete in club.team.match_players:
		athlete.nationality_id = "XXX"
	check_eq(paid.call([1, 1, 12]), base, "no home players: no bonus, even as champions")
	for athlete in club.team.match_players.slice(0, 3):
		athlete.nationality_id = club.nation_id
	check_eq(paid.call([1, 12, 12]), base + Sponsors.bonus(club), "three home players: the bonus, even last")
	check(club.ledger.any(func(e: Dictionary) -> bool: return e["reason"] == Ledger.SPONSOR_BONUS), "the bonus is its own entry")
