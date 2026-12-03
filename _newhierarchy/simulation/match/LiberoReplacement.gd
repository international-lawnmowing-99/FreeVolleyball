class_name LiberoReplacement
extends RefCounted

## The libero as a substitution rule (M6, docs/role-model.md 2.7; FIVB rules 19.2–19.4).
##
## - **Designation (19.1):** a team may name up to two liberos (the profile's
##   `max_liberos`), and must name two when its squad is larger than twelve
##   (`two_liberos_required_from_squad`). The AI names one, or two when it must or when the
##   strategy asks for two (`TeamStrategy.libero_count_preference`), choosing the bench
##   players who fit the libero role best. With two, the better passer is first.
## - **Plan:** which libero plays and whom they replace comes from the team's LiberoPlan,
##   separately for the rallies it receives and the rallies it serves. Any back-row player
##   may be replaced (19.3.1.1), by role, by being the weakest passer, or by system slot.
##   The AI uses one libero for the back-row middle, or with two liberos the passer when
##   receiving and the defender when serving.
## - **Replacements (19.3.2):** unlimited, between rallies only, and only for back-row
##   players. The libero may be replaced only by the player they replaced or by the other
##   libero (a libero exchange). A completed rally must separate two replacements, except
##   when the rules force one: a libero rotating into the front row, or into the service
##   spot when the competition doesn't let liberos serve (FIVB doesn't:
##   `RulesProfile.libero_may_serve`). A forced exit is not followed by an entry before the
##   next rally.
## - Replacements are not substitutions: the ledger never sees them.
##
## On court a libero plays the team's libero role (`TeamMatchData.libero_role`) and takes
## no system slot; the replaced player's slot is kept for their return. RoleResolver's
## rules filter applies the libero restrictions (no block, no attack above the net).

const EVENT_TYPE := "libero_replacement"

## How many liberos a squad of `squad_size` names under `rules`: two when the rules make
## it mandatory, else `preferred` (one by default), never more than the rules allow or
## than leaves six others.
static func libero_count(squad_size: int, rules: RulesProfile, preferred: int = 1) -> int:
	if rules.max_liberos <= 0 or squad_size <= 6:
		return 0
	var wanted := clampi(preferred, 0, 2)
	if rules.two_liberos_required_from_squad > 0 and squad_size >= rules.two_liberos_required_from_squad:
		wanted = 2
	return mini(mini(wanted, rules.max_liberos), squad_size - 6)

## AI designation and the team's plan. Keeps liberos a manager already named (G5 later);
## keeps the strategy's LiberoPlan if it has one, else picks one for the liberos named.
static func designate(match_data: TeamMatchData, rules: RulesProfile) -> void:
	match_data.libero_may_serve = rules.libero_may_serve
	if match_data.liberos.is_empty():
		var preferred := match_data.strategy.libero_count_preference if match_data.strategy != null else 1
		var count := libero_count(match_data.squad_size(), rules, preferred)
		var candidates: Array[AthleteData] = match_data.bench_players.duplicate()
		var role := match_data.libero_role
		candidates.sort_custom(func(x: AthleteData, y: AthleteData) -> bool:
			return RoleFit.fit(x, role) > RoleFit.fit(y, role))
		# A manager's chosen libero (G5) goes to the front of the list.
		var choice := match_data.strategy.libero_choice if match_data.strategy != null else ""
		var picked := -1
		for i in range(candidates.size()):
			if candidates[i].athlete_id == choice:
				picked = i
		if picked > 0:
			candidates.push_front(candidates.pop_at(picked))
		var chosen: Array[AthleteData] = candidates.slice(0, mini(count, candidates.size()))
		# The better passer first: the plan's receiving libero (a chosen libero stays first).
		chosen.sort_custom(func(x: AthleteData, y: AthleteData) -> bool:
			if x.athlete_id == choice or y.athlete_id == choice:
				return x.athlete_id == choice
			return float(x.reception) > float(y.reception))
		match_data.liberos.assign(chosen)
	var plan: LiberoPlan = match_data.strategy.libero_plan if match_data.strategy != null else null
	if plan == null:
		var style := match_data.strategy.libero_style if match_data.strategy != null else LiberoPlan.STYLE_AUTO
		plan = LiberoPlan.for_style(style, match_data.liberos.size())
	match_data.libero_plan = plan
	if match_data.acting_libero == null and not match_data.liberos.is_empty():
		match_data.acting_libero = match_data.liberos[0]

