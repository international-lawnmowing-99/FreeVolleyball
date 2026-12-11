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
## G4.2: the serving formation, where the serving team's players (not the server) stand as
## the serve is hit, as {rotation (1..6): {court position (2..6): team-relative spot}}.
## Only the spots the manager moved are kept; every other spot is the default
## (`TeamServeStrategy.SERVE_DEFENCE_SETUP_BY_ROTATION`), so an empty formation plays
## exactly as before. Edits go through `SystemPositionEdit`, which keeps it legal.
@export var serving_formation: Dictionary = {}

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
	# P2: the role lookups call this every time (several thousand times a match), and once
	# done it has nothing to do: the same checks as below, made at once.
	if rotation_roles.is_empty() and player_roles.is_empty() and schema_version == SCHEMA_VERSION \
			and slot_roles.size() >= 6 and not slot_roles.has(null):
		return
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

## G4.2: the court positions a serving formation places (the server, in position 1,
## stands behind the end line and is placed by the serve strategy).
const SERVING_POSITIONS: Array[int] = [2, 3, 4, 5, 6]
## Where a serving formation's spots may be, in team-relative metres: on the team's own
## court (rule 7.4: every player but the server is on court as the serve is hit).
const SERVING_SPOT_LIMITS := Rect2(0.2, -4.5, 8.8, 9.0)
## Two players can't stand closer than this (their points stand for whole bodies).
const SERVING_SPOT_SPACING: float = 0.4
## Where the setter target may be: in front of the attack line, inside the sidelines.
const SETTER_TARGET_LIMITS := Rect2(0.5, -3.0, 2.5, 6.0)

## Where the player in `position` stands at the serve hit in `rotation`: the manager's
## spot, or the default one (team-relative).
func serving_spot(rotation: int, position: int) -> Vector3:
	var spots: Variant = serving_formation.get(rotation)
	if spots != null and (spots as Dictionary).has(position):
		return spots[position]
	return default_serving_spot(position)

## Whether the manager moved anyone in this rotation's serving formation.
func has_serving_spots(rotation: int) -> bool:
	return serving_formation.has(rotation)

static func default_serving_spot(position: int) -> Vector3:
	return TeamServeStrategy.SERVE_DEFENCE_SETUP_BY_ROTATION.get(position, Vector3(6.0, 0.0, 0.0))

## The five spots of a rotation's serving formation, by court position.
func serving_spots(rotation: int) -> Dictionary:
	var spots := {}
	for position in SERVING_POSITIONS:
		spots[position] = serving_spot(rotation, position)
	return spots

## Moves the player in `position` to `spot` at the serve hit in `rotation`, unchecked
## (`SystemPositionEdit` checks first). A spot back on the default is dropped, so editing
## back leaves no residue and the system plays exactly as before.
func set_serving_spot(rotation: int, position: int, spot: Vector3) -> void:
	var spots: Dictionary = serving_formation.get(rotation, {})
	spot = Vector3(spot.x, 0.0, spot.z)
	if spot.is_equal_approx(default_serving_spot(position)):
		spots.erase(position)
	else:
		spots[position] = spot
	if spots.is_empty():
		serving_formation.erase(rotation)
	else:
		serving_formation[rotation] = spots

