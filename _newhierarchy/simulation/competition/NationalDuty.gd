class_name NationalDuty
extends RefCounted

## Players away on national duty (C5.4.1, decision 66): a player called up for a national-team
## competition played during the club season misses his club's matches for its span (its
## first to last day, CalendarClashes.span_of): in the squad and paid, but left out of every
## lineup and match, quick or detailed (TeamData.unavailable, as for E2's late registrations
## and P6.1's suspensions). He is back the day after it ends. A player who declined the
## call-up isn't in the squad, so he plays for his club. A club is never left without six:
## the players called up last (the competition's entrants in seeding order, each squad in its
## order) stay with the club once the others are away. Until A3 nobody tires from it.
##
## The players away are plain data in `world.national_duty`: {"athlete", "club", "team" (the
## national team id he plays for: "BRA", "BRA/B", "GBR"), "competition", "until" (the event's
## last day)}. The career starts them when it plays the competition (on its first day, before
## that day's club matches) and ends them on the day after "until".

## Sends the players of `entry`'s squads (a history entry of `circuit`'s, just played) who
## are at a club to national duty until `until`. Returns the duty entries started.
static func start(world: SimulationWorldState, circuit: InternationalCircuit, entry: Dictionary, until: int) -> Array[Dictionary]:
	var started: Array[Dictionary] = []
	var club_of := {}
	for club in world.clubs:
		if club.team == null:
			continue
		for athlete in club.team.match_players:
			club_of[athlete] = club
	for team_id in entry.get("entrants", []):
		var squad := squad_of(world, circuit, str(team_id))
		if squad == null:
			continue
		for athlete in squad.match_players:
			var club: ClubData = club_of.get(athlete)
			if club == null or is_away(world, athlete):
				continue
			# Six must stay: whoever would leave fewer stays with the club.
			if _available(club.team) - (0 if club.team.unavailable.has(athlete) else 1) < 6:
				continue
			var duty := {"athlete": athlete.athlete_id, "club": club.id, "team": str(team_id),
				"competition": str(entry.get("id", "")), "until": until}
			world.national_duty.append(duty)
			_sit_out(club.team, athlete)
			started.append(duty)
	return started

## The squad that played as `team_id` in the competition `circuit` has just played: the
## national team, a second team ("<nation>/B", decision 54) or Great Britain (W1.3).
static func squad_of(world: SimulationWorldState, circuit: InternationalCircuit, team_id: String) -> TeamData:
	if team_id == InternationalCircuit.GREAT_BRITAIN:
		return InternationalCircuit.great_britain_team(world)
	if team_id.ends_with(InternationalCircuit.SECOND_TEAM_SUFFIX):
		return circuit.second_teams.get(team_id) if circuit != null else null
	return world.national_team_by_nation.get(team_id)

## Ends every duty whose event ended before `day`: those players are back with their clubs.
## Returns the entries ended.
static func end_before(world: SimulationWorldState, day: int) -> Array[Dictionary]:
	var ended: Array[Dictionary] = []
	for duty in world.national_duty.duplicate():
		if int(duty["until"]) < day:
			world.national_duty.erase(duty)
			_release(world, duty)
			ended.append(duty)
	return ended

## The season is over: everyone still away is back (none should be: duty ends with its event).
static func end_season(world: SimulationWorldState) -> void:
	end_before(world, 1 << 30)

## Whether `athlete` is away on national duty.
static func is_away(world: SimulationWorldState, athlete: AthleteData) -> bool:
	return world.national_duty.any(func(duty: Dictionary) -> bool: return duty["athlete"] == athlete.athlete_id)

## `athlete`'s duty, or {} if he isn't away.
static func duty_of(world: SimulationWorldState, athlete: AthleteData) -> Dictionary:
	for duty in world.national_duty:
		if duty["athlete"] == athlete.athlete_id:
			return duty
	return {}

## Drops the duty of a player who left his club (Registrations.forget calls it).
static func forget(world: SimulationWorldState, athlete: AthleteData) -> void:
	for duty in world.national_duty.duplicate():
		if duty["athlete"] == athlete.athlete_id:
			world.national_duty.erase(duty)
			var club := _club(world, str(duty["club"]))
			if club != null:
				club.team.unavailable.erase(athlete)

## After loading a world: each player away is unavailable to his club again (the saved
## lineups already leave him out).
static func restore(world: SimulationWorldState) -> void:
	for duty in world.national_duty:
		var club := _club(world, str(duty["club"]))
		var athlete := _athlete(club, str(duty["athlete"]))
		if athlete != null:
			club.team.unavailable[athlete] = true

static func _available(team: TeamData) -> int:
	return team.match_players.filter(func(a: AthleteData) -> bool: return not team.unavailable.has(a)).size()

## Out of the lineup and off the bench. A starter means a new six (as a suspension does);
## anyone else just leaves the bench, so a human manager's six stands.
static func _sit_out(team: TeamData, athlete: AthleteData) -> void:
	team.unavailable[athlete] = true
	if team.court_players.has(athlete):
		team.select_starting_lineup()
	else:
		team.bench_players.erase(athlete)

## Back in the squad, unless he is also suspended or waits for a late registration. An AI
## club picks its six again; a human manager's six stands, with him on the bench.
static func _release(world: SimulationWorldState, duty: Dictionary) -> void:
	var club := _club(world, str(duty["club"]))
	var athlete := _athlete(club, str(duty["athlete"]))
	if athlete == null or Registrations.waiting(world, athlete) or Suspensions.is_suspended(world, athlete) \
			or Injuries.is_injured(athlete):
		return
	club.team.unavailable.erase(athlete)
	if club.team.is_human:
		if not club.team.court_players.has(athlete) and not club.team.bench_players.has(athlete):
			club.team.bench_players.append(athlete)
	else:
		club.team.select_starting_lineup()

static func _athlete(club: ClubData, athlete_id: String) -> AthleteData:
	if club == null:
		return null
	for athlete in club.team.match_players:
		if athlete.athlete_id == athlete_id:
			return athlete
	return null

static func _club(world: SimulationWorldState, club_id: String) -> ClubData:
	for club in world.clubs:
		if club.id == club_id:
			return club
	return null
