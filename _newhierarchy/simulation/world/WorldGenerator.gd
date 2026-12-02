class_name WorldGenerator
extends RefCounted

## Builds a new world (W2–W5): each nation's athletes from its talent pool, its clubs and
## league pyramid, the initial rosters (best players to the best clubs, some of each
## nation's best abroad) and its national team. Deterministic: each nation draws from its
## own RNG seeded from the new game's seed and the nation id, so adding a nation doesn't
## change the others.

const NATIONAL_ROLES: Array[String] = [RoleTemplates.SETTER_ID, RoleTemplates.OUTSIDE_ID, RoleTemplates.OPPOSITE_ID,
	RoleTemplates.MIDDLE_ID, RoleTemplates.LIBERO_ID]
## How many of each role a national squad takes, in this order of picking (scarcest first).
const NATIONAL_ROLE_COUNTS := {
	RoleTemplates.SETTER_ID: 2, RoleTemplates.LIBERO_ID: 2, RoleTemplates.OPPOSITE_ID: 2,
	RoleTemplates.MIDDLE_ID: 4, RoleTemplates.OUTSIDE_ID: 4,
}
## Budget per unit of reputation per dollar of GDP per person (first guess, E3 tunes it).
const BUDGET_PER_GDP := 60.0

var talent_model := TalentPoolModel.new()

## Fills `world` from its nation catalogue and `settings`, with `seed_value` the new game's.
func generate(world: SimulationWorldState, settings: WorldGenerationSettings, seed_value: int) -> void:
	world.leagues.clear()
	world.professional_teams.clear()
	world.national_teams.clear()
	var nations := _nations(world, settings)
	var athletes_by_nation := {}
	for nation in nations:
		var rng := _rng_for(seed_value, nation.id)
		var pool := talent_model.pool_for(nation, settings.scale)
		var athletes := AthleteGenerator.generate_for_nation(rng, nation.id, int(pool["size"]),
			float(pool["mean_skill"]), float(pool["skill_spread"]), world.firstNames, world.lastNames)
		for i in range(athletes.size()):
			athletes[i].athlete_id = "%s-%05d" % [nation.id, i]
		athletes.sort_custom(func(x: AthleteStats, y: AthleteStats) -> bool: return overall(x) > overall(y))
		athletes_by_nation[nation.id] = athletes
		world.players.append_array(athletes)
		_build_clubs(world, nation, settings, athletes.size())
	_assign_rosters(world, settings, nations, athletes_by_nation)
	for nation in nations:
		var team := select_national_team(nation, athletes_by_nation[nation.id], settings.national_squad_size)
		world.national_teams.append(team)
		world.national_team_by_nation[nation.id] = team

## One number for how good an athlete is now: the mean of the five skills, a little more
## for reach. Used to rank players for rosters; not a sim rating.
static func overall(athlete: AthleteStats) -> float:
	var skills := (float(athlete.serve) + float(athlete.reception) + float(athlete.set) + float(athlete.spike) + float(athlete.block)) / 5.0
	return skills + 10.0 * (float(athlete.spikeHeight) - 3.0)

## The best squad from `pool` by role: two setters, two liberos, two opposites, four
## middles and four outsides for fourteen (fewer for a smaller squad), each picked by role
## fit; the squad is short only if the nation has fewer athletes.
static func select_national_team(nation: NationData, pool: Array, squad_size: int = 14) -> TeamData:
	var team := TeamData.new()
	team.teamName = nation.name
	var chosen: Array[AthleteStats] = []
	var counts := NATIONAL_ROLE_COUNTS.duplicate()
	var total := 0
	for role_id in counts:
		total += int(counts[role_id])
	# Trim the outsides and middles first for a smaller squad.
	while total > squad_size:
		var key := RoleTemplates.OUTSIDE_ID if int(counts[RoleTemplates.OUTSIDE_ID]) >= int(counts[RoleTemplates.MIDDLE_ID]) else RoleTemplates.MIDDLE_ID
		counts[key] = int(counts[key]) - 1
		total -= 1
	for role_id in counts:
		var role := RoleTemplates.for_id(role_id)
		var candidates: Array = pool.filter(func(athlete: AthleteStats) -> bool: return not chosen.has(athlete))
		candidates.sort_custom(func(x: AthleteStats, y: AthleteStats) -> bool: return RoleFit.fit(x, role) > RoleFit.fit(y, role))
		for i in range(mini(int(counts[role_id]), candidates.size())):
			chosen.append(candidates[i])
	team.matchPlayers.assign(chosen)
	if chosen.size() >= 6:
		team.select_starting_lineup()
	return team

func _nations(world: SimulationWorldState, settings: WorldGenerationSettings) -> Array[NationData]:
	var nations: Array[NationData] = []
	for nation in world.nations.nations:
		if settings.nation_ids.is_empty() or settings.nation_ids.has(nation.id):
			nations.append(nation)
	nations.sort_custom(func(a: NationData, b: NationData) -> bool: return a.id < b.id)
	return nations

static func _rng_for(seed_value: int, nation_id: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash("%d|%s" % [seed_value, nation_id]))
	return rng

