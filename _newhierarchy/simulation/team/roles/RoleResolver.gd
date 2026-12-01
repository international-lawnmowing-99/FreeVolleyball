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
## Slots are match-local (`TeamMatchData.role_slots`). Until M5h assigns athletes to
## slots, an athlete takes the first free slot whose built-in template matches their
## position label, in court order; a substitute takes the slot their role left free. An
## athlete with no matching slot (a custom system, or a libero the system doesn't list)
## plays their label's built-in template with no exceptions. Without match data (tools,
## tests), the default 5-1 stands in and the athlete takes the first slot of their label.
##
## Nothing in the rally calls this yet; M5d–M5g switch decision points over one by one.
##
## The `situation` dictionary (all keys optional):
## - `in_system` (bool, default true): false applies the out-of-system patches;
## - `first_contact` (AthleteStats): who played the first ball, so can't set;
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

static var _template_cache: Dictionary = {}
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
static func behaviours_for(team_match_data: TeamMatchData, athlete: AthleteStats, phase: int = RoleException.Phase.RECEIVE, situation: Dictionary = {}) -> Dictionary:
	if athlete == null:
		return {}
	var in_system := bool(situation.get("in_system", true))
	var position := int(clamp(athlete.rotationPosition, 1, 6))
	var slot := slot_for(team_match_data, athlete)
	var system := system_for(team_match_data)
	var result: Dictionary
	var rotation := 0
	if slot >= 0:
		rotation = TeamSystem.rotation_for(slot, position)
		var match_exceptions: Array = team_match_data.role_exceptions if team_match_data != null else []
		result = system.instructions_for(slot, rotation, phase, in_system, match_exceptions)
	else:
		result = TeamSystem.resolve(_role_for_label(athlete.role), -1, 0, position, phase, in_system, [])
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
static func apply_situation(instructions: Dictionary, athlete: AthleteStats, situation: Dictionary) -> void:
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
static func setter_for(team_match_data: TeamMatchData, phase: int = RoleException.Phase.RECEIVE, situation: Dictionary = {}, players: Array = []) -> AthleteStats:
	if players.is_empty() and team_match_data != null:
		players = team_match_data.court_players
	var first_contact: AthleteStats = situation.get("first_contact", null)
	var can_reach_ball: Callable = situation.get("can_reach_ball", Callable())
	var by_priority := {}
	var available: Array[AthleteStats] = []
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
		if not CourtCoordinateSystem.is_front_court(athlete.rotationPosition):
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
	var system: TeamSystem = null
	if team_match_data.strategy != null:
		system = team_match_data.strategy.active_system
	if system == null and team_match_data.team != null:
		system = team_match_data.team.active_system
	if system == null:
		return _the_default_system()
	system.initialise_default_roles()
	return system

static func _the_default_system() -> TeamSystem:
	if _default_system == null:
		_default_system = RoleTemplates.five_one_system()
	return _default_system

## The athlete's slot in the team's system for this match, or −1 if no slot fits.
## Assignments live in `team_match_data.role_slots` and survive rotations; they are
## redone for athletes who are new on court or whose slot another athlete now holds.
static func slot_for(team_match_data: TeamMatchData, athlete: AthleteStats) -> int:
	if athlete == null:
		return -1
	if team_match_data == null:
		return _first_slot_for_label(_the_default_system(), int(athlete.role), {})
	if not _assignment_is_current(team_match_data, athlete):
		_assign_slots(team_match_data)
	return int(team_match_data.role_slots.get(athlete, -1))

static func is_libero(team_match_data: TeamMatchData, athlete: AthleteStats) -> bool:
	if team_match_data != null and team_match_data.liberos.has(athlete):
		return true
	# Until M6 designates liberos, the position label stands in.
	return athlete.role == SimEnums.Role.Libero

static func _assignment_is_current(team_match_data: TeamMatchData, athlete: AthleteStats) -> bool:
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
## unassigned athlete (in court order) the first free slot whose built-in template
## matches their label.
static func _assign_slots(team_match_data: TeamMatchData) -> void:
	var system := system_for(team_match_data)
	var kept := {}
	var taken := {}
	for athlete in team_match_data.court_players:
		var slot := int(team_match_data.role_slots.get(athlete, -1))
		if slot >= 0 and not taken.has(slot):
			kept[athlete] = slot
			taken[slot] = true
	for athlete in team_match_data.court_players:
		if kept.has(athlete):
			continue
		var found := _first_slot_for_label(system, int(athlete.role), taken)
		if found >= 0:
			taken[found] = true
		kept[athlete] = found
	team_match_data.role_slots = kept

static func _first_slot_for_label(system: TeamSystem, label: int, taken: Dictionary) -> int:
	for slot in range(6):
		if not taken.has(slot) and RoleTemplates.label_for_id(system.role_for_slot(slot).id) == label:
			return slot
	return -1

## What kind of attacker the player's role makes them, from the role's own front-row
## lane (before exceptions and "play where you are"): "middle" for the middle lane,
## "outside" for a pin, "other" otherwise. Set-distribution preferences
## (`prefer_middle_sets`, `prefer_outside_sets`) and stats group attackers by it.
static func attack_kind(team_match_data: TeamMatchData, athlete: AthleteStats) -> String:
	if athlete == null or is_libero(team_match_data, athlete):
		return "other"
	var slot := slot_for(team_match_data, athlete)
	var role: PlayerRoleDefinition = system_for(team_match_data).role_for_slot(slot) if slot >= 0 else _role_for_label(athlete.role)
	var lane := int(role.front_attack_lane)
	if lane == Role.Lane.MIDDLE:
		return "middle"
	if lane == Role.Lane.LEFT or lane == Role.Lane.RIGHT:
		return "outside"
	return "other"

static func _role_for_label(label: int) -> PlayerRoleDefinition:
	if not _template_cache.has(label):
		var template := RoleTemplates.for_label(label as SimEnums.Role)
		_template_cache[label] = template if template != null else Role.new()
	return _template_cache[label]

static func _best_setter(candidates: Array) -> AthleteStats:
	var best: AthleteStats = null
	for athlete in candidates:
		if best == null or float(athlete.set) > float(best.set):
			best = athlete
	return best