## Why a rotation's serving formation (the five spots by court position) isn't legal, or
## "": every spot on court, no two players on one spot, and rotation order at the hit
## (rules 7.4 and 7.5; the server is exempt, 7.4.3). Names the players by slot.
static func serving_spots_problem(rotation: int, spots: Dictionary) -> String:
	for position in SERVING_POSITIONS:
		var spot: Vector3 = spots[position]
		if not _within(SERVING_SPOT_LIMITS, spot):
			return "rotation %d: %s must stand on court (0.2 to 9 m from the net, within the sidelines)" % [rotation, _who(rotation, position)]
	for a in SERVING_POSITIONS:
		for b in SERVING_POSITIONS:
			if a < b and Vector2(spots[a].x, spots[a].z).distance_to(Vector2(spots[b].x, spots[b].z)) < SERVING_SPOT_SPACING:
				return "rotation %d: %s and %s can't stand on the same spot" % [rotation, _who(rotation, a), _who(rotation, b)]
	var faults := RotationOverlap.faults(spots, 1)
	if faults.is_empty():
		return ""
	var fault: Dictionary = faults[0]
	var pair: Array = fault["positions"]
	if str(fault["kind"]) == "front_back":
		return "rotation %d: %s must stand nearer the net than %s behind them (rule 7.4.1, overlap)" % [rotation, _who(rotation, pair[0]), _who(rotation, pair[1])]
	return "rotation %d: %s must stand to the left of %s (rule 7.4.2, overlap)" % [rotation, _who(rotation, pair[0]), _who(rotation, pair[1])]

static func setter_target_problem(spot: Vector3) -> String:
	if not _within(SETTER_TARGET_LIMITS, spot):
		return "the setter target must be 0.5 to 3 m from the net and within 3 m of the centre line"
	return ""

## Whether a team-relative spot is inside `limits` (x, z), edges included (Rect2.has_point
## leaves out the far ones).
static func _within(limits: Rect2, spot: Vector3) -> bool:
	return spot.x >= limits.position.x and spot.x <= limits.end.x and spot.z >= limits.position.y and spot.z <= limits.end.y

## "position 4 (Player C)": the court position and the slot standing there in `rotation`.
static func _who(rotation: int, position: int) -> String:
	return "position %d (%s)" % [position, slot_name(posmod(position - rotation, 6))]

func setter_target() -> Vector3:
	return tactical_positions.setter_target if tactical_positions != null else TacticalSystem.new().setter_target

func set_setter_target(spot: Vector3) -> void:
	if tactical_positions == null:
		tactical_positions = TacticalSystem.new()
	tactical_positions.setter_target = Vector3(spot.x, 0.0, spot.z)

## The highest value each behaviour field may take (G4: checking a system sent as a
## command); bool fields are marked `true`, and `block_can_shift_to` holds lanes.
const FIELD_LIMITS := {
	"receive_priority": 2, "receive_zone": 3, "receive_preparation": 2,
	"set_priority": 3, "can_dump": true,
	"front_attack_lane": 4, "back_attack_lane": 4, "decoy_lane": 4,
	"block_lane": 4, "block_mode": 2, "block_can_shift_to": 4, "drop_off_net": true,
	"defensive_slot": 4, "cover_slot": 4, "free_ball_slot": 4,
}

## The system as plain data (G4): what a manager's playbook saves and what the hub sends
## in a command (seam 1), so no object reference ever leaves the career. G4.2: the serving
## formation's moved spots and a moved setter target are included, only when there are any,
## so a system nobody moved gives the same data as before. The rest of the tactical
## positions aren't: no editor changes them yet (G4.2.1).
func to_dict() -> Dictionary:
	initialise_default_roles()
	var roles: Array = []
	for role in slot_roles:
		var entry := {"id": role.id, "name": role.display_name, "behaviours": role.behaviours()}
		if role.out_of_system != null and not role.out_of_system.is_empty():
			entry["out_of_system"] = {"hold_position": role.out_of_system.hold_position, "changes": role.out_of_system.changes.duplicate(true)}
		roles.append(entry)
	var rules: Array = []
	for exception in exceptions:
		if exception != null:
			rules.append({"slot": exception.slot, "rotations": exception.rotations.duplicate(), "phases": exception.phases,
				"hold_position": exception.hold_position, "changes": exception.changes.duplicate(true)})
	var data := {"id": id, "name": display_name, "guide": guide_text,
		"touches": [first_touch, second_touch, third_touch], "roles": roles, "exceptions": rules}
	var spots: Array = []
	var rotations: Array = serving_formation.keys()
	rotations.sort()
	for rotation in rotations:
		var positions: Array = serving_formation[rotation].keys()
		positions.sort()
		for position in positions:
			var spot: Vector3 = serving_formation[rotation][position]
			spots.append({"rotation": int(rotation), "position": int(position), "spot": [spot.x, spot.z]})
	if not spots.is_empty():
		data["serving_formation"] = spots
	var target := setter_target()
	if not target.is_equal_approx(TacticalSystem.new().setter_target):
		data["setter_target"] = [target.x, target.z]
	return data

