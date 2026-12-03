extends Resource
class_name PlayerRoleDefinition

## A role: a named bundle of independent volleyball behaviours (docs/role-model.md 2.2).
##
## Each behaviour is one field. A behaviour that is off (`NONE`) means the player has no
## job of that kind; having one *is* the responsibility. Roles carry no conditions
## (Level 0 only, decided 2026-12-01). What varies is:
## - **in system / out of system:** `out_of_system` patches the role when the team's
##   first contact was poor or the rally is a scramble;
## - **rotation and phase exceptions:** these belong to the system, per lineup slot
##   (`TeamSystem.exceptions`), because the same role can sit in different systems.
##
## Lanes and slots are named from the team's own point of view: `LEFT` is the team's
## left facing the net (position 4 at the front, 5 at the back). `CURRENT` means "play
## where you are": the lane or slot of the court position the player is standing in.
## It is how a role (or an exception, or the reach-in-time fallback) turns a switch off.
##
## Schema version 2 (M5a). Version 1 stored 36 per-rotation copies with duplicate
## coarse and detailed flags; `migrated_from_v1()` converts one of those copies. The v1
## fields stay at the bottom as storage only, so old saves still load.

const SCHEMA_VERSION := 2

## What a player who doesn't receive does while the serve comes over.
enum Preparation {
	NONE,
	## ReleaseToSettingWindow: go to where the second ball will be set.
	SET_SECOND_BALL,
	## PrepareAttack: go to the attack approach.
	ATTACK,
}
## Attack and block lanes. Values 0–3 match version 1.
enum Lane { NONE, LEFT, MIDDLE, RIGHT, CURRENT }
## Defence, cover and free-ball slots. Values 0–3 match version 1.
enum DefensiveSlot { NONE, LEFT, MIDDLE, RIGHT, CURRENT }
## ReceiveServe priority. `NONE` keeps the player out of the reception (AvoidReception).
enum ReceivePriority { NONE, SECONDARY, PRIMARY }
## Which part of the court a receiver covers. `ANY` lets the formation decide.
enum ReceiveZone { ANY, LEFT, MIDDLE, RIGHT }
## SetSecondBall priority. `BACKUP` sets when the primary setter can't (they played the
## first ball, or can't reach it); `EMERGENCY` only when neither can.
enum SetPriority { NONE, EMERGENCY, BACKUP, PRIMARY }
enum BlockMode { READ, COMMIT, SWING }

## Every behaviour field, in catalogue order. Exceptions and the out-of-system patch may
## change only these.
const BEHAVIOUR_FIELDS: Array[String] = [
	"receive_priority", "receive_zone", "receive_preparation",
	"set_priority", "can_dump",
	"front_attack_lane", "back_attack_lane", "decoy_lane",
	"block_lane", "block_mode", "block_can_shift_to", "drop_off_net",
	"defensive_slot", "cover_slot", "free_ball_slot",
]
## Fields that place a player in a lane or slot, and so take part in switching.
const POSITIONAL_FIELDS: Array[String] = [
	"front_attack_lane", "back_attack_lane", "decoy_lane", "block_lane",
	"defensive_slot", "cover_slot", "free_ball_slot",
]

@export var schema_version: int = SCHEMA_VERSION
@export var id: String = ""
@export var display_name: String = "New role"

@export_group("Serve receive")
@export var receive_priority: ReceivePriority = ReceivePriority.NONE
@export var receive_zone: ReceiveZone = ReceiveZone.ANY
@export var receive_preparation: Preparation = Preparation.NONE

@export_group("Second ball")
@export var set_priority: SetPriority = SetPriority.NONE
@export var can_dump: bool = false

