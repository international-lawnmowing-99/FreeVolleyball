class_name Sponsors
extends RefCounted

## E3 (c): each club's sponsor, from W4b's hand-made sponsors (`world.sponsors`): one named
## for a club ({"name", "club": id}) sponsors it, and the one marked "default" (Venus
## Packaging) sponsors every other club. A deal pays SPONSOR_SHARE of the club's budget at the
## season's end (that part of the budget no longer comes from the board), plus BONUS_SHARE of
## it more when its clause is met:
## - "finish" (performance): a league finish at `rank` or better, the top half of its league;
## - "home_players" (composition): at least `count` players of the club's nation in the squad.
## The clause is chosen from the club's id, so a world always gets the same deals.

const SPONSOR_SHARE := 0.15
const BONUS_SHARE := 0.5
const HOME_PLAYERS := 7
const FALLBACK_NAME := "a local firm"

static func ensure(world: SimulationWorldState) -> void:
	for club in world.clubs:
		if club.sponsor.is_empty():
			club.sponsor = deal_for(world, club)

static func deal_for(world: SimulationWorldState, club: ClubData) -> Dictionary:
	var name := FALLBACK_NAME
	for sponsor in world.sponsors:
		if str(sponsor.get("club", "")) == club.id:
			name = str(sponsor["name"])
			break
		if bool(sponsor.get("default", false)) and name == FALLBACK_NAME:
			name = str(sponsor["name"])
	var clause := {}
	if posmod(club.id.hash(), 2) == 0:
		var league := Economy.league_of(world, club)
		var size := league.clubs.size() if league != null else 2
		clause = {"kind": "finish", "rank": maxi(ceili(size / 2.0), 1)}
	else:
		clause = {"kind": "home_players", "count": HOME_PLAYERS}
	return {"name": name, "clause": clause}

static func base(club: ClubData) -> float:
	return snappedf(club.budget * SPONSOR_SHARE, 1000.0)

static func bonus(club: ClubData) -> float:
	return snappedf(base(club) * BONUS_SHARE, 1000.0)

## Whether `club`'s clause is met, with `finish` [tier, rank, league size] from the tables.
static func clause_met(club: ClubData, finish: Array) -> bool:
	var clause: Dictionary = club.sponsor.get("clause", {})
	match str(clause.get("kind", "")):
		"finish":
			return finish.size() >= 2 and int(finish[1]) <= int(clause["rank"])
		"home_players":
			var own := club.team.match_players.filter(func(a: AthleteData) -> bool: return a.nationality_id == club.nation_id).size()
			return own >= int(clause["count"])
	return false

## The season's payment: the deal, and the bonus if its clause is met.
static func settle(club: ClubData, finish: Array) -> void:
	var name := str(club.sponsor.get("name", FALLBACK_NAME))
	Ledger.post(club, Ledger.SPONSOR, base(club), name)
	if clause_met(club, finish):
		Ledger.post(club, Ledger.SPONSOR_BONUS, bonus(club), describe_clause(club))

static func describe_clause(club: ClubData) -> String:
	var clause: Dictionary = club.sponsor.get("clause", {})
	match str(clause.get("kind", "")):
		"finish":
			return "finish %s or better in the league" % Board.ordinal(int(clause["rank"]))
		"home_players":
			return "keep at least %d home players in the squad" % int(clause["count"])
	return "no clause"
