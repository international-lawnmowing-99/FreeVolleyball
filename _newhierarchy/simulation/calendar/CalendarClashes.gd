class_name CalendarClashes
extends RefCounted

## Clash checks between the three calendars (C3.1): the domestic season (SeasonSchedule's and
## LiveSeason's dates), the club competitions (ClubCircuit) and the national teams'
## competitions (InternationalCircuit). It only finds clashes; nothing is moved. Plain data
## in, plain data out.
##
## The club and international competitions are each played whole on one day, but in the
## real world they last days or weeks, and a clash is about the real span. SPANS gives each
## competition's length in days (first guesses from the 2024–2026 editions; see the
## constants), and span_of() turns a competition into its first and last day.
##
## Kinds of clash:
## - **same_day:** a club has two domestic matches on one day (a league round and a cup round).
## - **club_competition:** a club entered in a club competition has a domestic match within
##   its span.
## - **national_team:** a nation's competition span holds a domestic match of a club with
##   one of that national team's players. In the career the called-up players miss those
##   matches (C5.4.1, NationalDuty), so these show where that happens.
## - **international_overlap:** a nation is entered in two international competitions whose
##   spans overlap.

## Days each competition lasts, by id. Club competitions are played on the day they end
## (ClubCircuit), except the Club World Championship, which starts on its day; national
## competitions start on their day (InternationalCircuit). First guesses:
## - Club World Championship: 16–21 December 2025, 6 days.
## - CSV South American Club Championship: about 5 days in February.
## - CAVB African Club Championship: about 11 days, late April to early May.
## - AVC Champions League: about 7 days in May.
## - CEV Champions League: the Final Four weekend, 2 days (its pool and knockout matches,
##   midweek from November to March, aren't modelled as dates yet).
## - VNL: 2025 ran from 11 June to 3 August (54 days); 2024, an Olympic year, from 21 May to
##   30 June (41 days). Since C5.3 span_of() takes its days from InternationalCircuit's
##   vnl_schedule(), which matches these, and a played VNL's clash entries are its three
##   weeks and its Final Eight (international_entries()), not the gaps between them.
## - Olympics: 15–30 July (16 days). World Championship: 12–28 September 2025 (19 days from
##   InternationalCircuit's 10 September).
## - Continental championships: Europe about 18 days, Asia and Africa about 10, NORCECA 7,
##   South America 5. Asian Games about 15 days, Pan American Games about 10.
## - C5.1: Commonwealth Games 11 days (Glasgow 2026, 23 July – 2 August), Arab Games 11
##   (Algeria 2023, 5–15 July), Pacific Games 12 (Apia 2019's volleyball), European Games 15
##   (Baku 2015's volleyball, 13–27 June), African Games 11 (Rabat 2019's volleyball).
## - C5.2: the continental Olympic qualifiers (played only when
##   InternationalCircuit.olympic_qualifiers is on), in January of an Olympic year, take their
##   days from InternationalCircuit.OLYMPIC_QUALIFIERS (3 to 6, Tokyo 2020's); they are the
##   only national-team competitions in the club season.
## - Europe's championship qualifier: its last window, 5 days in mid-August.
const SPANS := {
	"club_world_championship": 6,
	"club_CSV": 5,
	"club_CAVB": 11,
	"club_AVC": 7,
	"club_CEV": 2,
	"vnl": 54,
	"vnl_olympic": 41,
	"olympics": 16,
	"world_championship": 19,
	"continental_CEV": 18,
	"continental_AVC": 10,
	"continental_CAVB": 10,
	"continental_NORCECA": 7,
	"continental_CSV": 5,
	"asian_games": 15,
	"pan_american_games": 10,
	"commonwealth_games": 11,
	"arab_games": 11,
	"pacific_games": 12,
	"european_games": 15,
	"african_games": 11,
	# EuroVolley 2026's qualifier: its last window, 13–17 August 2025.
	"continental_qualifier_CEV": 5,
}
## Competitions whose day (ClubCircuit's "start_day") is their last day, not their first.
const ENDS_ON_DAY := ["club_CSV", "club_CAVB", "club_AVC", "club_CEV"]

