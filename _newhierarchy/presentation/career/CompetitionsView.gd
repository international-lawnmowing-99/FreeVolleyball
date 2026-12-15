class_name CompetitionsView
extends VBoxContainer

## Competition and world browsing (G6), in six tabs under a nation and club choice:
## - **Tables:** every league tier of the chosen nation, so far, each a DataTable (U2, §8.4)
##   with the manager's club's row marked.
## - **Fixtures:** the chosen club's results this season in every competition (a DataTable),
##   and its next match.
## - **Brackets:** the chosen nation's knockout rounds so far (its cup and its top league's
##   play-offs), drawn (G6.1, BracketView).
## - **World ranking:** the national teams' ranking (C6), the manager's nation marked.
## - **Club and international:** the latest edition of every club and national-team
##   competition (C4, C5): its pools' tables and its knockout rounds drawn (G6.1), the chosen
##   nation's teams in bold or in colour.
## - **Champions:** the chosen nation's champions and cup winners of every season
##   (CareerLoop.honours), and the club and national-team competitions the world has
##   recorded (C4, C5).
## The choice starts at the manager's own nation and club and stays put while the career
## goes on. It only reads the career (AGENTS.md rule 4).

const RANKING_SHOWN := 40

var _nations: OptionButton
var _clubs: OptionButton
var _pages: TabContainer
## U2: the Tables and Fixtures pages, lists of headings and DataTables.
var _tables: VBoxContainer
var _fixtures: VBoxContainer
## G6.1: the Brackets and Club and international pages, lists of titles, tables and drawn brackets.
var _brackets: VBoxContainer
var _ranking: RichTextLabel
var _circuits: VBoxContainer
var _champions: RichTextLabel
var _loop: CareerLoop
var _home_nation := ""
var _home_club := ""
## What is being browsed: "" until the first show_career, then the manager's own.
var browsed_nation := ""
var browsed_club := ""

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	add_child(bar)
	var nation_label := Label.new()
	nation_label.text = tr("Nation")
	bar.add_child(nation_label)
	_nations = OptionButton.new()
	_nations.item_selected.connect(func(index: int) -> void:
		browse(str(_nations.get_item_metadata(index)), ""))
	bar.add_child(_nations)
	var club_label := Label.new()
	club_label.text = tr("Club")
	bar.add_child(club_label)
	_clubs = OptionButton.new()
	_clubs.item_selected.connect(func(index: int) -> void:
		browse(browsed_nation, str(_clubs.get_item_metadata(index))))
	bar.add_child(_clubs)
	_pages = TabContainer.new()
	_pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_pages)
	_tables = _list_page("Tables")
	_fixtures = _list_page("Fixtures")
	_brackets = _list_page("Brackets")
	_ranking = _page("World ranking")
	_circuits = _list_page("Club and international")
	_champions = _page("Champions")

## Shows the career, browsing the manager's own nation and club the first time (or when
## the manager's club changes) and whatever was chosen since otherwise.
func show_career(loop: CareerLoop, nation_id: String, club_id: String = "") -> void:
	_loop = loop
	if browsed_nation == "" or club_id != _home_club:
		browsed_nation = nation_id
		browsed_club = club_id
	_home_nation = nation_id
	_home_club = club_id
	_refresh()

## Browses another nation (and one of its clubs: "" for the manager's own club when it is
## in that nation, else the nation's first).
func browse(nation_id: String, club_id: String = "") -> void:
	if _loop == null or not _loop.world.leagues_by_nation.has(nation_id):
		return
	browsed_nation = nation_id
	browsed_club = club_id
	_refresh()

func _refresh() -> void:
	var names := {}
	for club in _loop.world.clubs:
		names[club.id] = club.name
	var clubs := clubs_of(_loop, browsed_nation)
	if not clubs.has(browsed_club):
		browsed_club = _home_club if clubs.has(_home_club) else (str(clubs[0]) if not clubs.is_empty() else "")
	_fill_choices(clubs, names)
	_fill_tables(names)
	_fill_fixtures(names)
	_fill_brackets(names)
	_ranking.text = ranking_text(_loop, _home_nation)
	_fill_circuits(names)
	_champions.text = champions_text(_loop, browsed_nation, names)

