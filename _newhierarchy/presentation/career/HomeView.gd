class_name HomeView
extends ScrollContainer

## The office's Home (U3, docs/ui-design.md §6.3): "where do I stand, and what should I do?".
## In priority order: the next match (opponent, competition, venue, the opponent's form and
## position, links to prepare for it or go to it), what needs the manager, the league around the
## club, form, squad availability, and money and the board in a line each linking to Club. Two
## columns from Expanded up; one, in that order, below. It reads the career and only asks the
## office to go somewhere (`navigate`, `open_link`).

## Where a link goes: a destination (&"squad", &"club", &"inbox", …) or &"watch" (the match).
signal navigate(destination: StringName)
## A name pressed: kind &"athlete" or &"club", and its id (§5.2).
signal open_link(kind: StringName, id: String)

## Clubs shown above and below the manager's in the league snippet.
const SNIPPET_REACH := 2

var loop: CareerLoop
var club_id := ""
## The next match in a line (G2's text: "Next: Sunday 5 July 2026 against …").
var next_line: Label
var next_opponent: Button
var next_details: Label
var next_actions: HBoxContainer
var needs_list: VBoxContainer
## The league snippet: four cells a row (rank, club, played, points) after a header row.
var league_rows: GridContainer
var form_label: Label
var availability: VBoxContainer
var money_link: Button
var board_link: Button
var _columns: BoxContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _cards: Dictionary = {}
var _single := false

func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_columns = BoxContainer.new()
	_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns.theme_type_variation = &"HBoxLoose"
	add_child(_columns)
	_left = _column(3.0)
	_right = _column(2.0)
	var next := _card(&"next", tr("Next match"))
	next_opponent = _link_button("", func() -> void: _open_opponent())
	next.add_child(next_opponent)
	next_details = UiKit.label("", &"body", &"text.secondary")
	next_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next.add_child(next_details)
	next_line = UiKit.label("", &"label", &"text.secondary")
	next_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next.add_child(next_line)
	next_actions = HBoxContainer.new()
	next.add_child(next_actions)
	needs_list = VBoxContainer.new()
	_card(&"needs", tr("Needs you")).add_child(needs_list)
	league_rows = GridContainer.new()
	league_rows.columns = 4
	league_rows.theme_type_variation = &"GridLoose"
	_card(&"league", tr("League")).add_child(league_rows)
	var form_card := _card(&"form", tr("Form"))
	form_label = UiKit.label("", &"body")
	form_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form_card.add_child(form_label)
	availability = VBoxContainer.new()
	_card(&"squad", tr("Squad")).add_child(availability)
	var money := _card(&"money", tr("Money and the board"))
	money_link = _link_button("", func() -> void: navigate.emit(&"club"))
	money.add_child(money_link)
	board_link = _link_button("", func() -> void: navigate.emit(&"club"))
	money.add_child(board_link)
	apply_layout(UiLayout.LayoutClass.EXPANDED)