## A competition's first and last day (inclusive), from its id and "start_day".
static func span_of(competition: Dictionary) -> Vector2i:
	var id := str(competition.get("id", ""))
	var day := int(competition.get("start_day", 0))
	var key := id
	if id == "vnl":
		var schedule := InternationalCircuit.vnl_schedule(int(GameDate.to_ymd(day)["year"]))
		return Vector2i((schedule["weeks"][0] as Vector2i).x, (schedule["finals"] as Vector2i).y)
	# C5.2: an Olympic qualifier's length is in InternationalCircuit.OLYMPIC_QUALIFIERS.
	if id.begins_with(InternationalCircuit.OLYMPIC_QUALIFIER_PREFIX):
		var qualifier: Dictionary = InternationalCircuit.OLYMPIC_QUALIFIERS.get(id.trim_prefix(InternationalCircuit.OLYMPIC_QUALIFIER_PREFIX), {})
		return Vector2i(day, day + int(qualifier.get("days", 1)) - 1)
	var length := int(SPANS.get(key, 1))
	if ENDS_ON_DAY.has(id):
		return Vector2i(day - length + 1, day)
	return Vector2i(day, day + length - 1)

## Every clash between:
## - `domestic`: dated domestic matches, [{"day", "home", "away", "competition"}] (as
##   SeasonSchedule.date_results gives them, with the competition id added);
## - `club_entries`: [{"id", "span": Vector2i, "teams": [club ids]}];
## - `international_entries`: [{"id", "span": Vector2i, "teams": [nation ids]}];
## - `squad_clubs`: nation id -> {club id: how many of its national team's players it has}.
## Returns [{"kind", "team", "day", "competition", "other"}] in a stable order (by day, then
## kind, team and competition); "team" is a club id, or a nation id for national clashes.
static func find(domestic: Array, club_entries: Array, international_entries: Array,
		squad_clubs: Dictionary) -> Array[Dictionary]:
	var clashes: Array[Dictionary] = []
	# Each club's domestic match days: club id -> day -> [competition ids].
	var days_of := {}
	for match in domestic:
		for club in [str(match["home"]), str(match["away"])]:
			if not days_of.has(club):
				days_of[club] = {}
			var on_day: Dictionary = days_of[club]
			var day := int(match["day"])
			if not on_day.has(day):
				on_day[day] = []
			(on_day[day] as Array).append(str(match.get("competition", "")))
	for club in days_of:
		for day in days_of[club]:
			var competitions: Array = days_of[club][day]
			if competitions.size() > 1:
				clashes.append(_clash("same_day", club, day, competitions[0], competitions[1]))
	for entry in club_entries:
		var span: Vector2i = entry["span"]
		for club in entry["teams"]:
			for day in _days_in(days_of.get(str(club), {}), span):
				clashes.append(_clash("club_competition", str(club), day, str(entry["id"]), days_of[str(club)][day][0]))
	for entry in international_entries:
		var span: Vector2i = entry["span"]
		for nation in entry["teams"]:
			# One clash per day: the first club (in id order) with a match that day.
			var clubs: Array = (squad_clubs.get(str(nation), {}) as Dictionary).keys()
			clubs.sort()
			var seen := {}
			for club in clubs:
				for day in _days_in(days_of.get(str(club), {}), span):
					if not seen.has(day):
						seen[day] = true
						clashes.append(_clash("national_team", str(nation), day, str(entry["id"]), str(club)))
	for i in range(international_entries.size()):
		for j in range(i + 1, international_entries.size()):
			var a: Dictionary = international_entries[i]
			var b: Dictionary = international_entries[j]
			var first := maxi((a["span"] as Vector2i).x, (b["span"] as Vector2i).x)
			var last := mini((a["span"] as Vector2i).y, (b["span"] as Vector2i).y)
			if first > last:
				continue
			for nation in a["teams"]:
				if (b["teams"] as Array).has(nation):
					clashes.append(_clash("international_overlap", str(nation), first, str(a["id"]), str(b["id"])))
	clashes.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if int(x["day"]) != int(y["day"]):
			return int(x["day"]) < int(y["day"])
		var kx := "%s|%s|%s|%s" % [x["kind"], x["team"], x["competition"], x["other"]]
		var ky := "%s|%s|%s|%s" % [y["kind"], y["team"], y["competition"], y["other"]]
		return kx < ky)
	return clashes

## How many clashes of each kind: kind -> count.
static func count_by_kind(clashes: Array) -> Dictionary:
	var counts := {}
	for clash in clashes:
		counts[clash["kind"]] = int(counts.get(clash["kind"], 0)) + 1
	return counts

