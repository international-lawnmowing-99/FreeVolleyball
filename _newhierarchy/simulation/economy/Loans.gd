class_name Loans
extends RefCounted

## Loans (E2, decision 61), a first version with placeholder numbers to tune. As in real
## volleyball, a loan lasts at most the rest of one league season and mostly sends a young
## player down to a club where he plays: the borrowing club pays a fee and the whole wage
## while he is there (he sits in its squad, so its wage bill counts him); his contract stays
## with the parent club, which keeps a place in its squad for his return. There is no
## recall, and he may play against his parent club. A loan may carry an option to buy at a
## set price: a sweetener that makes the deal more attractive (the borrower pays more for
## the loan, and a parent lends players it otherwise wouldn't); the borrower may take it up
## at any time before the loan ends, and AI borrowers decide when it ends.
##
## Loans go every way: AI clubs ask to borrow the human club's youngsters (as bids, in
## CareerLoop), the human club loans players in or out (commands), and AI clubs lend their
## own youngsters down to each other at the season's start (ai_loans).
##
## The loans in force are plain data in `world.loans`, one per athlete:
## {"athlete", "parent", "borrower" (club ids), "fee", "option" (price, 0 for none),
## "season" (the season year whose end brings him back)}.

## A parent lends players this young or younger (on 1 July) without an option to buy.
const LOAN_AGE := 23
## The loan fee: this share of the player's transfer value for the season…
const LOAN_FEE_SHARE := 0.1
## …and this much more with an option to buy, which also makes an AI borrower take a
## prospect up to Economy.YOUTH_SLACK below its weakest starter, not only one who'd start.
const OPTION_FEE_BONUS := 0.5
## An option to buy at least this share of the player's asking price (Economy.value, twice it
## for a parent's best six) lets a parent lend a player outside the age limit or in its best
## six, for half the fee.
const OPTION_FAIR := 1.0
const OPTION_FEE_DISCOUNT := 0.5
## AI clubs: the chance that a club lends a youngster down at the season's start, how many
## it lends at most, the chance an AI loan request comes with an option to buy, and that
## option's price as a share of the player's value.
const AI_LOAN_CHANCE := 0.35
const AI_LOANS_PER_CLUB := 1
const AI_OPTION_CHANCE := 0.3
const AI_OPTION_PRICE := 1.2
## AI loan requests for a human club's players: the chance at each window check, and how
## many clubs ask at once.
const AI_REQUEST_CHANCE := 0.5
const AI_REQUESTS_AT_ONCE := 2
## AI loan offers to a human club: the chance at each window check, how many of the best
## candidates are considered (each with a coin toss) and how many offers come at once.
const AI_OFFER_CHANCE := 0.4
const AI_OFFER_LOOK := 6
const AI_OFFERS_AT_ONCE := 2

## The loan `athlete_id` is on, or {}.
static func loan_of(world: SimulationWorldState, athlete_id: String) -> Dictionary:
	for loan in world.loans:
		if loan["athlete"] == athlete_id:
			return loan
	return {}

static func on_loan(world: SimulationWorldState, athlete: AthleteData) -> bool:
	return not loan_of(world, athlete.athlete_id).is_empty()

## How many of a club's squad places are taken: its squad plus the players it has out on
## loan, who come back to it.
static func squad_places(world: SimulationWorldState, club: ClubData) -> int:
	var out := 0
	for loan in world.loans:
		if loan["parent"] == club.id:
			out += 1
	return club.team.match_players.size() + out