@export_group("Attack")
## The lane this player attacks from in the front row (`NONE`: not an attack option).
@export var front_attack_lane: Lane = Lane.NONE
## The lane this player attacks from in the back row, behind the 3 m line. Any lane is
## legal there; the rules filter only stops a back-row player attacking in front of it.
@export var back_attack_lane: Lane = Lane.NONE
## A decoy approach in this lane, to draw blockers: the player runs in as if to attack but
## isn't an attack option. Legal from the back row too (a back-row middle dummying a
## quick at the net), as long as they don't play the ball there.
@export var decoy_lane: Lane = Lane.NONE

@export_group("Block")
## The lane this player blocks in the front row (`NONE`: doesn't block).
@export var block_lane: Lane = Lane.NONE
@export var block_mode: BlockMode = BlockMode.READ
## Other lanes this blocker moves to help in (the middle's "pull").
@export var block_can_shift_to: Array[int] = []
## A front-row player who doesn't block drops off the net to dig.
@export var drop_off_net: bool = false

@export_group("Defence")
## The back-court slot this player digs from (`NONE`: no back-court defence job).
@export var defensive_slot: DefensiveSlot = DefensiveSlot.NONE
## Where this player covers their own hitter.
@export var cover_slot: DefensiveSlot = DefensiveSlot.CURRENT
## Where this player waits for a free ball.
@export var free_ball_slot: DefensiveSlot = DefensiveSlot.CURRENT

@export_group("Out of system")
## Applied when the team is out of system: a poor first contact or a scramble. Use
## `hold_position` for "players defend and hit from where they are until the next dead
## ball", and `changes` for who sets or becomes the hitting option instead.
@export var out_of_system: RoleBehaviourPatch

func ensure_id() -> void:
	if id.is_empty():
		id = "%s-%s" % [display_name.to_snake_case(), str(Time.get_ticks_usec())]

func duplicate_role() -> PlayerRoleDefinition:
	var copy: PlayerRoleDefinition = duplicate(true)
	copy.id = ""
	copy.display_name = "%s copy" % display_name
	copy.ensure_id()
	return copy

## The role's own behaviour values, before out-of-system changes and exceptions.
## `CURRENT` is left unresolved; `TeamSystem.instructions_for()` resolves it.
func behaviours() -> Dictionary:
	var result := {}
	for field in BEHAVIOUR_FIELDS:
		var value: Variant = get(field)
		result[field] = value.duplicate() if value is Array else value
	return result

## The lane (or slot) of a court position, from the team's own point of view: front
## row 4/3/2 and back row 5/6/1 are left/middle/right.
static func lane_for_position(physical_position: int) -> int:
	match physical_position:
		4, 5:
			return Lane.LEFT
		3, 6:
			return Lane.MIDDLE
		2, 1:
			return Lane.RIGHT
	return Lane.NONE

## What the role asks of an athlete: attribute → weight, summed over the role's own
## behaviours (before exceptions). Role fit (`RoleFit`) scores athletes against this, so
## a custom "setter who blocks middle" weighs blocking more than the standard setter
## does (docs/role-model.md 2.6). Attribute keys are `RoleFit.ATTRIBUTE_RANGES` keys.
func attribute_demands() -> Dictionary:
	var demands := {}
	# Everyone serves and plays a whole match.
	_demand(demands, {"serve": 0.3, "stamina": 0.1})
	match receive_priority:
		ReceivePriority.PRIMARY:
			_demand(demands, {"reception": 1.0, "game_read": 0.3})
		ReceivePriority.SECONDARY:
			_demand(demands, {"reception": 0.4})
	if receive_preparation == Preparation.SET_SECOND_BALL:
		_demand(demands, {"speed": 0.2})
	match set_priority:
		SetPriority.PRIMARY:
			_demand(demands, {"set": 2.0, "game_read": 0.6, "speed": 0.2})
		SetPriority.BACKUP:
			_demand(demands, {"set": 0.6})
		SetPriority.EMERGENCY:
			_demand(demands, {"set": 0.1})
	if can_dump:
		_demand(demands, {"dump": 0.3})
	# A primary setter attacks only when someone else sets.
	var attack_share := 0.25 if set_priority == SetPriority.PRIMARY else 1.0
	if front_attack_lane != Lane.NONE:
		_demand(demands, {"spike": 1.0 * attack_share, "spike_height": 0.6 * attack_share})
		if front_attack_lane == Lane.MIDDLE:
			_demand(demands, {"speed": 0.2 * attack_share})
	if back_attack_lane != Lane.NONE:
		_demand(demands, {"spike": 0.3 * attack_share, "vertical_jump": 0.2 * attack_share})
	if block_lane != Lane.NONE:
		_demand(demands, {"block": 0.8, "block_height": 0.8})
		if not block_can_shift_to.is_empty():
			_demand(demands, {"block": 0.6, "block_height": 0.3, "speed": 0.2})
	if defensive_slot != DefensiveSlot.NONE:
		_demand(demands, {"reception": 0.3, "game_read": 0.3, "speed": 0.1})
	return demands

