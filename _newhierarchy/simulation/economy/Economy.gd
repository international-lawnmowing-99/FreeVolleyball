class_name Economy
extends RefCounted

## The club game's money and contracts, a first version for the playable game (E1, E2, E3),
## with placeholder numbers to tune:
## - **Wages (E1):** an athlete asks WAGE_AT_50 a year at overall 50, WAGE_GROWTH times
##   more for each point above (less below), less while young, a little less past 30.
##   Fitted so the median club in a generated world spends WAGE_SHARE of its budget on a
##   full squad. Contracts run one to three seasons.
## - **Money (E3):** a club's budget is its yearly income (the board's and broadcasters' part
##   and the sponsor's, Sponsors); at each season end it comes in with prize money for the
##   league finish, and the wages, the coach's salary and the stadium's overheads go out
##   (settle_accounts); gate takings come in after each home match (Stadium). Every change
##   goes through the club's Ledger. A club starts with START_BALANCE_SHARE of its budget
##   in the bank, for fees.
## - **Contracts at the season end:** an AI club keeps a player whose contract ends if they
##   are still in its best squad and it can afford them; the human club keeps the ones its
##   manager has renewed; everyone else leaves as a free agent.
## - **Signings (E2):** a club signs a free agent who accepts its wage (at least their
##   demand) if it has room in its squad, room under the foreign-player cap and room in its
##   wage budget. To buy a contracted player it pays a fee (their value: their wage times
##   the seasons left, times FEE_PER_WAGE_YEAR); the selling club accepts at the value for
##   a player outside its best six, at twice it for one in it; the player accepts if the
##   wage is at least their demand and the buying club isn't far below theirs.
## Every function is plain data in, world change out, called from the career loop's
## commands and year end, so it stays inside the simulation (AGENTS.md rules 1 and 6).

const WAGE_AT_50 := 19000.0
const WAGE_GROWTH := 1.06
const WAGE_SHARE := 0.7
const START_BALANCE_SHARE := 0.3
## A new world's clubs whose squads cost more than WAGE_SHARE of their budget get a budget
## that leaves this share of the allowance free (budgets grow with reputation in a straight
## line, wages faster, so the best clubs would otherwise start unable to sign anyone).
const START_WAGE_ROOM := 0.1
const FEE_PER_WAGE_YEAR := 1.5
## Prize money for a top-league finish, as a share of the budget: first, falling evenly to
## nothing for last; lower tiers get half as much again per tier down.
const PRIZE_SHARE_FOR_FIRST := 0.2
## How far below the athlete's current club in reputation (0..1, the club's best seven
## against the world's strongest club) a club can be and still sign them. Was 8.0, as if
## reputation were the overall itself, so it never held anyone back.
const REPUTATION_GAP_ACCEPTED := 0.12
## What a club pays to release a player: this share of the wages left on their contract.
const RELEASE_SHARE := 0.5
## Squads below this get the assistant's emergency signings at the season end.
const MIN_SQUAD := 10
## E3: the manager's salary, as a share of the club's budget (a first guess).
const COACH_WAGE_SHARE := 0.05

## E3: the season's accounts at its end, each through the ledger: the board's and
## broadcasters' share of the budget (all of it but the sponsor's part), the sponsor's deal
## and any bonus, league prize money; wages, the coach's salary and the stadium's overheads.
## (Gate takings came in match by match.) Returns the news line.
static func settle_accounts(world: SimulationWorldState, club: ClubData, finish: Array) -> String:
	var before := Ledger.totals(club)
	Ledger.post(club, Ledger.INCOME, club.budget - Sponsors.base(club))
	Sponsors.settle(club, finish)
	Ledger.post(club, Ledger.PRIZE, prize_money(club, finish))
	Ledger.post(club, Ledger.WAGES, -wage_bill(club))
	Ledger.post(club, Ledger.COACH, -snappedf(club.budget * COACH_WAGE_SHARE, 100.0))
	Ledger.post(club, Ledger.OVERHEADS, -Stadium.overheads(world, club))
	var after := Ledger.totals(club)
	var change := func(reason: String) -> float: return float(after.get(reason, 0.0)) - float(before.get(reason, 0.0))
	return "Season accounts: income %s, sponsor %s, prize money %s, gate takings %s; wages %s, coach %s, stadium %s; balance %s." % [
		money(change.call(Ledger.INCOME)), money(change.call(Ledger.SPONSOR) + change.call(Ledger.SPONSOR_BONUS)),
		money(change.call(Ledger.PRIZE)), money(float(after.get(Ledger.GATE, 0.0))), money(-change.call(Ledger.WAGES)),
		money(-change.call(Ledger.COACH)), money(-change.call(Ledger.OVERHEADS)), money(club.balance)]

