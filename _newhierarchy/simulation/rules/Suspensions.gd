class_name Suspensions
extends RefCounted

## Suspensions for later matches (P6.1, the competition's side of P6's sanctions). A player
## disqualified in a match (rule 21.3.3) also misses his club's next
## MATCHES_FOR_DISQUALIFICATION matches of the same competition: in the squad and paid, but
## left out of every lineup and match (TeamData.unavailable, as for E2's late registrations).
## A suspension not served by the season's end lapses, so nothing carries into a league the
## club may have left by promotion or relegation; one whose player leaves the club lapses too.
## Coaches are disqualified too (E4's outbursts) but nobody takes them off, so only athletes
## are suspended.
##
## The suspensions in force are plain data in `world.suspensions`:
## {"athlete", "club", "competition" (the competition's id), "matches" (still to miss)}.
## The career records a match's disqualifications when it is played (maybe on a worker
## thread) and applies them with its result (`after_match`), on the main thread.

## First guess (decision 64: balance waits): one match, as the FIVB's own competitions
## suspend a disqualified player automatically for the next.
const MATCHES_FOR_DISQUALIFICATION := 1

## The athletes disqualified in a finished match, as [{"club", "athlete"}] with the clubs
## that played as `home` (slot a) and `away` (slot b). Reads the match only, so it may run
## on the worker thread that played it.
static func disqualified(sim: MatchSimulation, home: String, away: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for event in sim.match_events():
		if str(event.get("type", "")) != "sanction" or str(event.get("sanction", "")) != Sanctions.DISQUALIFICATION:
			continue
		# The member is an athlete key (MatchStatsRecorder.athlete_key: the athlete's id), "coach"
		# or "" for the team; after_match drops any key that isn't one of the club's athletes.
		var member := str(event.get("member", ""))
		if member.is_empty() or member == MatchSimulation.COACH_MEMBER:
			continue
		found.append({"club": home if str(event.get("team", "a")) == "a" else away, "athlete": member})
	return found

## A match of `competition` between the clubs in `clubs` has been played: their suspended
## players have now missed it, and the match's `disqualifications` (from `disqualified`)
## suspend theirs. Returns the new or lengthened suspensions; `changed` (if given) gains
## "changed": true when any squad changed, so anything played ahead must go (P2).
static func after_match(world: SimulationWorldState, competition: String, clubs: Array, disqualifications: Array,
		changed: Dictionary = {}) -> Array[Dictionary]:
	for entry in world.suspensions.duplicate():
		if str(entry["competition"]) != competition or not clubs.has(entry["club"]):
			continue
		entry["matches"] = int(entry["matches"]) - 1
		if int(entry["matches"]) <= 0:
			world.suspensions.erase(entry)
			_release(world, entry)
			changed["changed"] = true
	var added: Array[Dictionary] = []
	for found in disqualifications:
		var club := _club(world, str(found["club"]))
		var athlete := _athlete(club, str(found["athlete"]))
		if athlete == null:
			continue
		var entry := _entry(world, athlete.athlete_id, competition)
		if entry.is_empty():
			entry = {"athlete": athlete.athlete_id, "club": club.id, "competition": competition, "matches": 0}
			world.suspensions.append(entry)
		entry["matches"] = int(entry["matches"]) + MATCHES_FOR_DISQUALIFICATION
		_sit_out(club.team, athlete)
		added.append(entry)
		changed["changed"] = true
	return added

## Whether `athlete` is suspended.
static func is_suspended(world: SimulationWorldState, athlete: AthleteData) -> bool:
	return world.suspensions.any(func(entry: Dictionary) -> bool: return entry["athlete"] == athlete.athlete_id)

## The suspensions `athlete` still has to serve (one per competition), for the screens to
## read (P6.2): copies, so a screen can't change them.
static func of(world: SimulationWorldState, athlete: AthleteData) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry in world.suspensions:
		if entry["athlete"] == athlete.athlete_id:
			found.append((entry as Dictionary).duplicate())
	return found

## Drops the suspensions of a player who left his club (sold, released or loaned out;
## Registrations.forget calls it).
static func forget(world: SimulationWorldState, athlete: AthleteData) -> void:
	for entry in world.suspensions.duplicate():
		if entry["athlete"] == athlete.athlete_id:
			world.suspensions.erase(entry)
			var club := _club(world, str(entry["club"]))
			if club != null:
				club.team.unavailable.erase(athlete)

## The season is over: every suspension not yet served lapses. Returns how many did.
static func end_season(world: SimulationWorldState) -> int:
	var lapsed := world.suspensions.size()
	for entry in world.suspensions.duplicate():
		world.suspensions.erase(entry)
		_release(world, entry)
	return lapsed

## After loading a world: each suspended player is unavailable to his club again (the
## saved lineups already leave him out).
static func restore(world: SimulationWorldState) -> void:
	for entry in world.suspensions:
		var club := _club(world, str(entry["club"]))
		var athlete := _athlete(club, str(entry["athlete"]))
		if athlete != null:
			club.team.unavailable[athlete] = true

## Out of the lineup and off the bench. A starter means a new six (as a late registration
## does); anyone else just leaves the bench, so a human manager's six stands.
static func _sit_out(team: TeamData, athlete: AthleteData) -> void:
	team.unavailable[athlete] = true
	if team.court_players.has(athlete):
		team.select_starting_lineup()
	else:
		team.bench_players.erase(athlete)

## Back in the squad, unless he also waits for a late registration or is away on national
## duty (C5.4.1). An AI club picks its six again; a human manager's six stands, with him on
## the bench.
static func _release(world: SimulationWorldState, entry: Dictionary) -> void:
	var club := _club(world, str(entry["club"]))
	var athlete := _athlete(club, str(entry["athlete"]))
	if athlete == null or Registrations.waiting(world, athlete) or NationalDuty.is_away(world, athlete) \
			or Injuries.is_injured(athlete):
		return
	club.team.unavailable.erase(athlete)
	if club.team.is_human:
		if not club.team.court_players.has(athlete) and not club.team.bench_players.has(athlete):
			club.team.bench_players.append(athlete)
	else:
		club.team.select_starting_lineup()

static func _entry(world: SimulationWorldState, athlete_id: String, competition: String) -> Dictionary:
	for entry in world.suspensions:
		if entry["athlete"] == athlete_id and str(entry["competition"]) == competition:
			return entry
	return {}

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
