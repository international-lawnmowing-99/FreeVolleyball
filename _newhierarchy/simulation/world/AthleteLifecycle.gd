class_name AthleteLifecycle
extends RefCounted

## The world's year end for athletes (A4): everyone ages a year (A1), some retire, a new
## intake arrives, clubs refill their squads and nations pick their national teams again.
##
## The world generator's age pyramid (normal around 25, AthleteGenerator) is treated as
## the steady state, and both halves are derived from it so a world keeps its size and
## shape year after year:
## - **intake**: athletes reach the level the world tracks at 17 to 25 (late developers
##   too), as many at each age as the pyramid grows by there, times the nation's talent
##   pool size (W2). Those 19 and under come through a club academy, chosen by facilities,
##   which also lifts their skill a little; the rest arrive as free agents.
## - **retirement**: from 25 on, the chance at each age is what the pyramid shrinks by
##   there (everyone retires after 38). Who retires is weighted by ability within their
##   nation and by having no club (no contract until E1), normalised so the expected
##   number stays the pyramid's.
## Squads then refill from their nation's free agents, best clubs first, until E1/E2
## bring contracts and transfers.

## Athletes this young enter through a club academy; older entrants are free agents.
const ACADEMY_MAX_AGE := 19
## Overall points an academy entrant gains per unit of facilities above the nation's mean.
const FACILITY_SKILL_BONUS := 5.0
## How much each standard deviation of ability below the nation's mean raises the chance
## of retiring (and above it lowers it), and the limits of that factor.
const ABILITY_WEIGHT := 0.3
const ABILITY_FACTOR_MIN := 0.25
const ABILITY_FACTOR_MAX := 1.75
## A3: a year's brittleness changes are cleared once the career's summary has given them;
## outside a career (tools) only this many are kept.
const MAX_BRITTLENESS_CHANGES_KEPT := 8
## Athletes without a club retire this much more readily.
const FREE_AGENT_FACTOR := 1.5

## Plays the year end of `year` (the calendar year just finished): athletes' ages are
## taken at the end of the year before, entrants are aged as of the end of this one.
## Returns {"year", "retired", "entered", "players"}.
## `human_clubs`: clubs whose managers sign their own players (E2): the refill leaves
## them alone. `trained`: the year's growth came from weekly training (A2, a career), so
## AgeingModel leaves out its yearly growth towards potential.
static func run_year(world: SimulationWorldState, year: int, rng: RandomNumberGenerator, human_clubs: Array = [],
		trained: bool = false) -> Dictionary:
	var previous_year_end := GameDate.from_ymd(year - 1, 12, 31)
	var ages := {}
	for athlete in world.players:
		ages[athlete] = athlete.age_on(previous_year_end)
		AgeingModel.age_one_year(athlete, int(ages[athlete]), rng, not trained)
		# A3: brittleness rises with age at the athlete's own hidden rate (no shared roll).
		InjuryModel.ensure(athlete, int(ages[athlete]))
		if athlete.brittleness_changes.size() > MAX_BRITTLENESS_CHANGES_KEPT:
			athlete.brittleness_changes.assign(athlete.brittleness_changes.slice(-MAX_BRITTLENESS_CHANGES_KEPT))
		InjuryModel.age_one_year(athlete, int(ages[athlete]))
		athlete.record_year(year - 1, int(ages[athlete]))
	# Teams whose roster changed, so only they pick a new lineup.
	var changed := {}
	var retired := _retire(world, ages, rng, changed)
	var entered := _intake(world, year, rng, changed)
	_refill_squads(world, changed, human_clubs, year - 1)
	_select_national_teams(world)
	return {"year": year, "retired": retired.size(), "entered": entered, "players": world.players.size()}

# --- The pyramid ----------------------------------------------------------------