static func wage_demand(athlete: AthleteData, year: int) -> float:
	var age := athlete.age_on(GameDate.from_ymd(year, 7, 1))
	var factor := 1.0
	if age <= 20:
		factor = 0.6
	elif age <= 23:
		factor = 0.85
	elif age >= 31:
		factor = 0.9
	return snappedf(WAGE_AT_50 * pow(WAGE_GROWTH, athlete.overall() - 50.0) * factor, 100.0)

## The fee a club wants for a contracted player in `year`: 0 for a free agent.
static func value(athlete: AthleteData, year: int) -> float:
	if athlete.contract_until < year:
		return 0.0
	var seasons_left := athlete.contract_until - year + 1
	return snappedf(maxf(athlete.wage, wage_demand(athlete, year)) * seasons_left * FEE_PER_WAGE_YEAR, 1000.0)

## What `seller` wants for `athlete`: double for one of its best six.
static func asking_price(seller: ClubData, athlete: AthleteData, year: int) -> float:
	return value(athlete, year) * (2.0 if is_core(seller, athlete) else 1.0)

static func wage_bill(club: ClubData) -> float:
	var total := 0.0
	for athlete in club.team.match_players:
		total += athlete.wage
	return total

## What `club` can still add to its wage bill.
static func wage_room(club: ClubData) -> float:
	return club.budget * WAGE_SHARE - wage_bill(club)

## Gives every club's athletes without a contract one at their demand, for one to three
## seasons, and every club its starting balance (a new world, or new academy entrants).
static func ensure_contracts(world: SimulationWorldState, year: int, rng: RandomNumberGenerator, new_world: bool = false) -> void:
	for club in world.clubs:
		for athlete in club.team.match_players:
			if athlete.contract_until < year or athlete.wage <= 0.0:
				athlete.wage = wage_demand(athlete, year)
				athlete.contract_until = year + rng.randi_range(0, 2)
		if new_world:
			var needed := wage_bill(club) / (WAGE_SHARE * (1.0 - START_WAGE_ROOM))
			if needed > club.budget:
				club.budget = snappedf(needed, 1000.0)
			Ledger.open(club, snappedf(club.budget * START_BALANCE_SHARE, 1000.0), year)
	for athlete in world.free_agent_players:
		athlete.wage = 0.0
		athlete.contract_until = 0

## Why `club` can't sign `athlete` on `wage` in `year`, or "" if it can (the fee aside).
static func signing_problem(world: SimulationWorldState, club: ClubData, athlete: AthleteData, wage: float, year: int) -> String:
	if club.team.match_players.has(athlete):
		return "already in the squad"
	var squad_size := world.generation_settings.squad_size if world.generation_settings != null else 14
	# E2 (decision 61): players out on loan keep their places for their return.
	if Loans.squad_places(world, club) >= squad_size:
		return "the squad is full (%d, counting players out on loan)" % squad_size
	if wage < wage_demand(athlete, year):
		return "%s wants at least %s a year" % [athlete.last_name, money(wage_demand(athlete, year))]
	if wage > wage_room(club):
		return "not enough room in the wage budget (%s left)" % money(maxf(wage_room(club), 0.0))
	var league := league_of(world, club)
	if league != null and league.foreign_player_cap > 0 and athlete.nationality_id != club.nation_id:
		var foreign := club.team.match_players.filter(func(a: AthleteData) -> bool: return a.nationality_id != club.nation_id).size()
		if foreign >= league.foreign_player_cap:
			return "the league allows %d foreign players" % league.foreign_player_cap
	var current := club_of(world, athlete)
	if current != null and current.reputation - club.reputation > REPUTATION_GAP_ACCEPTED:
		return "%s won't drop to a club this far below %s" % [athlete.last_name, current.name]
	return ""

## E2: why `club` can't sign anyone on `day` (its league's transfer window is shut), or "".
static func window_problem(world: SimulationWorldState, club: ClubData, day: int) -> String:
	var league := league_of(world, club)
	if league == null or league.transfer_windows.is_empty():
		return ""
	if TransferWindows.open_on(league.transfer_windows, day).is_empty():
		return TransferWindows.describe(league.transfer_windows, day)
	return ""