func _fill_choices(clubs: Array, names: Dictionary) -> void:
	_nations.clear()
	var nation_ids: Array = _loop.world.leagues_by_nation.keys()
	nation_ids.sort()
	nation_ids.erase(_home_nation)
	nation_ids.push_front(_home_nation)
	for nation_id in nation_ids:
		_nations.add_item(str(nation_id))
		_nations.set_item_metadata(_nations.item_count - 1, nation_id)
		if nation_id == browsed_nation:
			_nations.select(_nations.item_count - 1)
	_clubs.clear()
	for club_id in clubs:
		_clubs.add_item(str(names.get(club_id, club_id)))
		_clubs.set_item_metadata(_clubs.item_count - 1, club_id)
		if club_id == browsed_club:
			_clubs.select(_clubs.item_count - 1)

## A nation's clubs, tier by tier, each tier as its league lists them.
static func clubs_of(loop: CareerLoop, nation_id: String) -> Array:
	var ids: Array = []
	for league in loop.world.leagues_by_nation.get(nation_id, []):
		for club in league.clubs:
			ids.append(club.id)
	return ids

static func tables_text(loop: CareerLoop, nation_id: String, names: Dictionary) -> String:
	var lines: PackedStringArray = []
	for league in loop.world.leagues_by_nation.get(nation_id, []):
		lines.append("[b]%s[/b]" % league.format.display_name)
		var table := loop.season.table(league.id)
		if table.is_empty() or table.all(func(row: Dictionary) -> bool: return int(row["played"]) == 0):
			lines.append("  No matches played yet.")
		for row in table:
			lines.append("  %d. %s  %d played, %d won, %d pts" % [int(row["rank"]), names.get(row["team"], row["team"]),
				int(row["played"]), int(row["wins"]), int(row["match_points"])])
		lines.append("")
	return "\n".join(lines)

## The club's season so far: each result with its competition and round, then what's next.
static func fixtures_text(loop: CareerLoop, club_id: String, names: Dictionary) -> String:
	var lines: PackedStringArray = ["[b]Results[/b]"]
	var played := 0
	var ids: Array = loop.season.progress.keys()
	ids.sort()
	for id in ids:
		var running: CompetitionProgress = loop.season.progress[id]
		for result in running.played():
			if result["home"] != club_id and result["away"] != club_id:
				continue
			played += 1
			lines.append("  %s, %s: %s %s %s" % [id, str(result.get("round", "")), names.get(result["home"], result["home"]),
				score_text(result.get("sets", [])), names.get(result["away"], result["away"])])
	if played == 0:
		lines.append("  None yet.")
	lines.append("")
	lines.append("[b]Next[/b]")
	var next := loop.match_day()
	if next.is_empty():
		for id in ids:
			for fixture in (loop.season.progress[id] as CompetitionProgress).next_fixtures():
				if fixture["home"] == club_id or fixture["away"] == club_id:
					next = fixture.duplicate()
					next["competition"] = id
	if next.is_empty():
		lines.append("  Nothing scheduled.")
	else:
		lines.append("  %s, %s: %s v %s" % [next.get("competition", ""), str(next.get("round", "")),
			names.get(next["home"], next["home"]), names.get(next["away"], next["away"])])
	return "\n".join(lines)

