class_name Registrations
extends RefCounted

## Late registrations (E2): a league's window may say that a player registered in it plays
## only from a later round of the regular season (Data/transfer_windows.json's
## `eligible_from_round`). Italy's does: a player signed after the Volley Mercato (15 July)
## plays from the fourth round, if he is Italian or played in the league last season (a
## foreign player new to it plays at once). Until then he is in the squad, paid, but left out
## of every lineup and match (TeamData.unavailable).
##
## The registrations waiting are plain data in `world.late_registrations`:
## {"athlete", "club", "league" (the league competition's id), "from_round"}. LiveSeason
## releases them when the league's first match of that round comes up.

## Registers `athlete`, just joined `club` (from a club of `previous_nation`, "" for none),
## on `day`. Returns the round he plays from, or 0 when he plays at once.
static func register(world: SimulationWorldState, club: ClubData, athlete: AthleteData, previous_nation: String, day: int) -> int:
	var league := Economy.league_of(world, club)
	if league == null:
		return 0
	var window := TransferWindows.open_on(league.transfer_windows, day)
	if window.has("max_signings"):
		var key := _window_key(club, window, day)
		world.window_signings[key] = int(world.window_signings.get(key, 0)) + 1
	var from_round := int(window.get("eligible_from_round", 0))
	if from_round <= 1 or (athlete.nationality_id != club.nation_id and previous_nation != club.nation_id):
		return 0
	world.late_registrations.append({"athlete": athlete.athlete_id, "club": club.id, "league": league.id, "from_round": from_round})
	club.team.unavailable[athlete] = true
	club.team.select_starting_lineup()
	return from_round

## Why `club` can't sign anyone more in the window open on `day` (its `max_signings`, such
## as Italy's one extra registration until 20 March), or "".
static func limit_problem(world: SimulationWorldState, club: ClubData, day: int) -> String:
	var league := Economy.league_of(world, club)
	if league == null:
		return ""
	var window := TransferWindows.open_on(league.transfer_windows, day)
	if not window.has("max_signings"):
		return ""
	var most := int(window["max_signings"])
	if int(world.window_signings.get(_window_key(club, window, day), 0)) >= most:
		return "the %s allows %d signing%s, and you've made %s" % [window["name"], most, "" if most == 1 else "s",
			"it" if most == 1 else "them"]
	return ""

static func _window_key(club: ClubData, window: Dictionary, day: int) -> String:
	return "%s|%s|%d" % [club.id, window["name"], int(TransferWindows.dates(window, day).get("opens", day))]

## Whether `athlete` waits for a late registration.
static func waiting(world: SimulationWorldState, athlete: AthleteData) -> bool:
	return world.late_registrations.any(func(entry: Dictionary) -> bool: return entry["athlete"] == athlete.athlete_id)

## A match of `competition_id`'s regular season (stage 0) round `round` comes up, or a
## later stage: every registration waiting for it is released. Returns whether any was.
static func release(world: SimulationWorldState, competition_id: String, stage: int, round: int) -> bool:
	var released := false
	for entry in world.late_registrations.duplicate():
		if entry["league"] != competition_id or (stage == 0 and round < int(entry["from_round"])):
			continue
		world.late_registrations.erase(entry)
		var club := _club(world, str(entry["club"]))
		if club == null:
			continue
		for athlete in club.team.unavailable.keys():
			# P6.1: a player also suspended stays out until he has served it; C5.4.1: one away
			# on national duty until he is back.
			if (athlete as AthleteData).athlete_id == entry["athlete"] and not Suspensions.is_suspended(world, athlete) \
					and not NationalDuty.is_away(world, athlete) and not Injuries.is_injured(athlete):
				club.team.unavailable.erase(athlete)
		club.team.select_starting_lineup()
		released = true
	return released

## Drops a registration whose player left the club (sold, released or loaned out), and
## any suspension (P6.1) or national duty (C5.4.1) he had there.
static func forget(world: SimulationWorldState, athlete: AthleteData) -> void:
	Suspensions.forget(world, athlete)
	NationalDuty.forget(world, athlete)
	for entry in world.late_registrations.duplicate():
		if entry["athlete"] == athlete.athlete_id:
			world.late_registrations.erase(entry)
			var club := _club(world, str(entry["club"]))
			if club != null:
				club.team.unavailable.erase(athlete)

## After loading a world: each waiting player is unavailable to his club again (the saved
## lineups already leave him out).
static func restore(world: SimulationWorldState) -> void:
	for entry in world.late_registrations:
		var club := _club(world, str(entry["club"]))
		if club == null:
			continue
		for athlete in club.team.match_players:
			if athlete.athlete_id == entry["athlete"]:
				club.team.unavailable[athlete] = true

static func _club(world: SimulationWorldState, club_id: String) -> ClubData:
	for club in world.clubs:
		if club.id == club_id:
			return club
	return null