## Signs a free agent. Returns "" or why not.
static func sign_free_agent(world: SimulationWorldState, club: ClubData, athlete: AthleteData, wage: float, seasons: int, year: int) -> String:
	if not world.free_agent_players.has(athlete):
		return "not a free agent"
	var problem := signing_problem(world, club, athlete, wage, year)
	if problem != "":
		return problem
	world.free_agent_players.erase(athlete)
	_join(club, athlete, wage, year + clampi(seasons, 1, 3) - 1)
	return ""

## Buys a contracted player from their club for `fee`. Returns "" or why not.
static func buy(world: SimulationWorldState, club: ClubData, athlete: AthleteData, fee: float, wage: float, seasons: int, year: int) -> String:
	var seller := club_of(world, athlete)
	if seller == null:
		return "%s has no club: sign them as a free agent" % athlete.last_name
	if seller == club:
		return "already in the squad"
	var loan := Loans.loan_of(world, athlete.athlete_id)
	if not loan.is_empty():
		return "%s is on loan: ask the parent club once the loan ends" % athlete.last_name
	var asking := asking_price(seller, athlete, year)
	if fee < asking:
		return "%s want %s for %s" % [seller.name, money(asking), athlete.last_name]
	if fee > club.balance:
		return "not enough money (%s in the bank)" % money(club.balance)
	var problem := signing_problem(world, club, athlete, wage, year)
	if problem != "":
		return problem
	seller.team.match_players.erase(athlete)
	Registrations.forget(world, athlete)
	_after_leaving(seller)
	Ledger.transfer(club, seller, fee, "%s %s" % [athlete.first_name, athlete.last_name])
	_join(club, athlete, wage, year + clampi(seasons, 1, 3) - 1)
	return ""

## Renews a player's contract from `year` on. Returns "" or why not.
static func renew(club: ClubData, athlete: AthleteData, wage: float, seasons: int, year: int) -> String:
	if not club.team.match_players.has(athlete):
		return "not in the squad"
	if wage < wage_demand(athlete, year):
		return "%s wants at least %s a year" % [athlete.last_name, money(wage_demand(athlete, year))]
	if wage - athlete.wage > wage_room(club):
		return "not enough room in the wage budget"
	athlete.wage = wage
	athlete.contract_until = maxi(athlete.contract_until, year - 1) + clampi(seasons, 1, 3)
	return ""

## Releases a player: they become a free agent and the club pays RELEASE_SHARE of the
## wages left. Returns "" or why not.
static func release(world: SimulationWorldState, club: ClubData, athlete: AthleteData, year: int) -> String:
	if not club.team.match_players.has(athlete):
		return "not in the squad"
	if Loans.on_loan(world, athlete):
		return "%s is here on loan until the season's end" % athlete.last_name
	var left := maxi(athlete.contract_until - year + 1, 0)
	Ledger.post(club, Ledger.RELEASE, -athlete.wage * left * RELEASE_SHARE, athlete.last_name)
	club.team.match_players.erase(athlete)
	Registrations.forget(world, athlete)
	_after_leaving(club)
	athlete.wage = 0.0
	athlete.contract_until = 0
	world.free_agent_players.append(athlete)
	return ""

## The season end's money and contracts (call before the athletes' year, A4): income and
## prize money in, wages out; contracts ending this season are renewed (AI clubs) or end.
## `finishes` is club id -> [tier, rank, league size] from the season's tables. Returns
## the human clubs' news lines: {club id: [text, …]}.
static func season_end(world: SimulationWorldState, year: int, finishes: Dictionary, human_clubs: Array,
		rng: RandomNumberGenerator) -> Dictionary:
	var news := {}
	var managers := manager_index(world)
	for club in world.clubs:
		var lines: Array = []
		var lean := lean_of(managers, club.id)
		lines.append(settle_accounts(world, club, finishes.get(club.id, [])))
		var leaving: Array = []
		var kept: Array = []
		var best := club.team.match_players.duplicate()
		# E5: the manager keeps whom they rate: the best now, or for youth the most promising.
		best.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return appeal(a, lean) > appeal(b, lean))
		var age_cap := KEEP_AGE - roundi(YOUTH_AGE_CAP * float(lean["youth"])) + roundi(STAR_AGE_EXTRA * float(lean["stars"]))
		var keep_count := (world.generation_settings.squad_size if world.generation_settings != null else 14) - 2
		var staying := club.team.match_players.filter(func(a: AthleteData) -> bool: return a.contract_until > year).size()
		for athlete: AthleteData in best:
			if athlete.contract_until > year:
				continue
			var age: int = athlete.age_on(GameDate.from_ymd(year + 1, 7, 1))
			var wanted: bool = best.find(athlete) < keep_count and age < age_cap \
					and wage_demand(athlete, year + 1) - athlete.wage <= wage_room(club)
			# An AI club never lets its squad run below MIN_SQUAD (it keeps its best).
			if not human_clubs.has(club.id) and (wanted or staying < MIN_SQUAD):
				athlete.wage = wage_demand(athlete, year + 1)
				athlete.contract_until = year + contract_seasons(lean, rng)
				staying += 1
			elif human_clubs.has(club.id) and staying < MIN_SQUAD:
				# Nor does the human club's assistant: the best of the rest stay a season.
				athlete.wage = wage_demand(athlete, year + 1)
				athlete.contract_until = year + 1
				staying += 1
				kept.append("%s %s" % [athlete.first_name, athlete.last_name])
			else:
				leaving.append(athlete)
		for athlete in leaving:
			club.team.match_players.erase(athlete)
			athlete.wage = 0.0
			athlete.contract_until = 0
			world.free_agent_players.append(athlete)
		if not kept.is_empty():
			lines.append("So you can field a team, your assistant kept %s on one-season deals." % ", ".join(kept))
		if not leaving.is_empty():
			_after_leaving(club)
			lines.append("Out of contract and gone: %s." % ", ".join(leaving.map(func(a: AthleteData) -> String:
				return "%s %s" % [a.first_name, a.last_name])))
		if human_clubs.has(club.id):
			news[club.id] = lines
	return news