## Knockout rounds so far: the nation's cup and its top league's play-offs, round by round.
static func brackets_text(loop: CareerLoop, nation_id: String, names: Dictionary) -> String:
	var lines: PackedStringArray = []
	var leagues: Array = loop.world.leagues_by_nation.get(nation_id, [])
	var shown: Array = []
	if not leagues.is_empty():
		shown.append([leagues[0].id, "%s play-offs" % leagues[0].format.display_name, 1])
	shown.append(["%s-CUP" % nation_id, "Cup", 0])
	for entry in shown:
		var running: CompetitionProgress = loop.season.progress.get(entry[0])
		lines.append("[b]%s[/b]" % entry[1])
		if running == null:
			lines.append("  Not this season.")
			continue
		var rounds := {}
		var order: Array = []
		for result in running.played():
			if int(result.get("stage", 0)) < int(entry[2]):
				continue
			var label := "Round %d" % SeasonSchedule.round_number(result) if str(result.get("round", "")) != "third place" else "Third place"
			if not rounds.has(label):
				rounds[label] = {}
				order.append(label)
			var tie := "%s v %s" % [names.get(result["home"], result["home"]), names.get(result["away"], result["away"])]
			# A series' games, home and away, are one tie.
			var sorted_pair: Array = [str(result["home"]), str(result["away"])]
			sorted_pair.sort()
			var pair_key := "|".join(sorted_pair)
			if not rounds[label].has(pair_key):
				rounds[label][pair_key] = {"tie": tie, "games": []}
			rounds[label][pair_key]["games"].append(score_text(result.get("sets", [])))
		if order.is_empty():
			lines.append("  Not started.")
		for label in order:
			lines.append("  %s" % label)
			for pair_key in rounds[label]:
				var tie: Dictionary = rounds[label][pair_key]
				lines.append("    %s  (%s)" % [tie["tie"], ", ".join(tie["games"])])
		if running.is_finished():
			lines.append("  Winner: %s" % names.get(running.outcome()["champion"], running.outcome()["champion"]))
		lines.append("")
	return "\n".join(lines)

static func ranking_text(loop: CareerLoop, nation_id: String) -> String:
	var circuit: InternationalCircuit = loop.world.international_circuit
	if circuit == null or circuit.ranking.points.is_empty():
		return "The world ranking starts with the first international competition."
	var lines: PackedStringArray = ["[b]World ranking[/b] (national teams)"]
	var ranked: Array = circuit.ranking.ranked()
	for i in range(mini(ranked.size(), RANKING_SHOWN)):
		var team := str(ranked[i])
		var line := "  %d. %s  %.1f" % [i + 1, team, circuit.ranking.points_of(team)]
		lines.append("[b]%s[/b]" % line if team == nation_id else line)
	var own := ranked.find(nation_id)
	if own >= RANKING_SHOWN:
		lines.append("  …")
		lines.append("[b]  %d. %s  %.1f[/b]" % [own + 1, nation_id, circuit.ranking.points_of(nation_id)])
	return "\n".join(lines)

static func champions_text(loop: CareerLoop, nation_id: String, names: Dictionary) -> String:
	var lines: PackedStringArray = ["[b]%s[/b]" % nation_id]
	var own := loop.honours.filter(func(h: Dictionary) -> bool: return h["nation"] == nation_id)
	if own.is_empty():
		lines.append("  No season finished yet.")
	for index in range(own.size() - 1, -1, -1):
		var honour: Dictionary = own[index]
		lines.append("  %d/%02d  league: %s, cup: %s" % [int(honour["year"]), (int(honour["year"]) + 1) % 100,
			names.get(honour["league"], honour["league"]), names.get(honour["cup"], honour["cup"])])
	lines.append("")
	lines.append("[b]Club and international competitions[/b]")
	var entries: Array = []
	if loop.world.international_circuit != null:
		entries.append_array(loop.world.international_circuit.history.values())
	if loop.world.club_circuit != null:
		entries.append_array(loop.world.club_circuit.history.values())
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["start_day"]) > int(b["start_day"]))
	if entries.is_empty():
		lines.append("  None yet: the first competitions are later in the season.")
	for entry in entries:
		var title := str(entry.get("name", competition_name(str(entry["id"]))))
		lines.append("  %d %s: %s" % [int(entry["year"]), title, names.get(entry["champion"], entry["champion"])])
	return "\n".join(lines)

