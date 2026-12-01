extends RoleBehaviourPatch
class_name PlayerRoleException

## A manager-set exception in a system: for one lineup slot, in some rotations and
## phases, patch that slot's role. For example "in rotation 4, during serve receive, our
## outside hitter stays on the right" is `slot` 1, `rotations` [4], `phases` RECEIVE,
## `hold_position` true (and the same for the opposite, who then takes the left).

## Bit flags, so one exception can cover several phases.
enum Phase {
	## From the other team's serve until our first attack (sideout).
	RECEIVE = 1,
	## Our attack built from a dig, a cover or a free ball.
	TRANSITION = 2,
	## While the other team has the ball: our serve, block, dig and base positions.
	DEFENCE = 4,
	ALL = 7,
}

## Lineup slot 0–5 (Player A–F).
@export_range(0, 5) var slot: int = 0
## System rotations 1–6 (rotation r has slot 0 in court position r).
@export var rotations: Array[int] = [1, 2, 3, 4, 5, 6]
@export_flags("Receive", "Transition", "Defence") var phases: int = Phase.ALL

func matches(for_slot: int, rotation: int, phase: int) -> bool:
	return slot == for_slot and rotations.has(rotation) and (phases & phase) != 0
