class_name SquadView
extends VBoxContainer

## The squad screen (G3, first part): the human club's players in a DataTable (U2, docs/ui-design.md
## §6.5, §8.4) with column sets (Overview, Skills, Physical, Contract), the starting six marked;
## selecting a player shows their profile. Shows only what a manager may know about their own
## players: hidden traits (temperament, potential) stay hidden (seam 5). Each player's contract
## (E1) shows too, with Renew (at their wage demand, for the seasons chosen) and Release (after
## a confirmation stating its cost). Status badges (§7.7: injured, suspended, niggle, national
## duty, on loan; StatusBadge.statuses_of) mark the rows, with what and until when in their
## tooltips: a suspended player (P6.1) with the matches he still misses and why (P6.2), an
## injured one (A3) with his injury and the day he is back. Every player's brittleness shows
## (with what it is now, when tiredness raises it). The hidden ageing rate never shows.

const VISIBLE_SKILLS: Array[StringName] = [&"serve", &"reception", &"set", &"spike", &"block"]
const SIX_MARK := "●"
## The table's columns (the name frozen first) and column sets (§8.4).
const COLUMNS := [
	{"id": "name", "title": "Name", "width": 210},
	{"id": "six", "title": "Six", "tooltip": "In the starting six", "width": 44},
	{"id": "status", "title": "", "tooltip": "Status", "badges": true, "width": 64},
	{"id": "age", "title": "Age", "numeric": true, "width": 56},
	{"id": "role", "title": "Role", "tooltip": "The role he fits best", "width": 150},
	{"id": "overall", "title": "Ovr", "tooltip": "Overall rating", "numeric": true, "width": 60},
	{"id": "serve", "title": "Srv", "tooltip": "Serve", "numeric": true, "width": 56},
	{"id": "reception", "title": "Rec", "tooltip": "Reception", "numeric": true, "width": 56},
	{"id": "set", "title": "Set", "tooltip": "Setting", "numeric": true, "width": 56},
	{"id": "spike", "title": "Spk", "tooltip": "Spike", "numeric": true, "width": 56},
	{"id": "block", "title": "Blk", "tooltip": "Block", "numeric": true, "width": 56},
	{"id": "dump", "title": "Dump", "tooltip": "Setter's dump", "numeric": true, "width": 60},
	{"id": "read", "title": "Read", "tooltip": "Reads the game (%)", "numeric": true, "width": 60},
	{"id": "height", "title": "Height", "numeric": true, "width": 76},
	{"id": "jump", "title": "Jump", "tooltip": "Vertical jump (cm)", "numeric": true, "width": 60},
	{"id": "spike_reach", "title": "Spike reach", "tooltip": "Reach spiking (m)", "numeric": true, "width": 96},
	{"id": "block_reach", "title": "Block reach", "tooltip": "Reach blocking (m)", "numeric": true, "width": 96},
	{"id": "speed", "title": "Speed", "numeric": true, "width": 64},
	{"id": "stamina", "title": "Stamina", "tooltip": "Stamina (%)", "numeric": true, "width": 76},
	{"id": "brittle", "title": "Brittle", "tooltip": "Brittleness: how easily he is hurt (now, when tiredness raises it)", "numeric": true, "width": 76},
	{"id": "wage", "title": "Wage", "tooltip": "Wage a year", "numeric": true, "width": 84},
	{"id": "until", "title": "Until", "tooltip": "Contract to the end of", "width": 88},
	{"id": "demand", "title": "Asks", "tooltip": "The wage a year a new contract would cost", "numeric": true, "width": 72},
]
const COLUMN_SETS := {
	"Overview": ["six", "status", "age", "role", "overall", "wage", "until"],
	"Skills": ["six", "status", "overall", "serve", "reception", "set", "spike", "block", "dump", "read"],
	"Physical": ["six", "status", "age", "height", "jump", "spike_reach", "block_reach", "speed", "stamina", "brittle"],
	"Contract": ["six", "status", "age", "overall", "wage", "until", "demand"],
}

