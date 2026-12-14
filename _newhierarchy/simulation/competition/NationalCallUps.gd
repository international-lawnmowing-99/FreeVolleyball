class_name NationalCallUps
extends RefCounted

## National-team call-ups (C5.4, decision 66). Before each national-team competition every
## entrant calls up its squad afresh from all of its players, so a squad reflects the form of
## the day rather than last year end's. A player may decline: older players sometimes skip the
## lesser events (a VNL summer, a multi-sport games), rarely a World Championship or an Olympics.
## A player called up misses his club's matches during the event (decision 66): the continental
## Olympic qualifiers (C5.2) are in January, in the club season (C5.4.1, NationalDuty).
## The numbers are first guesses (the balance pass, decision 64).

## Players this old or older may decline…
const DECLINE_AGE := 29
## …with this chance at DECLINE_AGE, plus the second number for each year older, by the
## competition's kind (InternationalCircuit.competitions_in).
const DECLINE_CHANCE := {
	"nations_league": [0.10, 0.04],
	"multi_sport": [0.15, 0.05],
	"continental_championship": [0.05, 0.03],
	"world_championship": [0.02, 0.01],
	"olympics": [0.0, 0.005],
	# C5.2: an Olympic place is at stake, but in mid-season: a first guess between the two.
	"olympic_qualification": [0.03, 0.02],
	# A qualifier in August: a stronger nation's veterans skip it more often than the
	# championship itself (first guess).
	"continental_qualification": [0.08, 0.03],
}
const DECLINE_CAP := 0.6
## Only the best few of a nation's players are asked (the ones who could make the squad).
const ASKED := 30
## C5.3.1: how many players a nation registers for the VNL, its squad each week picked from
## them (a first guess from the real VNL's longer list; the squad is 14).
const REGISTERED := 30

## The chance `athlete` declines a call-up for a competition of `kind` in `year`.
static func decline_chance(athlete: AthleteData, kind: String, year: int) -> float:
	var age := athlete.age_on(GameDate.from_ymd(year, 6, 1))
	if age < DECLINE_AGE:
		return 0.0
	var chance: Array = DECLINE_CHANCE.get(kind, [0.05, 0.02])
	return minf(float(chance[0]) + float(chance[1]) * (age - DECLINE_AGE), DECLINE_CAP)

## Calls up `nation_id`'s squad for `competition` in `year`: its best players by role
## (WorldGenerator.select_national_team), less those who decline. The national team keeps its
## identity (manager, strategy); its players change. Returns the athletes who declined.
static func call_up(world: SimulationWorldState, nation_id: String, competition: Dictionary, year: int,
		rng: RandomNumberGenerator) -> Array[AthleteData]:
	var declined: Array[AthleteData] = []
	var team: TeamData = world.national_team_by_nation.get(nation_id)
	var nation := world.nations.get_nation(nation_id) if world.nations != null else null
	if team == null or nation == null:
		return declined
	var pool: Array = world.players.filter(func(a: AthleteData) -> bool: return a.nationality_id == nation_id)
	pool.sort_custom(func(x: AthleteData, y: AthleteData) -> bool:
		return x.overall() > y.overall() or (x.overall() == y.overall() and x.athlete_id < y.athlete_id))
	var kind := str(competition.get("kind", ""))
	var willing: Array = []
	for index in range(pool.size()):
		var athlete: AthleteData = pool[index]
		if index < ASKED and rng.randf() < decline_chance(athlete, kind, year):
			declined.append(athlete)
		else:
			willing.append(athlete)
	var squad_size := world.generation_settings.national_squad_size if world.generation_settings != null else 14
	var chosen := WorldGenerator.select_national_team(nation, willing, squad_size)
	if chosen.match_players.size() < 6:
		return declined
	team.match_players.assign(chosen.match_players)
	team.bench_players.clear()
	team.select_starting_lineup()
	return declined

## C5.3.1: the list `nation_id` registers for the VNL, as athlete ids: the squad just called
## up, then its best other players who didn't decline (`declined`), up to REGISTERED. The
## real VNL takes a longer list before the tournament and a squad from it each week.
static func register(world: SimulationWorldState, nation_id: String, declined: Array) -> Array:
	var team: TeamData = world.national_team_by_nation.get(nation_id)
	var listed: Array = []
	if team == null:
		return listed
	for athlete in team.match_players:
		listed.append(athlete.athlete_id)
	var refused := {}
	for athlete in declined:
		refused[athlete] = true
	for athlete in _best_of(world, nation_id):
		if listed.size() >= REGISTERED:
			break
		if not refused.has(athlete) and not listed.has(athlete.athlete_id):
			listed.append(athlete.athlete_id)
	return listed

## C5.3.1: `nation_id`'s squad for a VNL week, picked as call_up picks (by role) from its
## registered list (athlete ids), less anyone no longer playing. Until A3's fatigue and
## injuries the week's squad changes only when the list does (a retirement at the year end).
## A list that can't field six leaves the squad as it is.
static func call_up_registered(world: SimulationWorldState, nation_id: String, registered: Array) -> void:
	var team: TeamData = world.national_team_by_nation.get(nation_id)
	var nation := world.nations.get_nation(nation_id) if world.nations != null else null
	if team == null or nation == null or registered.is_empty():
		return
	var listed := {}
	for athlete_id in registered:
		listed[str(athlete_id)] = true
	var pool: Array = _best_of(world, nation_id).filter(func(a: AthleteData) -> bool: return listed.has(a.athlete_id))
	var squad_size := world.generation_settings.national_squad_size if world.generation_settings != null else 14
	var chosen := WorldGenerator.select_national_team(nation, pool, squad_size)
	if chosen.match_players.size() < 6:
		return
	team.match_players.assign(chosen.match_players)
	team.bench_players.clear()
	team.select_starting_lineup()

## `nation_id`'s players, best first (ties by id).
static func _best_of(world: SimulationWorldState, nation_id: String) -> Array:
	var pool: Array = world.players.filter(func(a: AthleteData) -> bool: return a.nationality_id == nation_id)
	pool.sort_custom(func(x: AthleteData, y: AthleteData) -> bool:
		return x.overall() > y.overall() or (x.overall() == y.overall() and x.athlete_id < y.athlete_id))
	return pool

## W1.3: the call-up of a team picked from several nations' players (Great Britain, from the
## home nations in `nation_ids` and its own in a world made before W1.3): the best ASKED of
## them are asked, as call_up asks a nation's. It has no standing team to fill: the squad is
## picked when it plays (InternationalCircuit.great_britain_team), without those who declined.
## Returns the athletes who declined.
static func call_up_combined(world: SimulationWorldState, team_id: String, nation_ids: Array, competition: Dictionary,
		year: int, rng: RandomNumberGenerator) -> Array[AthleteData]:
	var declined: Array[AthleteData] = []
	var pool: Array = world.players.filter(func(a: AthleteData) -> bool:
		return nation_ids.has(a.nationality_id) or a.nationality_id == team_id)
	pool.sort_custom(func(x: AthleteData, y: AthleteData) -> bool:
		return x.overall() > y.overall() or (x.overall() == y.overall() and x.athlete_id < y.athlete_id))
	var kind := str(competition.get("kind", ""))
	for index in range(mini(pool.size(), ASKED)):
		if rng.randf() < decline_chance(pool[index], kind, year):
			declined.append(pool[index])
	return declined