## The latest edition of each club and national-team competition, newest first: its tables
## and bracket from the circuit's history (CompetitionSummary). Teams of `nation_id` (the
## national team, or its clubs) are in bold.
static func circuits_text(loop: CareerLoop, nation_id: String, names: Dictionary) -> String:
	var entries := latest_circuit_entries(loop)
	if entries.is_empty():
		return "None yet: the first club and international competitions are later in the season."
	var own := {nation_id: true}
	for club in clubs_of(loop, nation_id):
		own[club] = true
	var team_name := func(team: String) -> String:
		# A second team ("BRA/B", decision 54) shows as "BRA B" and counts as its nation's.
		var nation := team.trim_suffix(InternationalCircuit.SECOND_TEAM_SUFFIX)
		var shown := str(names.get(team, team)) if nation == team else "%s B" % nation
		return "[b]%s[/b]" % shown if own.has(nation) else shown
	var lines: PackedStringArray = []
	for entry in entries:
		lines.append(_circuit_title(entry, team_name))
		lines.append_array(vnl_week_lines(entry, team_name))
		var stages: Array = entry.get("stages", [])
		if stages.is_empty():
			lines.append("  (no tables kept for this edition)")
		for stage in stages:
			lines.append_array(_stage_lines(stage, team_name))
		lines.append("")
	return "\n".join(lines)

## C5.3: a VNL entry's weeks, each pool with its host city's nation and teams, and the
## Final Eight's dates; nothing for other entries (or a VNL saved before C5.3).
static func vnl_week_lines(entry: Dictionary, team_name: Callable) -> PackedStringArray:
	var lines: PackedStringArray = []
	var weeks: Array = entry.get("weeks", [])
	for index in range(weeks.size()):
		var week: Dictionary = weeks[index]
		lines.append("  Week %d, %s to %s" % [index + 1, Fmt.date_long(int(week["start_day"])), Fmt.date_long(int(week["end_day"]))])
		var pools: Array = week.get("pools", [])
		for pool_index in range(pools.size()):
			var pool: Dictionary = pools[pool_index]
			var teams: PackedStringArray = []
			for team in pool.get("teams", []):
				teams.append(team_name.call(str(team)))
			lines.append("    Pool %s in %s: %s" % [char(65 + pool_index), team_name.call(str(pool.get("host", ""))), ", ".join(teams)])
	var finals: Dictionary = entry.get("finals", {})
	if not finals.is_empty():
		lines.append("  Final Eight, %s to %s" % [Fmt.date_long(int(finals["start_day"])), Fmt.date_long(int(finals["end_day"]))])
	return lines

static func _stage_lines(stage: Dictionary, team_name: Callable) -> PackedStringArray:
	var lines: PackedStringArray = []
	if str(stage.get("type", "")) == "knockout":
		var rounds: Array = stage.get("rounds", [])
		for index in range(rounds.size()):
			lines.append("  %s" % knockout_round_name(index, rounds.size()))
			for tie in rounds[index]:
				lines.append("    %s v %s  %s  → %s" % [team_name.call(str(tie["home"])), team_name.call(str(tie["away"])),
					", ".join(tie["games"]), team_name.call(str(tie["winner"]))])
		if stage.has("third_place"):
			var bronze: Dictionary = stage["third_place"]
			lines.append("  Third place: %s v %s  %s  → %s" % [team_name.call(str(bronze["home"])),
				team_name.call(str(bronze["away"])), ", ".join(bronze["games"]), team_name.call(str(bronze["winner"]))])
		return lines
	var tables: Array = stage.get("tables", [])
	for index in range(tables.size()):
		if tables.size() > 1:
			lines.append("  Pool %s" % char(65 + index))
		var rank := 0
		for row in tables[index]:
			rank += 1
			lines.append("    %d. %s  %d-%d, %d pts, sets %d-%d" % [rank, team_name.call(str(row["team"])), int(row["wins"]),
				int(row["losses"]), int(row["points"]), int(row["sets_won"]), int(row["sets_lost"])])
	return lines

## "Final", "Semi-finals", "Quarter-finals", "Round of 16", … for round `index` (0 first) of
## `total`, by the bracket's size (a first round with byes keeps its bracket's name).
static func knockout_round_name(index: int, total: int) -> String:
	match total - index:
		1:
			return "Final"
		2:
			return "Semi-finals"
		3:
			return "Quarter-finals"
	return "Round of %d" % int(pow(2, total - index))

