class_name TransfersView
extends VBoxContainer

## Signing players (E2, first version): search the world's free agents or other clubs'
## players by role, overall and wage, see each one's age, nation, club, wage demand and
## transfer value, and sign a free agent or bid for a player. Everything goes to the career
## loop as a command; Economy's rules decide (AGENTS.md rule 5). Shows the club's balance,
## wage bill and room, and how full the squad is.
##
## G3: a player's ratings show only when the career says the manager may see them
## (`CareerLoop.athlete_view`): otherwise the list shows public facts (height, spike and
## block reach, contract) and how many of their matches the club's staff have watched, and
## selecting them shows the scouts' counts. The overall filter needs the all-visible
## option, and the list is sorted by transfer value instead of overall. "Scout" sends the
## scouts to follow the selected player's club.
##
## E2 (decision 60): AI clubs' bids for the club's players are listed at the top, each with
## Accept and Reject, which go to the career as accept_bid and reject_bid commands.
##
## E2 loans (decision 61): AI clubs' requests to borrow the club's players are listed with the
## bids. "Your squad" lists the club's own players to loan out; a player at another club can
## be borrowed. An option to buy (0 for none) sweetens either. The loans in force are listed
## at the top, a loaned-in player with an option with a button to take it up.

const RESULTS_SHOWN := 150

var loop: CareerLoop
var club_id: String = ""
var _scope: OptionButton
var _role: OptionButton
var _min_overall: SpinBox
var _max_wage: SpinBox
var _money: Label
var _list: Tree
var _wage: SpinBox
var _fee: SpinBox
var _seasons: OptionButton
var _act: Button
var _status: Label
var selected: AthleteData
var _scouts: Label
var _scout: Button
var _all_visible: CheckBox
var _bids: VBoxContainer
var _loans: VBoxContainer
var _option: SpinBox
var _loan_fee: SpinBox
var _loan: Button

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_money = Label.new()
	add_child(_money)
	_bids = VBoxContainer.new()
	add_child(_bids)
	_loans = VBoxContainer.new()
	add_child(_loans)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 10)
	add_child(filters)
	_scope = OptionButton.new()
	_scope.add_item("Free agents")
	_scope.add_item("Players at other clubs")
	_scope.add_item("Your squad")
	filters.add_child(_scope)
	filters.add_child(_text("Role"))
	_role = OptionButton.new()
	_role.add_item("Any")
	for role in RoleTemplates.all():
		if role.display_name != "":
			_role.add_item(role.display_name)
	filters.add_child(_role)
	filters.add_child(_text("Overall at least"))
	_min_overall = _spin(0, 100, 30, 1)
	filters.add_child(_min_overall)
	filters.add_child(_text("Wage at most"))
	_max_wage = _spin(0, 5000000, 200000, 5000)
	filters.add_child(_max_wage)
	var search := Button.new()
	search.text = "Search"
	search.pressed.connect(refresh)
	filters.add_child(search)
	_list = Tree.new()
	_list.columns = 13
	_list.hide_root = true
	_list.column_titles_visible = true
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var titles := ["Name", "Age", "Nation", "Club", "Role", "Height", "Spike", "Block", "Overall", "Watched", "Wants", "Value", "Until"]
	for i in range(titles.size()):
		_list.set_column_title(i, titles[i])
		_list.set_column_expand(i, i == 0 or i == 3)
		_list.set_column_custom_minimum_width(i, [220, 50, 70, 200, 170, 70, 70, 70, 70, 80, 90, 90, 80][i])
	_list.item_selected.connect(_on_selected)
	add_child(_list)
	var scouting := HBoxContainer.new()
	scouting.add_theme_constant_override("separation", 10)
	add_child(scouting)
	_scouts = _text("")
	scouting.add_child(_scouts)
	_scout = Button.new()
	_scout.text = "Scout their club"
	_scout.disabled = true
	_scout.tooltip_text = "Your scouts watch every match of the selected player's club and count every touch"
	_scout.pressed.connect(toggle_scouting)
	scouting.add_child(_scout)
	_all_visible = CheckBox.new()
	_all_visible.text = "Show every player's ratings"
	_all_visible.toggled.connect(set_all_visible)
	scouting.add_child(_all_visible)
	var offer := HBoxContainer.new()
	offer.add_theme_constant_override("separation", 10)
	add_child(offer)
	offer.add_child(_text("Wage a year"))
	_wage = _spin(0, 5000000, 0, 1000)
	offer.add_child(_wage)
	offer.add_child(_text("Fee"))
	_fee = _spin(0, 50000000, 0, 1000)
	offer.add_child(_fee)
	_seasons = OptionButton.new()
	for seasons in [1, 2, 3]:
		_seasons.add_item("%d season%s" % [seasons, "" if seasons == 1 else "s"], seasons)
	_seasons.select(1)
	offer.add_child(_seasons)
	_act = Button.new()
	_act.text = "Make the offer"
	_act.disabled = true
	_act.pressed.connect(make_offer)
	offer.add_child(_act)
	offer.add_child(VSeparator.new())
	offer.add_child(_text("Loan fee"))
	_loan_fee = _spin(0, 50000000, 0, 1000)
	offer.add_child(_loan_fee)
	offer.add_child(_text("Option to buy"))
	_option = _spin(0, 50000000, 0, 1000)
	_option.tooltip_text = "0 for none. An option to buy makes a loan more attractive: a borrower pays more for it, and a club lends a player it otherwise wouldn't"
	_option.value_changed.connect(func(_v: float) -> void: _suggest_loan_fee())
	offer.add_child(_option)
	_loan = Button.new()
	_loan.text = "Loan"
	_loan.disabled = true
	_loan.pressed.connect(make_loan)
	offer.add_child(_loan)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)

