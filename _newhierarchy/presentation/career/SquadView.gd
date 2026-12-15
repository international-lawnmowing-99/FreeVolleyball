class_name SquadView
extends VBoxContainer

## The squad screen (G3, first part): the human club's players with age, best role, overall
## and the skills a manager reads, the starting six marked; selecting a player shows their
## profile. Shows only what a manager may know about their own players: hidden traits
## (temperament, potential) stay hidden (seam 5). Each player's contract (E1) shows too,
## with Renew (at their wage demand, for the seasons chosen) and Release. A suspended player
## (P6.1) is marked ⊘ with the matches he still misses and why (P6.2). A3: every player's
## brittleness shows (with what it is now, when tiredness raises it), and an injured player
## is marked ✚ with his injury and the day he is back. The hidden ageing rate never shows.

const VISIBLE_SKILLS: Array[StringName] = [&"serve", &"reception", &"set", &"spike", &"block"]
## P6.2: a suspended player's mark in the list (beside ● for the six and ✈ for national
## duty) and the colour of his row.
const SUSPENDED_MARK := "⊘"
const SUSPENDED_COLOUR := Color(0.95, 0.45, 0.4)
## A3: an injured player's mark and the colour of his row.
const INJURED_MARK := "✚"
const INJURED_COLOUR := Color(0.95, 0.7, 0.35)
## A3.1: a niggle he can play on with.
const NIGGLE_MARK := "◐"
const NIGGLE_COLOUR := Color(0.9, 0.85, 0.45)

