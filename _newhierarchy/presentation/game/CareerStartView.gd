class_name CareerStartView
extends Control

## G1 (d): the page between the new-career screen and the hub: the chosen club's stadium,
## money, budget, wage room, sponsor and the board's goal for the first season, and the
## difficulty chosen. It only reads the career; "Go to the club" opens the hub.

signal continued

const TEXT := &"text.primary"
const DIM := &"text.secondary"
const HIGHLIGHT := &"accent"

var loop: CareerLoop
var club_id := ""
## The lines shown, as [label, value] pairs (tests read them).
var rows: Array = []

## The page's rows for `club_id` in `loop`: [label, value] pairs.
static func rows_for(career: CareerLoop, id: String) -> Array:
	var club := career._club(id)
	if club == null:
		return []
	var league_name := ""
	for league in career.world.leagues_by_nation.get(club.nation_id, []):
		if league.clubs.has(club):
			league_name = league.format.display_name
	var expectation: Dictionary = career.expectations.get(id, {})
	var sponsor := "%s: %s a season" % [str(club.sponsor.get("name", Sponsors.FALLBACK_NAME)), Fmt.money(Sponsors.base(club))]
	if not (club.sponsor.get("clause", {}) as Dictionary).is_empty():
		sponsor += ", %s more if you %s" % [Fmt.money(Sponsors.bonus(club)), Sponsors.describe_clause(club)]
	var confidence := float(career.board_confidence.get(id, Board.START_CONFIDENCE))
	return [
		["League", league_name],
		["Difficulty", Difficulty.name_of(career.difficulty)],
		["Stadium", "%d seats" % club.stadium_capacity],
		["In the bank", Fmt.money(club.balance)],
		["Budget", "%s a season" % Fmt.money(club.budget)],
		["Wages", "%s a season, room for %s more" % [Fmt.money(Economy.wage_bill(club)),
			Fmt.money(maxf(Economy.wage_room(club), 0.0))]],
		["Sponsor", sponsor],
		["The board's goal", str(expectation.get("text", "none yet"))],
		["The board", "%d %% confidence in you; they sack a manager below %d %%" % [roundi(confidence * 100.0),
			roundi(career.sack_below(id) * 100.0)]],
	]

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func show_start(career: CareerLoop, id: String) -> void:
	loop = career
	club_id = id
	rows = rows_for(career, id)
	for child in get_children():
		child.queue_free()
	var background := UiKit.background()
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.theme_type_variation = &"MarginPage"
	add_child(margin)
	var column := VBoxContainer.new()
	column.theme_type_variation = &"VBoxLoose"
	margin.add_child(column)
	var club := career._club(id)
	column.add_child(_label("Welcome to %s" % (club.name if club != null else id), 28, TEXT))
	column.add_child(_label(tr("Your first season starts on 1 July."), 15, DIM))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.theme_type_variation = &"GridGroups"
	column.add_child(grid)
	for row in rows:
		grid.add_child(_label(str(row[0]), 17, DIM))
		var value := _label(str(row[1]), 17, TEXT)
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(value)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(footer)
	var go := Button.new()
	go.text = tr("Go to the club")
	go.custom_minimum_size = Vector2(180, 44)
	go.pressed.connect(func() -> void: continued.emit())
	footer.add_child(go)

## The value shown for `label`, or "".
func value_of(label: String) -> String:
	for row in rows:
		if row[0] == label:
			return str(row[1])
	return ""

static func _label(text: String, font_size: int, tone: StringName) -> Label:
	var label := UiKit.label(text, UiKit.role_for_size(font_size), tone)
	return label