func show_career(career: CareerLoop, human_club: String) -> void:
	loop = career
	club_id = human_club
	refresh()

## The players matching the filters, best first.
func search() -> Array:
	if loop == null:
		return []
	var club := _club()
	var pool: Array = []
	if _scope.selected == 0:
		pool = loop.world.free_agent_players.duplicate()
	elif _scope.selected == 2:
		pool = club.team.match_players.duplicate()
	else:
		for other in loop.world.clubs:
			if other != club:
				pool.append_array(other.team.match_players)
	var role := "" if _role.selected <= 0 else _role.get_item_text(_role.selected)
	var year := loop.season_year
	var visible := loop.scouting.ratings_visible
	var found := pool.filter(func(a: AthleteData) -> bool:
		return (not visible or a.overall() >= _min_overall.value) and Economy.wage_demand(a, year) <= _max_wage.value \
			and (role == "" or SquadView.best_role(a) == role))
	if visible:
		found.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
	else:
		# Ratings are unknown: by what the market says they're worth.
		found.sort_custom(func(a: AthleteData, b: AthleteData) -> bool:
			return Economy.value(a, year) > Economy.value(b, year) or (Economy.value(a, year) == Economy.value(b, year) and a.athlete_id < b.athlete_id))
	return found.slice(0, RESULTS_SHOWN)

