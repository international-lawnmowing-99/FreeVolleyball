class_name Economy
extends RefCounted

## The club game's money and contracts, a first version for the playable game (E1, E2, E3),
## with placeholder numbers to tune:
## - **Wages (E1):** an athlete asks WAGE_AT_50 a year at overall 50, WAGE_GROWTH times
##   more for each point above (less below), less while young, a little less past 30.
##   Fitted so the median club in a generated world spends WAGE_SHARE of its budget on a
##   full squad. Contracts run one to three seasons.
## - **Money (E3):** a club's budget is its yearly income; at each season end the income,
##   plus prize money for its league finish, comes in and the wage bill goes out, into its
##   balance. A club starts with START_BALANCE_SHARE of its budget in the bank, for fees.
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
## How far below the athlete's current club (in reputation, the mean overall of its best
## seven) a club can be and still sign them.
const REPUTATION_GAP_ACCEPTED := 8.0
## What a club pays to release a player: this share of the wages left on their contract.
const RELEASE_SHARE := 0.5
## Squads below this get the assistant's emergency signings at the season end.
const MIN_SQUAD := 10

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
			club.balance = snappedf(club.budget * START_BALANCE_SHARE, 1000.0)
	for athlete in world.free_agent_players:
		athlete.wage = 0.0
		athlete.contract_until = 0

## Why `club` can't sign `athlete` on `wage` in `year`, or "" if it can (the fee aside).
static func signing_problem(world: SimulationWorldState, club: ClubData, athlete: AthleteData, wage: float, year: int) -> String:
	if club.team.match_players.has(athlete):
		return "already in the squad"
	var squad_size := world.generation_settings.squad_size if world.generation_settings != null else 14
	if club.team.match_players.size() >= squad_size:
		return "the squad is full (%d)" % squad_size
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
	var asking := value(athlete, year) * (2.0 if is_core(seller, athlete) else 1.0)
	if fee < asking:
		return "%s want %s for %s" % [seller.name, money(asking), athlete.last_name]
	if fee > club.balance:
		return "not enough money (%s in the bank)" % money(club.balance)
	var problem := signing_problem(world, club, athlete, wage, year)
	if problem != "":
		return problem
	seller.team.match_players.erase(athlete)
	_after_leaving(seller)
	seller.balance += fee
	club.balance -= fee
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
	var left := maxi(athlete.contract_until - year + 1, 0)
	club.balance -= athlete.wage * left * RELEASE_SHARE
	club.team.match_players.erase(athlete)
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
	for club in world.clubs:
		var lines: Array = []
		var prize := prize_money(club, finishes.get(club.id, []))
		var wages := wage_bill(club)
		club.balance += club.budget + prize - wages
		lines.append("Season accounts: income %s, prize money %s, wages %s; balance %s." % [money(club.budget), money(prize),
			money(wages), money(club.balance)])
		var leaving: Array = []
		var kept: Array = []
		var best := club.team.match_players.duplicate()
		best.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
		var keep_count := (world.generation_settings.squad_size if world.generation_settings != null else 14) - 2
		var staying := club.team.match_players.filter(func(a: AthleteData) -> bool: return a.contract_until > year).size()
		for athlete: AthleteData in best:
			if athlete.contract_until > year:
				continue
			var age: int = athlete.age_on(GameDate.from_ymd(year + 1, 7, 1))
			var wanted: bool = best.find(athlete) < keep_count and age < 34 \
					and wage_demand(athlete, year + 1) - athlete.wage <= wage_room(club)
			# An AI club never lets its squad run below MIN_SQUAD (it keeps its best).
			if not human_clubs.has(club.id) and (wanted or staying < MIN_SQUAD):
				athlete.wage = wage_demand(athlete, year + 1)
				athlete.contract_until = year + rng.randi_range(1, 3)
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

## After the athletes' year: the human clubs' squads are topped up to MIN_SQUAD by the
## assistant with the best free agents they can afford (so a match can always be played).
## Returns the human clubs' news lines.
static func emergency_signings(world: SimulationWorldState, human_clubs: Array, year: int) -> Dictionary:
	var news := {}
	for club in world.clubs:
		if not human_clubs.has(club.id) or club.team.match_players.size() >= MIN_SQUAD:
			continue
		var free: Array = world.free_agent_players.duplicate()
		free.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
		var signed: Array = []
		for athlete in free:
			if club.team.match_players.size() >= MIN_SQUAD:
				break
			if sign_free_agent(world, club, athlete, wage_demand(athlete, year), 1, year) == "":
				signed.append("%s %s" % [athlete.first_name, athlete.last_name])
		if not signed.is_empty():
			news[club.id] = ["Your squad was short, so your assistant signed %s on one-season deals." % ", ".join(signed)]
	return news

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