## Clubs and tiers for a nation: one club per squad's worth of athletes, at least one
## league of the minimum size, tiers of at most `max_teams_per_tier`.
func _build_clubs(world: SimulationWorldState, nation: NationData, settings: WorldGenerationSettings, athlete_count: int) -> void:
	var club_count := clampi(athlete_count / settings.squad_size, settings.min_teams_per_tier,
		settings.max_teams_per_tier * settings.max_tiers)
	var tier_count := ceili(float(club_count) / settings.max_teams_per_tier)
	var nation_leagues: Array[LeagueData] = []
	var number := 0
	for tier in range(tier_count):
		var league := LeagueData.new()
		league.id = "%s-L%d" % [nation.id, tier + 1]
		league.nation_id = nation.id
		league.tier = tier
		league.foreign_player_cap = settings.foreign_player_cap
		var in_tier := club_count / tier_count + (1 if tier < club_count % tier_count else 0)
		for _i in range(in_tier):
			number += 1
			var club := ClubData.new()
			club.id = "%s-C%03d" % [nation.id, number]
			club.name = "%s VC %d" % [nation.name, number]
			club.nation_id = nation.id
			club.tier = tier
			club.team = TeamData.new()
			club.team.teamName = club.name
			league.clubs.append(club)
			world.clubs.append(club)
		var playoffs := 8 if tier == 0 and in_tier >= 8 else 0
		league.format = CompetitionFormat.league(true, playoffs, settings.gender)
		league.format.id = league.id
		league.format.display_name = "%s league %d" % [nation.name, tier + 1]
		nation_leagues.append(league)
		world.leagues.append(league)
	world.leagues_by_nation[nation.id] = nation_leagues

## W4: some of each nation's best athletes go abroad to the strongest clubs with room for
## foreigners; everyone else fills their own nation's clubs in order, the best squads to
## the clubs at the top. Athletes left over are free agents. Then reputation and budget
## follow the squads.
func _assign_rosters(world: SimulationWorldState, settings: WorldGenerationSettings, nations: Array[NationData],
		athletes_by_nation: Dictionary) -> void:
	var rosters := {}
	var foreigners := {}
	for club in world.clubs:
		rosters[club.id] = []
		foreigners[club.id] = 0
	# Clubs in order of attraction: top tiers of the strongest nations first.
	var nation_strength := {}
	for nation in nations:
		var top: Array = athletes_by_nation[nation.id].slice(0, settings.squad_size)
		nation_strength[nation.id] = _mean_overall(top)
	var destinations: Array = world.clubs.duplicate()
	destinations.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		if a.tier != b.tier:
			return a.tier < b.tier
		var x := float(nation_strength[a.nation_id])
		var y := float(nation_strength[b.nation_id])
		if not is_equal_approx(x, y):
			return x > y
		return a.id < b.id)
	var movers: Array = []
	for nation in nations:
		var athletes: Array = athletes_by_nation[nation.id]
		# Never so many that the nation's own clubs can't fill their squads.
		var own_clubs := world.clubs.filter(func(club: ClubData) -> bool: return club.nation_id == nation.id).size()
		var spare := maxi(athletes.size() - own_clubs * settings.squad_size, 0)
		var count := mini(floori(athletes.size() * settings.abroad_share), spare)
		movers.append_array(athletes.slice(0, count))
	movers.sort_custom(func(x: AthleteStats, y: AthleteStats) -> bool: return overall(x) > overall(y))
	var abroad := {}
	for athlete in movers:
		for club in destinations:
			if club.nation_id == athlete.nationality_id or int(foreigners[club.id]) >= settings.foreign_player_cap:
				continue
			if rosters[club.id].size() >= settings.squad_size:
				continue
			rosters[club.id].append(athlete)
			foreigners[club.id] += 1
			abroad[athlete] = true
			break
	for nation in nations:
		var staying: Array = athletes_by_nation[nation.id].filter(func(athlete: AthleteStats) -> bool: return not abroad.has(athlete))
		var clubs: Array = world.clubs.filter(func(club: ClubData) -> bool: return club.nation_id == nation.id)
		var index := 0
		for club in clubs:
			while rosters[club.id].size() < settings.squad_size and index < staying.size():
				rosters[club.id].append(staying[index])
				index += 1
		for i in range(index, staying.size()):
			world.free_agent_players.append(staying[i])
	var strongest := 0.0
	for club in world.clubs:
		club.team.matchPlayers.assign(rosters[club.id])
		var top: Array = rosters[club.id].duplicate()
		top.sort_custom(func(x: AthleteStats, y: AthleteStats) -> bool: return overall(x) > overall(y))
		club.reputation = _mean_overall(top.slice(0, 7))
		strongest = maxf(strongest, club.reputation)
	for club in world.clubs:
		club.reputation = clampf(club.reputation / strongest, 0.0, 1.0) if strongest > 0.0 else 0.0
		var nation := world.nations.get_nation(club.nation_id)
		club.budget = club.reputation * nation.gdp_per_capita * BUDGET_PER_GDP
		club.facilities = clampf(0.1 + 0.8 * club.reputation, 0.0, 1.0)
		if club.team.matchPlayers.size() >= 6:
			club.team.select_starting_lineup()
		world.professional_teams.append(club.team)

static func _mean_overall(athletes: Array) -> float:
	if athletes.is_empty():
		return 0.0
	var total := 0.0
	for athlete in athletes:
		total += overall(athlete)
	return total / athletes.size()