## Share of a nation's athletes aged `age` in the generator's pyramid: a rounded normal
## truncated to MIN_AGE..PYRAMID_MAX_AGE (AthleteGenerator.pyramid_age).
static func pyramid_share(age: int) -> float:
	var low := AthleteGenerator.MIN_AGE
	var high := AthleteGenerator.PYRAMID_MAX_AGE
	if age < low or age > high:
		return 0.0
	var inside := _normal_cdf(high + 0.5) - _normal_cdf(low - 0.5)
	return (_normal_cdf(age + 0.5) - _normal_cdf(age - 0.5)) / inside

## Share of the pool that enters at `age` each year: what the pyramid grows by there.
static func entry_share(age: int) -> float:
	return maxf(pyramid_share(age) - pyramid_share(age - 1), 0.0)

## Chance an athlete of `age` (before their modifiers) retires this year end: what the
## pyramid shrinks by from here to the next age.
static func base_retirement_chance(age: int) -> float:
	if age >= AthleteGenerator.PYRAMID_MAX_AGE:
		return 1.0
	var here := pyramid_share(age)
	if here <= 0.0:
		return 0.0
	return clampf(1.0 - pyramid_share(age + 1) / here, 0.0, 1.0)

static func _normal_cdf(x: float) -> float:
	var z := (x - AthleteGenerator.PYRAMID_PEAK_AGE) / (AthleteGenerator.PYRAMID_SPREAD * sqrt(2.0))
	return 0.5 * (1.0 + _erf(z))

## Abramowitz and Stegun 7.1.26 (error below 1.5e-7).
static func _erf(x: float) -> float:
	var sign_x := 1.0 if x >= 0.0 else -1.0
	x = absf(x)
	var t := 1.0 / (1.0 + 0.3275911 * x)
	var y := 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-x * x)
	return sign_x * y

# --- Retirement -----------------------------------------------------------------

static func _retire(world: SimulationWorldState, ages: Dictionary, rng: RandomNumberGenerator,
		changed: Dictionary) -> Array[AthleteData]:
	var clubbed := _clubbed_athletes(world)
	var by_nation := _by_nation(world.players)
	var retiring := {}
	for nation_id in _sorted_keys(by_nation):
		var athletes: Array = by_nation[nation_id]
		var stats := _mean_and_spread(athletes)
		var factors: Array[float] = []
		var factor_sum := 0.0
		var weight_sum := 0.0
		for athlete in athletes:
			var z: float = (athlete.overall() - float(stats[0])) / float(stats[1])
			var factor := clampf(1.0 - ABILITY_WEIGHT * z, ABILITY_FACTOR_MIN, ABILITY_FACTOR_MAX)
			if not clubbed.has(athlete):
				factor *= FREE_AGENT_FACTOR
			factors.append(factor)
			var base := base_retirement_chance(int(ages[athlete]))
			factor_sum += factor * base
			weight_sum += base
		# Normalise so the modifiers choose who retires, not how many.
		var norm := weight_sum / factor_sum if factor_sum > 0.0 else 1.0
		for i in range(athletes.size()):
			var athlete: AthleteData = athletes[i]
			var age := int(ages[athlete])
			var chance := 1.0 if age >= AthleteGenerator.PYRAMID_MAX_AGE \
					else clampf(base_retirement_chance(age) * factors[i] * norm, 0.0, 1.0)
			if rng.randf() < chance:
				retiring[athlete] = true
	var retired: Array[AthleteData] = []
	for athlete in world.players:
		if retiring.has(athlete):
			retired.append(athlete)
	if retired.is_empty():
		return retired
	world.players.assign(world.players.filter(func(a: AthleteData) -> bool: return not retiring.has(a)))
	world.free_agent_players.assign(world.free_agent_players.filter(func(a: AthleteData) -> bool: return not retiring.has(a)))
	for club in world.clubs:
		if _drop_from_team(club.team, retiring):
			changed[club.team] = true
	for team in world.national_teams:
		_drop_from_team(team, retiring)
	world.retired_players.append_array(retired)
	return retired

