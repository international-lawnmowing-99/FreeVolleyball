class_name TeamMatchStats
extends Resource

## One team's side of a MatchResult (M9): rally phase counts, how each point
## was won, and the player lines.
##
## The point breakdown is recorded per rally, independently of the player
## lines, so a test can check the players add up to it.

## Every count on this line, for the per-set lines (M9.1): a set's line is the totals
## less the totals at the set's start. A new count field goes here too (set_lines_test checks).
const COUNT_FIELDS: Array[StringName] = [
	&"points_won",
	&"serve_rallies",
	&"break_points",
	&"receive_rallies",
	&"side_outs",
	&"points_from_kills",
	&"points_from_aces",
	&"points_from_blocks",
	&"points_from_opponent_errors",
	&"points_from_penalties",
	&"points_unattributed",
	&"timeouts",
	&"substitutions",
	&"sanction_warnings",
	&"sanction_penalties",
	&"expulsions",
	&"disqualifications",
	&"timeout_pre_receive_rallies",
	&"timeout_pre_side_outs",
	&"timeout_next_receive_rallies",
	&"timeout_next_side_outs",
	&"run_no_timeout_receive_rallies",
	&"run_no_timeout_side_outs",
]

@export var team_slot: String = ""
@export var team_name: String = ""

@export var points_won: int = 0

@export_group("Phases")
## Rallies this team served, and how many of them it won.
@export var serve_rallies: int = 0
@export var break_points: int = 0
## Rallies this team received, and how many of them it won.
@export var receive_rallies: int = 0
@export var side_outs: int = 0

@export_group("Points by type")
@export var points_from_kills: int = 0
@export var points_from_aces: int = 0
@export var points_from_blocks: int = 0
@export var points_from_opponent_errors: int = 0
## Penalty points from sanctions (rule 21.2): won without a rally, so no player
## conceded them and they are neither side-outs nor break points.
@export var points_from_penalties: int = 0
## Points the record can't pin on a player (engine edge cases); kept so the
## breakdown still sums to points_won.
@export var points_unattributed: int = 0

@export_group("Bench")
## Timeouts called and players brought on by substitution (M7).
@export var timeouts: int = 0
@export var substitutions: int = 0

@export_group("Sanctions (P6)")
## Warnings (verbal, misconduct and delay warnings), penalties (misconduct and delay
## penalties, each a point to the opponents), expulsions and disqualifications.
@export var sanction_warnings: int = 0
@export var sanction_penalties: int = 0
@export var expulsions: int = 0
@export var disqualifications: int = 0

@export_group("Timeouts (M7c)")
## This team's receive rallies just before its timeouts (up to 4 per timeout,
## in the same set), and how many it sided out.
@export var timeout_pre_receive_rallies: int = 0
@export var timeout_pre_side_outs: int = 0
## The receive rally straight after its timeout.
@export var timeout_next_receive_rallies: int = 0
@export var timeout_next_side_outs: int = 0
## For comparison: receive rallies facing an opponent run of 3+ with no timeout.
@export var run_no_timeout_receive_rallies: int = 0
@export var run_no_timeout_side_outs: int = 0

@export var players: Array[PlayerMatchStats] = []

func side_out_rate() -> float:
	return float(side_outs) / float(receive_rallies) if receive_rallies > 0 else 0.0

func break_point_rate() -> float:
	return float(break_points) / float(serve_rallies) if serve_rallies > 0 else 0.0

func player_for(athlete_id: String) -> PlayerMatchStats:
	for line in players:
		if line.athlete_id == athlete_id:
			return line
	return null

## Returns the player's line, adding an empty one if this is their first stat.
func ensure_player(athlete_id: String, player_name: String) -> PlayerMatchStats:
	var line := player_for(athlete_id)
	if line == null:
		line = PlayerMatchStats.new()
		line.athlete_id = athlete_id
		line.player_name = player_name
		line.team_slot = team_slot
		players.append(line)
	return line

## Sum of one PlayerMatchStats field over every player line.
func player_total(field: StringName) -> int:
	var total := 0
	for line in players:
		total += int(line.get(field))
	return total

func attack_efficiency() -> float:
	var attempts := player_total(&"attack_attempts")
	if attempts == 0:
		return 0.0
	return float(player_total(&"kills") - player_total(&"attack_errors") - player_total(&"attacks_blocked")) / float(attempts)

## Adds another match's counts into this one; player lines are matched by athlete_id.
func add(other: TeamMatchStats) -> void:
	points_won += other.points_won
	serve_rallies += other.serve_rallies
	break_points += other.break_points
	receive_rallies += other.receive_rallies
	side_outs += other.side_outs
	points_from_kills += other.points_from_kills
	points_from_aces += other.points_from_aces
	points_from_blocks += other.points_from_blocks
	points_from_opponent_errors += other.points_from_opponent_errors
	points_unattributed += other.points_unattributed
	points_from_penalties += other.points_from_penalties
	timeouts += other.timeouts
	substitutions += other.substitutions
	sanction_warnings += other.sanction_warnings
	sanction_penalties += other.sanction_penalties
	expulsions += other.expulsions
	disqualifications += other.disqualifications
	timeout_pre_receive_rallies += other.timeout_pre_receive_rallies
	timeout_pre_side_outs += other.timeout_pre_side_outs
	timeout_next_receive_rallies += other.timeout_next_receive_rallies
	timeout_next_side_outs += other.timeout_next_side_outs
	run_no_timeout_receive_rallies += other.run_no_timeout_receive_rallies
	run_no_timeout_side_outs += other.run_no_timeout_side_outs
	for other_line in other.players:
		ensure_player(other_line.athlete_id, other_line.player_name).add(other_line)