static func _demand(demands: Dictionary, extra: Dictionary) -> void:
	for key in extra:
		demands[key] = float(demands.get(key, 0.0)) + float(extra[key])

## The court position that plays `lane` in a row: front left/middle/right are 4/3/2,
## back left/middle/right are 5/6/1 (0 for no lane). Position-keyed spot tables are read
## through this, so a player in a switched lane uses that lane's spot.
static func position_for_lane(front_row: bool, lane: int) -> int:
	match lane:
		Lane.LEFT:
			return 4 if front_row else 5
		Lane.MIDDLE:
			return 3 if front_row else 6
		Lane.RIGHT:
			return 2 if front_row else 1
	return 0

# Coarse responsibilities: "does this player receive / set / attack / block / defend?"
# The v1 editor and the system validator work at this level. Each maps onto behaviour
# fields; switching one on picks the "play where you are" default.

const RESPONSIBILITIES: Array[String] = ["receive", "set", "attack", "block", "defend", "backup_setter"]

## Whether resolved instructions (or `behaviours()`) include a responsibility.
static func has_responsibility(instructions: Dictionary, key: String) -> bool:
	match key:
		"receive":
			return int(instructions.get("receive_priority", ReceivePriority.NONE)) != ReceivePriority.NONE
		"set":
			return int(instructions.get("set_priority", SetPriority.NONE)) == SetPriority.PRIMARY
		"backup_setter":
			return int(instructions.get("set_priority", SetPriority.NONE)) == SetPriority.BACKUP
		"attack":
			return int(instructions.get("front_attack_lane", Lane.NONE)) != Lane.NONE \
				or int(instructions.get("back_attack_lane", Lane.NONE)) != Lane.NONE
		"block":
			return int(instructions.get("block_lane", Lane.NONE)) != Lane.NONE
		"defend":
			return int(instructions.get("defensive_slot", DefensiveSlot.NONE)) != DefensiveSlot.NONE
	return false

## The behaviour changes that switch a responsibility on or off, given the current
## values (so switching on keeps a lane or priority that is already set).
static func responsibility_changes(current: Dictionary, key: String, enabled: bool) -> Dictionary:
	if has_responsibility(current, key) == enabled:
		return {}
	match key:
		"receive":
			return {"receive_priority": ReceivePriority.PRIMARY if enabled else ReceivePriority.NONE}
		"set":
			return {"set_priority": SetPriority.PRIMARY if enabled else SetPriority.NONE}
		"backup_setter":
			return {"set_priority": SetPriority.BACKUP if enabled else SetPriority.NONE}
		"attack":
			var lane := Lane.CURRENT if enabled else Lane.NONE
			return {"front_attack_lane": lane, "back_attack_lane": lane}
		"block":
			return {"block_lane": Lane.CURRENT if enabled else Lane.NONE}
		"defend":
			return {"defensive_slot": DefensiveSlot.CURRENT if enabled else DefensiveSlot.NONE}
	return {}

