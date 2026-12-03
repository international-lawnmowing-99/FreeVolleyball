extends Control
class_name CourtLineupView

const TEAM_A_COLOUR := Color(0.13, 0.72, 0.98, 1.0)
const TEAM_B_COLOUR := Color(1.0, 0.42, 0.32, 1.0)
const OCCUPIED_COLOUR := Color(0.04, 0.08, 0.12, 0.94)
const EMPTY_COLOUR := Color(0.1, 0.14, 0.17, 0.9)

@onready var top_team_label: Label = $TopTeamLabel
@onready var bottom_team_label: Label = $BottomTeamLabel
@onready var top_bench_label: Label = $TopBenchLabel
@onready var bottom_bench_label: Label = $BottomBenchLabel
@onready var top_bench: VBoxContainer = $TopBench
@onready var bottom_bench: VBoxContainer = $BottomBench

var team_a: TeamData
var team_b: TeamData
var top_position_labels: Dictionary = {}
var bottom_position_labels: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_position_labels = {
		1: $Court/TopPosition2/Label,
		2: $Court/TopPosition1/Label,
		3: $Court/TopPosition6/Label,
		4: $Court/TopPosition5/Label,
		5: $Court/TopPosition4/Label,
		6: $Court/TopPosition3/Label
	}
	bottom_position_labels = {
		1: $Court/BottomPosition5/Label,
		2: $Court/BottomPosition4/Label,
		3: $Court/BottomPosition3/Label,
		4: $Court/BottomPosition2/Label,
		5: $Court/BottomPosition1/Label,
		6: $Court/BottomPosition6/Label
	}
	refresh()

func set_teams(_team_a: TeamData, _team_b: TeamData) -> void:
	team_a = _team_a
	team_b = _team_b
	refresh()

func _process(_delta: float) -> void:
	refresh()

func refresh() -> void:
	if not is_node_ready():
		return
	_update_team_half(team_b, TEAM_B_COLOUR, top_team_label, top_position_labels)
	_update_team_half(team_a, TEAM_A_COLOUR, bottom_team_label, bottom_position_labels)
	_update_bench(team_b, top_bench, top_bench_label, TEAM_B_COLOUR)
	_update_bench(team_a, bottom_bench, bottom_bench_label, TEAM_A_COLOUR)

func _update_team_half(team: TeamData, team_colour: Color, team_label: Label, labels: Dictionary) -> void:
	team_label.text = "Team B" if team == null else team.team_name
	team_label.add_theme_color_override("font_color", team_colour)
	var players_by_position := _players_by_position(team)
	for position_index in range(1, 7):
		var athlete: AthleteData = players_by_position.get(position_index)
		var label: Label = labels[position_index]
		label.text = "Position %d\n%s" % [position_index, _athlete_name(athlete)]
		label.modulate = Color.WHITE if athlete != null else Color(1, 1, 1, 0.45)
		var card: Panel = label.get_parent()
		_set_card_colour(card, team_colour, athlete != null)

func _update_bench(team: TeamData, bench: VBoxContainer, bench_label: Label, team_colour: Color) -> void:
	bench_label.add_theme_color_override("font_color", team_colour)
	var bench_players: Array = [] if team == null else team.bench_players
	for index in range(bench.get_child_count()):
		var player_label: Label = bench.get_child(index)
		var occupied: bool = index < bench_players.size()
		player_label.text = _athlete_name(bench_players[index]) if occupied else "Empty"
		player_label.modulate = Color.WHITE if occupied else Color(1, 1, 1, 0.45)
		player_label.add_theme_color_override("font_color", team_colour)
		_set_card_colour(player_label, team_colour, occupied)

func _set_card_colour(control: Control, team_colour: Color, occupied: bool) -> void:
	var style := control.get_theme_stylebox("panel")
	if style == null:
		style = control.get_theme_stylebox("normal")
	if style == null:
		return
	var card_style := style.duplicate()
	card_style.bg_color = OCCUPIED_COLOUR if occupied else EMPTY_COLOUR
	card_style.border_color = team_colour if occupied else Color(0.75, 0.82, 0.86, 0.75)
	control.add_theme_stylebox_override("panel" if control is Panel else "normal", card_style)

func _players_by_position(team: TeamData) -> Dictionary:
	var players_by_position := {}
	if team == null:
		return players_by_position
	for athlete in team.court_players:
		if athlete != null:
			players_by_position[int(athlete.rotation_position)] = athlete
	return players_by_position

func _athlete_name(athlete: AthleteData) -> String:
	if athlete == null:
		return "Empty"
	return "%s %s" % [athlete.first_name, athlete.last_name]
