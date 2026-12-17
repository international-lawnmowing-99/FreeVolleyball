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
## Players shown in the squad strip before "+N" (U10: the starting six and anyone out).
const STRIP_PLAYERS := 7

var loop: CareerLoop
var club_id := ""
## The next match in a line (G2's text: "Next: Sunday 5 July 2026 against …"): the poster's
## summary, read out as its accessible description and shown when there is no match.
var next_line: Label
## U10: the next match as a poster (MatchPoster); its opponent's name is the link to the club,
## its top line the details, its foot the actions.
var poster: MatchPoster
var next_opponent: Button
var next_details: Label
var next_actions: HBoxContainer
var needs_list: VBoxContainer
var needs_count: Label
## The league snippet: a header row, then a row per club (the manager's marked in the club's
## light with a *You* tag, not amber: decision 97).
var league_rows: VBoxContainer
var league_title: Label
## The manager's club's position and points, under its name on the poster.
var form_label: Label
var availability: VBoxContainer
var squad_strip: HBoxContainer
var money_link: FigureLink
var wage_link: FigureLink
var board_link: FigureLink
var _page: VBoxContainer
var _row: BoxContainer
var _strip_row: BoxContainer
var _cards: Dictionary = {}
var _single := false

func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.theme_type_variation = &"VBoxGroups"
	add_child(_page)
	poster = MatchPoster.new()
	poster.name = "NextMatch"
	_page.add_child(poster)
	_cards[&"next"] = poster
	next_opponent = poster.names[1]
	next_opponent.pressed.connect(_open_opponent)
	poster.names[0].pressed.connect(func() -> void: navigate.emit(&"club"))
	poster.names[0].tooltip_text = tr("Your club")
	next_details = poster.details
	next_actions = poster.actions
	form_label = poster.lines[0]
	next_line = UiKit.label("", &"label", &"text.secondary")
	next_line.visible = false
	_page.add_child(next_line)
	_row = BoxContainer.new()
	_row.theme_type_variation = &"HBoxGroups"
	_page.add_child(_row)
	var needs := _card(&"needs", tr("Needs you"))
	needs_count = UiKit.label("", &"label", &"text.secondary", HORIZONTAL_ALIGNMENT_RIGHT)
	needs_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	needs.get_child(0).add_child(needs_count)
	needs_list = VBoxContainer.new()
	needs_list.theme_type_variation = &"VBoxLoose"
	needs.add_child(needs_list)
	var league := _card(&"league", tr("League"))
	league_title = league.get_child(0).get_child(0) as Label
	league_rows = VBoxContainer.new()
	league_rows.theme_type_variation = &"VBoxFlush"
	league.add_child(league_rows)
	for key in [&"needs", &"league"]:
		_row.add_child(_cards[key])
	# The squad and the money in one strip (§6.3): availability, the avatars, three figures.
	var squad := PanelContainer.new()
	squad.theme_type_variation = &"PanelCard"
	_cards[&"squad"] = squad
	_strip_row = BoxContainer.new()
	_strip_row.theme_type_variation = &"HBoxGroups"
	squad.add_child(_strip_row)
	availability = VBoxContainer.new()
	availability.theme_type_variation = &"VBoxTight"
	availability.custom_minimum_size.x = 150
	availability.alignment = BoxContainer.ALIGNMENT_CENTER
	availability.add_child(UiKit.label(tr("Squad"), &"section", &"text.primary"))
	_strip_row.add_child(availability)
	squad_strip = HBoxContainer.new()
	squad_strip.theme_type_variation = &"HBoxLoose"
	squad_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strip_row.add_child(squad_strip)
	var money := HBoxContainer.new()
	money.theme_type_variation = &"HBoxGroups"
	money.alignment = BoxContainer.ALIGNMENT_END
	_strip_row.add_child(money)
	money_link = FigureLink.make(tr("Balance"), func() -> void: navigate.emit(&"club"))
	wage_link = FigureLink.make(tr("Wage room"), func() -> void: navigate.emit(&"club"))
	board_link = FigureLink.make(tr("Board"), func() -> void: navigate.emit(&"club"))
	for link in [money_link, wage_link, board_link]:
		money.add_child(link)
	_page.add_child(_cards[&"squad"])
	visibility_changed.connect(_entered)
	apply_layout(UiLayout.LayoutClass.EXPANDED)