var _list: Tree
var _profile: Label
var _team: TeamData
var _day: int = 0
## G5's pre-match lineup: a choice per system slot, sent as a command to `loop`.
var loop: CareerLoop
var club_id: String = ""
var _slot_labels: Array[Label] = []
var _slot_choices: Array[OptionButton] = []
var _server_choice: OptionButton
var _libero_choice: OptionButton
## G4: the system for the next match only ("" plays the manager's usual one).
var _system_choice: OptionButton
var _renew_seasons: OptionButton
var _renew: Button
var _release: Button
## The player selected in the list.
var selected: AthleteData

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = Tree.new()
	_list.columns = 13
	_list.hide_root = true
	_list.column_titles_visible = true
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var titles := ["", "Name", "Age", "Role", "Overall", "Serve", "Rec", "Set", "Spike", "Block", "Brittle", "Wage", "Until"]
	for i in range(titles.size()):
		_list.set_column_title(i, titles[i])
		_list.set_column_expand(i, i == 1)
		_list.set_column_custom_minimum_width(i, [34, 220, 50, 170, 70, 55, 55, 55, 55, 55, 75, 80, 80][i])
	_list.item_selected.connect(_on_selected)
	add_child(_list)
	# U0: the rows wrap rather than widen the hub past a narrow window.
	var lineup_row := HFlowContainer.new()
	lineup_row.add_theme_constant_override("h_separation", 10)
	lineup_row.add_theme_constant_override("v_separation", 6)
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
	var plan_row := HFlowContainer.new()
	plan_row.add_theme_constant_override("h_separation", 10)
	plan_row.add_theme_constant_override("v_separation", 6)
	add_child(plan_row)
	var server_label := Label.new()
	server_label.text = "Serves first"
	plan_row.add_child(server_label)
	_server_choice = OptionButton.new()
	_server_choice.custom_minimum_size = Vector2(190, 0)
	plan_row.add_child(_server_choice)
	var libero_label := Label.new()
	libero_label.text = "Libero"
	plan_row.add_child(libero_label)
	_libero_choice = OptionButton.new()
	_libero_choice.custom_minimum_size = Vector2(190, 0)
	plan_row.add_child(_libero_choice)
	var system_label := Label.new()
	system_label.text = "System"
	plan_row.add_child(system_label)
	_system_choice = OptionButton.new()
	_system_choice.custom_minimum_size = Vector2(190, 0)
	_system_choice.tooltip_text = "The system for the next match only; your usual one is set in Tactics"
	plan_row.add_child(_system_choice)
	var set_plan := Button.new()
	set_plan.text = "Set match plan"
	set_plan.pressed.connect(send_match_plan)
	plan_row.add_child(set_plan)
	var contract_row := HFlowContainer.new()
	contract_row.add_theme_constant_override("h_separation", 10)
	contract_row.add_theme_constant_override("v_separation", 6)
	add_child(contract_row)
	var contract_label := Label.new()
	contract_label.text = "Contract"
	contract_row.add_child(contract_label)
	_renew_seasons = OptionButton.new()
	for seasons in [1, 2, 3]:
		_renew_seasons.add_item("%d more season%s" % [seasons, "" if seasons == 1 else "s"], seasons)
	_renew_seasons.select(1)
	contract_row.add_child(_renew_seasons)
	_renew = Button.new()
	_renew.text = "Renew at their demand"
	_renew.pressed.connect(renew_selected)
	contract_row.add_child(_renew)
	_release = Button.new()
	_release.text = "Release"
	_release.tooltip_text = "They leave as a free agent; you pay half the wages left on their contract"
	_release.pressed.connect(release_selected)
	contract_row.add_child(_release)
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
		var away := loop != null and NationalDuty.is_away(loop.world, athlete)
		var suspension := suspension_note(loop, athlete)
		var injured := Injuries.is_injured(athlete)
		var niggled := InjuryModel.is_niggled(athlete)
		row.set_text(0, ("●" if not niggled else "●" + NIGGLE_MARK) if team.court_players.has(athlete) else (INJURED_MARK if injured else
			(SUSPENDED_MARK if suspension != "" else ("✈" if away else (NIGGLE_MARK if niggled else "")))))
		if niggled:
			row.set_tooltip_text(0, niggle_note(athlete))
			for column in range(_list.columns):
				row.set_custom_color(column, NIGGLE_COLOUR)
		if suspension != "":
			row.set_tooltip_text(0, suspension.left(1).to_upper() + suspension.substr(1))
			for column in range(_list.columns):
				row.set_custom_color(column, SUSPENDED_COLOUR)
		if injured:
			row.set_tooltip_text(0, "Injured: " + Injuries.describe(athlete))
			for column in range(_list.columns):
				row.set_custom_color(column, INJURED_COLOUR)
		row.set_text(1, "%s %s" % [athlete.first_name, athlete.last_name])
		row.set_text(2, str(athlete.age_on(day)))
		row.set_text(3, best_role(athlete))
		row.set_text(4, "%.0f" % athlete.overall())
		for i in range(VISIBLE_SKILLS.size()):
			row.set_text(5 + i, "%.0f" % float(athlete.get(VISIBLE_SKILLS[i])))
		row.set_text(10, brittleness_cell(athlete, day))
		row.set_tooltip_text(10, brittleness_text(athlete, day))
		row.set_text(11, Economy.money(athlete.wage))
		row.set_text(12, season_label(athlete.contract_until))
		row.set_metadata(0, athlete)
	_profile.text = "%d players; ● marks the starting six. Select a player for their profile." % players.size()
	var away_line := away_text(loop.world, team) if loop != null else ""
	if away_line != "":
		_profile.text += "\n" + away_line
	var suspended_line := suspended_text(loop, team)
	if suspended_line != "":
		_profile.text += "\n" + suspended_line
	var injured_line := injured_text(team)
	if injured_line != "":
		_profile.text += "\n" + injured_line
	var niggle_line := niggled_text(team)
	if niggle_line != "":
		_profile.text += "\n" + niggle_line
	# A2: the training plan, read only (the training UI is deferred, decision 84).
	if loop != null:
		for club in loop.world.clubs:
			if club.team == team:
				_profile.text += "\n" + Training.describe(club)
	var system := team.team_strategy.playing_system()
	for slot in range(6):
		_slot_labels[slot].text = system.role_for_slot(slot).display_name
		var choice := _slot_choices[slot]
		choice.clear()
		for athlete in team.match_players:
			# A suspended player stays choosable: the lineup command refuses him and says why.
			choice.add_item("%s %s%s" % [athlete.first_name.left(1) + ".", athlete.last_name,
				" (injured)" if Injuries.is_injured(athlete) else (" (suspended)" if suspension_note(loop, athlete) != "" else
				(" (niggle)" if InjuryModel.is_niggled(athlete) else ""))])
			choice.set_item_metadata(choice.item_count - 1, athlete.athlete_id)
		if slot < team.court_players.size():
			choice.select(team.match_players.find(team.court_players[slot]))
	_server_choice.clear()
	_server_choice.add_item("The coach's choice")
	_server_choice.set_item_metadata(0, "")
	for athlete in team.court_players:
		_server_choice.add_item("%s. %s" % [athlete.first_name.left(1), athlete.last_name])
		_server_choice.set_item_metadata(_server_choice.item_count - 1, athlete.athlete_id)
	_show_system_choices()
	_libero_choice.clear()
	_libero_choice.add_item("The coach's choice")
	_libero_choice.set_item_metadata(0, "")
	for athlete in team.bench_players:
		_libero_choice.add_item("%s. %s" % [athlete.first_name.left(1), athlete.last_name])
		_libero_choice.set_item_metadata(_libero_choice.item_count - 1, athlete.athlete_id)
		if athlete.athlete_id == team.team_strategy.libero_choice:
			_libero_choice.select(_libero_choice.item_count - 1)
	if loop != null:
		var server := str(loop.first_servers.get(club_id, ""))
		for i in range(_server_choice.item_count):
			if str(_server_choice.get_item_metadata(i)) == server:
				_server_choice.select(i)

