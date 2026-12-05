class_name CompetitionsView
extends VBoxContainer

## Competition and world browsing (G6), in six tabs under a nation and club choice:
## - **Tables:** every league tier of the chosen nation, so far.
## - **Fixtures:** the chosen club's results this season in every competition, and its next
##   match.
## - **Brackets:** the chosen nation's knockout rounds so far (its cup and its top league's
##   play-offs).
## - **World ranking:** the national teams' ranking (C6), the manager's nation marked.
## - **Club and international:** the latest edition of every club and national-team
##   competition (C4, C5): its pools' tables and its knockout rounds (G6.1), the chosen
##   nation's teams in bold.
## - **Champions:** the chosen nation's champions and cup winners of every season
##   (CareerLoop.honours), and the club and national-team competitions the world has
##   recorded (C4, C5).
## The choice starts at the manager's own nation and club and stays put while the career
## goes on. It only reads the career (AGENTS.md rule 4).

const RANKING_SHOWN := 40

var _nations: OptionButton
var _clubs: OptionButton
var _pages: TabContainer
var _tables: RichTextLabel
var _fixtures: RichTextLabel
var _brackets: RichTextLabel
var _ranking: RichTextLabel
var _circuits: RichTextLabel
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
	bar.add_theme_constant_override("separation", 10)
	add_child(bar)
	var nation_label := Label.new()
	nation_label.text = "Nation"
	bar.add_child(nation_label)
	_nations = OptionButton.new()
	_nations.item_selected.connect(func(index: int) -> void:
		browse(str(_nations.get_item_metadata(index)), ""))
	bar.add_child(_nations)
	var club_label := Label.new()
	club_label.text = "Club"
	bar.add_child(club_label)
	_clubs = OptionButton.new()
	_clubs.item_selected.connect(func(index: int) -> void:
		browse(browsed_nation, str(_clubs.get_item_metadata(index))))
	bar.add_child(_clubs)
	_pages = TabContainer.new()
	_pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_pages)
	_tables = _page("Tables")
	_fixtures = _page("Fixtures")
	_brackets = _page("Brackets")
	_ranking = _page("World ranking")
	_circuits = _page("Club and international")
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
	_tables.text = tables_text(_loop, browsed_nation, names)
	_fixtures.text = fixtures_text(_loop, browsed_club, names)
	_brackets.text = brackets_text(_loop, browsed_nation, names)
	_ranking.text = ranking_text(_loop, _home_nation)
	_circuits.text = circuits_text(_loop, browsed_nation, names)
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
	var latest := {}
	for circuit in [loop.world.international_circuit, loop.world.club_circuit]:
		if circuit == null:
			continue
		for entry in circuit.history.values():
			var id := str(entry["id"])
			if not latest.has(id) or int(entry["start_day"]) > int(latest[id]["start_day"]):
				latest[id] = entry
	if latest.is_empty():
		return "None yet: the first club and international competitions are later in the season."
	var entries: Array = latest.values()
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["start_day"]) > int(b["start_day"]))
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
		var title := str(entry.get("name", competition_name(str(entry["id"]))))
		var host := str(entry.get("host", ""))
		lines.append("[b]%s %d[/b]%s: won by %s" % [title, int(entry["year"]),
			(" (hosted by %s)" % team_name.call(host)) if host != "" else "", team_name.call(str(entry["champion"]))])
		var stages: Array = entry.get("stages", [])
		if stages.is_empty():
			lines.append("  (no tables kept for this edition)")
		for stage in stages:
			lines.append_array(_stage_lines(stage, team_name))
		lines.append("")
	return "\n".join(lines)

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
	match id:
		"vnl":
			return "Volleyball Nations League"
		"olympics":
			return "Olympic Games"
		"world_championship":
			return "World Championship"
		"asian_games":
			return "Asian Games"
		"pan_american_games":
			return "Pan American Games"
	if id.begins_with("continental_"):
		return "%s Championship" % id.trim_prefix("continental_")
	return id.capitalize()

func _page(title: String) -> RichTextLabel:
	var text := RichTextLabel.new()
	text.name = title
	text.bbcode_enabled = true
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("normal_font_size", 14)
	text.add_theme_font_size_override("bold_font_size", 15)
	_pages.add_child(text)
	return text