## A card titled `title` in the Section label role (§7.3): returns its body.
func _card(key: StringName, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelCard"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := VBoxContainer.new()
	body.theme_type_variation = &"VBoxLoose"
	var head := HBoxContainer.new()
	head.add_child(UiKit.label(title, &"section", &"text.primary"))
	body.add_child(head)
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

## Side by side from Expanded up; stacked below, in §6.3's priority order (the poster, what
## needs the manager, the league, the squad and money).
func apply_layout(layout_class: int) -> void:
	_single = layout_class <= UiLayout.LayoutClass.MEDIUM
	_row.vertical = _single
	_strip_row.vertical = layout_class == UiLayout.LayoutClass.COMPACT
	poster.set_small(layout_class <= UiLayout.LayoutClass.EXPANDED)

## U10 (§7.9): the cards enter one after another when Home is shown, then hold still.
func _entered() -> void:
	if is_visible_in_tree() and loop != null:
		UiKit.stagger_in([poster, _cards[&"needs"], _cards[&"league"], _cards[&"squad"]])

func show_career(career: CareerLoop, human_club: String) -> void:
	loop = career
	club_id = human_club
	refresh()

func refresh() -> void:
	if loop == null:
		return
	_show_next()
	_show_form()
	_show_needs()
	_show_league()
	_show_squad()
	_show_money()

## The poster: the manager's club on the left in its colours, the opponent on the right in
## theirs (§6.3), the competition and venue across the top.
func _show_next() -> void:
	next_line.text = OfficeAgenda.next_match_text(loop, club_id)
	poster.accessibility_description = next_line.text
	for child in next_actions.get_children():
		child.queue_free()
	var next := OfficeAgenda.next_match(loop, club_id)
	var ours := {"name": loop._name(club_id) if club_id != "" else tr("Out of work"), "colours": UiKit.club_colours(loop._club(club_id) if club_id != "" else null),
		"form": OfficeAgenda.form(loop, club_id)}
	if not next.has("opponent"):
		poster.show_match(ours, {}, "", false, tr("Your club rests in the next league round.") if next.has("rests") else tr("No match scheduled."))
		return
	var opponent := str(next["opponent"])
	var row := OfficeAgenda.table_row(loop, opponent)
	var theirs := {"name": loop._name(opponent), "colours": UiKit.rival_colours(ours["colours"], UiKit.club_colours(loop._club(opponent), true)),
		"form": OfficeAgenda.form(loop, opponent), "line": standing_line(row)}
	var top := "%s · %s · %s" % ["" if next["waiting"] else Fmt.date_day(int(next["day"])),
		competition_title(loop, str(next["competition"])), tr("Home") if next["home"] else tr("Away")]
	poster.show_match(ours, theirs, top.trim_prefix(" · "), bool(next["waiting"]))
	next_opponent.tooltip_text = tr("Open the club")
	next_actions.add_child(UiButton.secondary(tr("Prepare"), func() -> void: navigate.emit(&"squad")))
	if next["waiting"] and loop.detailed_human_leagues:
		next_actions.add_child(UiButton.quiet(tr("Go to the match"), func() -> void: navigate.emit(&"watch")))
	next_actions.add_child(UiButton.quiet(tr("Opponent plan"), func() -> void: navigate.emit(&"tactics")))

## "3rd · 18 pts" from a league row, or "No league games yet".
static func standing_line(row: Dictionary) -> String:
	if row.is_empty() or int(row["played"]) == 0:
		return "No league games yet"
	return "%s · %d pts" % [Fmt.ordinal(int(row["rank"])), int(row["match_points"])]

func _open_opponent() -> void:
	var next := OfficeAgenda.next_match(loop, club_id)
	if next.has("opponent"):
		open_link.emit(&"club", str(next["opponent"]))

func _show_needs() -> void:
	_clear(needs_list)
	var items := OfficeAgenda.needs_you(loop, club_id)
	var blocking := items.filter(func(item: Dictionary) -> bool: return item["blocking"]).size()
	needs_count.text = "" if items.is_empty() else ("%d to answer" % blocking if blocking > 0 else "%d to look at" % items.size())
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

## The league around the club: Pos, Club, P, W, Pts, the club's own row lit in its colours with
## a *You* tag (§6.3, §7.2). Names are links.
func _show_league() -> void:
	_clear(league_rows)
	var league := OfficeAgenda.league_id(loop, club_id)
	var table := loop.season.table(league) if league != "" else []
	if league != "":
		var title := competition_title(loop, league)
		(_cards[&"league"].get_child(0).get_child(0).get_child(0) as Label).text = title if title != "" else tr("League")
	if table.is_empty():
		league_rows.add_child(UiKit.label(tr("No league table yet."), &"body", &"text.secondary"))
		return
	var at := 0
	for index in range(table.size()):
		if str(table[index]["team"]) == club_id:
			at = index
	var first := clampi(at - SNIPPET_REACH, 0, maxi(table.size() - SNIPPET_REACH * 2 - 1, 0))
	league_rows.add_child(_league_row(null, [["Pos", "Position"], ["Club", ""], ["P", "Played"], ["W", "Won"], ["Pts", "Match points"]], true))
	var ours := UiKit.club_colours(loop._club(club_id))
	for index in range(first, mini(first + SNIPPET_REACH * 2 + 1, table.size())):
		var row: Dictionary = table[index]
		var team := str(row["team"])
		var own := team == club_id
		var name := _link_button(loop._name(team), func() -> void: open_link.emit(&"club", team))
		league_rows.add_child(_league_row(ours if own else {}, [[str(int(row["rank"])), ""], name,
			[str(int(row["played"])), ""], [str(int(row["wins"])), ""], [str(int(row["match_points"])), ""]], false))

## One row of the snippet: cells are [text, tooltip] pairs or a control (the club's link).
## `own` (the club's colours) marks the manager's club; a header is in the Label role.
func _league_row(own: Variant, cells: Array, header: bool) -> PanelContainer:
	var panel: PanelContainer
	if own is Dictionary and not (own as Dictionary).is_empty():
		panel = UiKit.styled_panel(UiKit.own_row_box(own))
	else:
		panel = PanelContainer.new()
		panel.theme_type_variation = &"PanelRowHeader" if header else &"PanelRow"
	var line := HBoxContainer.new()
	panel.add_child(line)
	var widths := [36, 0, 32, 32, 40]
	for index in range(cells.size()):
		var cell: Variant = cells[index]
		if cell is Control:
			# The name and, on the club's own row, the You tag right after it; long names are cut.
			var name_cell := HBoxContainer.new()
			name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_cell.clip_contents = true
			var link := cell as Button
			link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			link.clip_text = false
			link.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			name_cell.add_child(link)
			if own is Dictionary and not (own as Dictionary).is_empty():
				name_cell.add_child(UiKit.you_tag(own))
			line.add_child(name_cell)
			continue
		var text := UiKit.label(str(cell[0]), &"label" if header else &"numeric", &"text.secondary" if header or index == 0 else &"",
			HORIZONTAL_ALIGNMENT_LEFT if index <= 1 else HORIZONTAL_ALIGNMENT_RIGHT)
		text.tooltip_text = str(cell[1])
		text.mouse_filter = Control.MOUSE_FILTER_PASS
		text.custom_minimum_size.x = widths[index]
		if index == 1:
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(text)
	return panel

## The manager's club's position and points under its name on the poster.
func _show_form() -> void:
	form_label.text = standing_line(OfficeAgenda.table_row(loop, club_id))

## "W W L W W" (oldest first), or "none yet": letters, so it reads without colour.
static func form_text(form: Array[String]) -> String:
	return " ".join(form) if not form.is_empty() else "none yet"

## The squad strip (§6.3): how many are available, then the starting six and anyone out as
## avatars (U11's portraits replace the placeholders) with their badges, the out greyed, and
## "+N" for the rest; each opens the player.
func _show_squad() -> void:
	while availability.get_child_count() > 1:
		var old := availability.get_child(1)
		availability.remove_child(old)
		old.queue_free()
	_clear(squad_strip)
	var club := loop._club(club_id) if club_id != "" else null
	if club == null:
		availability.add_child(UiKit.label(tr("You have no club."), &"body", &"text.secondary"))
		return
	var colours := UiKit.club_colours(club)
	var out := 0
	var shown: Array = []
	var flagged: Array = []
	for athlete in club.team.match_players:
		var statuses := StatusBadge.statuses_of(loop, athlete)
		var is_out := statuses.any(func(s: Dictionary) -> bool: return s["kind"] in [&"injured", &"suspended", &"national_duty"])
		if is_out:
			out += 1
		if not statuses.is_empty():
			flagged.append([athlete, statuses, is_out])
	for athlete in club.team.court_players:
		if shown.size() < STRIP_PLAYERS - flagged.size() and not flagged.any(func(f: Array) -> bool: return f[0] == athlete):
			shown.append([athlete, [], false])
	shown.append_array(flagged)
	var summary := "%d available" % (club.team.match_players.size() - out)
	if out > 0:
		summary += " · %d out" % out
	availability.add_child(UiKit.label(summary, &"label", &"text.secondary"))
	for entry in shown.slice(0, STRIP_PLAYERS):
		var athlete: AthleteData = entry[0]
		var id := athlete.athlete_id
		var holder := UiButton.quiet("", func() -> void: open_link.emit(&"athlete", id))
		holder.custom_minimum_size = Vector2(AvatarPlaceholder.SIZE, AvatarPlaceholder.SIZE)
		var avatar := AvatarPlaceholder.make(colours, athlete.first_name, athlete.last_name, entry[1], entry[2])
		avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.tooltip_text = avatar.tooltip_text
		holder.accessibility_name = avatar.tooltip_text
		holder.add_child(avatar)
		squad_strip.add_child(holder)
	var rest := club.team.match_players.size() - mini(shown.size(), STRIP_PLAYERS)
	if rest > 0:
		var more := UiButton.secondary("+%d" % rest, func() -> void: navigate.emit(&"squad"))
		more.custom_minimum_size = Vector2(AvatarPlaceholder.SIZE, AvatarPlaceholder.SIZE)
		more.tooltip_text = tr("The whole squad")
		squad_strip.add_child(more)

## Money and the board as three big figures (§6.3), each a link to Club with its full line.
func _show_money() -> void:
	var club := loop._club(club_id) if club_id != "" else null
	for link in [money_link, wage_link, board_link]:
		link.visible = club != null
	if club == null:
		return
	money_link.show_figure(Fmt.money(club.balance), "Balance %s: the ledger, stadium and sponsor in Club" % Fmt.money(club.balance))
	wage_link.show_figure(Fmt.money(maxf(Economy.wage_room(club), 0.0)), "Wage room %s" % Fmt.money(maxf(Economy.wage_room(club), 0.0)))
	var confidence := roundi(float(loop.board_confidence.get(club.id, Board.START_CONFIDENCE)) * 100.0)
	board_link.show_figure(Fmt.percent(confidence / 100.0), ClubView.board_text(loop, club))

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