## A3: brittleness for the list: "52", or "52 (62)" when tiredness raises it now.
static func brittleness_cell(athlete: AthleteData, day: int) -> String:
	var base := roundi(maxf(athlete.brittleness, 0.0))
	var now := roundi(InjuryModel.effective_on(athlete, day))
	return str(base) if now <= base else "%d (%d)" % [base, now]

## A3: "Brittleness 52 (62 now: tired)" or "Brittleness 52".
static func brittleness_text(athlete: AthleteData, day: int) -> String:
	var base := roundi(maxf(athlete.brittleness, 0.0))
	var now := roundi(InjuryModel.effective_on(athlete, day))
	var why := "niggle" if InjuryModel.is_niggled(athlete) else "tired"
	if why == "niggle" and InjuryModel.effective(maxf(athlete.brittleness, 0.0), InjuryModel.week_on(athlete, day)) > base + 0.5:
		why = "niggle, tired"
	return "Brittleness %d" % base + (" (%d now: %s)" % [now, why] if now > base else "")

## A3.1: what a niggle costs and until when: "Niggle (sore back, until 14 December): plays
## on at 6 % less jump and 5 % less speed, brittleness ×1.5; each match he plays adds 2 days.
## Leave him out to rest it."
static func niggle_note(athlete: AthleteData) -> String:
	return "Niggle (%s): plays on at %d %% less jump and %d %% less speed, brittleness ×%.1f; each match he plays adds %d days. Leave him out to rest it." % [
		Injuries.describe_niggle(athlete), roundi(InjuryModel.NIGGLE_JUMP_LOSS * 100.0), roundi(InjuryModel.NIGGLE_SPEED_LOSS * 100.0),
		InjuryModel.NIGGLE_BRITTLENESS, InjuryModel.NIGGLE_DAYS_PER_MATCH]

## A3.1: the team's niggled players (◐ in the list), what and until when, and what it costs, or "".
static func niggled_text(team: TeamData) -> String:
	var lines: Array[String] = []
	for athlete in team.match_players:
		if InjuryModel.is_niggled(athlete):
			lines.append("%s %s (%s)" % [athlete.first_name.left(1) + ".", athlete.last_name, Injuries.describe_niggle(athlete)])
	if lines.is_empty():
		return ""
	return "%s Niggles: %s. They can play at %d %% less jump and %d %% less speed and are likelier to be hurt; each match played adds %d days." % [
		NIGGLE_MARK, "; ".join(lines), roundi(InjuryModel.NIGGLE_JUMP_LOSS * 100.0), roundi(InjuryModel.NIGGLE_SPEED_LOSS * 100.0),
		InjuryModel.NIGGLE_DAYS_PER_MATCH]

## A3: the team's injured players (✚ in the list), what and until when, or "".
static func injured_text(team: TeamData) -> String:
	var lines: Array[String] = []
	for athlete in team.match_players:
		if Injuries.is_injured(athlete):
			lines.append("%s %s (%s)" % [athlete.first_name.left(1) + ".", athlete.last_name, Injuries.describe(athlete)])
	return "" if lines.is_empty() else INJURED_MARK + " Injured: " + "; ".join(lines) + "."

