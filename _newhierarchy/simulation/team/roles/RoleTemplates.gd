extends RefCounted
class_name RoleTemplates

## Built-in role templates and the default 5-1 system (M5b). They describe what the
## simulation's hard-coded, label-driven logic does today, so that M5d–M5g can switch
## each decision point over to roles without changing a seeded match. Templates are
## ordinary editable roles with familiar names and no special status (2.6).
##
## Every call builds new resources, so callers can edit what they get.
##
## Today's behaviour, by label, and where it lives:
## - Serve receive (`TeamMatchData.get_serve_receive_candidates`): outsides, opposites
##   and liberos receive; the setter only when none of those is on court; middles never.
## - Movement after the pass (`TeamReceiveStrategy.receive_transition_local`): the setter
##   releases to the setting window, the libero stays back, everyone else goes to attack.
## - Second ball (`TeamSettingStrategy.choose_setter`, `RallyEngine._stand_in_setter`):
##   the setter; anyone else by setting skill when the setter played the first ball.
## - Attack spots (`TeamAttackStrategy.attack_role_bucket`): middles in the middle,
##   opposites on the right, outsides on the left except from position 2 (they stay
##   right), everyone else by court position, except a setter in position 3, who goes
##   right. Back-row attacks are by court position. Liberos never attack.
## - Block and defence (`SetPlayAnalysis.build_defensive_positioning_plan`,
##   `TeamBlockStrategy`): every front-row player blocks where they stand, the middle
##   pulls harder (`block_can_shift_to`); the back row digs by court position.
## - Cover: by court position.
##
## One known difference, left for M5f to settle deliberately: today a back-row middle is
## still an attack option but attacks from the front-row middle spot, which the rules
## don't allow. Here a back-row middle attacks from the back-row middle lane instead
## (managers can pick any back-row lane, or a front-row `decoy_lane`). See
## `KNOWN_DIFFERENCES`.

const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")

const SETTER_ID := "builtin-setter"
const OUTSIDE_ID := "builtin-outside"
const OPPOSITE_ID := "builtin-opposite"
const MIDDLE_ID := "builtin-middle"
const LIBERO_ID := "builtin-libero"
const FIVE_ONE_ID := "builtin-five-one"

## Slots of the default 5-1, in rotation order: the setter in 1 with the opposite across
## in 4, outsides in 2 and 5, middles in 3 and 6.
const FIVE_ONE_SLOT_LABELS: Array[SimEnums.Role] = [
	SimEnums.Role.Setter, SimEnums.Role.Outside, SimEnums.Role.Middle,
	SimEnums.Role.Opposite, SimEnums.Role.Outside, SimEnums.Role.Middle,
]

## Where the templates knowingly differ from the code they describe.
const KNOWN_DIFFERENCES := {
	"back_row_middle_attack": "Today a back-row middle attacks from the front-row middle spot; the Middle template attacks from the back-row middle lane, behind the 3 m line.",
}

static func setter() -> PlayerRoleDefinition:
	var role := _role(SETTER_ID, "Setter (5-1)")
	role.receive_priority = Role.ReceivePriority.SECONDARY
	role.receive_preparation = Role.Preparation.SET_SECOND_BALL
	role.set_priority = Role.SetPriority.PRIMARY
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

## The template a position label stands for, until M5h removes the labels.
static func for_label(label: SimEnums.Role) -> PlayerRoleDefinition:
	match label:
		SimEnums.Role.Setter:
			return setter()
		SimEnums.Role.Outside:
			return outside()
		SimEnums.Role.Opposite:
			return opposite()
		SimEnums.Role.Middle:
			return middle()
		SimEnums.Role.Libero:
			return libero()
	return null

## The position label a built-in template stands for, or −1 for any other role.
static func label_for_id(role_id: String) -> int:
	match role_id:
		SETTER_ID:
			return SimEnums.Role.Setter
		OUTSIDE_ID:
			return SimEnums.Role.Outside
		OPPOSITE_ID:
			return SimEnums.Role.Opposite
		MIDDLE_ID:
			return SimEnums.Role.Middle
		LIBERO_ID:
			return SimEnums.Role.Libero
	return -1

static func all() -> Array[PlayerRoleDefinition]:
	return [setter(), outside(), opposite(), middle(), libero()]

## The default 5-1 (see `FIVE_ONE_SLOT_LABELS`), with the two positional quirks of
## today's attack logic as exceptions: an outside in position 2 stays on the right, and
## a setter in position 3 attacks from the right when someone else sets.
static func five_one_system() -> TeamSystem:
	var system := TeamSystem.new()
	system.id = FIVE_ONE_ID
	system.display_name = "5-1"
	system.guide_text = "One setter, an opposite across from them, two outside hitters and two middles. Outsides receive with the opposite; the setter releases to the setting window."
	system.slot_roles.clear()
	for label in FIVE_ONE_SLOT_LABELS:
		system.slot_roles.append(for_label(label))
	for slot in range(FIVE_ONE_SLOT_LABELS.size()):
		if FIVE_ONE_SLOT_LABELS[slot] == SimEnums.Role.Outside:
			var stays_right := RoleException.new()
			stays_right.slot = slot
			stays_right.rotations = [TeamSystem.rotation_for(slot, 2)]
			stays_right.hold_position = true
			system.exceptions.append(stays_right)
	var setter_right := RoleException.new()
	setter_right.slot = 0
	setter_right.rotations = [TeamSystem.rotation_for(0, 3)]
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
