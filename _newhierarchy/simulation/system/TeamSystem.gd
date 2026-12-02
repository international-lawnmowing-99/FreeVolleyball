class_name TeamSystem
extends Resource

## A team's playing system: one role per lineup slot (Player A–F), plus exceptions for
## the rotations and phases that differ (decided 2026-12-01, docs/role-model.md
## section 4), plus the tactical target positions.
##
## Rotation numbering follows the editor: in rotation r, slot 0 stands in court
## position r, and slot s in position ((s + r − 1) mod 6) + 1.
##
## `instructions_for()` resolves what a slot is asked to do: role → out-of-system
## patch → matching exceptions (in list order) → `CURRENT` turned into the lane of the
## court position. Rules (back-row blocking, libero restrictions) and the reach-in-time
## fallback are not applied here; the M5c `RoleResolver` adds them on top.
##
## Schema version 2 (M5a). Version 1 kept 36 independent role copies
## (`rotation_roles`); `initialise_default_roles()` migrates them on first use.

const RoleDefinition = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const TacticalSystem = preload("res://_newhierarchy/simulation/team/roles/RoleTacticalSystem.gd")
const SCHEMA_VERSION := 2

@export var schema_version: int = SCHEMA_VERSION
@export var id: String = ""
@export var display_name: String = "New system"
@export_multiline var guide_text: String = ""
@export var first_touch: int = 0
@export var second_touch: int = 1
@export var third_touch: int = 2
## The role each lineup slot plays, slot 0 (Player A) to slot 5 (Player F).
@export var slot_roles: Array[PlayerRoleDefinition] = []
## Rotation and phase exceptions. Later entries win where two change the same field.
@export var exceptions: Array[PlayerRoleException] = []
@export var tactical_positions: RoleTacticalSystem = TacticalSystem.new()

## Version 1 storage, read only by the migration.
@export_storage var player_roles: Array[PlayerRoleDefinition] = []
@export_storage var rotation_roles: Array[PlayerRoleDefinition] = []

enum TouchGoal { PASS, SET, ATTACK }

func ensure_id() -> void:
	if id.is_empty():
		id = "%s-%s" % [display_name.to_snake_case(), str(Time.get_ticks_usec())]

## Migrates a version 1 system and makes sure every slot has a role. Safe to call
## repeatedly; everything that reads the system calls it first.
func initialise_default_roles() -> void:
	if not rotation_roles.is_empty() or not player_roles.is_empty():
		_migrate_from_v1()
	schema_version = SCHEMA_VERSION
	while slot_roles.size() < 6:
		slot_roles.append(null)
	for slot in range(6):
		if slot_roles[slot] == null:
			var role := RoleDefinition.new()
			role.display_name = slot_name(slot)
			slot_roles[slot] = role

static func slot_name(slot: int) -> String:
	return "Player %s" % char(65 + slot)

static func physical_position(slot: int, rotation: int) -> int:
	return ((slot + rotation - 1) % 6) + 1

## The rotation in which `slot` stands in court position `physical_position` (the
## inverse of `physical_position()`). Lets a player's own court position pick the
## rotation, whatever order the lineup is in.
static func rotation_for(slot: int, physical_position: int) -> int:
	return posmod(physical_position - 1 - slot, 6) + 1

func role_for_slot(slot: int) -> PlayerRoleDefinition:
	initialise_default_roles()
	return slot_roles[clampi(slot, 0, 5)]

## What slot `slot` is asked to do in `rotation` during `phase` (a
## `PlayerRoleException.Phase` flag). Returns every behaviour field, with `CURRENT`
## resolved to the lane of the slot's court position, plus `physical_position`,
## `role_name` and `holds_position` (true when an out-of-system patch or an exception
## turned switching off for this slot). `extra_exceptions` apply after the system's own
## (the match's tactic changes, M5c).
func instructions_for(slot: int, rotation: int, phase: int = PlayerRoleException.Phase.RECEIVE, in_system: bool = true, extra_exceptions: Array = []) -> Dictionary:
	var all_exceptions: Array = exceptions.duplicate()
	all_exceptions.append_array(extra_exceptions)
	return resolve(role_for_slot(slot), slot, rotation, physical_position(slot, rotation), phase, in_system, all_exceptions)