var table: DataTable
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
var _badges: HBoxContainer
## The players by id, for the table's selection.
var _by_id: Dictionary = {}
## The player selected in the list.
var selected: AthleteData

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	table = DataTable.new()
	table.table_id = "squad"
	table.set_columns(COLUMNS, COLUMN_SETS)
	if table.sort_column == &"":
		table.sort_by(&"overall", 1)
	table.set_empty_text(tr("No players in the squad. Sign some in Transfers."))
	table.row_selected.connect(_on_selected)
	add_child(table)
	# U0: the rows wrap rather than widen the hub past a narrow window.
	var lineup_row := HFlowContainer.new()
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
	var set_lineup := UiButton.secondary(tr("Set starting six"), send_lineup)
	lineup_row.add_child(set_lineup)
	var plan_row := HFlowContainer.new()
	add_child(plan_row)
	var server_label := Label.new()
	server_label.text = tr("Serves first")
	plan_row.add_child(server_label)
	_server_choice = OptionButton.new()
	_server_choice.custom_minimum_size = Vector2(190, 0)
	plan_row.add_child(_server_choice)
	var libero_label := Label.new()
	libero_label.text = tr("Libero")
	plan_row.add_child(libero_label)
	_libero_choice = OptionButton.new()
	_libero_choice.custom_minimum_size = Vector2(190, 0)
	plan_row.add_child(_libero_choice)
	var system_label := Label.new()
	system_label.text = tr("System")
	plan_row.add_child(system_label)
	_system_choice = OptionButton.new()
	_system_choice.custom_minimum_size = Vector2(190, 0)
	_system_choice.tooltip_text = tr("The system for the next match only; your usual one is set in Tactics")
	plan_row.add_child(_system_choice)
	var set_plan := UiButton.secondary(tr("Set match plan"), send_match_plan)
	plan_row.add_child(set_plan)
	var contract_row := HFlowContainer.new()
	add_child(contract_row)
	var contract_label := Label.new()
	contract_label.text = tr("Contract")
	contract_row.add_child(contract_label)
	_renew_seasons = OptionButton.new()
	for seasons in [1, 2, 3]:
		_renew_seasons.add_item("%d more season%s" % [seasons, "" if seasons == 1 else "s"], seasons)
	_renew_seasons.select(1)
	contract_row.add_child(_renew_seasons)
	_renew = UiButton.secondary(tr("Renew at their demand"), renew_selected)
	contract_row.add_child(_renew)
	_release = UiButton.danger(tr("Release"), confirm_release)
	_release.tooltip_text = tr("They leave as a free agent; you pay half the wages left on their contract")
	contract_row.add_child(_release)
	_update_contract_buttons()
	_badges = HBoxContainer.new()
	add_child(_badges)
	_profile = Label.new()
	_profile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_profile.custom_minimum_size = Vector2(0, 70)
	add_child(_profile)

func show_team(team: TeamData, day: int) -> void:
	_team = team
	_day = day
	_by_id.clear()
	var rows: Array = []
	for athlete in team.match_players:
		_by_id[athlete.athlete_id] = athlete
		rows.append(table_row(loop, team, athlete, day))
	table.set_rows(rows)
	var players := team.match_players
	_show_badges()
	_update_contract_buttons()
	_profile.text = "%d players; %s marks the starting six. Select a player for their profile." % [players.size(), SIX_MARK]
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