## Removes `leaving` athletes from the team; true if any were in it.
static func _drop_from_team(team: TeamData, leaving: Dictionary) -> bool:
	if team == null:
		return false
	var before := team.match_players.size()
	var keep := func(a: AthleteData) -> bool: return not leaving.has(a)
	team.match_players.assign(team.match_players.filter(keep))
	team.court_players.assign(team.court_players.filter(keep))
	team.bench_players.assign(team.bench_players.filter(keep))
	return team.match_players.size() != before

# --- Intake ---------------------------------------------------------------------

static func _intake(world: SimulationWorldState, year: int, rng: RandomNumberGenerator, changed: Dictionary) -> int:
	var scale := world.generation_settings.scale if world.generation_settings != null else WorldGenerationSettings.DEFAULT_SCALE
	var squad_size := _squad_size(world)
	var talent := TalentPoolModel.new()
	var clubs_by_nation := _clubs_by_nation(world)
	var entered := 0
	for nation_id in _sorted_keys(world.leagues_by_nation):
		var nation := world.nations.get_nation(nation_id)
		if nation == null:
			continue
		var pool := talent.pool_for(nation, scale)
		var clubs: Array = clubs_by_nation.get(nation_id, [])
		var mean_facilities := 0.0
		for club in clubs:
			mean_facilities += club.facilities
		mean_facilities = mean_facilities / clubs.size() if not clubs.is_empty() else 0.0
		var number := 0
		for age in range(AthleteGenerator.MIN_AGE, AthleteGenerator.PYRAMID_MAX_AGE + 1):
			var expected := entry_share(age) * float(pool["size"])
			if expected <= 0.0:
				continue
			var count := floori(expected) + (1 if rng.randf() < expected - floorf(expected) else 0)
			for _i in range(count):
				var peak_skill := clampf(rng.randfn(float(pool["mean_skill"]), float(pool["skill_spread"])), 0.0, 60.0)
				var academy: ClubData = null
				if age <= ACADEMY_MAX_AGE and not clubs.is_empty():
					academy = _pick_academy(clubs, rng)
					peak_skill += (academy.facilities - mean_facilities) * FACILITY_SKILL_BONUS
				var athlete := AthleteGenerator.generate_entrant(rng, nation_id, peak_skill, age,
					world.first_names, world.last_names, year)
				number += 1
				athlete.athlete_id = "%s-Y%d-%04d" % [nation_id, year, number]
				world.players.append(athlete)
				if academy != null and academy.team.match_players.size() < squad_size:
					academy.team.match_players.append(athlete)
					changed[academy.team] = true
				else:
					world.free_agent_players.append(athlete)
				entered += 1
	return entered

## A club chosen with weight 0.5 + facilities.
static func _pick_academy(clubs: Array, rng: RandomNumberGenerator) -> ClubData:
	var total := 0.0
	for club in clubs:
		total += 0.5 + club.facilities
	var roll := rng.randf() * total
	for club in clubs:
		roll -= 0.5 + club.facilities
		if roll <= 0.0:
			return club
	return clubs.back()

# --- Squads and national teams --------------------------------------------------