func _column(stretch: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.theme_type_variation = &"VBoxLoose"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = stretch
	_columns.add_child(column)
	return column

func _card(key: StringName, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelCard"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := VBoxContainer.new()
	body.add_child(UiKit.label(title, &"heading"))
	panel.add_child(body)
	_cards[key] = panel
	return body

## Names are links (§5.2): a quiet button, left-aligned, that reads as text.
static func _link_button(text: String, on_press: Callable) -> Button:
	var button := UiButton.quiet(text, on_press)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.clip_text = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button

## Two columns from Expanded up; one below, in §6.3's priority order.
func apply_layout(layout_class: int) -> void:
	_single = layout_class <= UiLayout.LayoutClass.MEDIUM
	_columns.vertical = _single
	var order: Array = [[&"next", &"needs", &"league", &"form", &"squad", &"money"], []] if _single \
		else [[&"next", &"form", &"squad", &"money"], [&"needs", &"league"]]
	for index in range(2):
		var column: VBoxContainer = [_left, _right][index]
		for key in order[index]:
			var card: Control = _cards[key]
			if card.get_parent() != null:
				card.get_parent().remove_child(card)
			column.add_child(card)
	_right.visible = not _single

func show_career(career: CareerLoop, human_club: String) -> void:
	loop = career
	club_id = human_club
	refresh()

func refresh() -> void:
	if loop == null:
		return
	_show_next()
	_show_needs()
	_show_league()
	_show_form()
	_show_squad()
	_show_money()

func _show_next() -> void:
	next_line.text = OfficeAgenda.next_match_text(loop, club_id)
	for child in next_actions.get_children():
		child.queue_free()
	var next := OfficeAgenda.next_match(loop, club_id)
	next_opponent.visible = next.has("opponent")
	if not next.has("opponent"):
		next_details.text = tr("Your club rests in the next league round.") if next.has("rests") else tr("No match scheduled.")
		return
	var opponent := str(next["opponent"])
	next_opponent.text = "%s %s" % ["v" if next["home"] else "at", loop._name(opponent)]
	next_opponent.tooltip_text = tr("Open the club")
	var row := OfficeAgenda.table_row(loop, opponent)
	var form := OfficeAgenda.form(loop, opponent)
	var standing := ("%s in the league" % Fmt.ordinal(int(row["rank"]))) if not row.is_empty() and int(row["played"]) > 0 else "no league games yet"
	next_details.text = "%s · %s · %s\n%s · form %s" % ["Today" if next["waiting"] else Fmt.date_day(int(next["day"])),
		competition_title(loop, str(next["competition"])), "home" if next["home"] else "away", standing, form_text(form)]
	next_actions.add_child(UiButton.secondary(tr("Prepare"), func() -> void: navigate.emit(&"squad")))
	if next["waiting"] and loop.detailed_human_leagues:
		next_actions.add_child(UiButton.quiet(tr("Go to the match"), func() -> void: navigate.emit(&"watch")))
	next_actions.add_child(UiButton.quiet(tr("Opponent plan"), func() -> void: navigate.emit(&"tactics")))

func _open_opponent() -> void:
	var next := OfficeAgenda.next_match(loop, club_id)
	if next.has("opponent"):
		open_link.emit(&"club", str(next["opponent"]))

func _show_needs() -> void:
	_clear(needs_list)
	var items := OfficeAgenda.needs_you(loop, club_id)
	if items.is_empty():
		needs_list.add_child(UiKit.label(tr("Nothing needs you."), &"body", &"text.secondary"))
		return
	for item in items:
		var row := HBoxContainer.new()
		var mark := UiKit.label("!" if item["blocking"] else "•", &"body", &"caution" if item["blocking"] else &"text.secondary")
		mark.tooltip_text = tr("Must be answered before you go on") if item["blocking"] else ""
		row.add_child(mark)
		var destination: StringName = item["destination"]
		var link := _link_button(str(item["text"]), func() -> void: navigate.emit(destination))
		link.tooltip_text = str(item["text"])
		row.add_child(link)
		needs_list.add_child(row)

func _show_league() -> void:
	_clear(league_rows)
	var league := OfficeAgenda.league_id(loop, club_id)
	var table := loop.season.table(league) if league != "" else []
	if table.is_empty():
		league_rows.columns = 1
		league_rows.add_child(UiKit.label(tr("No league table yet."), &"body", &"text.secondary"))
		return
	league_rows.columns = 4
	var at := 0
	for index in range(table.size()):
		if str(table[index]["team"]) == club_id:
			at = index
	var first := clampi(at - SNIPPET_REACH, 0, maxi(table.size() - SNIPPET_REACH * 2 - 1, 0))
	for heading in [["#", "Position"], ["Club", ""], ["P", "Played"], ["Pts", "Match points"]]:
		var label := UiKit.label(heading[0], &"label", &"text.secondary")
		label.tooltip_text = heading[1]
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		league_rows.add_child(label)
	for index in range(first, mini(first + SNIPPET_REACH * 2 + 1, table.size())):
		var row: Dictionary = table[index]
		var team := str(row["team"])
		var tone := &"accent" if team == club_id else &"text.primary"
		league_rows.add_child(UiKit.label(str(int(row["rank"])), &"numeric", tone))
		var name := _link_button(loop._name(team), func() -> void: open_link.emit(&"club", team))
		if team == club_id:
			name.text = "%s (you)" % name.text
		league_rows.add_child(name)
		league_rows.add_child(UiKit.label(str(int(row["played"])), &"numeric", tone))
		league_rows.add_child(UiKit.label(str(int(row["match_points"])), &"numeric", tone))

func _show_form() -> void:
	var form := OfficeAgenda.form(loop, club_id)
	var row := OfficeAgenda.table_row(loop, club_id)
	form_label.text = "League form %s" % form_text(form) if not form.is_empty() else tr("No league results yet.")
	if not row.is_empty() and int(row["played"]) > 0:
		form_label.text += " · %s, %d won, %d lost" % [Fmt.ordinal(int(row["rank"])), int(row["wins"]), int(row["losses"])]

## "W W L W W" (oldest first), or "none yet": letters, so it reads without colour.
static func form_text(form: Array[String]) -> String:
	return " ".join(form) if not form.is_empty() else "none yet"

func _show_squad() -> void:
	_clear(availability)
	var club := loop._club(club_id) if club_id != "" else null
	if club == null:
		availability.add_child(UiKit.label(tr("You have no club."), &"body", &"text.secondary"))
		return
	var out := 0
	var lines: Array = []
	for athlete in club.team.match_players:
		var statuses := StatusBadge.statuses_of(loop, athlete)
		if statuses.is_empty():
			continue
		if statuses.any(func(s: Dictionary) -> bool: return s["kind"] in [&"injured", &"suspended", &"national_duty"]):
			out += 1
		lines.append([athlete, statuses])
	availability.add_child(UiKit.label("%d players, %d available" % [club.team.match_players.size(), club.team.match_players.size() - out], &"body"))
	for line in lines:
		var athlete: AthleteData = line[0]
		var row := HBoxContainer.new()
		var id := athlete.athlete_id
		var name := _link_button("%s %s" % [athlete.first_name, athlete.last_name], func() -> void: open_link.emit(&"athlete", id))
		name.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		row.add_child(name)
		row.add_child(StatusBadge.row(line[1], true))
		availability.add_child(row)

func _show_money() -> void:
	var club := loop._club(club_id) if club_id != "" else null
	money_link.visible = club != null
	board_link.visible = club != null
	if club == null:
		return
	money_link.text = "Balance %s · wage room %s" % [Fmt.money(club.balance), Fmt.money(maxf(Economy.wage_room(club), 0.0))]
	money_link.tooltip_text = tr("The ledger, stadium and sponsor in Club")
	board_link.text = ClubView.board_text(loop, club)
	board_link.tooltip_text = tr("The board in Club")

## A competition's name for people: a league's or cup's own, else an international one's.
static func competition_title(career: CareerLoop, id: String) -> String:
	for league in career.world.leagues:
		if league.id == id:
			return league.format.display_name
	var running: CompetitionProgress = career.season.progress.get(id) if career.season != null else null
	if running != null and running.format != null and running.format.display_name != "":
		return running.format.display_name
	return CompetitionsView.competition_name(id)

static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