## The replacements before the next rally, applied to `match_data`. `serving` is whether
## the team serves the next rally; `next_rally` its number. Returns the events (at most
## one: a forced exit, a voluntary exit, an exchange or an entry).
static func before_rally(match_data: TeamMatchData, serving: bool, next_rally: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if match_data.liberos.is_empty():
		return events
	var on_court := match_data.libero_on_court
	if on_court != null:
		var position := match_data.court_players.find(on_court) + 1
		if _must_leave(match_data, position, serving) or not match_data.is_available(on_court):
			events.append(_swap_out(match_data, next_rally))
			return events
	# 19.3.2.1: a completed rally between two replacements.
	if match_data.last_libero_replacement_rally >= next_rally:
		return events
	var situation := LiberoPlan.SERVING if serving else LiberoPlan.RECEIVING
	var libero := libero_for(match_data, situation)
	var target := replacement_target(match_data, serving)
	if on_court != null:
		if libero == null or target == null or target != match_data.libero_replaced:
			# Not wanted, or wanted elsewhere: off now, on again after the next rally.
			events.append(_swap_out(match_data, next_rally))
		elif libero != on_court:
			events.append(_exchange(match_data, libero, next_rally))
		return events
	if libero != null and target != null:
		events.append(_swap_in(match_data, libero, target, next_rally))
	return events

## Takes the libero off before a set break so the lineup is the system's six again.
## Returns the event, or {} if no libero was on court.
static func withdraw(match_data: TeamMatchData, next_rally: int) -> Dictionary:
	if match_data.libero_on_court == null:
		return {}
	return _swap_out(match_data, next_rally)

## LIBERO_CHANGE: the team plays with `new_libero` in every situation from now on. If the
## other libero is on court they swap now (a libero exchange) when the pacing rule allows,
## else at the next decision point that does. `next_rally` is the rally about to start.
static func change_acting(match_data: TeamMatchData, new_libero: AthleteData, next_rally: int = -1) -> Dictionary:
	var index := match_data.liberos.find(new_libero)
	if index < 0:
		return {}
	var plan: LiberoPlan = match_data.libero_plan.duplicate() if match_data.libero_plan != null else LiberoPlan.standard()
	if plan.receiving_libero >= 0:
		plan.receiving_libero = index
	if plan.serving_libero >= 0:
		plan.serving_libero = index
	match_data.libero_plan = plan
	match_data.acting_libero = new_libero
	var on_court := match_data.libero_on_court
	if on_court == null or on_court == new_libero:
		return {}
	if next_rally < 0:
		next_rally = match_data.last_libero_replacement_rally + 1
	if match_data.last_libero_replacement_rally >= next_rally:
		return {}
	return _exchange(match_data, new_libero, next_rally)

## The libero the plan uses in `situation` (LiberoPlan.RECEIVING or SERVING), or null:
## the plan's libero if available, else another available libero.
static func libero_for(match_data: TeamMatchData, situation: String) -> AthleteData:
	var plan := match_data.libero_plan if match_data.libero_plan != null else LiberoPlan.standard()
	var index := plan.libero_index(situation)
	if index < 0:
		return null
	if index < match_data.liberos.size() and match_data.is_available(match_data.liberos[index]):
		return match_data.liberos[index]
	for libero in match_data.liberos:
		if match_data.is_available(libero):
			return libero
	return null

## The back-row player the libero should be replacing for the next rally, by the plan's
## priorities, or null. The libero's own spot counts as the replaced player's.
static func replacement_target(match_data: TeamMatchData, serving: bool) -> AthleteData:
	var plan := match_data.libero_plan if match_data.libero_plan != null else LiberoPlan.standard()
	var candidates: Array[AthleteData] = []
	for index in range(match_data.court_players.size()):
		if _must_leave(match_data, index + 1, serving):
			continue
		var athlete := match_data.court_players[index]
		if athlete == match_data.libero_on_court:
			athlete = match_data.libero_replaced
		if athlete == null or match_data.is_libero(athlete) or not match_data.is_available(athlete):
			continue
		candidates.append(athlete)
	for wanted in plan.replaces(LiberoPlan.SERVING if serving else LiberoPlan.RECEIVING):
		var found := _match(match_data, candidates, wanted)
		if found != null:
			return found
	return null

static func _match(match_data: TeamMatchData, candidates: Array[AthleteData], wanted: String) -> AthleteData:
	if wanted == LiberoPlan.WEAKEST_PASSER:
		var weakest: AthleteData = null
		for athlete in candidates:
			if _is_setter(match_data, athlete):
				continue
			if weakest == null or float(athlete.reception) < float(weakest.reception):
				weakest = athlete
		return weakest
	for athlete in candidates:
		if wanted == LiberoPlan.ANY:
			if not _is_setter(match_data, athlete):
				return athlete
		elif wanted.begins_with("slot:"):
			if _slot_of(match_data, athlete) == int(wanted.trim_prefix("slot:")):
				return athlete
		elif _role_of(match_data, athlete).id == wanted:
			return athlete
	return null

static func _is_setter(match_data: TeamMatchData, athlete: AthleteData) -> bool:
	return _role_of(match_data, athlete).set_priority == PlayerRoleDefinition.SetPriority.PRIMARY

static func _slot_of(match_data: TeamMatchData, athlete: AthleteData) -> int:
	if athlete == match_data.libero_replaced:
		return match_data.libero_replaced_slot
	return RoleResolver.slot_for(match_data, athlete)

static func _role_of(match_data: TeamMatchData, athlete: AthleteData) -> PlayerRoleDefinition:
	if athlete == match_data.libero_replaced and match_data.libero_replaced_slot >= 0:
		return RoleResolver.system_for(match_data).role_for_slot(match_data.libero_replaced_slot)
	return RoleResolver.role_of(match_data, athlete)

## Front-row spots are off limits to the libero, and so is the service spot when the team
## is about to serve and the competition doesn't let liberos serve.
static func _must_leave(match_data: TeamMatchData, position: int, serving: bool) -> bool:
	return CourtCoordinateSystem.is_front_court(position) or (position == 1 and serving and not match_data.libero_may_serve)

static func _swap_in(match_data: TeamMatchData, libero: AthleteData, target: AthleteData, next_rally: int) -> Dictionary:
	var index := match_data.court_players.find(target)
	match_data.libero_replaced_slot = RoleResolver.slot_for(match_data, target)
	match_data.court_players[index] = libero
	match_data.bench_players.erase(libero)
	match_data.bench_players.append(target)
	match_data.role_slots.erase(target)
	match_data.role_slots[libero] = -1
	match_data.libero_on_court = libero
	match_data.libero_replaced = target
	match_data.acting_libero = libero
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

## One libero for the other in the same spot (19.3.2.2); the replaced player stays the same.
static func _exchange(match_data: TeamMatchData, incoming: AthleteData, next_rally: int) -> Dictionary:
	var outgoing := match_data.libero_on_court
	var index := match_data.court_players.find(outgoing)
	match_data.court_players[index] = incoming
	match_data.bench_players.erase(incoming)
	match_data.bench_players.append(outgoing)
	match_data.role_slots.erase(outgoing)
	match_data.role_slots[incoming] = -1
	match_data.libero_on_court = incoming
	match_data.acting_libero = incoming
	match_data.last_libero_replacement_rally = next_rally
	match_data._sync_rotation_positions()
	var event := _event(match_data, "exchange", incoming, match_data.libero_replaced, index + 1, next_rally)
	event["libero_out"] = MatchStatsRecorder.athlete_key(outgoing)
	return event

static func _event(match_data: TeamMatchData, direction: String, libero: AthleteData, player: AthleteData,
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
