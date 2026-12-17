class_name InboxView
extends VBoxContainer

## The office's inbox (U3, docs/ui-design.md §6.4, §9.6): events and decisions. Decisions (bids,
## loan requests and offers, job offers) are pinned at the top until answered or lapsed, with
## their actions inline (Accept, a ConfirmDialog stating the cost; Reject) and their deadline.
## Below, the news: an icon for its kind, a line, the date, unread and needs-you marks; filters
## by kind; an item opens its detail (the whole text, links to the players and clubs it names,
## Archive). Items are archived, never deleted (CareerCommands' archive_news). Everything the
## manager does goes to the career as a command. As the Wide right pane (`pane_mode`) it shows
## the decisions and the latest news, and an item opens in the Inbox destination.

## A command was answered (the office redraws).
signal changed
## A name pressed: kind &"athlete" or &"club", and its id (§5.2).
signal open_link(kind: StringName, id: String)
## In the pane: an item pressed, by its index in the career's inbox.
signal item_opened(index: int)
## A job offer taken: the office moves to the new club (CareerHub.take_job).
signal take_job_requested(club_id: String)

const FILTERS := [["all", "All"], ["decisions", "Decisions"], ["matches", "Matches"], ["squad", "Squad"],
	["transfers", "Transfers"], ["club", "Club"]]
## News kind (CareerLoop._news) -> filter.
const KIND_GROUP := {
	"result": "matches", "champions": "matches", "promotion": "matches", "relegation": "matches",
	"club_competition": "matches", "season_start": "matches",
	"injury": "squad", "squad": "squad", "contracts": "squad", "year_end_stats": "squad", "international": "squad",
	"bid": "transfers", "transfers": "transfers", "transfer_window": "transfers",
	"board": "club", "finance": "club", "offers": "club", "new_job": "club", "sacked": "club", "year_end": "club",
}
## News kind -> icon (Icons.FILES).
const KIND_ICON := {
	"result": &"match", "champions": &"competitions", "promotion": &"competitions", "relegation": &"competitions",
	"club_competition": &"competitions", "season_start": &"competitions", "injury": &"injured", "squad": &"squad",
	"contracts": &"squad", "year_end_stats": &"squad", "international": &"national_duty", "bid": &"transfers",
	"transfers": &"transfers", "transfer_window": &"transfers", "board": &"club", "finance": &"transfer_listed",
	"offers": &"club", "new_job": &"club", "sacked": &"club", "year_end": &"home",
}
## Item data keys that name a player or a club, for the detail's links.
const ATHLETE_KEYS := ["athlete"]
const CLUB_KEYS := ["buyer", "lender", "borrower", "home", "away", "club"]
## News rows built at once; "Show older" adds as many again.
const PAGE := 60
const PANE_ROWS := 12

var loop: CareerLoop
var club_id := ""
var pane_mode := false
## Shared with the office's other inbox view: {"read": {index: true}, "seen_from": first index
## that came in after the career was opened}. Unread is kept for the session only (U3.1).
var state: Dictionary = {"read": {}, "seen_from": 0}
var filter := "all"
var show_archived := false
## The item open in the detail, by inbox index, or -1.
var selected := -1
var decisions: VBoxContainer
var list: VBoxContainer
var detail: VBoxContainer
## Why the last answer was refused, inline (§8.7: errors are never toasts).
var status: Label
var _filters: HBoxContainer
var _body: BoxContainer
var _limit := PAGE
var _archived_toggle: CheckButton

func _init(as_pane: bool = false) -> void:
	pane_mode = as_pane
	theme_type_variation = &"VBoxLoose"
	if pane_mode:
		add_child(UiKit.label(tr("Inbox"), &"title"))
	else:
		var bar := HBoxContainer.new()
		_filters = HBoxContainer.new()
		_filters.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var group := ButtonGroup.new()
		for entry in FILTERS:
			var button := UiButton.make(tr(entry[1]), UiButton.Kind.SECONDARY)
			button.theme_type_variation = &"ButtonSegment"
			button.toggle_mode = true
			button.button_group = group
			button.button_pressed = entry[0] == filter
			button.pressed.connect(set_filter.bind(str(entry[0])))
			button.name = str(entry[0])
			_filters.add_child(button)
		bar.add_child(_filters)
		_archived_toggle = CheckButton.new()
		_archived_toggle.text = tr("Show archived")
		_archived_toggle.toggled.connect(func(on: bool) -> void:
			show_archived = on
			refresh())
		bar.add_child(_archived_toggle)
		add_child(bar)
	status = UiKit.label("", &"body", &"negative")
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.visible = false
	add_child(status)
	_body = BoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.theme_type_variation = &"HBoxLoose"
	add_child(_body)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 3.0
	_body.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	decisions = VBoxContainer.new()
	column.add_child(decisions)
	list = VBoxContainer.new()
	column.add_child(list)
	detail = VBoxContainer.new()
	if not pane_mode:
		var panel := PanelContainer.new()
		panel.theme_type_variation = &"PanelCard"
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_stretch_ratio = 2.0
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_child(detail)
		_body.add_child(panel)

