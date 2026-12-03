extends RefCounted
class_name RoleTemplates

## Built-in role templates and systems (5-1 and 6-2). They began (M5b) as a
## description of the old label-driven logic, so that M5d–M5g could switch each decision
## point over to roles without changing a seeded match. Since M5h there are no labels:
## these are ordinary editable roles with familiar names and no special status (2.6),
## and new teams start with the 5-1.
##
## Every call builds new resources, so callers can edit what they get.
##
## What the templates ask for:
## - Serve receive: outsides, opposites and liberos receive; the setter only when nobody
##   else can; middles never. The setter releases to the setting window, the libero stays
##   back, everyone else goes to attack.
## - Second ball: the setter; anyone else (emergency) by setting skill.
## - Attack: middles in the middle, opposites on the right, outsides on the left except
##   from position 2 (an exception: they stay right), a setter attacking from where they
##   stand except in position 3 (an exception: right). Back-row attacks by court
##   position, middles from the back-row middle lane. Liberos never attack.
## - Block, defence and cover: everyone where they stand; the middle helps in other lanes
##   (`block_can_shift_to`).

const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")

const SETTER_ID := "builtin-setter"
const OUTSIDE_ID := "builtin-outside"
const OPPOSITE_ID := "builtin-opposite"
const MIDDLE_ID := "builtin-middle"
const LIBERO_ID := "builtin-libero"
const FIVE_ONE_ID := "builtin-five-one"
const SIX_TWO_ID := "builtin-six-two"
const FOUR_TWO_ID := "builtin-four-two"

## Slots of the default 5-1, in rotation order: the setter in 1 with the opposite across
## in 4, outsides in 2 and 5, middles in 3 and 6.
const FIVE_ONE_SLOTS: Array[String] = [SETTER_ID, OUTSIDE_ID, MIDDLE_ID, OPPOSITE_ID, OUTSIDE_ID, MIDDLE_ID]
## Slots of the built-in 6-2: two setters across from each other (the back-row one sets;
## the front-row one attacks on the right), outsides and middles as in the 5-1.
const SIX_TWO_SLOTS: Array[String] = [SETTER_ID, OUTSIDE_ID, MIDDLE_ID, SETTER_ID, OUTSIDE_ID, MIDDLE_ID]

static func setter() -> PlayerRoleDefinition:
	var role := _role(SETTER_ID, "Setter (5-1)")
	role.receive_priority = Role.ReceivePriority.SECONDARY
	role.receive_preparation = Role.Preparation.SET_SECOND_BALL
	role.set_priority = Role.SetPriority.PRIMARY
	# May dump a tight pass from the front row (M3).
	role.can_dump = true
	# Attacks only when someone else sets (the setter played the first ball).
	role.front_attack_lane = Role.Lane.CURRENT
	role.back_attack_lane = Role.Lane.CURRENT
	return role

static func outside() -> PlayerRoleDefinition:
	var role := _role(OUTSIDE_ID, "Outside hitter")
	role.receive_priority = Role.ReceivePriority.PRIMARY
	role.receive_preparation = Role.Preparation.ATTACK
	role.set_priority = Role.SetPriority.EMERGENCY
	role.front_attack_lane = Role.Lane.LEFT
	role.back_attack_lane = Role.Lane.CURRENT
	return role

static func opposite() -> PlayerRoleDefinition:
	var role := _role(OPPOSITE_ID, "Opposite")
	role.receive_priority = Role.ReceivePriority.PRIMARY
	role.receive_preparation = Role.Preparation.ATTACK
	role.set_priority = Role.SetPriority.EMERGENCY
	role.front_attack_lane = Role.Lane.RIGHT
	role.back_attack_lane = Role.Lane.CURRENT
	return role

static func middle() -> PlayerRoleDefinition:
	var role := _role(MIDDLE_ID, "Middle blocker")
	role.receive_preparation = Role.Preparation.ATTACK
	role.set_priority = Role.SetPriority.EMERGENCY
	role.front_attack_lane = Role.Lane.MIDDLE
	# Today back-row middles stay an attack option; this keeps them one, legally.
	role.back_attack_lane = Role.Lane.MIDDLE
	role.block_can_shift_to = [Role.Lane.LEFT, Role.Lane.RIGHT]
	return role

