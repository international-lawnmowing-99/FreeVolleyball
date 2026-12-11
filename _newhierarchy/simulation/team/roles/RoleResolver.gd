extends RefCounted
class_name RoleResolver

## What is this player asked and allowed to do right now? (docs/role-model.md 2.4, 2.5)
##
## `behaviours_for()` resolves the layers from most general to most specific:
## 1. the role of the player's system slot (`TeamSystem.slot_roles`);
## 2. the role's out-of-system patch, when the team is out of system;
## 3. the system's rotation and phase exceptions;
## 4. the match's own tactic changes (`TeamMatchData.role_exceptions`, M7 commands);
## 5. `CURRENT` turned into the lane of the player's court position;
## 6. the rules filter: what the laws forbid (back-row blocking, libero restrictions),
##    applied after every choice and never editable;
## 7. the rally situation: a switch the player can't reach in time doesn't happen
##    (decided 2026-12-01: "switch only if you can reach the spot before your next
##    contact there; otherwise play where you are").
##
## `setter_for()` walks the second-ball priorities: PRIMARY (the back-row one first,
## as in a 6-2), then BACKUP, then EMERGENCY by setting skill, skipping whoever played
## the first ball or can't reach it.
##
## Slots are match-local (`TeamMatchData.role_slots`): the starting lineup is in slot
## order (M5h), and a substitute takes the slot the command gives them. An athlete on
## court without a slot takes the free slot they fit best (`RoleFit`). Without match data
## there are no slots, and the player gets a blank role (no behaviours).
##
## The `situation` dictionary (all keys optional):
## - `in_system` (bool, default true): false applies the out-of-system patches;
## - `first_contact` (AthleteData): who played the first ball, so can't set;
## - `can_reach` (Callable(athlete, field: String, lane: int) -> bool): whether the
##   player can get to a switched lane before their next contact there;
## - `can_reach_ball` (Callable(athlete) -> bool): whether a setter can get to the second
##   ball.

const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")

## Rules the filter applied, as reported in `rules_applied`: where the laws overrode a
## behaviour the player's role or the manager asked for.
const RULE_LIBERO_NO_ATTACK := "libero_no_attack"
const RULE_LIBERO_NO_BLOCK := "libero_no_block"
## setter_for's mark for a key it hasn't answered yet this rally (an answer may be null).
const NOT_CACHED := "not cached"
## The default situation: one shared empty dictionary rather than a new one at every call.
const NO_SITUATION := {}

static var _blank: PlayerRoleDefinition
static var _default_system: TeamSystem

## The player's resolved instructions. Every behaviour field (lanes and slots are
## concrete, never `CURRENT`), plus:
## - `slot`, `rotation`, `physical_position`, `is_front_row`, `role_name`, `in_system`;
## - `attack_lane`: the lane they attack from in their current row (`NONE`: not an
##   option); `decoy_lane` stays usable from either row;
## - `is_libero`, `may_serve`, `may_block`, `may_attack_above_net`, and
##   `front_zone_overhand_set_attackable` (false for a libero: their overhand set from in
##   front of the 3 m line can't be attacked above the net);
## - `holds_position` (a patch turned switching off), `switches_skipped` (fields the
##   reach fallback reset), `rules_applied` (the rules that removed something).
static func behaviours_for(team_match_data: TeamMatchData, athlete: AthleteData, phase: int = RoleException.Phase.RECEIVE, situation: Dictionary = NO_SITUATION) -> Dictionary:
	# P2: during a rally nothing these depend on changes (slots, rotation, exceptions,
	# liberos), so the engine turns on a per-rally cache. Cached answers are shared and
	# read-only (copying each was about 5 % of a background rally). The usual call, with no
	# situation, is kept across rallies too (TeamMatchData.resolved_behaviours), by athlete
	# and phase; one with a situation (which may hold a reach check) only for the rally.
	if team_match_data != null and team_match_data.behaviour_cache != null and athlete != null:
		var cache: Dictionary = team_match_data.behaviour_cache
		var by_phase: Variant
		var key: Variant = phase
		if situation.is_empty() or _situation_is_plain(situation):
			by_phase = team_match_data.resolved_behaviours.get(athlete)
			if by_phase == null:
				by_phase = {}
				team_match_data.resolved_behaviours[athlete] = by_phase
		else:
			by_phase = cache
			key = "%d|%d|%d" % [athlete.get_instance_id(), phase, hash(situation)]
		var cached: Variant = (by_phase as Dictionary).get(key)
		if cached == null:
			cached = _resolve_behaviours(team_match_data, athlete, phase, situation)
			(cached as Dictionary).make_read_only()
			by_phase[key] = cached
		return cached
	return _resolve_behaviours(team_match_data, athlete, phase, situation)