## The club competitions of the season starting in `year` that `circuit` has played, as
## entries for find().
static func club_entries(circuit: ClubCircuit, year: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for competition in ClubCircuit.competitions_in(year):
		var on_year := int(GameDate.to_ymd(int(competition["start_day"]))["year"])
		var played: Dictionary = circuit.history.get("%d|%s" % [on_year, competition["id"]], {})
		if played.is_empty():
			continue
		entries.append({"id": competition["id"], "span": span_of(competition), "teams": played["entrants"]})
	return entries

## The international competitions of `year` that `circuit` has played, as entries for find().
static func international_entries(circuit: InternationalCircuit, year: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for competition in InternationalCircuit.competitions_in(year):
		var played: Dictionary = circuit.history.get("%d|%s" % [year, competition["id"]], {})
		if played.is_empty():
			continue
		if played.has("weeks"):
			# C5.3: the VNL's teams are busy in its weeks and, for the top eight, the Final Eight.
			for week in played["weeks"]:
				entries.append({"id": competition["id"], "span": Vector2i(int(week["start_day"]), int(week["end_day"])),
					"teams": played["entrants"]})
			var finals: Dictionary = played.get("finals", {})
			if not finals.is_empty():
				entries.append({"id": competition["id"], "span": Vector2i(int(finals["start_day"]), int(finals["end_day"])),
					"teams": (played["ranking"] as Array).slice(0, 8)})
			continue
		entries.append({"id": competition["id"], "span": span_of(competition), "teams": played["entrants"]})
	return entries

## For each national team, the clubs its players play for and how many: nation id ->
## {club id: count}. Players without a club (free agents) are left out.
static func squad_clubs(world: SimulationWorldState) -> Dictionary:
	var club_of := {}
	for club in world.clubs:
		if club.team == null:
			continue
		for athlete in club.team.match_players:
			club_of[athlete] = club.id
	var result := {}
	for nation in world.national_team_by_nation:
		var team: TeamData = world.national_team_by_nation[nation]
		var clubs := {}
		for athlete in team.match_players:
			if club_of.has(athlete):
				clubs[club_of[athlete]] = int(clubs.get(club_of[athlete], 0)) + 1
		result[nation] = clubs
	# W1.3: Great Britain's Olympic squad comes from the home nations' players.
	var great_britain := InternationalCircuit.great_britain_team(world)
	if great_britain != null:
		var clubs := {}
		for athlete in great_britain.match_players:
			if club_of.has(athlete):
				clubs[club_of[athlete]] = int(clubs.get(club_of[athlete], 0)) + 1
		result[InternationalCircuit.GREAT_BRITAIN] = clubs
	return result

## Every domestic match of SeasonRunner `outcomes` for the season starting in `year`, dated
## as SeasonSchedule dates them, as matches for find(). `paused` is LiveSeason's (nation ->
## [Vector2i]): the leagues keep off those days.
static func domestic_matches(outcomes: Dictionary, year: int, paused: Dictionary = {}, cup_paused: Dictionary = {}) -> Array:
	var matches: Array = []
	var nation_ids: Array = outcomes.keys()
	nation_ids.sort()
	for nation_id in nation_ids:
		var outcome: Dictionary = outcomes[nation_id]
		for league_outcome in outcome.get("leagues", []):
			for result in SeasonSchedule.date_results(league_outcome["results"], "league", year, paused.get(nation_id, [])):
				matches.append({"day": result["day"], "home": result["home"], "away": result["away"],
					"competition": str(league_outcome["league"])})
		if outcome.has("cup"):
			for result in SeasonSchedule.date_results(outcome["cup"]["results"], "cup", year, cup_paused.get(nation_id, [])):
				matches.append({"day": result["day"], "home": result["home"], "away": result["away"],
					"competition": "%s-CUP" % nation_id})
	return matches

static func _days_in(days: Dictionary, span: Vector2i) -> Array:
	var found: Array = []
	for day in days:
		if int(day) >= span.x and int(day) <= span.y:
			found.append(int(day))
	found.sort()
	return found

static func _clash(kind: String, team: String, day: int, competition: String, other: String) -> Dictionary:
	return {"kind": kind, "team": team, "day": day, "competition": competition, "other": other}
