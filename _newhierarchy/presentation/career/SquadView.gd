class_name SquadView
extends VBoxContainer

## The squad screen (G3, first part): the human club's players with age, best role, overall
## and the skills a manager reads, the starting six marked; selecting a player shows their
## profile. Shows only what a manager may know about their own players: hidden traits
## (temperament, potential) stay hidden (seam 5).

const VISIBLE_SKILLS: Array[StringName] = [&"serve", &"reception", &"set", &"spike", &"block"]

var _list: Tree
var _profile: Label
var _team: TeamData
var _day: int = 0
## G5's pre-match lineup: a choice per system slot, sent as a command to `loop`.
var loop: CareerLoop
var club_id: String = ""
var _slot_labels: Array[Label] = []
var _slot_choices: Array[OptionButton] = []

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = Tree.new()
	_list.columns = 10
	_list.hide_root = true
	_list.column_titles_visible = true
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var titles := ["", "Name", "Age", "Role", "Overall", "Serve", "Rec", "Set", "Spike", "Block"]
	for i in range(titles.size()):
		_list.set_column_title(i, titles[i])
		_list.set_column_expand(i, i == 1)
		_list.set_column_custom_minimum_width(i, [28, 260, 50, 170, 80, 60, 60, 60, 60, 60][i])
	_list.item_selected.connect(_on_selected)
	add_child(_list)
	var lineup_row := HBoxContainer.new()
	lineup_row.add_theme_constant_override("separation", 10)
	add_child(lineup_row)
	for slot in range(6):
		var box := VBoxContainer.new()
		var role := Label.new()
		box.add_child(role)
		var choice := OptionButton.new()
		choice.custom_minimum_size = Vector2(190, 0)
		box.add_child(choice)
		lineup_row.add_child(box)
		_slot_labels.append(role)
		_slot_choices.append(choice)
	var set_lineup := Button.new()
	set_lineup.text = "Set starting six"
	set_lineup.pressed.connect(send_lineup)
	lineup_row.add_child(set_lineup)
	_profile = Label.new()
	_profile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_profile.custom_minimum_size = Vector2(0, 70)
	add_child(_profile)

func show_team(team: TeamData, day: int) -> void:
	_team = team
	_day = day
	_list.clear()
	var root := _list.create_item()
	var players := team.match_players.duplicate()
	players.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
	for athlete in players:
		var row := _list.create_item(root)
		row.set_text(0, "●" if team.court_players.has(athlete) else "")
		row.set_text(1, "%s %s" % [athlete.first_name, athlete.last_name])
		row.set_text(2, str(athlete.age_on(day)))
		row.set_text(3, best_role(athlete))
		row.set_text(4, "%.0f" % athlete.overall())
		for i in range(VISIBLE_SKILLS.size()):
			row.set_text(5 + i, "%.0f" % float(athlete.get(VISIBLE_SKILLS[i])))
		row.set_metadata(0, athlete)
	_profile.text = "%d players; ● marks the starting six. Select a player for their profile." % players.size()
	var system := team.team_strategy.playing_system()
	for slot in range(6):
		_slot_labels[slot].text = system.role_for_slot(slot).display_name
		var choice := _slot_choices[slot]
		choice.clear()
		for athlete in team.match_players:
			choice.add_item("%s %s" % [athlete.first_name.left(1) + ".", athlete.last_name])
			choice.set_item_metadata(choice.item_count - 1, athlete.athlete_id)
		if slot < team.court_players.size():
			choice.select(team.match_players.find(team.court_players[slot]))

## The lineup chosen in the slot boxes, as the career command.
func lineup_command() -> Dictionary:
	var six: Array = []
	for choice in _slot_choices:
		six.append(str(choice.get_item_metadata(choice.selected)) if choice.selected >= 0 else "")
	return {"type": "lineup", "club": club_id, "six": six}

func send_lineup() -> void:
	if loop == null:
		return
	var problem := loop.submit(lineup_command())
	show_team(_team, _day)
	_profile.text = "Starting six set for the next match." if problem == "" else problem

## The built-in court role the athlete fits best, by RoleFit. The libero is left out: its
## demands (passing and defence) suit almost anyone, so it would name most of a squad;
## who is the libero is the team's choice (M6).
static func best_role(athlete: AthleteData) -> String:
	var best := ""
	var best_fit := -INF
	for role in RoleTemplates.all():
		if role.id == RoleTemplates.LIBERO_ID:
			continue
		var fit := RoleFit.fit(athlete, role)
		if fit > best_fit:
			best_fit = fit
			best = role.display_name
	return best

static func profile_text(athlete: AthleteData, day: int) -> String:
	return "%s %s, %d, from %s. %.2f m tall, %.0f cm jump; reaches %.2f m spiking and %.2f m blocking. Speed %.1f, stamina %.0f %%, reads the game %.0f %%. Dump %.0f." % [
		athlete.first_name, athlete.last_name, athlete.age_on(day), athlete.nationality_id, athlete.height,
		athlete.vertical_jump * 100.0, athlete.spike_height, athlete.block_height, athlete.speed, athlete.stamina * 100.0,
		athlete.game_read * 100.0, athlete.dump]

func _on_selected() -> void:
	var item := _list.get_selected()
	if item != null and item.get_metadata(0) is AthleteData:
		_profile.text = profile_text(item.get_metadata(0), _day)