## Whether a situation resolves as no situation at all: only `in_system` (when false) and
## `can_reach` change the answer, so setter_for's {"first_contact": …} shares the kept
## answers (P2: resolving those afresh each rally was about 9 % of a background rally).
static func _situation_is_plain(situation: Dictionary) -> bool:
	return not situation.has("can_reach") and bool(situation.get("in_system", true))

static func _resolve_behaviours(team_match_data: TeamMatchData, athlete: AthleteData, phase: int, situation: Dictionary) -> Dictionary:
	if athlete == null:
		return {}
	var in_system := bool(situation.get("in_system", true))
	var position := int(clamp(athlete.rotation_position, 1, 6))
	var slot := slot_for(team_match_data, athlete)
	var system := system_for(team_match_data)
	var result: Dictionary
	var rotation := 0
	if is_libero(team_match_data, athlete) and slot < 0:
		result = TeamSystem.resolve(team_match_data.libero_role, -1, 0, position, phase, in_system, [])
	elif slot >= 0:
		rotation = TeamSystem.rotation_for(slot, position)
		var match_exceptions: Array = team_match_data.role_exceptions if team_match_data != null else []
		result = system.instructions_for(slot, rotation, phase, in_system, match_exceptions)
	else:
		result = TeamSystem.resolve(_blank_role(), -1, 0, position, phase, in_system, [])
	# G4.1: the manager's in-match receive priority for this player, if any.
	if team_match_data != null and not team_match_data.receive_priorities.is_empty():
		var override: Variant = team_match_data.receive_priorities.get(MatchStatsRecorder.athlete_key(athlete))
		if override != null:
			result["receive_priority"] = int(override)
	result["slot"] = slot
	result["rotation"] = rotation
	result["in_system"] = in_system
	result["is_front_row"] = CourtCoordinateSystem.is_front_court(position)
	apply_rules(result, is_libero(team_match_data, athlete))
	apply_situation(result, athlete, situation)
	result["attack_lane"] = result.front_attack_lane if result.is_front_row else result.back_attack_lane
	return result

## Layer 6. Removes what the laws of the game forbid. A block lane describes what the
## player does in the front row, so in the back row it simply doesn't apply (not
## recorded); a libero designation overrides what the role asks for (recorded).
static func apply_rules(instructions: Dictionary, libero: bool) -> void:
	var rules: Array[String] = []
	if not instructions.is_front_row:
		instructions.block_lane = Role.Lane.NONE
		instructions.block_can_shift_to = []
	if libero:
		if int(instructions.front_attack_lane) != Role.Lane.NONE or int(instructions.back_attack_lane) != Role.Lane.NONE:
			rules.append(RULE_LIBERO_NO_ATTACK)
		instructions.front_attack_lane = Role.Lane.NONE
		instructions.back_attack_lane = Role.Lane.NONE
		if int(instructions.block_lane) != Role.Lane.NONE:
			rules.append(RULE_LIBERO_NO_BLOCK)
		instructions.block_lane = Role.Lane.NONE
		instructions.block_can_shift_to = []
	instructions["is_libero"] = libero
	instructions["may_serve"] = not libero
	instructions["may_block"] = instructions.is_front_row and not libero
	instructions["may_attack_above_net"] = not libero
	instructions["front_zone_overhand_set_attackable"] = not libero
	instructions["rules_applied"] = rules

## Layer 7. A switch is a positional behaviour whose lane isn't the player's own; if
## the situation says they can't get there in time, they play where they are.
static func apply_situation(instructions: Dictionary, athlete: AthleteData, situation: Dictionary) -> void:
	var skipped: Array[String] = []
	var can_reach: Callable = situation.get("can_reach", Callable())
	if can_reach.is_valid():
		var own_lane := Role.lane_for_position(int(instructions.physical_position))
		for field in Role.POSITIONAL_FIELDS:
			var lane := int(instructions[field])
			if lane == Role.Lane.NONE or lane == own_lane:
				continue
			if not bool(can_reach.call(athlete, field, lane)):
				instructions[field] = own_lane
				skipped.append(field)
	instructions["switches_skipped"] = skipped

