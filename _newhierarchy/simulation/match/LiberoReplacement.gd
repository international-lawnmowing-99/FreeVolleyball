class_name LiberoReplacement
extends RefCounted

## The libero as a substitution rule (M6, docs/role-model.md 2.7; rules 19.2–19.3).
##
## - **Designation:** before the match each team names its liberos from the squad: up to
##   the profile's `max_liberos`, and two when the squad is at least
##   `two_liberos_required_from_squad`. The AI picks the bench players who fit the
##   libero role best. One of them is the acting libero; a LIBERO_CHANGE swaps them.
## - **Replacement:** between rallies the acting libero replaces a back-row player and
##   takes their place in the rotation. Which player is a team setting
##   (`TeamStrategy.libero_replaces_role_id`, the middle blocker by default). A libero
##   can't serve here (FIVB), so they don't come in for the player about to serve, and
##   leave before rotating into the front row or into the service position. The
##   replaced player is the only one who may come back for them.
## - **Pacing:** a completed rally must separate two replacements (19.3.2.1), except a
##   replacement the rules force (the libero would be in the front row or serving).
## - Replacements are not substitutions: the ledger never sees them.
##
## On court the libero plays the team's libero role (`TeamMatchData.libero_role`) and
## takes no system slot; the replaced player's slot is kept for their return.
## RoleResolver's rules filter applies the libero restrictions (no block, no attack
## above the net, no serve).

const EVENT_TYPE := "libero_replacement"

## How many liberos a squad of `squad_size` names under `rules`.
static func libero_count(squad_size: int, rules: RulesProfile) -> int:
	if rules.max_liberos <= 0 or squad_size <= 6:
		return 0
	var wanted := 1
	if rules.two_liberos_required_from_squad > 0 and squad_size >= rules.two_liberos_required_from_squad:
		wanted = 2
	return mini(mini(wanted, rules.max_liberos), squad_size - 6)

## AI designation: the bench players with the best fit for the libero role. Does
## nothing if the team already has liberos (a human manager's choice, later G5).
static func designate(match_data: TeamMatchData, rules: RulesProfile) -> void:
	if not match_data.liberos.is_empty():
		_ensure_acting(match_data)
		return
	var count := libero_count(match_data.squad_size(), rules)
	var candidates: Array[AthleteStats] = match_data.bench_players.duplicate()
	var role := match_data.libero_role
	candidates.sort_custom(func(x: AthleteStats, y: AthleteStats) -> bool:
		return RoleFit.fit(x, role) > RoleFit.fit(y, role))
	for i in range(mini(count, candidates.size())):
		match_data.liberos.append(candidates[i])
	_ensure_acting(match_data)

## The replacements before the next rally, applied to `match_data`. `serving` is
## whether the team serves the next rally; `next_rally` its number. Returns the events.
static func before_rally(match_data: TeamMatchData, serving: bool, next_rally: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if match_data.acting_libero == null:
		return events
	var forced := false
	if match_data.libero_on_court != null:
		var position := match_data.court_players.find(match_data.libero_on_court) + 1
		if _must_leave(position, serving):
			events.append(_swap_out(match_data, next_rally))
			forced = true
	if match_data.libero_on_court == null and not forced \
			and match_data.last_libero_replacement_rally < next_rally - 1:
		var target := replacement_target(match_data, serving)
		if target != null:
			events.append(_swap_in(match_data, target, next_rally))
	return events

## Takes the libero off before a set break so the lineup is the system's six again.
## Returns the event, or {} if the libero wasn't on court.
static func withdraw(match_data: TeamMatchData, next_rally: int) -> Dictionary:
	if match_data.libero_on_court == null:
		return {}
	return _swap_out(match_data, next_rally)

## Swaps the libero on court (if any) for the new acting libero (LIBERO_CHANGE).
static func change_acting(match_data: TeamMatchData, new_libero: AthleteStats) -> void:
	var on_court := match_data.libero_on_court
	match_data.acting_libero = new_libero
	if on_court == null or on_court == new_libero:
		return
	var index := match_data.court_players.find(on_court)
	match_data.court_players[index] = new_libero
	match_data.bench_players.erase(new_libero)
	match_data.bench_players.append(on_court)
	match_data.role_slots.erase(on_court)
	match_data.role_slots[new_libero] = -1
	match_data.libero_on_court = new_libero
	match_data._sync_rotation_positions()

## The back-row player the libero would replace now, or null: the first court player in
## the back row whose role is the one the team replaces, apart from the next server.
static func replacement_target(match_data: TeamMatchData, serving: bool) -> AthleteStats:
	var role_id := match_data.libero_replaces_role_id()
	if role_id.is_empty():
		return null
	for index in range(match_data.court_players.size()):
		var position := index + 1
		if _must_leave(position, serving):
			continue
		var athlete := match_data.court_players[index]
		if match_data.is_libero(athlete):
			continue
		if RoleResolver.role_of(match_data, athlete).id == role_id:
			return athlete
	return null

## Front-row spots are off limits to the libero, and so is the service spot when the
## team is about to serve.
static func _must_leave(position: int, serving: bool) -> bool:
	return CourtCoordinateSystem.is_front_court(position) or (position == 1 and serving)

static func _swap_in(match_data: TeamMatchData, target: AthleteStats, next_rally: int) -> Dictionary:
	var libero := match_data.acting_libero
	var index := match_data.court_players.find(target)
	match_data.libero_replaced_slot = RoleResolver.slot_for(match_data, target)
	match_data.court_players[index] = libero
	match_data.bench_players.erase(libero)
	match_data.bench_players.append(target)
	match_data.role_slots.erase(target)
	match_data.role_slots[libero] = -1
	match_data.libero_on_court = libero
	match_data.libero_replaced = target
	match_data.last_libero_replacement_rally = next_rally
	match_data._sync_rotation_positions()
	return _event(match_data, "in", libero, target, index + 1, next_rally)

static func _swap_out(match_data: TeamMatchData, next_rally: int) -> Dictionary:
	var libero := match_data.libero_on_court
	var returning := match_data.libero_replaced
	var index := match_data.court_players.find(libero)
	match_data.court_players[index] = returning
	match_data.bench_players.erase(returning)
	match_data.bench_players.append(libero)
	match_data.role_slots.erase(libero)
	if match_data.libero_replaced_slot >= 0:
		match_data.role_slots[returning] = match_data.libero_replaced_slot
	match_data.libero_on_court = null
	match_data.libero_replaced = null
	match_data.libero_replaced_slot = -1
	match_data.last_libero_replacement_rally = next_rally
	match_data._sync_rotation_positions()
	return _event(match_data, "out", libero, returning, index + 1, next_rally)

static func _event(match_data: TeamMatchData, direction: String, libero: AthleteStats, player: AthleteStats,
		position: int, next_rally: int) -> Dictionary:
	return {
		"type": EVENT_TYPE,
		"team": match_data.team_slot,
		"direction": direction,
		"libero": MatchStatsRecorder.athlete_key(libero),
		"player": MatchStatsRecorder.athlete_key(player),
		"position": position,
		"before_rally": next_rally,
		"applied": true,
	}

static func _ensure_acting(match_data: TeamMatchData) -> void:
	if match_data.acting_libero == null and not match_data.liberos.is_empty():
		match_data.acting_libero = match_data.liberos[0]