func refresh() -> void:
	if loop == null:
		return
	var club := _club()
	var squad_size: int = loop.world.generation_settings.squad_size if loop.world.generation_settings != null else 14
	var away := Loans.loans_of(loop.world, club_id, true).size()
	_money.text = "Balance %s   |   wages %s a year of %s allowed (%s room)   |   squad %d of %d" % [
		Economy.money(club.balance), Economy.money(Economy.wage_bill(club)), Economy.money(club.budget * Economy.WAGE_SHARE),
		Economy.money(maxf(Economy.wage_room(club), 0.0)), Loans.squad_places(loop.world, club), squad_size] \
		+ (" (%d out on loan)" % away if away > 0 else "") + "\n" + loop.transfer_window_text(club_id)
	_refresh_bids()
	_refresh_loans()
	_list.clear()
	var root := _list.create_item()
	var year := loop.season_year
	for athlete in search():
		var row := _list.create_item(root)
		var current := Economy.club_of(loop.world, athlete)
		row.set_text(0, "%s %s" % [athlete.first_name, athlete.last_name])
		row.set_text(1, str(athlete.age_on(loop.current_day())))
		row.set_text(2, athlete.nationality_id)
		var loan := Loans.loan_of(loop.world, athlete.athlete_id)
		row.set_text(3, (current.name if current != null else "free agent") if loan.is_empty() \
			else "%s (on loan from %s)" % [current.name, loop._name(str(loan["parent"]))])
		row.set_text(4, SquadView.best_role(athlete))
		var view := loop.athlete_view(athlete, club_id)
		row.set_text(5, "%.2f" % view["height"])
		row.set_text(6, "%.2f" % view["spike_reach"])
		row.set_text(7, "%.2f" % view["block_reach"])
		row.set_text(8, "%.0f" % view["ratings"]["overall"] if view.has("ratings") else "?")
		row.set_text(9, str(view["scouted"].get("matches", 0)))
		row.set_text(10, Economy.money(Economy.wage_demand(athlete, year)))
		row.set_text(11, Economy.money(asking_fee(athlete)))
		row.set_text(12, SquadView.season_label(athlete.contract_until))
		row.set_metadata(0, athlete)
	_refresh_scouting()

## The bids for the club's players, each a line with Accept and Reject.
func _refresh_bids() -> void:
	for child in _bids.get_children():
		_bids.remove_child(child)
		child.queue_free()
	var bids := loop.bids_for(club_id)
	if bids.is_empty():
		return
	var title := Label.new()
	title.text = "Bids, loan requests and loan offers"
	_bids.add_child(title)
	for bid in bids:
		var row := HBoxContainer.new()
		var athlete := loop.find_athlete(str(bid["athlete"]))
		var buyer := ""
		for club in loop.world.clubs:
			if club.id == str(bid["buyer"]):
				buyer = club.name
		var line := Label.new()
		var who := "%s %s" % [athlete.first_name if athlete != null else "?", athlete.last_name if athlete != null else str(bid["athlete"])]
		if str(bid.get("kind", "transfer")) == "loan_offer":
			line.text = "%s: offer you %s on loan for the season, fee %s%s (you pay the wage, %s), until %s" % [buyer, who,
				Economy.money(float(bid["fee"])), Loans.option_text(float(bid.get("option", 0.0))), Economy.money(float(bid["wage"])),
				GameDate.describe(int(bid["closes"]))]
		elif str(bid.get("kind", "transfer")) == "loan":
			line.text = "%s: to borrow %s for the season, fee %s%s (they pay the wage), until %s" % [buyer, who,
				Economy.money(float(bid["fee"])), Loans.option_text(float(bid.get("option", 0.0))), GameDate.describe(int(bid["closes"]))]
		else:
			line.text = "%s: %s for %s (wage %s), until %s" % [buyer, Economy.money(float(bid["fee"])), who,
				Economy.money(float(bid["wage"])), GameDate.describe(int(bid["closes"]))]
		row.add_child(line)
		for answer in [["Accept", "accept_bid"], ["Reject", "reject_bid"]]:
			var button := Button.new()
			button.text = answer[0]
			button.pressed.connect(answer_bid.bind(str(bid["id"]), answer[1]))
			row.add_child(button)
		_bids.add_child(row)

## Answers a bid ("accept_bid" or "reject_bid") through the career; returns "" or why not.
func answer_bid(bid_id: String, kind: String) -> String:
	var problem := loop.submit({"type": kind, "bid": bid_id})
	_status.text = problem if problem != "" else ("Done." if kind == "accept_bid" else "Rejected.")
	refresh()
	return problem