## C5.4.1: who in `team` is away on national duty and until when (✈ in the list), or "".
static func away_text(world: SimulationWorldState, team: TeamData) -> String:
	var lines: Array[String] = []
	for athlete in team.match_players:
		var duty := NationalDuty.duty_of(world, athlete)
		if not duty.is_empty():
			lines.append("%s %s (%s, until %s)" % [athlete.first_name.left(1) + ".", athlete.last_name,
				InternationalCircuit.title_of(str(duty["competition"])), GameDate.describe(int(duty["until"]))])
	return "" if lines.is_empty() else "✈ Away on national duty: " + "; ".join(lines) + "."

## P6.2: why and for how long the athlete is suspended ("suspended for the league's next
## match, after a disqualification"), or "" when he isn't (or there is no career).
static func suspension_note(career: CareerLoop, athlete: AthleteData) -> String:
	var detail := suspension_detail(career, athlete)
	return "" if detail == "" else "suspended for " + detail

## "the league's next match, after a disqualification", or "".
static func suspension_detail(career: CareerLoop, athlete: AthleteData) -> String:
	if career == null:
		return ""
	var parts: Array[String] = []
	for entry in Suspensions.of(career.world, athlete):
		var matches := int(entry["matches"])
		parts.append("the %s's next %s" % [competition_kind(career, str(entry["competition"])),
			"match" if matches == 1 else "%d matches" % matches])
	if parts.is_empty():
		return ""
	return "%s, after a disqualification" % " and ".join(parts)

## "league", "cup", … for a competition of this season (as the suspension news says it).
static func competition_kind(career: CareerLoop, competition: String) -> String:
	var info: Dictionary = career.season.info.get(competition, {}) if career.season != null else {}
	return str(info.get("kind", competition))

## P6.2: the team's suspended players (⊘ in the list) and why, or "".
static func suspended_text(career: CareerLoop, team: TeamData) -> String:
	var lines: Array[String] = []
	for athlete in team.match_players:
		var detail := suspension_detail(career, athlete)
		if detail != "":
			lines.append("%s %s (%s)" % [athlete.first_name.left(1) + ".", athlete.last_name, detail])
	return "" if lines.is_empty() else SUSPENDED_MARK + " Suspended: " + "; ".join(lines) + "."

## P6.2: the team's suspended players' short names, for the live screen's lineup panel.
static func suspended_names(career: CareerLoop, team: TeamData) -> Array[String]:
	var names: Array[String] = []
	if career == null:
		return names
	for athlete in team.match_players:
		if Suspensions.is_suspended(career.world, athlete):
			names.append("%s. %s" % [athlete.first_name.left(1), athlete.last_name])
	return names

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

const HISTORY_SHOWN := 6

static func profile_text(athlete: AthleteData, day: int) -> String:
	return "%s %s, %d, from %s. %.2f m tall, %.0f cm jump; reaches %.2f m spiking and %.2f m blocking. Speed %.1f, stamina %.0f %%, reads the game %.0f %%. Dump %.0f." % [
		athlete.first_name, athlete.last_name, athlete.age_on(day), athlete.nationality_id, athlete.height,
		athlete.vertical_jump * 100.0, athlete.spike_height, athlete.block_height, athlete.speed, athlete.stamina * 100.0,
		athlete.game_read * 100.0, athlete.dump] + " %s." % brittleness_text(athlete, day) + history_text(athlete)

## The last HISTORY_SHOWN year ends of the athlete's ratings (G3), newest first.
static func history_text(athlete: AthleteData) -> String:
	if athlete.history.is_empty():
		return "\nNo history yet: it starts at the first year end."
	var lines: PackedStringArray = ["\nYear  age  overall  serve  rec  set  spike  block"]
	for index in range(athlete.history.size() - 1, maxi(athlete.history.size() - HISTORY_SHOWN, 0) - 1, -1):
		var entry: Dictionary = athlete.history[index]
		lines.append("%d  %d  %.1f  %.0f  %.0f  %.0f  %.0f  %.0f" % [int(entry["year"]), int(entry["age"]), float(entry["overall"]),
			float(entry["serve"]), float(entry["reception"]), float(entry["set"]), float(entry["spike"]), float(entry["block"])])
	return "\n".join(lines)