# Version 1 storage. These load old saves and feed `migrated_from_v1()`; nothing else
# reads them, and a migrated role leaves them at their defaults so they aren't saved.

@export_storage var receive: bool = false
@export_storage var set_role: bool = false
@export_storage var attack: bool = false
@export_storage var block: bool = false
@export_storage var defend: bool = false
@export_storage var backup_setter: bool = false
## v1 editor dropdown: 0 = "Prepare for next role", 1 = "Chill".
@export_storage var non_receive_preparation: int = 0
@export_storage var designated_receiver: bool = false
@export_storage var non_receiver_preparation: int = 0
@export_storage var designated_setter_good_pass: bool = false
@export_storage var backup_setter_if_primary_receives: bool = false
@export_storage var emergency_setter: bool = false
@export_storage var designated_front_blocker: bool = false
@export_storage var defend_in_back_court: bool = false
@export_storage var position_overrides: Array[PlayerRolePositionOverride] = []

## A version 2 role with the behaviours a version 1 copy described. Coarse and detailed
## v1 flags for the same concept are merged (either one switches the behaviour on). A
## responsibility switched on without a lane or slot becomes `CURRENT`, which is what the
## v1 coarse flags meant. `overrides` are v1 instruction keys to apply first (from a
## `PlayerRolePositionOverride`).
func migrated_from_v1(overrides: Dictionary = {}) -> PlayerRoleDefinition:
	var v1 := {
		"designated_receiver": designated_receiver,
		"non_receiver_preparation": non_receiver_preparation,
		"designated_setter_good_pass": designated_setter_good_pass,
		"backup_setter_if_primary_receives": backup_setter_if_primary_receives,
		"emergency_setter": emergency_setter,
		"front_attack_lane": front_attack_lane,
		"back_attack_lane": back_attack_lane,
		"designated_front_blocker": designated_front_blocker,
		"block_lane": block_lane,
		"defend_in_back_court": defend_in_back_court,
		"defensive_slot": defensive_slot,
	}
	for key in overrides:
		v1[key] = overrides[key]

	var role := PlayerRoleDefinition.new()
	role.id = id
	role.display_name = display_name
	role.receive_priority = ReceivePriority.PRIMARY if receive or bool(v1.designated_receiver) else ReceivePriority.NONE

	role.receive_preparation = int(v1.non_receiver_preparation) as Preparation
	if role.receive_preparation == Preparation.NONE and non_receive_preparation == 0:
		# The v1 editor's "Prepare for next role": a setter releases, an attacker approaches.
		if set_role:
			role.receive_preparation = Preparation.SET_SECOND_BALL
		elif attack:
			role.receive_preparation = Preparation.ATTACK

	if set_role or bool(v1.designated_setter_good_pass):
		role.set_priority = SetPriority.PRIMARY
	elif backup_setter or bool(v1.backup_setter_if_primary_receives):
		role.set_priority = SetPriority.BACKUP
	elif bool(v1.emergency_setter):
		role.set_priority = SetPriority.EMERGENCY

	role.front_attack_lane = int(v1.front_attack_lane) as Lane
	role.back_attack_lane = int(v1.back_attack_lane) as Lane
	if attack and role.front_attack_lane == Lane.NONE and role.back_attack_lane == Lane.NONE:
		role.front_attack_lane = Lane.CURRENT
		role.back_attack_lane = Lane.CURRENT

	if block or bool(v1.designated_front_blocker):
		role.block_lane = int(v1.block_lane) as Lane if int(v1.block_lane) != Lane.NONE else Lane.CURRENT

	if defend or bool(v1.defend_in_back_court):
		role.defensive_slot = int(v1.defensive_slot) as DefensiveSlot if int(v1.defensive_slot) != DefensiveSlot.NONE else DefensiveSlot.CURRENT
	return role