## What the player's club asks (twice their value for one of its best six); 0 for a free agent.
func asking_fee(athlete: AthleteData) -> float:
	var current := Economy.club_of(loop.world, athlete)
	if current == null:
		return 0.0
	return Economy.value(athlete, loop.season_year) * (2.0 if Economy.is_core(current, athlete) else 1.0)

func _on_selected() -> void:
	var item := _list.get_selected()
	if item == null:
		return
	select(item.get_metadata(0))

## Picks a player and fills in an offer they and their club would accept.
func select(athlete: AthleteData) -> void:
	selected = athlete
	_wage.value = Economy.wage_demand(athlete, loop.season_year)
	_fee.value = asking_fee(athlete)
	var free := Economy.club_of(loop.world, athlete) == null
	var own := _club().team.match_players.has(athlete)
	_fee.editable = not free
	_act.disabled = own
	_act.text = "Sign" if free else "Bid"
	_loan.disabled = free or Loans.on_loan(loop.world, athlete)
	_loan.text = "Loan out" if own else "Borrow"
	_option.value = 0.0
	_suggest_loan_fee()
	if own:
		_status.text = "%s: loan them out for the season (the borrower pays the wage and the fee), with an option to buy if you like.\n%s" % [
			athlete.last_name, scouting_text(loop.athlete_view(athlete, club_id))]
		_refresh_scouting()
		return
	_status.text = "%s: %s wants %s a year%s.\n%s" % [athlete.last_name, SquadView.best_role(athlete),
		Economy.money(_wage.value), "" if free else ", and the club asks %s" % Economy.money(_fee.value),
		scouting_text(loop.athlete_view(athlete, club_id))]
	_refresh_scouting()

## Sends the offer as a career command and shows the answer.
func make_offer() -> String:
	if loop == null or selected == null:
		return "nobody selected"
	var free := Economy.club_of(loop.world, selected) == null
	var command := {"type": "sign" if free else "buy", "club": club_id, "athlete": selected.athlete_id,
		"wage": _wage.value, "seasons": _seasons.get_selected_id(), "fee": _fee.value}
	var problem := loop.submit(command)
	var name := "%s %s" % [selected.first_name, selected.last_name]
	_status.text = ("%s joins you." % name) if problem == "" else problem
	if problem == "":
		selected = null
		_act.disabled = true
	refresh()
	return problem

## Sends the selected player out on loan, or borrows them, as a career command.
func make_loan() -> String:
	if loop == null or selected == null:
		return "nobody selected"
	var own := _club().team.match_players.has(selected)
	var command := {"type": "loan_out" if own else "loan_in", "club": club_id, "athlete": selected.athlete_id,
		"fee": _loan_fee.value, "option": _option.value}
	var problem := loop.submit(command)
	var current := Economy.club_of(loop.world, selected)
	_status.text = problem if problem != "" else ("%s goes on loan to %s." % [selected.last_name, current.name] if own
		else "%s joins you on loan." % selected.last_name)
	if problem == "":
		selected = null
		_act.disabled = true
		_loan.disabled = true
	refresh()
	return problem

## The loan fee that goes with the option to buy (more with one).
func _suggest_loan_fee() -> void:
	if loop == null or selected == null or Economy.club_of(loop.world, selected) == null:
		return
	var current := Economy.club_of(loop.world, selected)
	var fee := Loans.fee_for(selected, loop.season_year, _option.value > 0.0)
	# Borrowing with a fair option, the parent asks less.
	if current.id != club_id and Loans.fair_option(current, selected, _option.value, loop.season_year):
		fee = Loans.fee_for(selected, loop.season_year) * Loans.OPTION_FEE_DISCOUNT
	_loan_fee.value = fee

