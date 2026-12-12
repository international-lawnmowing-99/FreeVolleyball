class_name Stadium
extends RefCounted

## E3 (b, e): a club's home arena, its gate takings and its upkeep. First-guess numbers to
## tune, all named here:
## - **Capacity** comes from the club's reputation and its nation's wealth (GDP per person
##   at PPP), so a big club in a rich nation has the big hall; made once, from the world's
##   data, for a club that has none.
## - **Gate takings** per home match: the seats sold times the ticket price (a share of the
##   nation's GDP per person, so the local economy sets the price). The share of seats sold
##   rises with the home club's form, its stars (and a little the visitors'), a weekend date
##   and a final, and never passes the capacity. No random draw: the same match always
##   draws the same crowd.
## - **Overheads:** each season, every seat costs OVERHEAD_TICKETS_PER_SEAT tickets' worth.
## - **Upgrades:** seats bought in steps at UPGRADE_TICKETS_PER_SEAT tickets each, ready at once.

const BASE_SEATS := 600.0
const SEATS_FOR_REPUTATION := 4400.0
## Wealth's pull on capacity: (GDP / REFERENCE_GDP) ^ WEALTH_POWER, within the bounds.
const REFERENCE_GDP := 30000.0
const WEALTH_POWER := 0.25
const WEALTH_BOUNDS := Vector2(0.7, 1.3)
const TICKET_PRICE_PER_GDP := 0.0002
const MIN_TICKET_PRICE := 1.0

## The share of seats sold: a base, then the pulls below.
const BASE_SHARE := 0.4
## Form from 0 (all lost) to 1 (all won) moves the share by up to ±FORM_PULL / 2.
const FORM_PULL := 0.3
const FORM_GAMES := 5
## An athlete at STAR_OVERALL or better is a star; up to MAX_STARS count.
const STAR_OVERALL := 70.0
const MAX_STARS := 4
const HOME_STAR_PULL := 0.06
const AWAY_STAR_PULL := 0.03
const WEEKEND_PULL := 0.1
const FINAL_PULL := 0.35
const MIN_SHARE := 0.05

const OVERHEAD_TICKETS_PER_SEAT := 4.0
const UPGRADE_STEP := 500
const MAX_UPGRADE := 5000
const UPGRADE_TICKETS_PER_SEAT := 40.0

## Gives every club without a stadium its capacity.
static func ensure(world: SimulationWorldState) -> void:
	for club in world.clubs:
		if club.stadium_capacity <= 0:
			club.stadium_capacity = capacity_for(world, club)

static func capacity_for(world: SimulationWorldState, club: ClubData) -> int:
	var wealth := clampf(pow(_gdp(world, club) / REFERENCE_GDP, WEALTH_POWER), WEALTH_BOUNDS.x, WEALTH_BOUNDS.y)
	return int(snappedf((BASE_SEATS + SEATS_FOR_REPUTATION * clampf(club.reputation, 0.0, 1.0)) * wealth, 100.0))

static func ticket_price(world: SimulationWorldState, club: ClubData) -> float:
	return maxf(snappedf(_gdp(world, club) * TICKET_PRICE_PER_GDP, 0.5), MIN_TICKET_PRICE)

## The crowd at `home`'s match against `away` on `day`: {"attendance", "takings"}.
static func gate(world: SimulationWorldState, home: ClubData, away: ClubData, day: int, is_final: bool) -> Dictionary:
	var share := BASE_SHARE + FORM_PULL * (form_of(home) - 0.5)
	share += HOME_STAR_PULL * stars(home) + (AWAY_STAR_PULL * stars(away) if away != null else 0.0)
	if GameDate.weekday(day) >= 5:
		share += WEEKEND_PULL
	if is_final:
		share += FINAL_PULL
	var attendance := int(home.stadium_capacity * clampf(share, MIN_SHARE, 1.0))
	return {"attendance": attendance, "takings": attendance * ticket_price(world, home)}

## 0..1: the share of the last FORM_GAMES won (0.5 with none played).
static func form_of(club: ClubData) -> float:
	if club.form.is_empty():
		return 0.5
	var won := 0.0
	for result in club.form:
		won += float(result)
	return won / club.form.size()

static func record_result(club: ClubData, won: bool) -> void:
	club.form.append(1 if won else 0)
	while club.form.size() > FORM_GAMES:
		club.form.pop_front()

static func stars(club: ClubData) -> int:
	var count := 0
	for athlete in club.team.match_players:
		if athlete.overall() >= STAR_OVERALL:
			count += 1
	return mini(count, MAX_STARS)

static func overheads(world: SimulationWorldState, club: ClubData) -> float:
	return snappedf(club.stadium_capacity * ticket_price(world, club) * OVERHEAD_TICKETS_PER_SEAT, 100.0)

static func upgrade_cost(world: SimulationWorldState, club: ClubData, seats: int) -> float:
	return snappedf(seats * ticket_price(world, club) * UPGRADE_TICKETS_PER_SEAT, 1000.0)

## Adds `seats` (a multiple of UPGRADE_STEP, at most MAX_UPGRADE) and pays for them.
## Returns "" or why not.
static func upgrade(world: SimulationWorldState, club: ClubData, seats: int) -> String:
	if seats <= 0 or seats > MAX_UPGRADE or seats % UPGRADE_STEP != 0:
		return "seats come in steps of %d, up to %d at a time" % [UPGRADE_STEP, MAX_UPGRADE]
	var cost := upgrade_cost(world, club, seats)
	if cost > club.balance:
		return "%d seats cost %s (%s in the bank)" % [seats, Economy.money(cost), Economy.money(club.balance)]
	Ledger.post(club, Ledger.UPGRADE, -cost, "%d seats" % seats)
	club.stadium_capacity += seats
	return ""

static func _gdp(world: SimulationWorldState, club: ClubData) -> float:
	var nation: NationData = world.nations.get_nation(club.nation_id) if world.nations != null else null
	return nation.gdp_per_capita if nation != null else NationData.DEFAULT_GDP_PER_CAPITA