## The loans out of (`as_parent`) or into a club.
static func loans_of(world: SimulationWorldState, club_id: String, as_parent: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for loan in world.loans:
		if loan["parent" if as_parent else "borrower"] == club_id:
			out.append(loan)
	return out

## What a borrower pays for a season's loan of `athlete` (more with an option to buy).
static func fee_for(athlete: AthleteData, year: int, with_option: bool = false) -> float:
	var fee := Economy.value(athlete, year) * LOAN_FEE_SHARE * (1.0 + (OPTION_FEE_BONUS if with_option else 0.0))
	return snappedf(fee, 1000.0)

## What the parent asks to sell the player outright (Economy's asking price).
static func asking_price(parent: ClubData, athlete: AthleteData, year: int) -> float:
	return Economy.value(athlete, year) * (2.0 if Economy.is_core(parent, athlete) else 1.0)

## Whether an option at `option` is generous enough to change a parent's mind.
static func fair_option(parent: ClubData, athlete: AthleteData, option: float, year: int) -> bool:
	return option > 0.0 and option >= asking_price(parent, athlete, year) * OPTION_FAIR

## Why the parent `parent` won't lend `athlete` for `fee` with an option at `option` (0 for
## none), or "": it lends a young player outside its best six for the loan fee; with a fair
## option to buy it lends anyone for half of it. It never lends below MIN_SQUAD.
static func lend_problem(world: SimulationWorldState, parent: ClubData, athlete: AthleteData, fee: float, option: float, year: int) -> String:
	if parent.team.match_players.size() <= Economy.MIN_SQUAD:
		return "%s can't spare a player" % parent.name
	var fair := fair_option(parent, athlete, option, year)
	if not fair:
		if athlete.age_on(GameDate.from_ymd(year, 7, 1)) > LOAN_AGE:
			return "%s only lend players aged %d or under (unless you add an option to buy at %s or more)" % [
				parent.name, LOAN_AGE, Economy.money(asking_price(parent, athlete, year) * OPTION_FAIR)]
		if Economy.is_core(parent, athlete):
			return "%s won't lend one of their best six (unless you add an option to buy at %s or more)" % [
				parent.name, Economy.money(asking_price(parent, athlete, year) * OPTION_FAIR)]
	var asking := fee_for(athlete, year) * (OPTION_FEE_DISCOUNT if fair else 1.0)
	if fee < asking:
		return "%s want a loan fee of %s" % [parent.name, Economy.money(asking)]
	return ""

## Why `borrower` can't take `athlete` on loan for `fee`, or "": its squad needs room (its
## own players out on loan count; an AI club, `release_weakest`, makes room by releasing its
## weakest player, as for a bid), the wage budget and the league's foreign-player cap must
## allow him, and it must have the fee. Unlike a transfer, a player goes down on loan.
static func borrow_problem(world: SimulationWorldState, borrower: ClubData, athlete: AthleteData, fee: float, year: int,
		release_weakest: bool = false) -> String:
	if borrower.team.match_players.has(athlete):
		return "already in the squad"
	var squad_size := world.generation_settings.squad_size if world.generation_settings != null else 14
	var freed := 0.0
	if squad_places(world, borrower) >= squad_size:
		var worst := Economy._weakest(borrower, world) if release_weakest else null
		if worst == null or squad_places(world, borrower) > squad_size:
			return "%s's squad is full (%d, counting players out on loan)" % [borrower.name, squad_size]
		freed = worst.wage
	var wage := athlete.wage
	if wage > Economy.wage_room(borrower) + freed:
		return "not enough room in %s's wage budget for %s a year" % [borrower.name, Economy.money(wage)]
	var league := Economy.league_of(world, borrower)
	if league != null and league.foreign_player_cap > 0 and athlete.nationality_id != borrower.nation_id:
		var foreign := borrower.team.match_players.filter(func(a: AthleteData) -> bool: return a.nationality_id != borrower.nation_id).size()
		if foreign >= league.foreign_player_cap:
			return "the league allows %d foreign players" % league.foreign_player_cap
	if fee > borrower.balance:
		return "%s haven't the money (%s in the bank)" % [borrower.name, Economy.money(borrower.balance)]
	return ""

## Whether an AI borrower wants `athlete` for `fee`: he would start for it, or, with an
## option to buy, is a prospect close to its weakest starter; and the fee is at most what
## it would pay.
static func ai_wants(borrower: ClubData, athlete: AthleteData, fee: float, option: float, year: int) -> bool:
	var weakest := INF
	for starter in borrower.team.court_players:
		weakest = minf(weakest, starter.overall())
	if weakest == INF:
		return false
	var good_enough := athlete.overall() >= weakest or (option > 0.0 and athlete.overall() >= weakest - Economy.YOUTH_SLACK
		and athlete.potential > weakest)
	return good_enough and fee <= fee_for(athlete, year, option > 0.0) and fee <= borrower.balance * Economy.AI_FEE_SHARE

## The AI clubs that would take `athlete` on loan from `parent` for `fee` with an option at
## `option`, most reputable first.
static func interested(world: SimulationWorldState, parent: ClubData, athlete: AthleteData, fee: float, option: float,
		year: int, human_clubs: Array) -> Array[ClubData]:
	var out: Array[ClubData] = []
	for club in world.clubs:
		if club == parent or human_clubs.has(club.id):
			continue
		if ai_wants(club, athlete, fee, option, year) and borrow_problem(world, club, athlete, fee, year, true) == "":
			out.append(club)
	out.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	return out

## Moves `athlete` from `parent` to `borrower` on loan until the end of season `year`; the
## borrower pays `fee`. The callers have checked lend_problem and borrow_problem.
static func start(world: SimulationWorldState, parent: ClubData, borrower: ClubData, athlete: AthleteData, fee: float,
		option: float, year: int, release_weakest: bool = false) -> Dictionary:
	if release_weakest:
		Economy.make_room(world, borrower, year)
	parent.team.match_players.erase(athlete)
	parent.team.bench_players.erase(athlete)
	Registrations.forget(world, athlete)
	borrower.team.match_players.append(athlete)
	Ledger.transfer(borrower, parent, fee, "loan of %s" % athlete.last_name)
	var loan := {"athlete": athlete.athlete_id, "parent": parent.id, "borrower": borrower.id, "fee": fee,
		"option": snappedf(option, 1000.0), "season": year}
	world.loans.append(loan)
	for club in [parent, borrower]:
		if club.team.match_players.size() >= 6:
			club.team.select_starting_lineup()
	return loan

## The borrower takes up the option: it pays the price and the player is its own, his
## contract running at least another season. Returns "" or why not.
static func exercise(world: SimulationWorldState, athlete_id: String, year: int) -> String:
	var loan := loan_of(world, athlete_id)
	if loan.is_empty():
		return "not on loan"
	if float(loan["option"]) <= 0.0:
		return "this loan has no option to buy"
	var borrower := _club(world, str(loan["borrower"]))
	var parent := _club(world, str(loan["parent"]))
	var price := float(loan["option"])
	if price > borrower.balance:
		return "not enough money (%s in the bank)" % Economy.money(borrower.balance)
	Ledger.transfer(borrower, parent, price, "option on %s" % athlete_id)
	world.loans.erase(loan)
	var athlete := _athlete(borrower, athlete_id)
	if athlete != null:
		athlete.contract_until = maxi(athlete.contract_until, year + 1)
	return ""

## The season's end (call before Economy.season_end): every loan for season `year` ends.
## An AI borrower takes up an option to buy if the player is now in its best six and it can
## afford the price; everyone else goes back to the parent club. Returns
## {"bought": [loan, …], "returned": [loan, …]}.
static func end_season(world: SimulationWorldState, year: int, human_clubs: Array) -> Dictionary:
	var bought: Array = []
	var returned: Array = []
	for loan in world.loans.duplicate():
		if int(loan["season"]) > year:
			continue
		var borrower := _club(world, str(loan["borrower"]))
		var parent := _club(world, str(loan["parent"]))
		var athlete := _athlete(borrower, str(loan["athlete"]))
		if athlete == null or parent == null:
			world.loans.erase(loan)
			continue
		var price := float(loan["option"])
		if price > 0.0 and not human_clubs.has(borrower.id) and Economy.is_core(borrower, athlete) \
				and price <= borrower.balance * Economy.STAR_FEE_SHARE and exercise(world, athlete.athlete_id, year) == "":
			bought.append(loan)
			continue
		world.loans.erase(loan)
		borrower.team.match_players.erase(athlete)
		borrower.team.bench_players.erase(athlete)
		parent.team.match_players.append(athlete)
		returned.append(loan)
		for club in [parent, borrower]:
			if club.team.match_players.size() >= 6:
				club.team.select_starting_lineup()
	return {"bought": bought, "returned": returned}

## AI clubs lend youngsters down (call at the season's start, after the summer's transfers):
## with AI_LOAN_CHANCE, a club with players to spare lends its most promising young
## non-starter to a club where he would start. Returns the loans made.
static func ai_loans(world: SimulationWorldState, year: int, human_clubs: Array, rng: RandomNumberGenerator) -> Array:
	var made: Array = []
	var july := GameDate.from_ymd(year, 7, 1)
	var lenders: Array = world.clubs.filter(func(club: ClubData) -> bool: return not human_clubs.has(club.id))
	lenders.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	var borrowed := {}
	for parent: ClubData in lenders:
		if rng.randf() >= AI_LOAN_CHANCE or parent.team.match_players.size() <= Economy.MIN_SQUAD + 1:
			continue
		var young: Array = parent.team.match_players.filter(func(a: AthleteData) -> bool:
			return a.age_on(july) <= LOAN_AGE and not parent.team.court_players.has(a) and not Economy.is_core(parent, a) \
				and not on_loan(world, a))
		young.sort_custom(func(a: AthleteData, b: AthleteData) -> bool:
			return a.potential > b.potential if a.potential != b.potential else a.athlete_id < b.athlete_id)
		var lent := 0
		for athlete: AthleteData in young:
			if lent >= AI_LOANS_PER_CLUB:
				break
			var fee := fee_for(athlete, year)
			var keen: Array = []
			for club: ClubData in world.clubs:
				if club == parent or human_clubs.has(club.id) or borrowed.has(club.id) or club.reputation > parent.reputation:
					continue
				if ai_wants(club, athlete, fee, 0.0, year) and borrow_problem(world, club, athlete, fee, year, true) == "":
					keen.append(club)
			if keen.is_empty():
				continue
			var borrower: ClubData = keen[rng.randi_range(0, keen.size() - 1)]
			borrowed[borrower.id] = true
			made.append(start(world, parent, borrower, athlete, fee, 0.0, year, true))
			lent += 1
	return made

## AI clubs ask to borrow a human club's youngsters (the CareerLoop raises them with the
## bids): {"borrower", "athlete", "fee", "option"} for young players outside its best six
## whom a club would start; some come with an option to buy as a sweetener.
static func ai_requests(world: SimulationWorldState, club: ClubData, year: int, human_clubs: Array,
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var requests: Array[Dictionary] = []
	if rng.randf() >= AI_REQUEST_CHANCE or club.team.match_players.size() <= Economy.MIN_SQUAD:
		return requests
	var july := GameDate.from_ymd(year, 7, 1)
	var young: Array = club.team.match_players.filter(func(a: AthleteData) -> bool:
		return a.age_on(july) <= LOAN_AGE and not Economy.is_core(club, a) and not on_loan(world, a))
	young.sort_custom(func(a: AthleteData, b: AthleteData) -> bool:
		return a.potential > b.potential if a.potential != b.potential else a.athlete_id < b.athlete_id)
	var used := {}
	for athlete: AthleteData in young:
		if requests.size() >= AI_REQUESTS_AT_ONCE:
			break
		var option := 0.0
		if rng.randf() < AI_OPTION_CHANCE:
			option = snappedf(Economy.value(athlete, year) * AI_OPTION_PRICE, 1000.0)
		var fee := fee_for(athlete, year, option > 0.0)
		var keen: Array = interested(world, club, athlete, fee, option, year, human_clubs).filter(func(c: ClubData) -> bool:
			return not used.has(c.id))
		if keen.is_empty():
			continue
		var borrower: ClubData = keen[rng.randi_range(0, keen.size() - 1)]
		used[borrower.id] = true
		requests.append({"borrower": borrower.id, "athlete": athlete.athlete_id, "fee": fee, "option": option})
	return requests

## ", with an option to buy at $1.2m", or "" for none.
static func option_text(option: float) -> String:
	return ", with an option to buy at %s" % Economy.money(option) if option > 0.0 else ""

## AI clubs offer the human club their spare youngsters on loan (the CareerLoop raises them
## with the bids): {"lender", "athlete", "fee", "option"} for young players outside a
## lender's best six who would start for the human club, from clubs with players to spare;
## some come with an option to buy. A full squad still gets offers (it makes room to accept).
static func ai_offers(world: SimulationWorldState, club: ClubData, year: int, human_clubs: Array,
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	if rng.randf() >= AI_OFFER_CHANCE:
		return offers
	var weakest := INF
	for starter in club.team.court_players:
		weakest = minf(weakest, starter.overall())
	if weakest == INF:
		return offers
	var july := GameDate.from_ymd(year, 7, 1)
	var candidates: Array = []
	for lender in world.clubs:
		if lender == club or human_clubs.has(lender.id) or lender.team.match_players.size() <= Economy.MIN_SQUAD + 1:
			continue
		for athlete in lender.team.match_players:
			if athlete.age_on(july) <= LOAN_AGE and athlete.overall() >= weakest and not Economy.is_core(lender, athlete) \
					and not lender.team.court_players.has(athlete) and not on_loan(world, athlete):
				candidates.append([lender, athlete])
	candidates.sort_custom(func(a: Array, b: Array) -> bool:
		return (a[1] as AthleteData).overall() > (b[1] as AthleteData).overall() \
			or ((a[1] as AthleteData).overall() == (b[1] as AthleteData).overall() and (a[1] as AthleteData).athlete_id < (b[1] as AthleteData).athlete_id))
	for pair in candidates.slice(0, AI_OFFER_LOOK):
		if offers.size() >= AI_OFFERS_AT_ONCE:
			break
		if rng.randf() >= 0.5:
			continue
		var athlete: AthleteData = pair[1]
		var option := 0.0
		if rng.randf() < AI_OPTION_CHANCE:
			option = snappedf(Economy.value(athlete, year) * AI_OPTION_PRICE, 1000.0)
		offers.append({"lender": (pair[0] as ClubData).id, "athlete": athlete.athlete_id, "fee": fee_for(athlete, year), "option": option})
	return offers

static func _club(world: SimulationWorldState, club_id: String) -> ClubData:
	for club in world.clubs:
		if club.id == club_id:
			return club
	return null

static func _athlete(club: ClubData, athlete_id: String) -> AthleteData:
	if club == null:
		return null
	for athlete in club.team.match_players:
		if athlete.athlete_id == athlete_id:
			return athlete
	return null