## The detail beside the list from Expanded up, under it below (a full view comes with U6).
func apply_layout(layout_class: int) -> void:
	_body.vertical = pane_mode or layout_class <= UiLayout.LayoutClass.MEDIUM

func show_career(career: CareerLoop, human_club: String) -> void:
	loop = career
	club_id = human_club
	refresh()

func set_filter(kind: String) -> void:
	filter = kind
	_limit = PAGE
	if _filters != null:
		for button in _filters.get_children():
			(button as Button).set_pressed_no_signal(str(button.name) == kind)
	refresh()

func refresh() -> void:
	if loop == null:
		return
	_show_decisions()
	_show_list()
	_show_detail()

## Whether the item at `index` waits for the manager (a bid still open, the latest job offers).
func needs_action(index: int) -> bool:
	var item: Dictionary = loop.inbox[index]
	match str(item["kind"]):
		"bid":
			var id := str((item["data"] as Dictionary).get("id", ""))
			return loop.bids_for(club_id).any(func(bid: Dictionary) -> bool: return str(bid["id"]) == id)
		"offers":
			return not loop.job_offers.is_empty() and index == _last_of_kind("offers")
	return false

func is_unread(index: int) -> bool:
	return index >= int(state["seen_from"]) and not (state["read"] as Dictionary).has(index)

func is_archived(index: int) -> bool:
	return bool(loop.inbox[index].get("archived", false))

func _last_of_kind(kind: String) -> int:
	for index in range(loop.inbox.size() - 1, -1, -1):
		if str(loop.inbox[index]["kind"]) == kind:
			return index
	return -1

## The inbox indices shown under the current filter, newest first.
func shown_indices() -> Array[int]:
	var out: Array[int] = []
	for index in range(loop.inbox.size() - 1, -1, -1):
		if is_archived(index) and not show_archived:
			continue
		var kind := str(loop.inbox[index]["kind"])
		if filter == "decisions" and not needs_action(index):
			continue
		if filter not in ["all", "decisions"] and str(KIND_GROUP.get(kind, "")) != filter:
			continue
		out.append(index)
	return out

func _show_decisions() -> void:
	HomeView._clear(decisions)
	var bids: Array = loop.bids_for(club_id) if club_id != "" else []
	if bids.is_empty() and loop.job_offers.is_empty():
		return
	decisions.add_child(UiKit.label(tr("Decisions"), &"section", &"text.primary"))
	for bid in bids:
		var row := _decision_row(&"transfers", OfficeAgenda.bid_title(loop, bid), "by %s" % Fmt.date_short(int(bid["closes"])))
		_bid_buttons(row, str(bid["id"]))
		decisions.add_child(row)
	for offer in loop.job_offers:
		var target: Dictionary = loop.expectations.get(offer, {})
		var row := _decision_row(&"club", "%s want you as manager" % loop._name(str(offer)), str(target.get("text", "")))
		var take := UiButton.secondary(tr("Take the job"), confirm_take_job.bind(str(offer)))
		row.add_child(take)
		decisions.add_child(row)