## After the athletes' year: every squad below MIN_SQUAD (the human clubs' by their
## assistant) is topped up with the best free agents it can afford, and when there are
## none, with youngsters from the club's academy, so a match can always be played (a
## small world's pool can run dry). Returns the human clubs' news lines.
## The peak skill of an academy youngster called up because no free agent was left.
const ACADEMY_CALL_UP_SKILL := 35.0
const ACADEMY_CALL_UP_AGE := 18

static func emergency_signings(world: SimulationWorldState, human_clubs: Array, year: int,
		rng: RandomNumberGenerator = null) -> Dictionary:
	var news := {}
	for club in world.clubs:
		if club.team.match_players.size() >= MIN_SQUAD:
			continue
		var free: Array = world.free_agent_players.duplicate()
		free.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
		var signed: Array = []
		for athlete in free:
			if club.team.match_players.size() >= MIN_SQUAD:
				break
			if sign_free_agent(world, club, athlete, wage_demand(athlete, year), 1, year) == "":
				signed.append("%s %s" % [athlete.first_name, athlete.last_name])
		var lines: Array = []
		if not signed.is_empty():
			lines.append("Your squad was short, so your assistant signed %s on one-season deals." % ", ".join(signed))
		var called_up: Array = []
		while club.team.match_players.size() < MIN_SQUAD and rng != null:
			var athlete := AthleteGenerator.generate_entrant(rng, club.nation_id, ACADEMY_CALL_UP_SKILL, ACADEMY_CALL_UP_AGE,
				world.first_names, world.last_names, year)
			athlete.athlete_id = "%s-A%d-%02d" % [club.id, year, called_up.size() + 1]
			world.players.append(athlete)
			_join(club, athlete, wage_demand(athlete, year), year)
			called_up.append("%s %s" % [athlete.first_name, athlete.last_name])
		if not called_up.is_empty():
			lines.append("With no free agents left, your assistant called up %s from the academy." % ", ".join(called_up))
		if not lines.is_empty() and human_clubs.has(club.id):
			news[club.id] = lines
	return news

## E2: the AI clubs' summer market. Each AI club, strongest first, may try to buy one
## player who would beat its weakest starter by AI_UPGRADE, from a club no bigger than it
## (AI_REPUTATION_SLACK) that hasn't sold this summer and isn't a human club; it pays the asking price
## (Economy.buy) if that is at most AI_FEE_SHARE of its balance and the wage fits, making
## room by releasing its weakest player if the squad is full (paying RELEASE_SHARE of the
## wages left, as release() does). Sellers keep at least
## MIN_SQUAD + 1. `year` is the season about to start. Returns every transfer as
## {"athlete", "from", "to", "fee"}, biggest fee first.
## E5 (decision 59): how an AI manager's youth_vs_stars leans their club's business. A
## youth-minded manager (youth 1 at youth_vs_stars 0) also signs prospects up to
## YOUTH_AGE whose potential would be an upgrade and whose overall is within YOUTH_SLACK of
## it, and weighs a candidate's growth room (potential − overall) by YOUTH_GROWTH; they let
## players go YOUTH_AGE_CAP years sooner. A star-minded one keeps players STAR_AGE_EXTRA
## years longer, buys more often (up to STAR_BUY_CHANCE) and spends a bigger share of the
## balance on a fee (up to STAR_FEE_SHARE). A neutral manager (0.5) does business as before.
const YOUTH_AGE := 23
const YOUTH_SLACK := 6.0
const YOUTH_GROWTH := 1.5
const YOUTH_AGE_CAP := 6
const STAR_AGE_EXTRA := 2
const STAR_BUY_CHANCE := 0.9
const STAR_FEE_SHARE := 0.8
## Candidates a youth-minded buyer compares before choosing.
const AI_CANDIDATES := 8
## The last age at which an AI club offers a player a new contract (before preferences).
const KEEP_AGE := 34