## "3-1" from a result's set scores.
static func score_text(sets: Array) -> String:
	var home := 0
	for set_score in sets:
		home += 1 if set_score.x > set_score.y else 0
	return "%d-%d" % [home, sets.size() - home]

## A national-team competition's name from its id (C5).
static func competition_name(id: String) -> String:
	return InternationalCircuit.title_of(id)

## G6.1: the chosen nation's cup and top league play-offs, drawn.
func _fill_brackets(names: Dictionary) -> void:
	_clear(_brackets)
	var leagues: Array = _loop.world.leagues_by_nation.get(browsed_nation, [])
	var shown: Array = []
	if not leagues.is_empty():
		shown.append([leagues[0].id, "%s play-offs" % leagues[0].format.display_name, 1])
	shown.append(["%s-CUP" % browsed_nation, "Cup", 0])
	# Every team here is the nation's, so only the manager's own club stands out.
	var own := {_home_club: true} if _home_club != "" else {}
	for entry in shown:
		var running: CompetitionProgress = _loop.season.progress.get(entry[0])
		_brackets.add_child(_text_block("[b]%s[/b]" % entry[1]))
		if running == null:
			_brackets.add_child(_text_block("  Not this season."))
			continue
		var bracket := live_bracket(running, int(entry[2]))
		if (bracket["rounds"] as Array).is_empty():
			_brackets.add_child(_text_block("  Not started."))
			continue
		_brackets.add_child(_bracket(bracket["rounds"], bracket["names"], {}, names, own))
		if running.is_finished():
			var champion := str(running.outcome()["champion"])
			_brackets.add_child(_text_block("  Winner: %s" % names.get(champion, champion)))

## G6.1: the latest edition of every club and national-team competition: its title, its
## pools' tables as text and its knockout stages drawn.
func _fill_circuits(names: Dictionary) -> void:
	_clear(_circuits)
	var entries := latest_circuit_entries(_loop)
	if entries.is_empty():
		_circuits.add_child(_text_block("None yet: the first club and international competitions are later in the season."))
		return
	var own := {browsed_nation: true}
	for club in clubs_of(_loop, browsed_nation):
		own[club] = true
	var bold := func(team: String) -> String:
		var nation := team.trim_suffix(InternationalCircuit.SECOND_TEAM_SUFFIX)
		var shown := str(names.get(team, team)) if nation == team else "%s B" % nation
		return "[b]%s[/b]" % shown if own.has(nation) else shown
	for entry in entries:
		var lines: PackedStringArray = [_circuit_title(entry, bold)]
		lines.append_array(vnl_week_lines(entry, bold))
		var stages: Array = entry.get("stages", [])
		if stages.is_empty():
			lines.append("  (no tables kept for this edition)")
		for stage in stages:
			if str(stage.get("type", "")) == "knockout":
				_circuits.add_child(_text_block("\n".join(lines)))
				lines = []
				var rounds: Array = stage.get("rounds", [])
				var round_names: Array = []
				for index in range(rounds.size()):
					round_names.append(knockout_round_name(index, rounds.size()))
				_circuits.add_child(_bracket(rounds, round_names, stage.get("third_place", {}), names, own))
			else:
				lines.append_array(_stage_lines(stage, bold))
		lines.append("")
		_circuits.add_child(_text_block("\n".join(lines)))

## U2: the league tables' columns (§8.4; the team frozen first).
const TABLE_COLUMNS := [
	{"id": "team", "title": "Team", "width": 240},
	{"id": "rank", "title": "Pos", "tooltip": "Position", "numeric": true, "width": 56},
	{"id": "played", "title": "P", "tooltip": "Played", "numeric": true, "width": 48},
	{"id": "wins", "title": "W", "tooltip": "Won", "numeric": true, "width": 48},
	{"id": "losses", "title": "L", "tooltip": "Lost", "numeric": true, "width": 48},
	{"id": "sets", "title": "Sets", "tooltip": "Sets won and lost", "numeric": true, "width": 72},
	{"id": "points", "title": "Pts", "tooltip": "Match points", "numeric": true, "width": 56},
]
const FIXTURE_COLUMNS := [
	{"id": "competition", "title": "Competition", "width": 150},
	{"id": "round", "title": "Round", "width": 110},
	{"id": "home", "title": "Home", "width": 220},
	{"id": "score", "title": "Sets", "tooltip": "Sets, home first", "numeric": true, "width": 64},
	{"id": "away", "title": "Away", "width": 220},
]