func _decision_row(icon_name: StringName, title: String, note: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var icon := TextureRect.new()
	icon.texture = Icons.icon(icon_name)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(icon)
	var text := UiKit.label(title, &"body")
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.custom_minimum_size.x = 120
	row.add_child(text)
	if note != "":
		row.add_child(UiKit.label(note, &"caption"))
	return row

func _bid_buttons(row: Container, bid_id: String) -> void:
	row.add_child(UiButton.secondary(tr("Accept"), confirm_accept.bind(bid_id)))
	row.add_child(UiButton.quiet(tr("Reject"), answer_bid.bind(bid_id, "reject_bid")))

func _show_list() -> void:
	HomeView._clear(list)
	var indices := shown_indices()
	if not pane_mode:
		list.add_child(UiKit.label(tr("News"), &"section", &"text.primary"))
	if indices.is_empty():
		list.add_child(EmptyState.make(tr("Nothing here yet.") if filter == "all" else tr("Nothing of this kind.")))
		return
	var limit := PANE_ROWS if pane_mode else _limit
	for index in indices.slice(0, limit):
		list.add_child(_row(index))
	if indices.size() > limit:
		if pane_mode:
			list.add_child(UiButton.quiet(tr("All the news"), func() -> void: item_opened.emit(-1)))
		else:
			list.add_child(UiButton.quiet(tr("Show older"), func() -> void:
				_limit += PAGE
				refresh()))

func _row(index: int) -> HBoxContainer:
	var item: Dictionary = loop.inbox[index]
	var row := HBoxContainer.new()
	row.name = "item_%d" % index
	var unread := UiKit.label("●" if is_unread(index) else " ", &"caption", &"accent")
	unread.tooltip_text = tr("Unread") if is_unread(index) else ""
	unread.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(unread)
	var open := UiButton.quiet(str(item["text"]), select_item.bind(index))
	open.icon = Icons.icon(KIND_ICON.get(str(item["kind"]), &"inbox"))
	open.alignment = HORIZONTAL_ALIGNMENT_LEFT
	open.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	open.clip_text = true
	open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open.toggle_mode = true
	open.set_pressed_no_signal(index == selected and not pane_mode)
	open.tooltip_text = str(item["text"])
	open.accessibility_name = "%s%s: %s" % ["Unread, " if is_unread(index) else "", Fmt.date_short(int(item["day"])), str(item["text"])]
	row.add_child(open)
	if needs_action(index):
		row.add_child(UiKit.label(tr("Needs you"), &"caption", &"caution"))
	elif is_archived(index):
		row.add_child(UiKit.label(tr("Archived"), &"caption"))
	row.add_child(UiKit.label(Fmt.date_short(_shown_day(item)), &"caption"))
	return row

## The day the news is from.
static func _shown_day(item: Dictionary) -> int:
	return int(item["day"])

## Opens the item at `index` in the detail (or, in the pane, asks the office to) and marks it read.
func select_item(index: int) -> void:
	(state["read"] as Dictionary)[index] = true
	if pane_mode:
		item_opened.emit(index)
		return
	selected = index
	status.visible = false
	refresh()

func _show_detail() -> void:
	if pane_mode:
		return
	HomeView._clear(detail)
	if selected < 0 or selected >= loop.inbox.size():
		detail.add_child(EmptyState.make(tr("Choose a message to read it.")))
		return
	var item: Dictionary = loop.inbox[selected]
	var data: Dictionary = item.get("data", {})
	detail.add_child(UiKit.label("%s · %s" % [str(item["kind"]).capitalize(), Fmt.date_long(_shown_day(item))], &"heading"))
	var text := UiKit.label(str(item["text"]), &"body")
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(text)
	if needs_action(selected):
		var actions := HBoxContainer.new()
		if str(item["kind"]) == "bid":
			_bid_buttons(actions, str(data.get("id", "")))
		else:
			for offer in loop.job_offers:
				actions.add_child(UiButton.secondary("Take %s" % loop._name(str(offer)), confirm_take_job.bind(str(offer))))
		detail.add_child(actions)
	var links := HFlowContainer.new()
	for key in ATHLETE_KEYS:
		var athlete := loop.find_athlete(str(data.get(key, ""))) if data.has(key) else null
		if athlete != null:
			var id := athlete.athlete_id
			links.add_child(HomeView._link_button("%s %s" % [athlete.first_name, athlete.last_name], func() -> void: open_link.emit(&"athlete", id)))
	var named := {}
	for key in CLUB_KEYS:
		var id := str(data.get(key, ""))
		if id != "" and not named.has(id) and loop._club(id) != null:
			named[id] = true
			links.add_child(HomeView._link_button(loop._name(id), func() -> void: open_link.emit(&"club", id)))
	for link in links.get_children():
		(link as Button).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if links.get_child_count() > 0:
		detail.add_child(links)
	var archived := is_archived(selected)
	detail.add_child(UiButton.quiet(tr("Restore") if archived else tr("Archive"), archive.bind(selected, not archived)))

## Files the item at `index` away (or brings it back), as a career command.
func archive(index: int, on: bool = true) -> String:
	var problem := loop.submit(CareerCommands.archive_news(index, on))
	_show_problem(problem)
	if problem == "":
		changed.emit()
	return problem

## Accept goes through a confirmation stating its cost (principle 8); returns the dialog.
func confirm_accept(bid_id: String) -> ConfirmDialog:
	var bid := _bid(bid_id)
	if bid.is_empty():
		_show_problem("no such bid (it may have lapsed)")
		return null
	var verb := "Accept"
	return ConfirmDialog.ask(_host(), OfficeAgenda.bid_title(loop, bid), OfficeAgenda.accept_cost(loop, bid), verb,
		answer_bid.bind(bid_id, "accept_bid"), false)

## Answers a bid ("accept_bid" or "reject_bid") through the career; returns "" or why not.
func answer_bid(bid_id: String, kind: String) -> String:
	var problem := loop.submit({"type": kind, "bid": bid_id})
	_show_problem(problem)
	if problem == "":
		if is_inside_tree():
			Toast.show_in(_host(), tr("Accepted.") if kind == "accept_bid" else tr("Rejected."))
		changed.emit()
	return problem

func confirm_take_job(offer: String) -> ConfirmDialog:
	var target: Dictionary = loop.expectations.get(offer, {})
	var leaving := "" if club_id == "" else "You leave %s. " % loop._name(club_id)
	return ConfirmDialog.ask(_host(), "Take the job at %s" % loop._name(offer),
		"%sThe board's goal: %s." % [leaving, str(target.get("text", "not set yet"))], tr("Take the job"),
		func() -> void: take_job_requested.emit(offer), false)

func _bid(bid_id: String) -> Dictionary:
	for bid in loop.pending_bids:
		if str(bid["id"]) == bid_id:
			return bid
	return {}

func _show_problem(problem: String) -> void:
	status.text = problem
	status.visible = problem != ""

## Where dialogs and toasts go: the office (the top control this view is in).
func _host() -> Control:
	var node: Node = self
	while node.get_parent() is Control:
		node = node.get_parent()
	return node as Control