## A club manager's lean (E5, decision 59): {"youth": 0..1, "stars": 0..1, "long": whether
## they give long contracts}, from `managers` (club id -> ManagerData, manager_index()).
static func lean_of(managers: Dictionary, club_id: String) -> Dictionary:
	var manager: ManagerData = managers.get(club_id)
	if manager == null:
		return {"youth": 0.0, "stars": 0.0, "long": false}
	return {"youth": clampf(1.0 - 2.0 * manager.youth_vs_stars, 0.0, 1.0),
		"stars": clampf(2.0 * manager.youth_vs_stars - 1.0, 0.0, 1.0), "long": manager.contract_style == "long"}

## Club id -> its manager (world.manager_of and world.managers).
static func manager_index(world: SimulationWorldState) -> Dictionary:
	var by_id := {}
	for manager in world.managers:
		by_id[manager.id] = manager
	var out := {}
	for key in world.manager_of:
		if by_id.has(world.manager_of[key]):
			out[key] = by_id[world.manager_of[key]]
	return out

## Seasons a new contract runs (1 is the coming one only): long-contract managers give two or
## three, short-contract ones one or two.
static func contract_seasons(lean: Dictionary, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(2, 3) if bool(lean["long"]) else rng.randi_range(1, 2)

## How much a manager of `lean` wants `athlete`: their overall, plus growth room for youth.
static func appeal(athlete: AthleteData, lean: Dictionary) -> float:
	return athlete.overall() + float(lean["youth"]) * YOUTH_GROWTH * maxf(athlete.potential - athlete.overall(), 0.0)

const AI_BUY_CHANCE := 0.5
const AI_UPGRADE := 2.0
## A player moves to a club at most this far below their own in reputation (a sideways
## move for more playing time), or to any bigger one.
const AI_REPUTATION_SLACK := 0.05
const AI_FEE_SHARE := 0.5
## How far above the buyer's weakest starter (in overall) the search starts, and how many
## players it looks at: better ones are out of reach anyway, and it keeps the window quick.
const AI_SEARCH_BAND := 15.0
const AI_SEARCH_LIMIT := 150

## E2 winter windows: `buyer_nations` limits the buyers to clubs of those nations and
## `open_nations` the sellers to clubs whose window is open (both nation id -> true; empty for
## everyone, as in the summer), and `activity` scales every club's chance to buy. Players on
## loan aren't for sale, and a loaned-out player keeps his place in the squad.
static func ai_transfers(world: SimulationWorldState, year: int, human_clubs: Array, rng: RandomNumberGenerator,
		buyer_nations: Dictionary = {}, open_nations: Dictionary = {}, activity: float = 1.0) -> Array:
	var squad_size := world.generation_settings.squad_size if world.generation_settings != null else 14
	var club_by_athlete := {}
	var market: Array = []
	for club in world.clubs:
		if human_clubs.has(club.id) or (not open_nations.is_empty() and not open_nations.has(club.nation_id)):
			continue
		for athlete in club.team.match_players:
			if not world.loans.is_empty() and Loans.on_loan(world, athlete):
				continue
			club_by_athlete[athlete] = club
			market.append(athlete)
	var overall_of := {}
	for athlete in market:
		overall_of[athlete] = athlete.overall()
	market.sort_custom(func(a: AthleteData, b: AthleteData) -> bool:
		return float(overall_of[a]) > float(overall_of[b]) if overall_of[a] != overall_of[b] else a.athlete_id < b.athlete_id)
	var buyers: Array = world.clubs.filter(func(club: ClubData) -> bool:
		return not human_clubs.has(club.id) and (buyer_nations.is_empty() or buyer_nations.has(club.nation_id)))
	buyers.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	var sold := {}
	var moved := {}
	var core_of := {}
	var changed := {}
	# Each athlete's [wage demand, value], worked out the first time a buyer looks at them.
	var demand_of := {}
	var transfers: Array = []
	var managers := manager_index(world)
	var july := GameDate.from_ymd(year, 7, 1)
	# E5 (decision 62): no limit on how many players a club buys in a summer. The market runs
	# in rounds: each round every club still in it may buy one player (with its manager's
	# chance), and a club stays in while it buys; money, its squad and the players it can find
	# are the only limits. A seller sells at most one player a round.
	var active: Array = buyers
	while not active.is_empty():
		var still_buying: Array = []
		var round_changed := {}
		sold.clear()
		for buyer: ClubData in active:
			var lean := lean_of(managers, buyer.id)
			var stars := float(lean["stars"])
			if rng.randf() >= lerpf(AI_BUY_CHANCE, STAR_BUY_CHANCE, stars) * activity or buyer.balance <= 0.0 or buyer.team.court_players.is_empty():
				continue
			var weakest := INF
			for starter in buyer.team.court_players:
				weakest = minf(weakest, starter.overall())
			var youth := float(lean["youth"])
			var start := _first_at_most(market, overall_of, weakest + AI_SEARCH_BAND)
			# E5: a youth-minded buyer looks a little lower, for prospects, and compares several.
			var floor := weakest + AI_UPGRADE - YOUTH_SLACK * youth
			var wanted_count := AI_CANDIDATES if youth > 0.0 else 1
			var candidates: Array = []
			var limit := buyer.balance * lerpf(AI_FEE_SHARE, STAR_FEE_SHARE, stars)
			# A full squad makes room by releasing its weakest player, whose wage frees up.
			var worst: AthleteData = buyer.team.match_players.reduce(func(low: AthleteData, a: AthleteData) -> AthleteData:
				return a if a.overall() < low.overall() else low) if world.loans.is_empty() else _weakest(buyer, world)
			if worst == null:
				continue
			var full := Loans.squad_places(world, buyer) >= squad_size
			var room := wage_room(buyer) + (worst.wage if full else 0.0)
			var looked := 0
			for index in range(start, market.size()):
				var athlete: AthleteData = market[index]
				if float(overall_of[athlete]) < floor or looked >= AI_SEARCH_LIMIT or candidates.size() >= wanted_count:
					break
				if moved.has(athlete):
					continue
				if float(overall_of[athlete]) < weakest + AI_UPGRADE and (athlete.age_on(july) > YOUTH_AGE
						or athlete.potential < weakest + AI_UPGRADE):
					continue
				looked += 1
				var seller: ClubData = club_by_athlete[athlete]
				if seller == buyer or sold.has(seller.id) or seller.reputation > buyer.reputation + AI_REPUTATION_SLACK \
						or seller.team.match_players.size() <= MIN_SQUAD + 1:
					continue
				if not demand_of.has(athlete):
					demand_of[athlete] = [wage_demand(athlete, year), value(athlete, year)]
				var wage: float = demand_of[athlete][0]
				if wage > room:
					continue
				var fee: float = demand_of[athlete][1]
				if fee > limit:
					continue
				if not core_of.has(seller):
					var best: Array = seller.team.match_players.duplicate()
					best.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
					core_of[seller] = best.slice(0, 6)
				if (core_of[seller] as Array).has(athlete):
					fee *= 2.0
					if fee > limit:
						continue
				if not _ai_may_sign(world, buyer, athlete, worst if full else null):
					continue
				candidates.append([athlete, seller, wage, fee])
			if candidates.is_empty():
				continue
			# The most appealing candidate (for a neutral or star-minded buyer, the first: the best).
			var chosen: Array = candidates[0]
			for candidate in candidates:
				if appeal(candidate[0], lean) > appeal(chosen[0], lean):
					chosen = candidate
			var athlete: AthleteData = chosen[0]
			var seller: ClubData = chosen[1]
			var wage: float = chosen[2]
			var fee: float = chosen[3]
			# The moves are made by hand rather than through release() and buy(), so the
			# lineups are picked once per club at the end instead of at every move (P2).
			if full:
				Ledger.post(buyer, Ledger.RELEASE, -worst.wage * maxi(worst.contract_until - year + 1, 0) * RELEASE_SHARE, worst.last_name)
				buyer.team.match_players.erase(worst)
				worst.wage = 0.0
				worst.contract_until = 0
				world.free_agent_players.append(worst)
			seller.team.match_players.erase(athlete)
			Ledger.transfer(buyer, seller, fee, athlete.last_name)
			athlete.wage = wage
			athlete.contract_until = year + contract_seasons(lean, rng) - 1
			buyer.team.match_players.append(athlete)
			club_by_athlete[athlete] = buyer
			changed[buyer] = true
			changed[seller] = true
			round_changed[buyer] = true
			round_changed[seller] = true
			sold[seller.id] = true
			moved[athlete] = true
			core_of.erase(seller)
			core_of.erase(buyer)
			transfers.append({"athlete": athlete, "from": seller, "to": buyer, "fee": fee})
			still_buying.append(buyer)
		for club in round_changed:
			if (club as ClubData).team.match_players.size() >= 6:
				(club as ClubData).team.select_starting_lineup()
		active = still_buying
	for club in changed:
		if (club as ClubData).team.match_players.size() >= 6:
			(club as ClubData).team.select_starting_lineup()
	transfers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["fee"]) > float(b["fee"]))
	return transfers

