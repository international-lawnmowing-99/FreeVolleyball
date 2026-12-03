class_name BoxScoreView
extends Tree

## The post-match box score (G5): each team's players with points, kills, attacks, aces,
## blocks, digs and receptions, from the match's MatchResult (M9). Reads only.

const COLUMNS := ["Player", "Pts", "K", "Att", "Err", "Aces", "Blk", "Digs", "Rec", "Rec+"]

func _init() -> void:
	columns = COLUMNS.size()
	hide_root = true
	column_titles_visible = true
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 220)
	for i in range(COLUMNS.size()):
		set_column_title(i, COLUMNS[i])
		set_column_expand(i, i == 0)
		set_column_custom_minimum_width(i, 220 if i == 0 else 56)

func show_match(sim: MatchSimulation) -> void:
	clear()
	var root := create_item()
	var result := sim.build_match_result()
	for slot in ["a", "b"]:
		var team: TeamMatchStats = result.team(slot)
		var header := create_item(root)
		header.set_text(0, "%s: %d points" % [team.team_name, team.points_won])
		var lines: Array = team.players.duplicate()
		lines.sort_custom(func(x: PlayerMatchStats, y: PlayerMatchStats) -> bool: return points(x) > points(y))
		for line in lines:
			var row := create_item(header)
			var values := [line.player_name, points(line), line.kills, line.attack_attempts, line.attack_errors, line.aces,
				line.block_solos + line.block_assists, line.digs, line.reception_attempts, line.reception_perfect + line.reception_good]
			for i in range(values.size()):
				row.set_text(i, str(values[i]))

## Points a player scored: kills, aces and blocks (assists count half, rounded down per match).
static func points(line: PlayerMatchStats) -> int:
	return line.kills + line.aces + line.block_solos + line.block_assists / 2