## Builds a system from `to_dict()`'s data. Check it with `problem_with()` first when it
## came from outside the career.
static func from_dict(data: Dictionary) -> TeamSystem:
	var system := TeamSystem.new()
	system.id = str(data.get("id", ""))
	system.display_name = str(data.get("name", "New system"))
	system.guide_text = str(data.get("guide", ""))
	var touches: Array = data.get("touches", [0, 1, 2])
	system.first_touch = int(touches[0])
	system.second_touch = int(touches[1])
	system.third_touch = int(touches[2])
	system.slot_roles.clear()
	for entry in data.get("roles", []):
		var role := RoleDefinition.new()
		role.id = str(entry.get("id", ""))
		role.display_name = str(entry.get("name", ""))
		var behaviours: Dictionary = entry.get("behaviours", {})
		for field in behaviours:
			role.set(field, _field_value(field, behaviours[field]))
		if entry.has("out_of_system"):
			var patch := RoleBehaviourPatch.new()
			patch.hold_position = bool(entry["out_of_system"].get("hold_position", false))
			patch.changes = _typed_changes(entry["out_of_system"].get("changes", {}))
			role.out_of_system = patch
		system.slot_roles.append(role)
	for rule in data.get("exceptions", []):
		var exception := PlayerRoleException.new()
		exception.slot = int(rule.get("slot", 0))
		exception.rotations.clear()
		for rotation in rule.get("rotations", []):
			exception.rotations.append(int(rotation))
		exception.phases = int(rule.get("phases", PlayerRoleException.Phase.ALL))
		exception.hold_position = bool(rule.get("hold_position", false))
		exception.changes = _typed_changes(rule.get("changes", {}))
		system.exceptions.append(exception)
	for entry in data.get("serving_formation", []):
		system.set_serving_spot(int(entry["rotation"]), int(entry["position"]), spot_from_data(entry["spot"]))
	if data.has("setter_target"):
		system.set_setter_target(spot_from_data(data["setter_target"]))
	system.initialise_default_roles()
	return system

## A spot sent as [x, z] (team-relative metres).
static func spot_from_data(pair: Array) -> Vector3:
	return Vector3(float(pair[0]), 0.0, float(pair[1]))

## Whether `value` is a spot as plain data: [x, z], two finite numbers.
static func is_spot_data(value: Variant) -> bool:
	return value is Array and value.size() == 2 \
		and value.all(func(v: Variant) -> bool: return (v is int or v is float) and is_finite(float(v)))

## Whether `value` is a whole number (an int, or a float with no fraction, as JSON gives).
static func is_whole_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))