func _on_selected() -> void:
	var item := _list.get_selected()
	if item != null and item.get_metadata(0) is AthleteData:
		selected = item.get_metadata(0)
		_profile.text = profile_text(selected, _day) + "\n" + contract_text(selected)
		if Injuries.is_injured(selected):
			_profile.text += "\n%s Injured: %s." % [INJURED_MARK, Injuries.describe(selected)]
		if InjuryModel.is_niggled(selected):
			_profile.text += "\n%s %s" % [NIGGLE_MARK, niggle_note(selected)]
		var suspension := suspension_note(loop, selected)
		if suspension != "":
			_profile.text += "\n%s %s." % [SUSPENDED_MARK, suspension.left(1).to_upper() + suspension.substr(1)]

## "2027/28" for the season starting in `year`; "-" for none.
static func season_label(year: int) -> String:
	return "%d/%02d" % [year, (year + 1) % 100] if year > 0 else "-"

func contract_text(athlete: AthleteData) -> String:
	if loop == null:
		return ""
	return "Contract: %s a year to the end of %s. A new one would cost %s a year." % [Economy.money(athlete.wage),
		season_label(athlete.contract_until), Economy.money(Economy.wage_demand(athlete, loop.season_year))]

## Renews the selected player at their demand, for the seasons chosen (a career command).
func renew_selected() -> void:
	if loop == null or selected == null:
		return
	var problem := loop.submit({"type": "renew", "club": club_id, "athlete": selected.athlete_id,
		"wage": Economy.wage_demand(selected, loop.season_year), "seasons": _renew_seasons.get_selected_id()})
	var renewed := selected
	show_team(_team, _day)
	_profile.text = ("Renewed: %s" % contract_text(renewed)) if problem == "" else problem

func release_selected() -> void:
	if loop == null or selected == null:
		return
	var name := "%s %s" % [selected.first_name, selected.last_name]
	var problem := loop.submit({"type": "release", "club": club_id, "athlete": selected.athlete_id})
	selected = null
	show_team(_team, _day)
	_profile.text = ("%s released." % name) if problem == "" else problem

## The usual system first, then every system the manager can play, the next match's marked.
## G4.3: against an opponent with a standing order, "usual" is the system kept for them.
func _show_system_choices() -> void:
	_system_choice.clear()
	var manager: ManagerData = loop._manager_for(club_id) if loop != null else null
	if manager == null:
		return
	var usual := manager.preferred_system
	var label := "Usual (%s)"
	var data := loop.match_day()
	if not data.is_empty() and (data["home"] == club_id or data["away"] == club_id):
		var kept := manager.system_against(str(data["away"] if data["home"] == club_id else data["home"]))
		if manager.has_system(kept):
			usual = kept
			label = "Kept for this opponent (%s)"
	for choice in manager.system_choices():
		if choice[0] == usual:
			usual = choice[1]
	_system_choice.add_item(label % usual)
	_system_choice.set_item_metadata(0, "")
	var planned := str(loop.match_systems.get(club_id, ""))
	for choice in manager.system_choices():
		_system_choice.add_item(str(choice[1]))
		_system_choice.set_item_metadata(_system_choice.item_count - 1, choice[0])
		if choice[0] == planned:
			_system_choice.select(_system_choice.item_count - 1)

## The serve order and libero chosen, as the career command (G5).
func match_plan_command() -> Dictionary:
	return {"type": "match_plan", "club": club_id,
		"server": str(_server_choice.get_item_metadata(maxi(_server_choice.selected, 0))),
		"libero": str(_libero_choice.get_item_metadata(maxi(_libero_choice.selected, 0))),
		"system": str(_system_choice.get_item_metadata(_system_choice.selected)) if _system_choice.selected >= 0 else ""}

func send_match_plan() -> void:
	if loop == null:
		return
	var problem := loop.submit(match_plan_command())
	show_team(_team, _day)
	_profile.text = "Match plan set." if problem == "" else problem