func _fill_tables(names: Dictionary) -> void:
	_clear(_tables)
	for league in _loop.world.leagues_by_nation.get(browsed_nation, []):
		_tables.add_child(UiKit.label(league.format.display_name, &"heading"))
		var table := _loop.season.table(league.id)
		if table.is_empty() or table.all(func(row: Dictionary) -> bool: return int(row["played"]) == 0):
			_tables.add_child(UiKit.label(tr("No matches played yet."), &"body", &"text.secondary"))
		var rows: Array = []
		for row in table:
			rows.append({"id": row["team"], "own": row["team"] == _home_club,
				"cells": {"team": str(names.get(row["team"], row["team"])), "rank": str(int(row["rank"])),
					"played": str(int(row["played"])), "wins": str(int(row["wins"])), "losses": str(int(row["losses"])),
					"sets": "%d–%d" % [int(row["sets_won"]), int(row["sets_lost"])], "points": str(int(row["match_points"]))},
				"sort": {"sets": int(row["sets_won"]) - int(row["sets_lost"])}})
		_tables.add_child(_data_table("league_table", TABLE_COLUMNS, rows, tr("No clubs in this league.")))

func _fill_fixtures(names: Dictionary) -> void:
	_clear(_fixtures)
	_fixtures.add_child(UiKit.label(tr("Results"), &"heading"))
	var rows: Array = []
	var ids: Array = _loop.season.progress.keys()
	ids.sort()
	for id in ids:
		var running: CompetitionProgress = _loop.season.progress[id]
		for result in running.played():
			if result["home"] != browsed_club and result["away"] != browsed_club:
				continue
			rows.append({"id": rows.size(), "own": false,
				"cells": {"competition": str(id), "round": str(result.get("round", "")), "home": str(names.get(result["home"], result["home"])),
					"score": score_text(result.get("sets", [])), "away": str(names.get(result["away"], result["away"]))},
				"sort": {"score": rows.size()}})
	_fixtures.add_child(_data_table("fixtures", FIXTURE_COLUMNS, rows, tr("No results yet this season.")))
	_fixtures.add_child(UiKit.label(tr("Next"), &"heading"))
	_fixtures.add_child(UiKit.label(next_text(_loop, browsed_club, names)))

## The club's next match: "cup, Round 2: Home v Away", or "Nothing scheduled.".
static func next_text(loop: CareerLoop, club_id: String, names: Dictionary) -> String:
	var lines := fixtures_text(loop, club_id, names).split("\n")
	return lines[lines.size() - 1].strip_edges()

func _data_table(id: String, defs: Array, rows: Array, empty: String) -> DataTable:
	var view := DataTable.new()
	view.table_id = id
	view.fit_content = true
	view.set_columns(defs)
	view.set_empty_text(empty)
	view.set_rows(rows)
	return view

## The text of a list page's titles and tables (tests read it; the drawn brackets aren't text).
static func page_text(page: Control) -> String:
	var parts: PackedStringArray = []
	for child in page.get_children():
		if child is RichTextLabel:
			parts.append((child as RichTextLabel).get_parsed_text())
		elif child is Label:
			parts.append((child as Label).text)
		elif child is DataTable:
			parts.append((child as DataTable).text_dump())
		elif child is BracketView:
			for column in (child as BracketView).rounds:
				for tie in column:
					parts.append("%s v %s" % [tie["home"], tie["away"]])
	return "\n".join(parts)

