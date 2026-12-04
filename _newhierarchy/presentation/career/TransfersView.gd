class_name TransfersView
extends VBoxContainer

## Signing players (E2, first version): search the world's free agents or other clubs'
## players by role, overall and wage, see each one's age, nation, club, wage demand and
## transfer value, and sign a free agent or bid for a player. Everything goes to the career
## loop as a command; Economy's rules decide (AGENTS.md rule 5). Shows the club's balance,
## wage bill and room, and how full the squad is.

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

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_money = Label.new()
	add_child(_money)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 10)
	add_child(filters)
	_scope = OptionButton.new()
	_scope.add_item("Free agents")
	_scope.add_item("Players at other clubs")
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
	_list.columns = 9
	_list.hide_root = true
	_list.column_titles_visible = true
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var titles := ["Name", "Age", "Nation", "Club", "Role", "Overall", "Wants", "Value", "Until"]
	for i in range(titles.size()):
		_list.set_column_title(i, titles[i])
		_list.set_column_expand(i, i == 0 or i == 3)
		_list.set_column_custom_minimum_width(i, [220, 50, 70, 200, 170, 70, 90, 90, 80][i])
	_list.item_selected.connect(_on_selected)
	add_child(_list)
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
	else:
		for other in loop.world.clubs:
			if other != club:
				pool.append_array(other.team.match_players)
	var role := "" if _role.selected <= 0 else _role.get_item_text(_role.selected)
	var year := loop.season_year
	var found := pool.filter(func(a: AthleteData) -> bool:
		return a.overall() >= _min_overall.value and Economy.wage_demand(a, year) <= _max_wage.value \
			and (role == "" or SquadView.best_role(a) == role))
	found.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
	return found.slice(0, RESULTS_SHOWN)

func refresh() -> void:
	if loop == null:
		return
	var club := _club()
	var squad_size: int = loop.world.generation_settings.squad_size if loop.world.generation_settings != null else 14
	_money.text = "Balance %s   |   wages %s a year of %s allowed (%s room)   |   squad %d of %d" % [
		Economy.money(club.balance), Economy.money(Economy.wage_bill(club)), Economy.money(club.budget * Economy.WAGE_SHARE),
		Economy.money(maxf(Economy.wage_room(club), 0.0)), club.team.match_players.size(), squad_size] \
		+ "\n" + loop.transfer_window_text(club_id)
	_list.clear()
	var root := _list.create_item()
	var year := loop.season_year
	for athlete in search():
		var row := _list.create_item(root)
		var current := Economy.club_of(loop.world, athlete)
		row.set_text(0, "%s %s" % [athlete.first_name, athlete.last_name])
		row.set_text(1, str(athlete.age_on(loop.current_day())))
		row.set_text(2, athlete.nationality_id)
		row.set_text(3, current.name if current != null else "free agent")
		row.set_text(4, SquadView.best_role(athlete))
		row.set_text(5, "%.0f" % athlete.overall())
		row.set_text(6, Economy.money(Economy.wage_demand(athlete, year)))
		row.set_text(7, Economy.money(asking_fee(athlete)))
		row.set_text(8, SquadView.season_label(athlete.contract_until))
		row.set_metadata(0, athlete)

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
	_fee.editable = not free
	_act.disabled = false
	_act.text = "Sign" if free else "Bid"
	_status.text = "%s: %s wants %s a year%s." % [athlete.last_name, SquadView.best_role(athlete),
		Economy.money(_wage.value), "" if free else ", and the club asks %s" % Economy.money(_fee.value)]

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