## Why `data` isn't a system `from_dict()` can build, or "" when it is: six roles, known
## behaviour fields with values in range, exceptions for real slots, rotations and phases.
static func problem_with(data: Variant) -> String:
	if not data is Dictionary:
		return "a system is a dictionary"
	var name := str(data.get("name", "")).strip_edges()
	if name == "" or name.length() > 40:
		return "a system needs a name of up to 40 characters"
	var touches: Variant = data.get("touches", [0, 1, 2])
	if not touches is Array or touches.size() != 3 or touches.any(func(t: Variant) -> bool: return not t is int or t < 0 or t > 2):
		return "the three touch goals are 0 (pass), 1 (set) or 2 (attack)"
	var roles: Variant = data.get("roles", [])
	if not roles is Array or roles.size() != 6:
		return "a system has six roles"
	for entry in roles:
		if not entry is Dictionary or not entry.get("behaviours", {}) is Dictionary:
			return "each role is a dictionary with its behaviours"
		var problem := _changes_problem(entry["behaviours"])
		if problem == "" and entry.has("out_of_system"):
			problem = "out of system is a dictionary" if not entry["out_of_system"] is Dictionary \
				else _changes_problem(entry["out_of_system"].get("changes", {}))
		if problem != "":
			return problem
	var rules: Variant = data.get("exceptions", [])
	if not rules is Array or rules.size() > 200:
		return "a system has up to 200 exceptions"
	for rule in rules:
		if not rule is Dictionary:
			return "each exception is a dictionary"
		var slot: Variant = rule.get("slot", -1)
		if not slot is int or slot < 0 or slot > 5:
			return "an exception's slot is 0 to 5"
		var rotations: Variant = rule.get("rotations", [])
		if not rotations is Array or rotations.any(func(r: Variant) -> bool: return not r is int or r < 1 or r > 6):
			return "an exception's rotations are 1 to 6"
		var phases: Variant = rule.get("phases", PlayerRoleException.Phase.ALL)
		if not phases is int or phases < 1 or phases > PlayerRoleException.Phase.ALL:
			return "an exception's phases are flags from 1 to 7"
		var problem := _changes_problem(rule.get("changes", {}))
		if problem != "":
			return problem
	return _positions_problem(data)

## G4.2: the serving formation and setter target in `data`: their shape, then each
## rotation's formation is legal and the setter target in range.
static func _positions_problem(data: Dictionary) -> String:
	var spots: Variant = data.get("serving_formation", [])
	if not spots is Array or spots.size() > 30:
		return "a serving formation is a list of up to 30 spots"
	var by_rotation := {}
	for entry in spots:
		if not entry is Dictionary or not is_whole_number(entry.get("rotation")) or not is_whole_number(entry.get("position")) \
				or not is_spot_data(entry.get("spot")):
			return "each serving spot has a rotation, a position and a spot [x, z]"
		var rotation := int(entry["rotation"])
		var position := int(entry["position"])
		if rotation < 1 or rotation > 6 or not SERVING_POSITIONS.has(position):
			return "a serving spot is for rotation 1 to 6 and court position 2 to 6"
		if not by_rotation.has(rotation):
			by_rotation[rotation] = {}
		by_rotation[rotation][position] = spot_from_data(entry["spot"])
	for rotation in by_rotation:
		var formation := {}
		for position in SERVING_POSITIONS:
			formation[position] = by_rotation[rotation].get(position, default_serving_spot(position))
		var problem := serving_spots_problem(rotation, formation)
		if problem != "":
			return problem
	if data.has("setter_target"):
		if not is_spot_data(data["setter_target"]):
			return "the setter target is a spot [x, z]"
		return setter_target_problem(spot_from_data(data["setter_target"]))
	return ""

static func _changes_problem(changes: Variant) -> String:
	if not changes is Dictionary:
		return "behaviour changes are a dictionary"
	for field in changes:
		if not FIELD_LIMITS.has(field):
			return "no behaviour called %s" % str(field)
		var value: Variant = changes[field]
		var limit: Variant = FIELD_LIMITS[field]
		if limit is bool:
			if not value is bool:
				return "%s is true or false" % field
		elif field == "block_can_shift_to":
			if not value is Array or value.any(func(v: Variant) -> bool: return not v is int or v < 0 or v > int(limit)):
				return "%s is a list of lanes" % field
		elif not value is int or value < 0 or value > int(limit):
			return "%s must be between 0 and %d" % [field, int(limit)]
	return ""

## A field's value as the role stores it (an Array[int] for the shift lanes).
static func _field_value(field: String, value: Variant) -> Variant:
	if field == "block_can_shift_to":
		var lanes: Array[int] = []
		for lane in value:
			lanes.append(int(lane))
		return lanes
	return value

static func _typed_changes(changes: Dictionary) -> Dictionary:
	var typed := {}
	for field in changes:
		typed[str(field)] = _field_value(str(field), changes[field])
	return typed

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