## Who takes the second ball: PRIMARY (back row first, then court order), then BACKUP
## (court order), then EMERGENCY (best setting skill), then anyone (best setting skill).
## Skips `situation.first_contact` and anyone `situation.can_reach_ball` rules out.
## `players` defaults to the match's court players (pass the team's own court list when
## there is no match data).
static func setter_for(team_match_data: TeamMatchData, phase: int = RoleException.Phase.RECEIVE, situation: Dictionary = {}, players: Array = []) -> AthleteData:
	if players.is_empty() and team_match_data != null:
		players = team_match_data.court_players
	var first_contact: AthleteData = situation.get("first_contact", null)
	var can_reach_ball: Callable = situation.get("can_reach_ball", Callable())
	# P2: formation planning asks this about 50 times a rally with the same inputs, and
	# within a rally the answer can't change (see behaviours_for), so it shares that cache.
	# A reach check is a Callable that may differ between calls, so those aren't cached.
	var cache: Variant = team_match_data.behaviour_cache if team_match_data != null else null
	# An array key rather than a formatted string (P2): cheaper to build.
	var cache_key: Variant = null
	if cache != null and not can_reach_ball.is_valid():
		cache_key = [phase, first_contact, hash(players), hash(situation.get("in_system", true))]
		var known: Variant = (cache as Dictionary).get(cache_key, NOT_CACHED)
		if not (known is String):
			return known
	var setter := _choose_setter(team_match_data, phase, situation, players, first_contact, can_reach_ball)
	if cache_key != null:
		cache[cache_key] = setter
	return setter

static func _choose_setter(team_match_data: TeamMatchData, phase: int, situation: Dictionary, players: Array,
		first_contact: AthleteData, can_reach_ball: Callable) -> AthleteData:
	var by_priority := {}
	var available: Array[AthleteData] = []
	for athlete in players:
		if athlete == null or athlete == first_contact:
			continue
		if can_reach_ball.is_valid() and not bool(can_reach_ball.call(athlete)):
			continue
		available.append(athlete)
		var priority := int(behaviours_for(team_match_data, athlete, phase, situation).set_priority)
		if not by_priority.has(priority):
			by_priority[priority] = []
		by_priority[priority].append(athlete)
	var primaries: Array = by_priority.get(Role.SetPriority.PRIMARY, [])
	for athlete in primaries:
		if not CourtCoordinateSystem.is_front_court(athlete.rotation_position):
			return athlete
	if not primaries.is_empty():
		return primaries[0]
	var backups: Array = by_priority.get(Role.SetPriority.BACKUP, [])
	if not backups.is_empty():
		return backups[0]
	var emergency := _best_setter(by_priority.get(Role.SetPriority.EMERGENCY, []))
	return emergency if emergency != null else _best_setter(available)

## The team's system for this match (the match copy of the strategy carries it).
static func system_for(team_match_data: TeamMatchData) -> TeamSystem:
	if team_match_data == null:
		return _the_default_system()
	if team_match_data.strategy != null:
		return team_match_data.strategy.playing_system()
	if team_match_data.team != null and team_match_data.team.active_system != null:
		team_match_data.team.active_system.initialise_default_roles()
		return team_match_data.team.active_system
	return _the_default_system()

static func _the_default_system() -> TeamSystem:
	if _default_system == null:
		_default_system = RoleTemplates.five_one_system()
	return _default_system

## The athlete's slot in the team's system for this match, or −1 if no slot fits.
## Assignments live in `team_match_data.role_slots` and survive rotations; they are
## redone for athletes who are new on court or whose slot another athlete now holds.
static func slot_for(team_match_data: TeamMatchData, athlete: AthleteData) -> int:
	if athlete == null or team_match_data == null:
		return -1
	if not _assignment_is_current(team_match_data, athlete):
		_assign_slots(team_match_data)
	return int(team_match_data.role_slots.get(athlete, -1))