## E2 (decision 60): AI clubs' bids for a human club's players. Each check, with this chance,
## up to AI_BIDS_AT_ONCE clubs bid for different players.
const AI_BID_CHANCE := 0.6
const AI_BIDS_AT_ONCE := 2
## A bid is the asking price (twice the value for one of the seller's best six) raised by
## up to this share, so a good offer is worth a thought.
const AI_BID_PREMIUM := 0.25
## How many of a human club's players AI clubs look at, best first.
const AI_BID_LOOK := 8

## Bids AI clubs would make now for `club`'s players: [{"buyer", "athlete" (ids), "fee",
## "wage"}], each for a different player and from a different club. A buyer must want the
## player (they beat its weakest starter by AI_UPGRADE), afford the fee (at most
## AI_FEE_SHARE of its balance) and the wage, and be a club the player would join
## (signing_problem()); a full squad would release its weakest player to make room, as in
## the summer's AI transfers (make_room()). Nothing is bid while the seller would drop to
## MIN_SQUAD + 1 or fewer. Pure: it changes nothing.
static func ai_bids(world: SimulationWorldState, club: ClubData, year: int, human_clubs: Array,
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var bids: Array[Dictionary] = []
	if club.team.match_players.size() <= MIN_SQUAD + 1 or rng.randf() >= AI_BID_CHANCE:
		return bids
	var squad: Array = club.team.match_players.duplicate()
	squad.sort_custom(func(a: AthleteData, b: AthleteData) -> bool:
		return a.overall() > b.overall() if a.overall() != b.overall() else a.athlete_id < b.athlete_id)
	var buyers: Array = world.clubs.filter(func(other: ClubData) -> bool:
		return other != club and not human_clubs.has(other.id) and other.balance > 0.0 and not other.team.court_players.is_empty())
	buyers.sort_custom(func(a: ClubData, b: ClubData) -> bool: return a.id < b.id)
	var used_buyers := {}
	for athlete: AthleteData in squad.slice(0, AI_BID_LOOK):
		if bids.size() >= AI_BIDS_AT_ONCE:
			break
		if Loans.on_loan(world, athlete):
			continue
		var asking := value(athlete, year) * (2.0 if is_core(club, athlete) else 1.0)
		var wage := wage_demand(athlete, year)
		var keen: Array = []
		for buyer: ClubData in buyers:
			if used_buyers.has(buyer.id):
				continue
			var weakest := INF
			for starter in buyer.team.court_players:
				weakest = minf(weakest, starter.overall())
			if athlete.overall() < weakest + AI_UPGRADE or asking > buyer.balance * AI_FEE_SHARE:
				continue
			if _bid_problem(world, buyer, athlete, wage, year) != "":
				continue
			keen.append(buyer)
		if keen.is_empty():
			continue
		var buyer: ClubData = keen[rng.randi_range(0, keen.size() - 1)]
		var fee := snappedf(minf(asking * (1.0 + rng.randf() * AI_BID_PREMIUM), buyer.balance * AI_FEE_SHARE), 1000.0)
		used_buyers[buyer.id] = true
		bids.append({"buyer": buyer.id, "athlete": athlete.athlete_id, "fee": maxf(fee, asking), "wage": wage})
	return bids

## Why `buyer` couldn't sign `athlete` at `wage`, counting the room a full squad makes by
## releasing its weakest player (that wage frees up too), or "".
static func _bid_problem(world: SimulationWorldState, buyer: ClubData, athlete: AthleteData, wage: float, year: int) -> String:
	var squad_size := world.generation_settings.squad_size if world.generation_settings != null else 14
	if Loans.squad_places(world, buyer) < squad_size:
		return signing_problem(world, buyer, athlete, wage, year)
	var worst := _weakest(buyer, world)
	buyer.team.match_players.erase(worst)
	var problem := signing_problem(world, buyer, athlete, wage, year)
	buyer.team.match_players.append(worst)
	return problem

## What make_room() would cost `club`: 0 for a squad with room.
static func room_cost(world: SimulationWorldState, club: ClubData, year: int) -> float:
	var squad_size := world.generation_settings.squad_size if world.generation_settings != null else 14
	if Loans.squad_places(world, club) < squad_size:
		return 0.0
	var worst := _weakest(club, world)
	return worst.wage * maxi(worst.contract_until - year + 1, 0) * RELEASE_SHARE

## A full squad releases its weakest player to free agency (paying RELEASE_SHARE of the
## wages left, as AI transfers do), so it can sign another. Nothing for a squad with room.
static func make_room(world: SimulationWorldState, club: ClubData, year: int) -> void:
	var squad_size := world.generation_settings.squad_size if world.generation_settings != null else 14
	if Loans.squad_places(world, club) < squad_size:
		return
	var worst := _weakest(club, world)
	Ledger.post(club, Ledger.RELEASE, -room_cost(world, club, year), worst.last_name)
	club.team.match_players.erase(worst)
	worst.wage = 0.0
	worst.contract_until = 0
	world.free_agent_players.append(worst)
	_after_leaving(club)

## A club's weakest player, never one here on loan (he isn't the club's to release).
static func _weakest(club: ClubData, world: SimulationWorldState = null) -> AthleteData:
	var own: Array = club.team.match_players.filter(func(a: AthleteData) -> bool:
		return world == null or not Loans.on_loan(world, a))
	return own.reduce(func(low: AthleteData, a: AthleteData) -> AthleteData:
		return a if a.overall() < low.overall() or (a.overall() == low.overall() and a.athlete_id < low.athlete_id) else low)

## Whether an AI club's league lets it sign `athlete` (the market checks the rest of
## signing_problem itself): the foreign-player cap, counting `leaving` out.
static func _ai_may_sign(world: SimulationWorldState, club: ClubData, athlete: AthleteData, leaving: AthleteData) -> bool:
	var league := league_of(world, club)
	if league != null and league.foreign_player_cap > 0 and athlete.nationality_id != club.nation_id:
		var foreign := club.team.match_players.filter(func(a: AthleteData) -> bool:
			return a != leaving and a.nationality_id != club.nation_id).size()
		if foreign >= league.foreign_player_cap:
			return false
	return true

## The first index in `market` (sorted best first) whose overall is at most `ceiling`.
static func _first_at_most(market: Array, overall_of: Dictionary, ceiling: float) -> int:
	var low := 0
	var high := market.size()
	while low < high:
		var middle := (low + high) / 2
		if float(overall_of[market[middle]]) > ceiling:
			low = middle + 1
		else:
			high = middle
	return low

static func prize_money(club: ClubData, finish: Array) -> float:
	if finish.size() < 3:
		return 0.0
	var tier := int(finish[0])
	var rank := int(finish[1])
	var size := maxi(int(finish[2]), 2)
	var share := PRIZE_SHARE_FOR_FIRST * float(size - rank) / float(size - 1) * pow(0.5, tier - 1)
	return snappedf(club.budget * share, 1000.0)

## Whether `athlete` is in `club`'s best six (sold only at twice their value).
static func is_core(club: ClubData, athlete: AthleteData) -> bool:
	var best := club.team.match_players.duplicate()
	best.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
	return best.slice(0, 6).has(athlete)

static func club_of(world: SimulationWorldState, athlete: AthleteData) -> ClubData:
	for club in world.clubs:
		if club.team.match_players.has(athlete):
			return club
	return null

static func league_of(world: SimulationWorldState, club: ClubData) -> LeagueData:
	for league in world.leagues_by_nation.get(club.nation_id, []):
		if league.clubs.has(club):
			return league
	return null

## "$1.2m", "$450k".
static func money(amount: float) -> String:
	var sign := "-" if amount < 0.0 else ""
	var size := absf(amount)
	if size >= 1000000.0:
		return "%s$%.1fm" % [sign, size / 1000000.0]
	if size >= 1000.0:
		return "%s$%.0fk" % [sign, size / 1000.0]
	return "%s$%.0f" % [sign, size]

static func _join(club: ClubData, athlete: AthleteData, wage: float, until: int) -> void:
	athlete.wage = wage
	athlete.contract_until = until
	club.team.match_players.append(athlete)
	if club.team.match_players.size() >= 6:
		club.team.select_starting_lineup()

## A squad that lost a player picks its lineup again (if it still has six).
static func _after_leaving(club: ClubData) -> void:
	if club.team.match_players.size() >= 6:
		club.team.select_starting_lineup()