static func libero() -> PlayerRoleDefinition:
	var role := _role(LIBERO_ID, "Libero")
	role.receive_priority = Role.ReceivePriority.PRIMARY
	role.set_priority = Role.SetPriority.EMERGENCY
	role.block_lane = Role.Lane.NONE
	return role

## A new copy of the built-in template with this id, or null.
static func for_id(role_id: String) -> PlayerRoleDefinition:
	match role_id:
		SETTER_ID:
			return setter()
		OUTSIDE_ID:
			return outside()
		OPPOSITE_ID:
			return opposite()
		MIDDLE_ID:
			return middle()
		LIBERO_ID:
			return libero()
	return null

static func all() -> Array[PlayerRoleDefinition]:
	return [setter(), outside(), opposite(), middle(), libero()]

## The default 5-1 (see `FIVE_ONE_SLOTS`), with the two positional quirks the
## hard-coded attack logic had, kept as exceptions: an outside in position 2 stays on the
## right, and a setter in position 3 attacks from the right when someone else sets.
static func five_one_system() -> TeamSystem:
	return system_from(FIVE_ONE_SLOTS, FIVE_ONE_ID, "5-1",
		"One setter, an opposite across from them, two outside hitters and two middles. Outsides receive with the opposite; the setter releases to the setting window.")

## The built-in 6-2 (see `SIX_TWO_SLOTS`), with the same exceptions as the 5-1.
static func six_two_system() -> TeamSystem:
	return system_from(SIX_TWO_SLOTS, SIX_TWO_ID, "6-2",
		"Two setters across from each other: the back-row one sets, the front-row one attacks, so three hitters are always at the net.")

## The built-in 4-2: the 6-2's slots, but each setter sets from the front row only. From
## the back row a setter is the backup setter and goes to attack after the pass, so there
## are always two front-row hitters and a front-row setter (rotation exceptions).
static func four_two_system() -> TeamSystem:
	var system := system_from(SIX_TWO_SLOTS, FOUR_TWO_ID, "4-2",
		"Two setters across from each other: whichever is in the front row sets, leaving two front-row hitters. Simple to run, at the cost of a hitter.")
	for slot in range(SIX_TWO_SLOTS.size()):
		if SIX_TWO_SLOTS[slot] != SETTER_ID:
			continue
		var back_row := RoleException.new()
		back_row.slot = slot
		back_row.rotations = []
		for position in [1, 5, 6]:
			back_row.rotations.append(TeamSystem.rotation_for(slot, position))
		back_row.rotations.sort()
		back_row.changes = {
			"set_priority": Role.SetPriority.BACKUP,
			"receive_preparation": Role.Preparation.ATTACK,
		}
		system.exceptions.append(back_row)
	return system

## The built-in systems the editor offers as starting points.
static func systems() -> Array[TeamSystem]:
	return [five_one_system(), six_two_system(), four_two_system()]

## A system from template ids in slot order. Outsides hold the right side from position
## 2 and setters attack right from position 3 (see `five_one_system`).
static func system_from(slot_ids: Array[String], system_id: String, display_name: String, guide: String = "") -> TeamSystem:
	var system := TeamSystem.new()
	system.id = system_id
	system.display_name = display_name
	system.guide_text = guide
	system.slot_roles.clear()
	for role_id in slot_ids:
		system.slot_roles.append(for_id(role_id))
	for slot in range(slot_ids.size()):
		if slot_ids[slot] == OUTSIDE_ID:
			var stays_right := RoleException.new()
			stays_right.slot = slot
			stays_right.rotations = [TeamSystem.rotation_for(slot, 2)]
			stays_right.hold_position = true
			system.exceptions.append(stays_right)
		elif slot_ids[slot] == SETTER_ID:
			var setter_right := RoleException.new()
			setter_right.slot = slot
			setter_right.rotations = [TeamSystem.rotation_for(slot, 3)]
			setter_right.changes = {"front_attack_lane": Role.Lane.RIGHT}
			system.exceptions.append(setter_right)
	system.initialise_default_roles()
	return system

static func _role(id: String, display_name: String) -> PlayerRoleDefinition:
	var role := Role.new()
	role.id = id
	role.display_name = display_name
	# Today nobody switches to a block or defence spot: everyone plays where they stand.
	role.block_lane = Role.Lane.CURRENT
	role.defensive_slot = Role.DefensiveSlot.CURRENT
	return role