## Resolves a role on its own: role → out-of-system patch → exceptions matching
## (`slot`, `rotation`, `phase`), in order → `CURRENT` into the lane of
## `physical_position`. A role that isn't in a system passes slot −1, so no exception
## matches it.
static func resolve(role: PlayerRoleDefinition, slot: int, rotation: int, position: int, phase: int, in_system: bool, role_exceptions: Array) -> Dictionary:
	var result := role.behaviours()
	var holds := false
	if not in_system and role.out_of_system != null:
		result = role.out_of_system.apply_to(result)
		holds = role.out_of_system.hold_position
	for exception in role_exceptions:
		if exception != null and exception.matches(slot, rotation, phase):
			result = exception.apply_to(result)
			holds = holds or exception.hold_position
	for field in PlayerRoleDefinition.POSITIONAL_FIELDS:
		if int(result[field]) == PlayerRoleDefinition.Lane.CURRENT:
			result[field] = PlayerRoleDefinition.lane_for_position(position)
	result["physical_position"] = position
	result["role_name"] = role.display_name
	result["holds_position"] = holds
	return result

## Sets behaviour values for one slot in one rotation (all phases), as the per-rotation
## editor does. Values that match the slot's role are dropped, and an exception left
## with no changes is removed, so editing back to the role leaves no residue.
func set_rotation_changes(slot: int, rotation: int, changes: Dictionary) -> void:
	var role := role_for_slot(slot)
	var exception := _rotation_exception(slot, rotation)
	if exception == null:
		exception = PlayerRoleException.new()
		exception.slot = slot
		exception.rotations = [rotation]
		exceptions.append(exception)
	for field in changes:
		exception.changes[field] = changes[field]
	var base := role.behaviours()
	for field in exception.changes.keys():
		if base.get(field) == exception.changes[field]:
			exception.changes.erase(field)
	if exception.is_empty():
		exceptions.erase(exception)

## Edits a slot's role itself, so the change applies in every rotation (M5i). Rotation
## exceptions that now just repeat the role's value are dropped, and exceptions left
## empty are removed.
func set_role_changes(slot: int, changes: Dictionary) -> void:
	var role := role_for_slot(slot)
	for field in changes:
		if PlayerRoleDefinition.BEHAVIOUR_FIELDS.has(field):
			var value: Variant = changes[field]
			role.set(field, value.duplicate() if value is Array else value)
	_prune_exceptions(slot)

## Starts a slot from a fresh copy of a built-in template (`RoleTemplates` id). The
## system's exceptions for that slot stay.
func use_template(slot: int, template_id: String) -> void:
	var template := RoleTemplates.for_id(template_id)
	if template == null:
		return
	initialise_default_roles()
	slot_roles[clampi(slot, 0, 5)] = template
	_prune_exceptions(slot)

## Removes every exception for a slot in one rotation, so it plays its role there. An
## exception that also covers other rotations keeps applying to those.
func clear_rotation_changes(slot: int, rotation: int) -> void:
	for exception in exceptions.duplicate():
		if exception == null or exception.slot != slot or not exception.rotations.has(rotation):
			continue
		if exception.rotations.size() == 1:
			exceptions.erase(exception)
		else:
			exception.rotations.erase(rotation)

## The behaviour fields that differ from the slot's role in a rotation and phase (from
## any exception), for the editor to highlight.
func overridden_fields(slot: int, rotation: int, phase: int = PlayerRoleException.Phase.RECEIVE) -> Array[String]:
	var fields: Array[String] = []
	for exception in exceptions:
		if exception == null or not exception.matches(slot, rotation, phase):
			continue
		if exception.hold_position:
			for field in PlayerRoleDefinition.POSITIONAL_FIELDS:
				if not fields.has(field):
					fields.append(field)
		for field in exception.changes:
			if not fields.has(str(field)):
				fields.append(str(field))
	return fields