## A running competition's knockout rounds from `min_stage` on, as BracketView takes them:
## {"rounds": [[{"home", "away", "games", "winner"}, …], …], "names": […]}. A series' games are
## one tie; a tie's winner is whoever of its teams plays a later round (or won the final).
static func live_bracket(running: CompetitionProgress, min_stage: int) -> Dictionary:
	var order: Array = []
	var by_label := {}
	for result in running.played():
		if int(result.get("stage", 0)) < min_stage or str(result.get("round", "")) == "third place":
			continue
		var label := "Round %d" % SeasonSchedule.round_number(result)
		if not by_label.has(label):
			by_label[label] = {}
			order.append(label)
		var pair: Array = [str(result["home"]), str(result["away"])]
		pair.sort()
		var key := "|".join(pair)
		if not by_label[label].has(key):
			by_label[label][key] = {"home": str(result["home"]), "away": str(result["away"]), "games": [], "winner": "", "wins": {}}
		var tie: Dictionary = by_label[label][key]
		tie["games"].append(score_text(result.get("sets", [])))
		var sets: Array = result.get("sets", [])
		var home_sets := 0
		for set_score in sets:
			home_sets += 1 if set_score.x > set_score.y else 0
		var game_winner := str(result["home"]) if home_sets * 2 > sets.size() else str(result["away"])
		tie["wins"][game_winner] = int(tie["wins"].get(game_winner, 0)) + 1
	var rounds: Array = []
	for label in order:
		rounds.append((by_label[label] as Dictionary).values())
	for index in range(rounds.size()):
		var later := {}
		for next_index in range(index + 1, rounds.size()):
			for tie in rounds[next_index]:
				later[tie["home"]] = true
				later[tie["away"]] = true
		for tie in rounds[index]:
			if later.has(tie["home"]):
				tie["winner"] = tie["home"]
			elif later.has(tie["away"]):
				tie["winner"] = tie["away"]
			elif index == rounds.size() - 1 and running.is_finished():
				var champion := str(running.outcome()["champion"])
				if champion == tie["home"] or champion == tie["away"]:
					tie["winner"] = champion
			tie.erase("wins")
	var names: Array = []
	for index in range(rounds.size()):
		names.append(order[index] if not running.is_finished() else knockout_round_name(index, rounds.size()))
	return {"rounds": rounds, "names": names}

## The latest edition of every club and national-team competition, newest first.
static func latest_circuit_entries(loop: CareerLoop) -> Array:
	var latest := {}
	for circuit in [loop.world.international_circuit, loop.world.club_circuit]:
		if circuit == null:
			continue
		for entry in circuit.history.values():
			var id := str(entry["id"])
			if not latest.has(id) or int(entry["start_day"]) > int(latest[id]["start_day"]):
				latest[id] = entry
	var entries: Array = latest.values()
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["start_day"]) > int(b["start_day"]))
	return entries

static func _circuit_title(entry: Dictionary, team_name: Callable) -> String:
	var title := str(entry.get("name", competition_name(str(entry["id"]))))
	var host := str(entry.get("host", ""))
	return "[b]%s %d[/b]%s: won by %s" % [title, int(entry["year"]),
		(" (hosted by %s)" % team_name.call(host)) if host != "" else "", team_name.call(str(entry["champion"]))]

func _bracket(rounds: Array, round_names: Array, bronze: Dictionary, names: Dictionary, own: Dictionary) -> BracketView:
	var view := BracketView.new()
	view.team_name = func(team: String) -> String:
		var nation := team.trim_suffix(InternationalCircuit.SECOND_TEAM_SUFFIX)
		return str(names.get(team, team)) if nation == team else "%s B" % nation
	var highlight := {}
	for column in rounds:
		for tie in column:
			for team in [str(tie["home"]), str(tie["away"])]:
				if own.has(team.trim_suffix(InternationalCircuit.SECOND_TEAM_SUFFIX)):
					highlight[team] = true
	view.highlight = highlight
	view.show_bracket(rounds, round_names, bronze)
	return view

func _text_block(bbcode: String) -> RichTextLabel:
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.text = bbcode
	return text

static func _clear(list: Control) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()

func _list_page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list

func _page(title: String) -> RichTextLabel:
	var text := RichTextLabel.new()
	text.name = title
	text.bbcode_enabled = true
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.add_child(text)
	return text