## A3.1: the team's niggled players (the niggle badge in the list), what and until when, and what it costs, or "".
static func niggled_text(team: TeamData) -> String:
	var lines: Array[String] = []
	for athlete in team.match_players:
		if InjuryModel.is_niggled(athlete):
			lines.append("%s %s (%s)" % [athlete.first_name.left(1) + ".", athlete.last_name, Injuries.describe_niggle(athlete)])
	if lines.is_empty():
		return ""
	return "Niggles: %s. They can play at %d %% less jump and %d %% less speed and are likelier to be hurt; each match played adds %d days." % [
		"; ".join(lines), roundi(InjuryModel.NIGGLE_JUMP_LOSS * 100.0), roundi(InjuryModel.NIGGLE_SPEED_LOSS * 100.0),
		InjuryModel.NIGGLE_DAYS_PER_MATCH]

## A3: the team's injured players (the injured badge in the list), what and until when, or "".
static func injured_text(team: TeamData) -> String:
	var lines: Array[String] = []
	for athlete in team.match_players:
		if Injuries.is_injured(athlete):
			lines.append("%s %s (%s)" % [athlete.first_name.left(1) + ".", athlete.last_name, Injuries.describe(athlete)])
	return "" if lines.is_empty() else "Injured: " + "; ".join(lines) + "."

## C5.4.1: who in `team` is away on national duty and until when (the national duty badge in the list), or "".
static func away_text(world: SimulationWorldState, team: TeamData) -> String:
	var lines: Array[String] = []
	for athlete in team.match_players:
		var duty := NationalDuty.duty_of(world, athlete)
		if not duty.is_empty():
			lines.append("%s %s (%s, until %s)" % [athlete.first_name.left(1) + ".", athlete.last_name,
				InternationalCircuit.title_of(str(duty["competition"])), Fmt.date_long(int(duty["until"]))])
	return "" if lines.is_empty() else "Away on national duty: " + "; ".join(lines) + "."

## P6.2: why and for how long the athlete is suspended ("suspended for the league's next
## match, after a disqualification"), or "" when he isn't (or there is no career).
static func suspension_note(career: CareerLoop, athlete: AthleteData) -> String:
	var detail := suspension_detail(career, athlete)
	return "" if detail == "" else "suspended for " + detail

## "the league's next match, after a disqualification", or "".
static func suspension_detail(career: CareerLoop, athlete: AthleteData) -> String:
	return StatusBadge.suspension_detail(career, athlete)

## "league", "cup", … for a competition of this season (as the suspension news says it).
static func competition_kind(career: CareerLoop, competition: String) -> String:
	var info: Dictionary = career.season.info.get(competition, {}) if career.season != null else {}
	return str(info.get("kind", competition))

## P6.2: the team's suspended players (the suspended badge in the list) and why, or "".
static func suspended_text(career: CareerLoop, team: TeamData) -> String:
	var lines: Array[String] = []
	for athlete in team.match_players:
		var detail := suspension_detail(career, athlete)
		if detail != "":
			lines.append("%s %s (%s)" % [athlete.first_name.left(1) + ".", athlete.last_name, detail])
	return "" if lines.is_empty() else "Suspended: " + "; ".join(lines) + "."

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

func _on_selected(id: Variant) -> void:
	var athlete: AthleteData = _by_id.get(id)
	if athlete == null:
		return
	selected = athlete
	_profile.text = profile_text(selected, _day) + "\n" + contract_text(selected)
	if Injuries.is_injured(selected):
		_profile.text += "\nInjured: %s." % Injuries.describe(selected)
	if InjuryModel.is_niggled(selected):
		_profile.text += "\n%s" % niggle_note(selected)
	var suspension := suspension_note(loop, selected)
	if suspension != "":
		_profile.text += "\n%s." % (suspension.left(1).to_upper() + suspension.substr(1))
	_show_badges()
	_update_contract_buttons()

## The selected player's status badges with their words (§7.7: icon and word in profiles).
func _show_badges() -> void:
	for child in _badges.get_children():
		_badges.remove_child(child)
		child.queue_free()
	if selected != null and _by_id.has(selected.athlete_id):
		for status in StatusBadge.statuses_of(loop, selected):
			_badges.add_child(StatusBadge.make(status["kind"], str(status["detail"]), true))
	_badges.visible = _badges.get_child_count() > 0

