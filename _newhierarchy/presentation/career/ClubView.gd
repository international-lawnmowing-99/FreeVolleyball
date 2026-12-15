class_name ClubView
extends ScrollContainer

## The office's Club destination (U3, docs/ui-design.md §5.1, §6.10's first part): the club's
## money (balance, wages, room, budget), the season's ledger by reason, the stadium and sponsor
## (E3), and the board's goal and confidence with the manager's reputation (E6). These were the
## hub's header lines before U3. Reads only.

var money: Label
var ledger: Label
var board: Label

func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var column := VBoxContainer.new()
	column.theme_type_variation = &"VBoxLoose"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(column)
	money = _section(column, tr("Money"))
	ledger = _section(column, tr("This season, the stadium and the sponsor"))
	board = _section(column, tr("The board"))

static func _section(column: VBoxContainer, title: String) -> Label:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelCard"
	var body := VBoxContainer.new()
	body.add_child(UiKit.label(title, &"heading"))
	var text := UiKit.label("", &"body")
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(text)
	panel.add_child(body)
	column.add_child(panel)
	return text

func show_career(loop: CareerLoop, club: ClubData) -> void:
	if club == null:
		money.text = tr("You have no club.")
		ledger.text = ""
		board.text = ""
		return
	money.text = "Balance %s · wages %s a year (room for %s more) · budget %s a year" % [Fmt.money(club.balance),
		Fmt.money(Economy.wage_bill(club)), Fmt.money(maxf(Economy.wage_room(club), 0.0)), Fmt.money(club.budget)]
	ledger.text = CareerHub.ledger_text(club)
	board.text = board_text(loop, club)

## "Board: finish in the top half · confidence 60 % · your reputation 42" (E6).
static func board_text(loop: CareerLoop, club: ClubData) -> String:
	var expectation: Dictionary = loop.expectations.get(club.id, {})
	var manager := loop.human_manager()
	return "Board: %s · confidence %d %% · your reputation %d" % [str(expectation.get("text", "no goal yet")),
		roundi(float(loop.board_confidence.get(club.id, Board.START_CONFIDENCE)) * 100.0),
		roundi((manager.reputation if manager != null else 0.0) * 100.0)]
