class_name MatchResult
extends Resource

## The stats outcome of one match (M9). A plain Resource with typed exported
## fields so it can be saved under user:// and summed across many matches
## (TeamMatchStats.add) by the M10 calibration harness.
##
## Built by MatchStatsRecorder from rally records; nothing in the rally engine
## writes to it.

@export var team_a: TeamMatchStats
@export var team_b: TeamMatchStats
## Points per finished set, x = team A, y = team B.
@export var set_scores: Array[Vector2i] = []
## "a", "b", or "" while the match is unfinished.
@export var winner_slot: String = ""
@export var total_rallies: int = 0
## Ball contacts summed over every rally (serve included), for rally length (M10).
@export var total_contacts: int = 0
## Ball flight time summed over every rally, in seconds.
@export var total_rally_time: float = 0.0

func _init() -> void:
	team_a = TeamMatchStats.new()
	team_a.team_slot = "a"
	team_b = TeamMatchStats.new()
	team_b.team_slot = "b"

func team(slot: String) -> TeamMatchStats:
	return team_a if slot == "a" else team_b

func opponent(slot: String) -> TeamMatchStats:
	return team_b if slot == "a" else team_a

func sets_won(slot: String) -> int:
	var won := 0
	for set_score in set_scores:
		if (set_score.x > set_score.y) == (slot == "a"):
			won += 1
	return won

## A fixed-width text box score, for the debug UI and logs.
func format_box_score() -> String:
	var lines: Array[String] = []
	var set_texts: Array[String] = []
	for set_score in set_scores:
		set_texts.append("%d-%d" % [set_score.x, set_score.y])
	lines.append("%s %d - %d %s   (%s)   rallies: %d" % [
		team_a.team_name, sets_won("a"), sets_won("b"), team_b.team_name,
		", ".join(set_texts), total_rallies
	])
	for team_stats in [team_a, team_b]:
		lines.append("")
		lines.append(_format_team(team_stats))
	return "\n".join(lines)

func _format_team(stats: TeamMatchStats) -> String:
	var lines: Array[String] = []
	lines.append("%s   points %d (kills %d, aces %d, blocks %d, opp. errors %d, penalties %d, other %d)" % [
		stats.team_name, stats.points_won, stats.points_from_kills, stats.points_from_aces,
		stats.points_from_blocks, stats.points_from_opponent_errors, stats.points_from_penalties, stats.points_unattributed
	])
	lines.append("  side-out %s (%d/%d)   break-point %s (%d/%d)   attack %s" % [
		_percent(stats.side_out_rate()), stats.side_outs, stats.receive_rallies,
		_percent(stats.break_point_rate()), stats.break_points, stats.serve_rallies,
		_three_places(stats.attack_efficiency())
	])
	lines.append("  %-20s %3s %3s %3s %3s %6s | %3s %3s %3s | %3s %-11s %4s | %3s %3s %3s %3s %5s" % [
		"Player", "K", "E", "BS", "TA", "Att%", "SA", "SE", "SV", "Rec", "#/+/-/=", "Rat",
		"BkS", "BkA", "Dig", "Ast", "Pts"
	])
	var ordered: Array[PlayerMatchStats] = stats.players.duplicate()
	ordered.sort_custom(func(x: PlayerMatchStats, y: PlayerMatchStats) -> bool:
		return x.points_scored() > y.points_scored()
	)
	for line in ordered:
		lines.append("  %-20s %3d %3d %3d %3d %6s | %3d %3d %3d | %3d %-11s %4.2f | %3d %3d %3d %3d %5.1f" % [
			line.player_name.left(20), line.kills, line.attack_errors, line.attacks_blocked,
			line.attack_attempts, _three_places(line.attack_efficiency()),
			line.aces, line.service_errors, line.serve_attempts,
			line.reception_attempts,
			"%d/%d/%d/%d" % [line.reception_perfect, line.reception_good, line.reception_poor, line.reception_errors],
			line.reception_rating(),
			line.block_solos, line.block_assists, line.digs, line.set_assists, line.points_scored()
		])
	return "\n".join(lines)

static func _percent(rate: float) -> String:
	return "%.1f%%" % (rate * 100.0)

## Attack % is conventionally shown as .345 rather than 34.5 %.
static func _three_places(rate: float) -> String:
	var text := "%.3f" % rate
	return text.replace("0.", ".")
