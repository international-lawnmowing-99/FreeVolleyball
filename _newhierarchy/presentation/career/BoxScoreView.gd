class_name BoxScoreView
extends VBoxContainer

## The post-match box score (G5): each team's players with points, kills, attacks, aces,
## blocks, digs and receptions, from the match's MatchResult (M9). Reads only.
##
## A row of filter buttons above the table (All, Set 1, Set 2, …) shows the whole match
## or one set, as the legacy stats screen's set selection did (M9.1, decision 22). It
## reads the result's per-set lines and is hidden when the result has none (a version 1
## result). The choice is kept while the box score refreshes during a live match.

const COLUMNS := ["Player", "Pts", "K", "Att", "Err", "Aces", "Blk", "Digs", "Rec", "Rec+"]

## The set filter's buttons: "All" first, then one per set line.
var filter: HBoxContainer
var table: Tree
## 0 shows the whole match; N shows set N.
var selected_set: int = 0

var _filter_group := ButtonGroup.new()
var _result: MatchResult

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	filter = HBoxContainer.new()
	filter.visible = false
	add_child(filter)
	table = Tree.new()
	table.columns = COLUMNS.size()
	table.hide_root = true
	table.column_titles_visible = true
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table.custom_minimum_size = Vector2(0, 220)
	for i in range(COLUMNS.size()):
		table.set_column_title(i, COLUMNS[i])
		table.set_column_expand(i, i == 0)
		table.set_column_custom_minimum_width(i, 220 if i == 0 else 56)
	add_child(table)

func show_match(sim: MatchSimulation) -> void:
	show_result(sim.build_match_result())

func show_result(result: MatchResult) -> void:
	_result = result
	_build_filter()
	_fill_table()

## Shows set `number` (0 for the whole match). A set the result has no line for shows
## the whole match.
func select_set(number: int) -> void:
	selected_set = number
	if _result != null:
		_build_filter()
		_fill_table()

## What the table shows now: the match, or the chosen set's line.
func shown_result() -> MatchResult:
	if _result == null:
		return null
	if selected_set > 0:
		var line := _result.set_line(selected_set)
		if line != null:
			return line
	return _result

func _build_filter() -> void:
	var numbers: Array[int] = [0]
	for line in _result.set_lines:
		numbers.append(line.set_number)
	if _result.set_line(selected_set) == null:
		selected_set = 0
	filter.visible = numbers.size() > 1
	# Rebuilt only when the sets change, so a live refresh keeps the same buttons.
	var current: Array[int] = []
	for button in filter.get_children():
		current.append(int(button.get_meta("set_number")))
	if current != numbers:
		for button in filter.get_children():
			filter.remove_child(button)
			button.queue_free()
		for number in numbers:
			var button := Button.new()
			button.text = "All" if number == 0 else "Set %d" % number
			button.toggle_mode = true
			button.button_group = _filter_group
			button.set_meta("set_number", number)
			button.pressed.connect(select_set.bind(number))
			filter.add_child(button)
	for button: Button in filter.get_children():
		button.set_pressed_no_signal(int(button.get_meta("set_number")) == selected_set)

func _fill_table() -> void:
	table.clear()
	var root := table.create_item()
	var result := shown_result()
	for slot in ["a", "b"]:
		var team: TeamMatchStats = result.team(slot)
		var header := table.create_item(root)
		header.set_text(0, "%s: %d points" % [team.team_name, team.points_won])
		var lines: Array = team.players.duplicate()
		lines.sort_custom(func(x: PlayerMatchStats, y: PlayerMatchStats) -> bool: return points(x) > points(y))
		for line in lines:
			var row := table.create_item(header)
			var values := [line.player_name, points(line), line.kills, line.attack_attempts, line.attack_errors, line.aces,
				line.block_solos + line.block_assists, line.digs, line.reception_attempts, line.reception_perfect + line.reception_good]
			for i in range(values.size()):
				row.set_text(i, str(values[i]))

## Points a player scored: kills, aces and blocks (assists count half, rounded down per match).
static func points(line: PlayerMatchStats) -> int:
	return line.kills + line.aces + line.block_solos + line.block_assists / 2