## G4.2: the system rotation the team stands in (slot 0 in court position r), from any
## court player with a slot; 0 if none has one.
static func team_rotation(team_match_data: TeamMatchData) -> int:
	if team_match_data == null:
		return 0
	for athlete in team_match_data.court_players:
		var slot := slot_for(team_match_data, athlete)
		if slot >= 0:
			return TeamSystem.rotation_for(slot, int(clamp(athlete.rotation_position, 1, 6)))
	return 0

## Whether the athlete is a designated libero in this match (M6 designates them).
static func is_libero(team_match_data: TeamMatchData, athlete: AthleteData) -> bool:
	return team_match_data != null and team_match_data.liberos.has(athlete)

## The role of the athlete's slot, before exceptions (a blank role if they have none).
static func role_of(team_match_data: TeamMatchData, athlete: AthleteData) -> PlayerRoleDefinition:
	if is_libero(team_match_data, athlete):
		return team_match_data.libero_role
	var slot := slot_for(team_match_data, athlete)
	return system_for(team_match_data).role_for_slot(slot) if slot >= 0 else _blank_role()

static func _assignment_is_current(team_match_data: TeamMatchData, athlete: AthleteData) -> bool:
	if not team_match_data.role_slots.has(athlete):
		return false
	var slot := int(team_match_data.role_slots[athlete])
	if slot < 0:
		return true
	for other in team_match_data.court_players:
		if other != athlete and int(team_match_data.role_slots.get(other, -2)) == slot:
			return false
	return true

## Keeps every court athlete's slot that is still theirs alone, then gives each
## unassigned athlete (in court order) the free slot they fit best.
static func _assign_slots(team_match_data: TeamMatchData) -> void:
	var system := system_for(team_match_data)
	var kept := {}
	var taken := {}
	for athlete in team_match_data.court_players:
		if is_libero(team_match_data, athlete):
			# The libero plays the libero role and keeps no system slot (M6).
			kept[athlete] = -1
			continue
		var slot := int(team_match_data.role_slots.get(athlete, -1))
		if slot >= 0 and not taken.has(slot):
			kept[athlete] = slot
			taken[slot] = true
	for athlete in team_match_data.court_players:
		if kept.has(athlete):
			continue
		var found := _best_free_slot(system, athlete, taken)
		if found >= 0:
			taken[found] = true
		kept[athlete] = found
	team_match_data.role_slots = kept

static func _best_free_slot(system: TeamSystem, athlete: AthleteData, taken: Dictionary) -> int:
	var best := -1
	var best_fit := -INF
	for slot in range(6):
		if taken.has(slot):
			continue
		var fit := RoleFit.fit(athlete, system.role_for_slot(slot))
		if fit > best_fit:
			best = slot
			best_fit = fit
	return best

## What kind of attacker the player's role makes them, from the role's own front-row
## lane (before exceptions and "play where you are"): "middle" for the middle lane,
## "outside" for a pin, "other" otherwise. Set-distribution preferences
## (`prefer_middle_sets`, `prefer_outside_sets`) and stats group attackers by it.
static func attack_kind(team_match_data: TeamMatchData, athlete: AthleteData) -> String:
	# P2: kept with the role behaviours (TeamMatchData.kept_answer): the set assessment asks
	# for every option, and finding the role went through the slot and system each time.
	var kept: Variant = team_match_data.kept_answer(athlete, TeamMatchData.KeptAnswer.ATTACK_KIND) \
		if team_match_data != null else null
	if kept != null:
		return kept
	var kind := _attack_kind_now(team_match_data, athlete)
	if team_match_data != null:
		team_match_data.keep_answer(athlete, TeamMatchData.KeptAnswer.ATTACK_KIND, kind)
	return kind

static func _attack_kind_now(team_match_data: TeamMatchData, athlete: AthleteData) -> String:
	if athlete == null or is_libero(team_match_data, athlete):
		return "other"
	var lane := int(role_of(team_match_data, athlete).front_attack_lane)
	if lane == Role.Lane.MIDDLE:
		return "middle"
	if lane == Role.Lane.LEFT or lane == Role.Lane.RIGHT:
		return "outside"
	return "other"

static func _blank_role() -> PlayerRoleDefinition:
	if _blank == null:
		_blank = Role.new()
	return _blank

static func _best_setter(candidates: Array) -> AthleteData:
	var best: AthleteData = null
	for athlete in candidates:
		if best == null or float(athlete.set) > float(best.set):
			best = athlete
	return best