## Clubs with room sign their nation's best free agents they can afford (E1: the wage
## demand within the club's wage room; a club short of six signs the cheapest regardless),
## top tier and best reputation first, then pick a lineup. Human managers' clubs sign their
## own. `season` is the season the new contracts start in.
static func _refill_squads(world: SimulationWorldState, changed: Dictionary, human_clubs: Array = [], season: int = 0) -> void:
	var squad_size := _squad_size(world)
	var free_by_nation := _by_nation(world.free_agent_players)
	var signed := {}
	var clubs_by_nation := _clubs_by_nation(world)
	for nation_id in _sorted_keys(clubs_by_nation):
		var clubs: Array = clubs_by_nation[nation_id].duplicate()
		clubs.sort_custom(func(a: ClubData, b: ClubData) -> bool:
			if a.tier != b.tier:
				return a.tier < b.tier
			if not is_equal_approx(a.reputation, b.reputation):
				return a.reputation > b.reputation
			return a.id < b.id)
		var free: Array = free_by_nation.get(nation_id, []).duplicate()
		free.sort_custom(func(x: AthleteData, y: AthleteData) -> bool: return x.overall() > y.overall())
		for club in clubs:
			if human_clubs.has(club.id):
				continue
			for athlete in free:
				if club.team.match_players.size() >= squad_size:
					break
				if signed.has(athlete):
					continue
				var demand := Economy.wage_demand(athlete, season) if season > 0 else 0.0
				var short: bool = club.team.match_players.size() < 6
				if season > 0 and demand > Economy.wage_room(club) and not short:
					continue
				club.team.match_players.append(athlete)
				if season > 0:
					athlete.wage = demand
					athlete.contract_until = season + 1
				changed[club.team] = true
				signed[athlete] = true
	# A club still short of six (its nation ran dry) signs the best free agents anywhere.
	var anywhere: Array = world.free_agent_players.filter(func(a: AthleteData) -> bool: return not signed.has(a))
	anywhere.sort_custom(func(x: AthleteData, y: AthleteData) -> bool: return x.overall() > y.overall())
	for club in world.clubs:
		if human_clubs.has(club.id):
			continue
		while club.team.match_players.size() < 6 and not anywhere.is_empty():
			var athlete: AthleteData = anywhere.pop_back()
			club.team.match_players.append(athlete)
			if season > 0:
				athlete.wage = Economy.wage_demand(athlete, season)
				athlete.contract_until = season + 1
			changed[club.team] = true
			signed[athlete] = true
	if not signed.is_empty():
		world.free_agent_players.assign(world.free_agent_players.filter(func(a: AthleteData) -> bool: return not signed.has(a)))
	for club in world.clubs:
		if changed.has(club.team) and club.team.match_players.size() >= 6:
			club.team.select_starting_lineup()

static func _select_national_teams(world: SimulationWorldState) -> void:
	if world.national_team_by_nation.is_empty():
		return
	var squad_size := world.generation_settings.national_squad_size if world.generation_settings != null else 14
	var by_nation := _by_nation(world.players)
	var teams: Array[TeamData] = []
	for nation_id in _sorted_keys(world.national_team_by_nation):
		var nation := world.nations.get_nation(nation_id)
		var pool: Array = by_nation.get(nation_id, []).duplicate()
		pool.sort_custom(func(x: AthleteData, y: AthleteData) -> bool: return x.overall() > y.overall())
		var team := WorldGenerator.select_national_team(nation, pool, squad_size)
		world.national_team_by_nation[nation_id] = team
		teams.append(team)
	world.national_teams = teams

# --- Helpers --------------------------------------------------------------------

static func _squad_size(world: SimulationWorldState) -> int:
	return world.generation_settings.squad_size if world.generation_settings != null else 14

static func _clubbed_athletes(world: SimulationWorldState) -> Dictionary:
	var clubbed := {}
	for club in world.clubs:
		for athlete in club.team.match_players:
			clubbed[athlete] = true
	return clubbed

static func _clubs_by_nation(world: SimulationWorldState) -> Dictionary:
	var result := {}
	for club in world.clubs:
		if not result.has(club.nation_id):
			result[club.nation_id] = []
		result[club.nation_id].append(club)
	return result

static func _by_nation(athletes: Array) -> Dictionary:
	var result := {}
	for athlete in athletes:
		if not result.has(athlete.nationality_id):
			result[athlete.nationality_id] = []
		result[athlete.nationality_id].append(athlete)
	return result

static func _sorted_keys(dictionary: Dictionary) -> Array:
	var keys := dictionary.keys()
	keys.sort()
	return keys

## [mean, standard deviation (at least 1)] of the athletes' overall ratings.
static func _mean_and_spread(athletes: Array) -> Array:
	var total := 0.0
	for athlete in athletes:
		total += athlete.overall()
	var mean := total / maxf(athletes.size(), 1.0)
	var squares := 0.0
	for athlete in athletes:
		squares += pow(athlete.overall() - mean, 2.0)
	return [mean, maxf(sqrt(squares / maxf(athletes.size(), 1.0)), 1.0)]