## Renew and Release need a player: disabled with the reason until one is selected (§8.1).
func _update_contract_buttons() -> void:
	var reason := "" if selected != null and _by_id.has(selected.athlete_id) else tr("Select a player first")
	UiButton.disable_with_reason(_renew, reason)
	UiButton.disable_with_reason(_release, reason)

## The table row for `athlete` (§8.4): cells, sort values, tooltips and status badges.
static func table_row(career: CareerLoop, team: TeamData, athlete: AthleteData, day: int) -> Dictionary:
	var cells := {
		"name": "%s %s" % [athlete.first_name, athlete.last_name],
		"six": SIX_MARK if team.court_players.has(athlete) else "",
		"age": str(athlete.age_on(day)), "role": best_role(athlete), "overall": "%.0f" % athlete.overall(),
		"dump": "%.0f" % athlete.dump, "read": "%.0f" % (athlete.game_read * 100.0),
		"height": Fmt.height(athlete.height), "jump": "%.0f" % (athlete.vertical_jump * 100.0),
		"spike_reach": Fmt.decimal(athlete.spike_height, 2), "block_reach": Fmt.decimal(athlete.block_height, 2),
		"speed": Fmt.decimal(athlete.speed, 1), "stamina": "%.0f" % (athlete.stamina * 100.0),
		"brittle": brittleness_cell(athlete, day), "wage": Fmt.money(athlete.wage), "until": season_label(athlete.contract_until),
		"demand": Fmt.money(Economy.wage_demand(athlete, career.season_year)) if career != null else "",
	}
	for skill in VISIBLE_SKILLS:
		cells[skill] = "%.0f" % float(athlete.get(skill))
	return {
		"id": athlete.athlete_id, "cells": cells,
		"sort": {"overall": athlete.overall(), "height": athlete.height, "brittle": InjuryModel.effective_on(athlete, day),
			"wage": athlete.wage, "until": athlete.contract_until, "six": 1 if team.court_players.has(athlete) else 0,
			"demand": Economy.wage_demand(athlete, career.season_year) if career != null else 0.0},
		"tips": {"brittle": brittleness_text(athlete, day), "six": "In the starting six" if team.court_players.has(athlete) else ""},
		"badges": StatusBadge.statuses_of(career, athlete),
	}

## "2027/28" for the season starting in `year`; "-" for none.
static func season_label(year: int) -> String:
	return "%d/%02d" % [year, (year + 1) % 100] if year > 0 else "-"

func contract_text(athlete: AthleteData) -> String:
	if loop == null:
		return ""
	return "Contract: %s a year to the end of %s. A new one would cost %s a year." % [Fmt.money(athlete.wage),
		season_label(athlete.contract_until), Fmt.money(Economy.wage_demand(athlete, loop.season_year))]

## Renews the selected player at their demand, for the seasons chosen (a career command).
func renew_selected() -> void:
	if loop == null or selected == null:
		return
	var problem := loop.submit({"type": "renew", "club": club_id, "athlete": selected.athlete_id,
		"wage": Economy.wage_demand(selected, loop.season_year), "seasons": _renew_seasons.get_selected_id()})
	var renewed := selected
	show_team(_team, _day)
	_profile.text = ("Renewed: %s" % contract_text(renewed)) if problem == "" else problem

## Release asks first (principle 8): the title is the action, the body its cost.
func confirm_release() -> void:
	if loop == null or selected == null:
		return
	var left := maxi(selected.contract_until - loop.season_year + 1, 0)
	var cost := selected.wage * left * Economy.RELEASE_SHARE
	ConfirmDialog.ask(self, "Release %s %s?" % [selected.first_name, selected.last_name],
		"He leaves as a free agent. You pay %s, half the wages left on his contract." % Fmt.money(cost),
		tr("Release"), release_selected, true, _release)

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
