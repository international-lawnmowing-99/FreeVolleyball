class_name PlayerMatchStats
extends Resource

## One player's box-score line for a match (M9).
##
## Only raw counts are stored, so lines from many matches can be summed with
## add() and the rates worked out afterwards (M10 calibration relies on this).

## Every count on this line, for the per-set lines (M9.1): a set's line is the totals
## less the totals at the set's start. A new count field goes here too (set_lines_test checks).
const COUNT_FIELDS: Array[StringName] = [
	&"serve_attempts",
	&"aces",
	&"service_errors",
	&"reception_attempts",
	&"reception_perfect",
	&"reception_good",
	&"reception_poor",
	&"reception_errors",
	&"attack_attempts",
	&"kills",
	&"attack_errors",
	&"attacks_blocked",
	&"set_assists",
	&"setting_errors",
	&"block_solos",
	&"block_assists",
	&"blocking_errors",
	&"digs",
]

@export var athlete_id: String = ""
@export var player_name: String = ""
## "a" or "b": which side of the MatchResult this player played for.
@export var team_slot: String = ""

@export_group("Serve")
@export var serve_attempts: int = 0
@export var aces: int = 0
@export var service_errors: int = 0

@export_group("Reception")
## Serve receptions only; a ball received off an attack is a dig.
@export var reception_attempts: int = 0
@export var reception_perfect: int = 0
@export var reception_good: int = 0
@export var reception_poor: int = 0
@export var reception_errors: int = 0

@export_group("Attack")
@export var attack_attempts: int = 0
@export var kills: int = 0
## Attacks that lost the point without being blocked (out, net).
@export var attack_errors: int = 0
## Attacks stuffed by the opponent's block. Kept apart from attack_errors.
@export var attacks_blocked: int = 0

@export_group("Set")
## Sets that a team-mate killed directly.
@export var set_assists: int = 0
## Ball-handling errors that lost the point (setting errors for now).
@export var setting_errors: int = 0

@export_group("Block")
@export var block_solos: int = 0
@export var block_assists: int = 0
## Net touches and centre-line faults while blocking (M2b).
@export var blocking_errors: int = 0

@export_group("Defence")
@export var digs: int = 0

@export_group("Load (M8)")
## Max-effort jumps (spikes, blocks, jump serves).
@export var jumps: int = 0
## Jump-equivalent load left at the end of the match, after in-match rest.
## The world applies JumpDecayModel.recover() before the next match. Not summed
## by add(): it's a state, not a count.
@export var end_load: float = 0.0

## Attack percentage as volleyball statisticians quote it: (kills - errors - blocked) / attempts.
func attack_efficiency() -> float:
	if attack_attempts == 0:
		return 0.0
	return float(kills - attack_errors - attacks_blocked) / float(attack_attempts)

func kill_rate() -> float:
	return float(kills) / float(attack_attempts) if attack_attempts > 0 else 0.0

## Average reception grade on a 0-3 scale (perfect 3, good 2, poor 1, error 0).
func reception_rating() -> float:
	if reception_attempts == 0:
		return 0.0
	return float(reception_perfect * 3 + reception_good * 2 + reception_poor) / float(reception_attempts)

## Block points with assists counted as half, the usual convention.
func total_blocks() -> float:
	return float(block_solos) + 0.5 * float(block_assists)

## Points this player scored directly (kills, aces and blocks).
func points_scored() -> float:
	return float(kills + aces) + total_blocks()

func add(other: PlayerMatchStats) -> void:
	serve_attempts += other.serve_attempts
	aces += other.aces
	service_errors += other.service_errors
	reception_attempts += other.reception_attempts
	reception_perfect += other.reception_perfect
	reception_good += other.reception_good
	reception_poor += other.reception_poor
	reception_errors += other.reception_errors
	attack_attempts += other.attack_attempts
	kills += other.kills
	attack_errors += other.attack_errors
	attacks_blocked += other.attacks_blocked
	set_assists += other.set_assists
	setting_errors += other.setting_errors
	block_solos += other.block_solos
	block_assists += other.block_assists
	digs += other.digs
	blocking_errors += other.blocking_errors
	jumps += other.jumps

## Errors by this player that handed the opponent a point. A blocked attack is
## not one: that point is credited to the blockers instead.
func errors_conceding_points() -> int:
	return service_errors + attack_errors + setting_errors + blocking_errors
