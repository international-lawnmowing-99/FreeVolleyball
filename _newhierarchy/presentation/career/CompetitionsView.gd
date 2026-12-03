class_name CompetitionsView
extends TabContainer

## Competition and world browsing (G6), in five tabs:
## - **Tables:** every league tier of the human club's nation, so far.
## - **Fixtures:** the club's results this season in every competition, and its next match.
## - **Brackets:** the knockout rounds so far (the national cup and the league play-offs).
## - **World ranking:** the national teams' ranking (C6), the club's nation marked.
## - **Champions:** the club and national-team competitions the world has recorded (C4,
##   C5) and every season's domestic champions and cup winners (CareerLoop.honours).
## It only reads the career (AGENTS.md rule 4).

const RANKING_SHOWN := 40

var _tables: RichTextLabel
var _fixtures: RichTextLabel
var _brackets: RichTextLabel
var _ranking: RichTextLabel
var _champions: RichTextLabel

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tables = _page("Tables")
	_fixtures = _page("Fixtures")
	_brackets = _page("Brackets")
	_ranking = _page("World ranking")
	_champions = _page("Champions")

func show_career(loop: CareerLoop, nation_id: String, club_id: String = "") -> void:
	var names := {}
	for club in loop.world.clubs:
		names[club.id] = club.name
	_tables.text = tables_text(loop, nation_id, names)
	_fixtures.text = fixtures_text(loop, club_id, names)
	_brackets.text = brackets_text(loop, nation_id, names)
	_ranking.text = ranking_text(loop, nation_id)
	_champions.text = champions_text(loop, nation_id, names)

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
	add_child(text)
	return text