## The club's loans in force, out and in; a loaned-in player with an option can be bought.
func _refresh_loans() -> void:
	for child in _loans.get_children():
		_loans.remove_child(child)
		child.queue_free()
	var out := Loans.loans_of(loop.world, club_id, true)
	var into := Loans.loans_of(loop.world, club_id, false)
	if out.is_empty() and into.is_empty():
		return
	var title := Label.new()
	title.text = "Loans until the season's end"
	_loans.add_child(title)
	for loan in out + into:
		var athlete := _loan_athlete(loan)
		var row := HBoxContainer.new()
		var line := Label.new()
		var who := "%s %s" % [athlete.first_name, athlete.last_name] if athlete != null else str(loan["athlete"])
		var away := str(loan["parent"]) == club_id
		line.text = ("%s: at %s" if away else "%s: from %s") % [who, loop._name(str(loan["borrower" if away else "parent"]))] \
			+ Loans.option_text(float(loan["option"]))
		row.add_child(line)
		if not away and float(loan["option"]) > 0.0:
			var buy := Button.new()
			buy.text = "Buy for %s" % Economy.money(float(loan["option"]))
			buy.pressed.connect(exercise_option.bind(str(loan["athlete"])))
			row.add_child(buy)
		_loans.add_child(row)

## Takes up the option to buy a loaned-in player; returns "" or why not.
func exercise_option(athlete_id: String) -> String:
	var problem := loop.submit({"type": "exercise_option", "club": club_id, "athlete": athlete_id})
	_status.text = problem if problem != "" else "Bought: the player is yours."
	refresh()
	return problem

func _loan_athlete(loan: Dictionary) -> AthleteData:
	return loop.find_athlete(str(loan["athlete"]))

## What the manager knows of a player beyond the list: physical data, the scouts' counts
## and, when visible, the ratings.
static func scouting_text(view: Dictionary) -> String:
	var text := "%.2f m tall, spike reach %.2f m, block reach %.2f m. %s" % [view["height"], view["spike_reach"],
		view["block_reach"], Scouting.summary(view["scouted"])]
	if view.has("ratings"):
		var r: Dictionary = view["ratings"]
		text += " Ratings: serve %.0f, reception %.0f, set %.0f, spike %.0f, block %.0f." % [r["serve"], r["reception"], r["set"], r["spike"], r["block"]]
	return text

## The scouts' clubs, and the Scout button for the selected player's club.
func _refresh_scouting() -> void:
	var names: Array = loop.scouting.assignments.map(func(id: String) -> String: return loop._name(id))
	_scouts.text = "Scouts (%d of %d): %s" % [names.size(), Scouting.SCOUTS, "none" if names.is_empty() else ", ".join(names)]
	_all_visible.set_block_signals(true)
	_all_visible.button_pressed = loop.scouting.ratings_visible
	_all_visible.set_block_signals(false)
	_min_overall.editable = loop.scouting.ratings_visible
	_min_overall.tooltip_text = "" if loop.scouting.ratings_visible else "Ratings are unknown until you show every player's ratings"
	var target := Economy.club_of(loop.world, selected) if selected != null else null
	_scout.disabled = target == null or target.id == club_id
	if target != null:
		_scout.text = ("Stop scouting %s" if loop.scouting.assignments.has(target.id) else "Scout %s") % target.name

## Sends the scouts to the selected player's club, or calls them back.
func toggle_scouting() -> String:
	var target := Economy.club_of(loop.world, selected) if selected != null else null
	if target == null:
		return "no club to scout"
	var on := not loop.scouting.assignments.has(target.id)
	var problem := loop.submit({"type": "scout", "club": club_id, "target": target.id, "on": on})
	_status.text = problem if problem != "" else ("Your scouts will watch %s's matches." % target.name if on else "Your scouts stop following %s." % target.name)
	_refresh_scouting()
	return problem

func set_all_visible(on: bool) -> void:
	loop.submit({"type": "ratings_visible", "on": on})
	refresh()

func _club() -> ClubData:
	for club in loop.world.clubs:
		if club.id == club_id:
			return club
	return null

static func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label

static func _spin(low: float, high: float, value: float, step: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.step = step
	spin.value = value
	spin.custom_minimum_size = Vector2(120, 0)
	return spin