func _prune_exceptions(slot: int) -> void:
	var base := role_for_slot(slot).behaviours()
	for exception in exceptions.duplicate():
		if exception == null or exception.slot != slot:
			continue
		for field in exception.changes.keys():
			if base.get(field) == exception.changes[field]:
				exception.changes.erase(field)
		if exception.is_empty():
			exceptions.erase(exception)

## The editor's own exception for a slot and rotation: one rotation, every phase.
func _rotation_exception(slot: int, rotation: int) -> PlayerRoleException:
	for exception in exceptions:
		if exception != null and exception.slot == slot and exception.rotations == [rotation] \
				and exception.phases == PlayerRoleException.Phase.ALL and not exception.hold_position:
			return exception
	return null

func duplicate_system() -> TeamSystem:
	var copy: TeamSystem = duplicate(true)
	copy.id = ""
	copy.display_name = "%s copy" % display_name
	copy.ensure_id()
	copy.initialise_default_roles()
	return copy

## Version 1 → 2. Each slot's six rotation copies become one role (the behaviours most
## rotations share; ties go to the earliest rotation) plus one exception per group of
## rotations that differ the same way. v1 position overrides apply in the rotations
## where that slot stands in the overridden position, so they fold into the same
## exceptions.
func _migrate_from_v1() -> void:
	var copies: Array[PlayerRoleDefinition] = rotation_roles.duplicate()
	if copies.size() != 36:
		# A v1 system whose 36 copies were never created: its six player roles applied
		# in every rotation.
		copies.clear()
		for _rotation in range(6):
			for slot in range(6):
				copies.append(player_roles[slot] if slot < player_roles.size() else null)
	slot_roles.clear()
	exceptions.clear()
	for slot in range(6):
		var per_rotation: Array[PlayerRoleDefinition] = []
		for rotation in range(1, 7):
			var copy: PlayerRoleDefinition = copies[(rotation - 1) * 6 + slot]
			if copy == null:
				per_rotation.append(RoleDefinition.new())
				continue
			var overrides := {}
			for override in copy.position_overrides:
				if override != null and override.matches(physical_position(slot, rotation), rotation):
					overrides = override.apply_to(overrides)
			per_rotation.append(copy.migrated_from_v1(overrides))
		var base := _most_common(per_rotation)
		if base.display_name.is_empty() or base.display_name == "New role":
			base.display_name = slot_name(slot)
		slot_roles.append(base)
		_add_v1_exceptions(slot, base, per_rotation)
	rotation_roles.clear()
	player_roles.clear()

func _add_v1_exceptions(slot: int, base: PlayerRoleDefinition, per_rotation: Array[PlayerRoleDefinition]) -> void:
	var base_values := base.behaviours()
	var grouped: Array[PlayerRoleException] = []
	for index in range(per_rotation.size()):
		var changes := {}
		var values := per_rotation[index].behaviours()
		for field in PlayerRoleDefinition.BEHAVIOUR_FIELDS:
			if values[field] != base_values[field]:
				changes[field] = values[field]
		if changes.is_empty():
			continue
		var existing: PlayerRoleException = null
		for exception in grouped:
			if exception.changes == changes:
				existing = exception
		if existing != null:
			existing.rotations.append(index + 1)
			continue
		var exception := PlayerRoleException.new()
		exception.slot = slot
		exception.rotations = [index + 1]
		exception.changes = changes
		grouped.append(exception)
	exceptions.append_array(grouped)

static func _most_common(roles: Array[PlayerRoleDefinition]) -> PlayerRoleDefinition:
	var best: PlayerRoleDefinition = roles[0]
	var best_count := 0
	for candidate in roles:
		var count := 0
		for other in roles:
			if other.behaviours() == candidate.behaviours():
				count += 1
		if count > best_count:
			best = candidate
			best_count = count
	return best
