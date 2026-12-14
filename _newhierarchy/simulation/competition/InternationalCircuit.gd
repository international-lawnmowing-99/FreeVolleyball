class_name InternationalCircuit
extends RefCounted

## The national teams' year (C5): which international competitions happen in a year,
## when, who qualifies (the GDD's rules), playing them, and the world ranking and
## history they leave behind. Plain data in, plain data out, so a save can keep it (P1).
##
## The cycle follows FIVB's 2025–2028 calendar and the 2025/26 editions (real-world data,
## user 2026-12-03):
## - **Nations League (VNL)** every year: VNL_SIZE members, twelve matches each in three
##   weeks of three pools of six, each pool in one of its members' cities (C5.3,
##   vnl_schedule()), then a Final Eight (from 10 June; from 20 May in an Olympic year, as in
##   2024). The Final Eight's
##   host, drawn from the members, plays it even when it finishes outside the top eight
##   (it takes the eighth place). The last is replaced by the highest-ranked nation not
##   in it.
## - **Olympic Games** every four years (OLYMPIC_YEAR_ANCHOR, +4, …), from mid-July (LA28:
##   15–30 July): the host, each continental champion from two years before, the top three
##   of the previous year's World Championship not already in, then the top three of the
##   ranking, twelve in all: LA28's real route (FIVB, 11 December 2025), which has no indoor
##   Olympic qualifiers.
## - **Continental Olympic qualifiers** (C5.2, OLYMPIC_QUALIFIERS) are kept but not played
##   (`olympic_qualifiers`, off; user 2026-12-14): a past route (Tokyo 2020's, in January of
##   an Olympic year, in the club season) for a future qualification cycle that brings them
##   back. When on, each confederation's winner takes its Olympic place instead of its
##   continental champion, and C5.4.1 takes its called-up players out of their clubs.
## - **Continental championship qualifiers** (CONTINENTAL_QUALIFIERS) in August of the year
##   before a continental championship, as the real ones are: Europe's only for now
##   (EuroVolley 2026's: pools of three, home and away, the winners and best runners-up
##   joining the nations that go straight in). They fall between club seasons, so nobody
##   misses club matches for them.
## - **Continental championships** in even years, in late August and September, each with
##   its own size and shape (CONTINENTAL, from the 2026 men's editions): Europe 24 in four
##   pools of six with a round of 16; Asia 12; Africa 16, seeded in pools and all into a
##   round of 16; NORCECA 8; South America 6.
## - **World Championship** in odd years (FIVB now calls it the World Cup), from
##   10 September: the host, the holder, the top three of each continental championship
##   of the year before, the rest by ranking, 32 in eight pools of four and a round of 16.
## - **Multi-sport games** (MULTI_SPORT): the Asian Games two years before an Olympics
##   (2026: from 27 September) and the Pan American Games the year before (2027: from
##   24 July). They give no ranking points (decision 55). When one overlaps the VNL (the Pan
##   American Games do), each VNL member sends its second team (decision 54): its best
##   players outside the national squad, entered as "<nation>/B" (SECOND_TEAM_SUFFIX).
##   C5.1 adds the other multi-sport games, each every four years with men's and women's
##   tournaments: the Commonwealth Games two years before an Olympics (2026: from 23 July;
##   the home nations, not Great Britain, decision 68), and the year before an Olympics the
##   Arab Games (from 5 July), Pacific Games (from 7 July), European Games (from 20 June; the
##   home nations too since W1.3) and African Games (from 20 August). A games with a
##   "nations" list takes only those nations (a membership, not a confederation); "exclude"
##   leaves nations out of its confederations.
## - **Great Britain** (W1.3, decision 68) plays the Olympics only: a home nation (England,
##   Scotland, Wales, Northern Ireland) that qualifies qualifies Great Britain instead, which
##   takes one place however many of them do, and its squad is picked from all four nations'
##   players (great_britain_team). It has no ranking and enters nothing else; its Olympic
##   matches give nobody ranking points.
## Every random roll (hosts) uses the RNG passed in.

const OLYMPIC_YEAR_ANCHOR := 2028
const VNL_SIZE := 18
const WORLD_CHAMPIONSHIP_SIZE := 32
const OLYMPICS_SIZE := 12
## Start dates (month, day). Club seasons (C3) run from autumn to spring around these.
const VNL_START := Vector2i(6, 10)
const VNL_START_OLYMPIC := Vector2i(5, 20)
const OLYMPICS_START := Vector2i(7, 15)
## C5.3: the VNL's preliminary weeks and Final Eight, as days after its start, and how many
## days each lasts. From the 2025 men's edition (weeks 11–15 June, 25–29 June and 16–20 July,
## the Final Eight 30 July to 3 August) and the Olympic year 2024 (21–26 May, 4–9 June and
## 18–23 June, the Final Eight 27–30 June). The women's weeks run a week earlier in the real
## calendar; one calendar serves both here.
const VNL_WEEK_OFFSETS := [0, 14, 35]
const VNL_WEEK_OFFSETS_OLYMPIC := [0, 14, 28]
const VNL_WEEK_DAYS := 5
const VNL_WEEK_DAYS_OLYMPIC := 6
const VNL_FINALS_OFFSET := 49
const VNL_FINALS_OFFSET_OLYMPIC := 37
const VNL_FINALS_DAYS := 5
const VNL_FINALS_DAYS_OLYMPIC := 4
const WORLD_CHAMPIONSHIP_START := Vector2i(9, 10)
## Each confederation's championship: start, size, pools and how many go through per pool.
const CONTINENTAL := {
	"CEV": {"start": Vector2i(9, 9), "size": 24, "pools": 4, "advance": 4},
	"AVC": {"start": Vector2i(9, 4), "size": 12, "pools": 4, "advance": 2},
	"CAVB": {"start": Vector2i(9, 15), "size": 16, "pools": 4, "advance": 4},
	"NORCECA": {"start": Vector2i(9, 11), "size": 8, "pools": 2, "advance": 4},
	"CSV": {"start": Vector2i(9, 15), "size": 6, "pools": 1, "advance": 4},
}
## Multi-sport games: the years before an Olympics they fall in (Olympic year minus
## "before"), the confederations that enter (or, narrower, the "nations" that may, and the
## nations "exclude"d), start, size and shape. C5.1's games are first guesses from their
## recent editions (CHANGELOG C5.1): the African Games' volleyball (Rabat 2019, from about
## 20 August; Accra 2024 slipped to March); the European Games as at Baku 2015, the only
## edition with indoor volleyball (12 teams, two pools of six, quarter-finals); the Pacific
## Games as at Apia 2019 (July; Honiara 2023 was late November); the Arab Games as at Algeria
## 2023 (July); the Commonwealth Games on Glasgow 2026's dates, though indoor volleyball has
## never been on their programme (the GDD lists them, so they are in).
const MULTI_SPORT := {
	"asian_games": {"name": "Asian Games", "before": 2, "confederations": ["AVC"], "start": Vector2i(9, 27),
		"size": 16, "pools": 4, "advance": 2},
	"pan_american_games": {"name": "Pan American Games", "before": 1, "confederations": ["NORCECA", "CSV"],
		"start": Vector2i(7, 24), "size": 8, "pools": 2, "advance": 2},
	"commonwealth_games": {"name": "Commonwealth Games", "before": 2,
		"confederations": ["CAVB", "AVC", "CEV", "NORCECA", "CSV"], "nations": COMMONWEALTH,
		"start": Vector2i(7, 23), "size": 12, "pools": 2, "advance": 4},
	"arab_games": {"name": "Arab Games", "before": 1, "confederations": ["CAVB", "AVC"], "nations": ARAB_LEAGUE,
		"start": Vector2i(7, 5), "size": 8, "pools": 2, "advance": 2},
	"pacific_games": {"name": "Pacific Games", "before": 1, "confederations": ["AVC"], "nations": PACIFIC_GAMES,
		"start": Vector2i(7, 7), "size": 8, "pools": 2, "advance": 2},
	"european_games": {"name": "European Games", "before": 1, "confederations": ["CEV"],
		"start": Vector2i(6, 20), "size": 12, "pools": 2, "advance": 4},
	"african_games": {"name": "African Games", "before": 1, "confederations": ["CAVB"],
		"start": Vector2i(8, 20), "size": 10, "pools": 2, "advance": 2},
}
## C5.2: the continental Olympic qualifiers, one per confederation in January of an Olympic
## year: start, days, size, and pools with how many go through per pool (one pool: a round
## robin whose top team wins). The real route for LA28 has no indoor qualifiers (the
## continental champions of 2026 qualify instead); these follow the last route that had
## continental ones, Tokyo 2020's men's tournaments (first guesses): Europe in Berlin 5–10
## January 2020 (8 teams, two pools of four, semi-finals), Asia in Jiangmen 7–12 January (8,
## the same), Africa in Cairo 5–9 January (5, a round robin), NORCECA in Vancouver 10–12
## January (4, a round robin) and South America in Bogotá 10–12 January (4, a round robin).
const OLYMPIC_QUALIFIERS := {
	"CEV": {"start": Vector2i(1, 5), "days": 6, "size": 8, "pools": 2, "advance": 2},
	"AVC": {"start": Vector2i(1, 7), "days": 6, "size": 8, "pools": 2, "advance": 2},
	"CAVB": {"start": Vector2i(1, 5), "days": 5, "size": 5, "pools": 1, "advance": 0},
	"NORCECA": {"start": Vector2i(1, 10), "days": 3, "size": 4, "pools": 1, "advance": 0},
	"CSV": {"start": Vector2i(1, 10), "days": 3, "size": 4, "pools": 1, "advance": 0},
}
const OLYMPIC_QUALIFIER_PREFIX := "olympic_qualifier_"
## Whether the continental Olympic qualifiers (C5.2) are played. Off: LA28's route has none
## (user 2026-12-14). Kept so a future qualification cycle can bring them back; tests of C5.2
## and C5.4.1 turn it on and back off.
static var olympic_qualifiers := false
## Continental championship qualifiers, played in August of the year before the championship
## (so between club seasons). Europe's follows EuroVolley 2026's (CEV; Wikipedia's "2026 Men's
## European Volleyball Championship qualification"): seven pools of three, a double round
## robin played in windows from August 2024 to its last matches on 13–17 August 2025, the
## seven winners and five best runners-up joining twelve nations that go straight in (the
## hosts and the best of the previous edition; here the previous edition's top twelve, or the
## best ranked when there was none). Played whole on the last window's first day here. Other
## confederations fill their championships by ranking, as before (Asia's 2026 entrants were
## also confirmed by the AVC, not played for).
const CONTINENTAL_QUALIFIERS := {
	"CEV": {"start": Vector2i(8, 13), "days": 5, "pools": 7, "pool_size": 3, "best_runners_up": 5,
		"direct": 12},
}
const CONTINENTAL_QUALIFIER_PREFIX := "continental_qualifier_"
## C5.1.1 (decision 82): indoor volleyball joins the Commonwealth Games in this year.
const COMMONWEALTH_VOLLEYBALL_FROM := 2034
## C5.1: memberships that aren't a confederation, as nation ids in Data/nations.json (nations
## the data lacks, such as Jersey, Niue or Wallis and Futuna, are left out).
## The Commonwealth's members and the home nations and territories that send their own teams
## to its Games; Great Britain doesn't play them (decision 68).
const COMMONWEALTH: Array[String] = [
	"BOT", "CMR", "GAB", "GAM", "GHA", "KEN", "LES", "MWI", "MRI", "MOZ", "NAM", "NGA", "RWA", "SEY",
	"SLE", "RSA", "SWZ", "TAN", "TOG", "UGA", "ZAM",
	"BAN", "BRU", "IND", "MAS", "MDV", "PAK", "SIN", "SRI",
	"AIA", "ATG", "BAH", "BRB", "BLZ", "BER", "VGB", "CAN", "CAY", "DMA", "GRN", "GUY", "JAM", "MSR",
	"SKN", "LCA", "VIN", "TRI", "TCA",
	"CYP", "MLT", "GIB", "ENG", "SCO", "WAL", "NIR",
	"AUS", "COK", "FIJ", "KIR", "NRU", "NZL", "PNG", "SAM", "SOL", "TGA", "TUV", "VAN",
]
## The Arab League's members, in Africa (CAVB) and Asia (AVC).
const ARAB_LEAGUE: Array[String] = [
	"ALG", "COM", "DJI", "EGY", "LBY", "MTN", "MAR", "SOM", "SDN", "TUN",
	"BHR", "IRQ", "JOR", "KUW", "LBN", "OMA", "PLE", "QAT", "KSA", "SYR", "UAE", "YEM",
]
## The Pacific Community's members that play the Pacific Games; Australia and New Zealand
## don't enter its volleyball.
const PACIFIC_GAMES: Array[String] = [
	"ASA", "COK", "FIJ", "GUM", "KIR", "MHL", "FSM", "NRU", "NCL", "PLW", "PNG", "SAM", "SOL", "TAH",
	"TGA", "TUV", "VAN",
]
## England, Scotland, Wales and Northern Ireland, whom Great Britain plays the Olympics for
## (W1.3, decision 68); they play everything else as themselves.
const HOME_NATIONS: Array[String] = NationCatalogue.HOME_NATIONS
const GREAT_BRITAIN := NationCatalogue.GREAT_BRITAIN
## Ranking points a national team starts with: BASE + PER_RATING × (its starting six's
## mean overall − the world's mean), at least 0. Only used when the ranking is empty.
const STARTING_POINTS_BASE := 200.0
const STARTING_POINTS_PER_RATING := 10.0
## Hosts are drawn from the best-ranked share of the eligible nations.
const HOST_POOL_SHARE := 0.4
var ranking := WorldRanking.new()
var vnl_members: Array[String] = []
## "year|competition id" -> {"entrants" (seeding order), "host", "ranking" (final order),
## "champion", "start_day", "stages" (its tables and bracket, CompetitionSummary; G6.1)}.
## The VNL's entry also has (C5.3) "weeks": [{"start_day", "end_day", "pools": [{"host",
## "teams"}]}] and "finals": {"start_day", "end_day"}; entries saved before C5.3 have neither.
var history: Dictionary = {}
## The second teams of the competition being played, "<nation>/B" -> TeamData (decision 54).
## Built when a competition needs them and not saved: a regenerated team is the same.
var second_teams: Dictionary = {}
## C5.4: the players who declined the competition being played (athlete -> true), kept out of
## its second teams too. Not saved: it lasts one competition.
var declined_now: Dictionary = {}
## C5.2: "<year>" -> the Olympic host of that year, drawn when its first qualifier is played
## (so the qualifiers can leave it out) or else when the Olympics are. Saves from before have
## none and draw it at the Olympics, as before.
var olympic_hosts: Dictionary = {}
## C5.3.1: the VNL being played week by week in the career, from its first week to its Final
## Eight ({} otherwise): {"year", "start_day", "kind", "teams" (seeding order), "host" (the
## Final Eight's), "declined" (nation -> athlete ids), "registered" (nation -> the athlete
## ids of its list), "results" (runner game key -> [[home, away] points per set], the
## preliminary matches played so far), "weeks_played"}. Saved, so a career saved between
## weeks plays on the same.
var vnl_live: Dictionary = {}
const SECOND_TEAM_SUFFIX := "/B"

static func is_olympic_year(year: int) -> bool:
	return posmod(year - OLYMPIC_YEAR_ANCHOR, 4) == 0

static func has_continental_championships(year: int) -> bool:
	return posmod(year, 2) == 0

static func has_world_championship(year: int) -> bool:
	return posmod(year, 2) == 1

## The competitions of `year` in the order they start: [{"id", "kind" (WorldRanking
## match weight), "start_day", "confederation" ("" for worldwide), "confederations"}].
static func competitions_in(year: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = [_competition("vnl", "nations_league", year,
		VNL_START_OLYMPIC if is_olympic_year(year) else VNL_START)]
	if is_olympic_year(year):
		list.append(_competition("olympics", "olympics", year, OLYMPICS_START))
		for confederation in NationCatalogue.CONFEDERATIONS if olympic_qualifiers else []:
			var qualifier := _competition(OLYMPIC_QUALIFIER_PREFIX + confederation, "olympic_qualification", year,
				OLYMPIC_QUALIFIERS[confederation]["start"])
			qualifier["confederation"] = confederation
			list.append(qualifier)
	if has_continental_championships(year):
		for confederation in NationCatalogue.CONFEDERATIONS:
			var entry := _competition("continental_%s" % confederation, "continental_championship", year,
				CONTINENTAL[confederation]["start"])
			entry["confederation"] = confederation
			list.append(entry)
	if has_continental_championships(year + 1):
		for confederation in CONTINENTAL_QUALIFIERS:
			var qualifier := _competition(CONTINENTAL_QUALIFIER_PREFIX + confederation, "continental_qualification", year,
				CONTINENTAL_QUALIFIERS[confederation]["start"])
			qualifier["confederation"] = confederation
			list.append(qualifier)
	if has_world_championship(year):
		list.append(_competition("world_championship", "world_championship", year, WORLD_CHAMPIONSHIP_START))
	for id in MULTI_SPORT:
		var games: Dictionary = MULTI_SPORT[id]
		if posmod(year - OLYMPIC_YEAR_ANCHOR, 4) == 4 - int(games["before"]) and _games_has_volleyball(id, year):
			var entry := _competition(id, "multi_sport", year, games["start"])
			entry["confederations"] = (games["confederations"] as Array).duplicate()
			list.append(entry)
	# In date order; on the same day, as listed (stable).
	var indexed: Array = []
	for i in range(list.size()):
		indexed.append([list[i], i])
	indexed.sort_custom(func(a: Array, b: Array) -> bool:
		var day_a := int(a[0]["start_day"])
		var day_b := int(b[0]["start_day"])
		return day_a < day_b or (day_a == day_b and int(a[1]) < int(b[1])))
	var sorted: Array[Dictionary] = []
	for pair in indexed:
		sorted.append(pair[0])
	return sorted

## C5.1.1 (decision 82): whether a multi-sport games has indoor volleyball in `year`. The
## Commonwealth Games have never had it; in the game it joins them in 2034.
static func _games_has_volleyball(id: String, year: int) -> bool:
	return id != "commonwealth_games" or year >= COMMONWEALTH_VOLLEYBALL_FROM

## `year`'s competition `id` (from competitions_in), or {} if there is none that year.
static func competition_in(year: int, id: String) -> Dictionary:
	for competition in competitions_in(year):
		if str(competition["id"]) == id:
			return competition
	return {}

## A competition's name for news and pages, from its id.
static func title_of(id: String) -> String:
	match id:
		"vnl":
			return "Volleyball Nations League"
		"olympics":
			return "Olympic Games"
		"world_championship":
			return "World Championship"
	if MULTI_SPORT.has(id):
		return str(MULTI_SPORT[id]["name"])
	if id.begins_with(OLYMPIC_QUALIFIER_PREFIX):
		return "%s Olympic Qualifier" % id.trim_prefix(OLYMPIC_QUALIFIER_PREFIX)
	if id.begins_with(CONTINENTAL_QUALIFIER_PREFIX):
		return "%s Championship Qualifier" % id.trim_prefix(CONTINENTAL_QUALIFIER_PREFIX)
	if id.begins_with("continental_"):
		return "%s Championship" % id.trim_prefix("continental_")
	return id.capitalize()

## C5.3: the days of `year`'s VNL: {"weeks": [Vector2i(first day, last day)] for the three
## preliminary weeks, "finals": Vector2i for the Final Eight}.
static func vnl_schedule(year: int) -> Dictionary:
	var olympic := is_olympic_year(year)
	var start := GameDate.from_ymd(year, (VNL_START_OLYMPIC if olympic else VNL_START).x,
		(VNL_START_OLYMPIC if olympic else VNL_START).y)
	var week_days := VNL_WEEK_DAYS_OLYMPIC if olympic else VNL_WEEK_DAYS
	var weeks: Array[Vector2i] = []
	for offset in (VNL_WEEK_OFFSETS_OLYMPIC if olympic else VNL_WEEK_OFFSETS):
		weeks.append(Vector2i(start + int(offset), start + int(offset) + week_days - 1))
	var finals_start := start + (VNL_FINALS_OFFSET_OLYMPIC if olympic else VNL_FINALS_OFFSET)
	var finals_days := VNL_FINALS_DAYS_OLYMPIC if olympic else VNL_FINALS_DAYS
	return {"weeks": weeks, "finals": Vector2i(finals_start, finals_start + finals_days - 1)}

## Puts `year`'s competitions on the calendar as "international_competition" events. C5.3.1:
## the VNL as one event per preliminary week ("part": "week", "week": 0–2) and one for the
## Final Eight ("part": "finals"), each on its first day (play_on_day plays them). C5.4.1:
## each comes before that day's club matches (order -1), so the players it calls up miss them.
static func schedule(calendar: Calendar, year: int) -> void:
	for competition in competitions_in(year):
		if str(competition["id"]) != "vnl":
			calendar.schedule(int(competition["start_day"]), "international_competition", competition.duplicate(), [Calendar.FLAG_MATCHES],
				false, -1)
			continue
		var dates := vnl_schedule(year)
		for week in range((dates["weeks"] as Array).size()):
			var part := competition.duplicate()
			part["part"] = "week"
			part["week"] = week
			calendar.schedule((dates["weeks"][week] as Vector2i).x, "international_competition", part, [Calendar.FLAG_MATCHES], false, -1)
		var finals := competition.duplicate()
		finals["part"] = "finals"
		calendar.schedule((dates["finals"] as Vector2i).x, "international_competition", finals, [Calendar.FLAG_MATCHES], false, -1)

## Plays every competition of `year` in order with `play` (a CompetitionRunner play
## Callable over nation ids), updating the ranking after each, then moves teams in and out
## of the VNL. Returns the history entries of the year, in order.
func run_year(world: SimulationWorldState, year: int, play: Callable, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var played: Array[Dictionary] = []
	for competition in competitions_in(year):
		var entry := play_competition(world, year, competition, play, rng)
		if not entry.is_empty():
			played.append(entry)
	finish_year(world, year)
	return played

## C5.3.1: plays what a calendar event of `year` holds (schedule's): a whole competition, or
## one part of the VNL. Its first week starts it (host, entrants, call-ups and registered
## lists) and plays that week; each later week calls the squads up again from the registered
## lists and plays its matches; the Final Eight finishes it. A VNL without its weekly pools
## (other than eighteen teams) is played whole on its first week. Returns the history entry
## when a competition finishes; for a VNL week, {"id": "vnl", "part": "week", "week",
## "entrants", "declined" (the first week's), "table" (team ids, the table so far)}; {} if
## nothing was played.
func play_on_day(world: SimulationWorldState, year: int, competition: Dictionary, play: Callable,
		rng: RandomNumberGenerator) -> Dictionary:
	var part := str(competition.get("part", ""))
	if part == "":
		return play_competition(world, year, competition, play, rng)
	if part == "week" and int(competition.get("week", 0)) == 0:
		_prepare(world)
		var state := _vnl_begin(world, year, competition, rng)
		vnl_live = {}
		if state.is_empty():
			return {}
		if _vnl_weeks(state) == 0:
			return _vnl_finish(world, state, play, rng)
		vnl_live = state
	if vnl_live.is_empty() or int(vnl_live["year"]) != year:
		return {}
	if part == "finals":
		var entry := _vnl_finish(world, vnl_live, play, rng)
		vnl_live = {}
		return entry
	var week := int(competition.get("week", 0))
	if week != int(vnl_live["weeks_played"]) or week >= _vnl_weeks(vnl_live):
		return {}
	_vnl_week(world, vnl_live, week, play)
	return {"id": "vnl", "year": year, "part": "week", "week": week, "entrants": (vnl_live["teams"] as Array).duplicate(),
		"declined": vnl_live["declined"] if week == 0 else {}, "table": vnl_table()}

## C5.3.1: the table of the VNL being played (vnl_live), team ids best first; [] if none is.
func vnl_table() -> Array:
	if vnl_live.is_empty():
		return []
	var results: Array = []
	var kept: Dictionary = vnl_live["results"]
	var keys := kept.keys()
	keys.sort()
	for key in keys:
		var parts := str(key).split("|")
		results.append({"home": parts[parts.size() - 2], "away": parts[parts.size() - 1], "sets": _sets_from(kept[key])})
	var format := CompetitionFormat.nations_league()
	return Standings.compute(vnl_live["teams"], results, format.points_rule, format.tiebreakers).map(
		func(row: Dictionary) -> String: return str(row["team"]))

## Plays one of `year`'s competitions (from competitions_in) whole: run_year calls this for
## each, and the career (play_on_day) for all but the VNL's parts. Returns its history
## entry, or {} if fewer than two teams entered.
func play_competition(world: SimulationWorldState, year: int, competition: Dictionary, play: Callable,
		rng: RandomNumberGenerator) -> Dictionary:
	_prepare(world)
	var id := str(competition["id"])
	if id == "vnl":
		# C5.3.1: the same steps as the career's, one after another.
		var state := _vnl_begin(world, year, competition, rng)
		if state.is_empty():
			return {}
		for week in range(_vnl_weeks(state)):
			_vnl_week(world, state, week, play)
		return _vnl_finish(world, state, play, rng)
	var host := ""
	var teams: Array[String] = []
	if id.begins_with(OLYMPIC_QUALIFIER_PREFIX) or id.begins_with(CONTINENTAL_QUALIFIER_PREFIX):
		# C5.2: the Olympic host is known before the qualifiers, which leave it out. A
		# qualifier is hosted by one of its entrants, as in the real tournaments.
		if id.begins_with(OLYMPIC_QUALIFIER_PREFIX):
			olympic_host(world, year, rng)
		teams = entrants(world, competition, year)
		if teams.size() < 2:
			return {}
		host = _pick_from_best(teams, rng)
	else:
		host = olympic_host(world, year, rng) if id == "olympics" else _pick_host(world, competition, rng)
		teams = entrants(world, competition, year, host)
		if teams.size() < 2:
			return {}
	# W1.3: a home nation drawn to host the Olympics hosts them as Great Britain.
	if id == "olympics" and HOME_NATIONS.has(host):
		host = GREAT_BRITAIN
	# C5.4 (decision 66): each entrant calls up its squad for this competition.
	declined_now.clear()
	var declined := {}
	for nation_id in teams:
		var refusals := NationalCallUps.call_up_combined(world, nation_id, HOME_NATIONS, competition, year, rng) \
			if nation_id == GREAT_BRITAIN else NationalCallUps.call_up(world, nation_id, competition, year, rng)
		if not refusals.is_empty():
			declined[nation_id] = refusals.map(func(a: AthleteData) -> String: return a.athlete_id)
		for athlete in refusals:
			declined_now[athlete] = true
	teams = _with_second_teams(world, competition, year, teams)
	var format := _format_for(competition, teams.size(), _gender(world))
	var prefix := "%d|%s|" % [year, id]
	var keyed := func(home: String, away: String, game_key: String) -> Array:
		return play.call(home, away, prefix + game_key)
	var outcome := CompetitionRunner.run(format, teams, keyed)
	_rank(outcome["results"], str(competition["kind"]))
	var entry := {"year": year, "id": id, "entrants": teams, "host": host, "ranking": outcome["ranking"],
		"champion": outcome["champion"], "start_day": competition["start_day"],
		"stages": CompetitionSummary.compact(outcome), "declined": declined}
	if id.begins_with(CONTINENTAL_QUALIFIER_PREFIX):
		# Who went straight in, as it stood when the qualifier was played.
		entry["direct"] = _continental_direct(world, competition, year + 1)
		entry["qualified"] = (outcome["stages"][0]["through"] as Array).duplicate()
		# Pools only, so no final: the best pool winner heads it, for pages that name one.
		entry["champion"] = str((outcome["ranking"] as Array)[0])
	history["%d|%s" % [year, id]] = entry
	return entry

## The ranking seeded and the VNL's members set, before any competition is played.
func _prepare(world: SimulationWorldState) -> void:
	seed_ranking(world)
	if vnl_members.is_empty():
		vnl_members.assign(_ranked_nations(world).slice(0, VNL_SIZE))
	_drop_olympics_only(world)

## C5.3.1: the VNL's start. The Final Eight's host is drawn from the members (the VNL tours
## several countries); each entrant calls up its squad (C5.4) and registers its list for the
## tournament from those who accepted (NationalCallUps.register). Returns the state that
## _vnl_week and _vnl_finish play on (vnl_live's shape), or {} if fewer than two entered.
func _vnl_begin(world: SimulationWorldState, year: int, competition: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var host := _pick_vnl_host(world, rng)
	var teams := entrants(world, competition, year)
	if teams.size() < 2:
		return {}
	declined_now.clear()
	var declined := {}
	var registered := {}
	for nation_id in teams:
		var refusals := NationalCallUps.call_up(world, nation_id, competition, year, rng)
		if not refusals.is_empty():
			declined[nation_id] = refusals.map(func(a: AthleteData) -> String: return a.athlete_id)
		for athlete in refusals:
			declined_now[athlete] = true
		registered[nation_id] = NationalCallUps.register(world, nation_id, refusals)
	return {"year": year, "start_day": int(competition["start_day"]), "kind": str(competition["kind"]), "teams": teams,
		"host": host, "declined": declined, "registered": registered, "results": {}, "weeks_played": 0}

## How many preliminary weeks the VNL of `state` has: three with eighteen teams, else 0 (one
## stage played whole).
static func _vnl_weeks(state: Dictionary) -> int:
	return Fixtures.weekly_pools(state["teams"]).size()

## C5.3.1: one preliminary week: every entrant calls its squad for the week up from its
## registered list, the week's matches are played and kept, and the ranking takes them.
func _vnl_week(world: SimulationWorldState, state: Dictionary, week: int, play: Callable) -> void:
	_call_up_registered(world, state)
	var outcome := _vnl_run(world, state, play, week)
	_rank((outcome["results"] as Array).filter(func(result: Dictionary) -> bool:
		return _week_of(str(result["round"])) == week), str(state["kind"]))
	state["weeks_played"] = week + 1

## C5.3.1: the Final Eight (and any week not yet played, or the whole VNL when it has no
## weeks): the squads are called up from the registered lists again, the rest is played, the
## ranking takes what it hasn't, and the history entry is written.
func _vnl_finish(world: SimulationWorldState, state: Dictionary, play: Callable, rng: RandomNumberGenerator) -> Dictionary:
	_call_up_registered(world, state)
	var outcome := _vnl_run(world, state, play, VNL_SIZE)
	var played := int(state["weeks_played"])
	_rank((outcome["results"] as Array).filter(func(result: Dictionary) -> bool:
		return _week_of(str(result["round"])) < 0 or _week_of(str(result["round"])) >= played), str(state["kind"]))
	var year := int(state["year"])
	var entry := {"year": year, "id": "vnl", "entrants": state["teams"], "host": state["host"], "ranking": outcome["ranking"],
		"champion": outcome["champion"], "start_day": state["start_day"],
		"stages": CompetitionSummary.compact(outcome), "declined": state["declined"]}
	_add_vnl_weeks(entry, world, year, rng)
	history["%d|vnl" % year] = entry
	return entry

## Runs the VNL of `state` through CompetitionRunner: matches already played come from
## state["results"]; a preliminary week up to `last_week` (and every other match: the Final
## Eight, or the whole of a VNL without weeks) is played with `play`, its preliminary matches
## kept; a later week's matches get a stand-in result, never kept, so the run can finish.
## Fixtures don't depend on results, so a week's matches are the same in every run.
func _vnl_run(world: SimulationWorldState, state: Dictionary, play: Callable, last_week: int) -> Dictionary:
	var teams: Array = state["teams"]
	var format := _format_for({"id": "vnl", "kind": "nations_league"}, teams.size(), _gender(world))
	var host := str(state["host"])
	if teams.has(host):
		# The Final Eight's host plays it whatever its place (CompetitionRunner's "host").
		format.stages[0]["host"] = host
	var prefix := "%d|vnl|" % int(state["year"])
	var kept: Dictionary = state["results"]
	# Round robins may play on worker threads (P2), so the kept results are locked.
	var lock := Mutex.new()
	var keyed := func(home: String, away: String, game_key: String) -> Array:
		lock.lock()
		var found: Variant = kept.get(game_key)
		lock.unlock()
		if found != null:
			return _sets_from(found)
		var week := _week_of(game_key.get_slice("|", 1)) if game_key.begins_with("s0|") else -1
		if week > last_week:
			return [Vector2i(25, 0), Vector2i(25, 0), Vector2i(25, 0)]
		var sets: Array = play.call(home, away, prefix + game_key)
		if week >= 0:
			lock.lock()
			kept[game_key] = sets.map(func(v: Vector2i) -> Array: return [v.x, v.y])
			lock.unlock()
		return sets
	return CompetitionRunner.run(format, teams, keyed)

## The preliminary week (0–2) of a round label ("week 2 pool B round 6"), or -1.
static func _week_of(round_label: String) -> int:
	if not round_label.begins_with("week "):
		return -1
	return int(round_label.get_slice(" ", 1)) - 1

static func _sets_from(kept: Array) -> Array:
	return kept.map(func(pair: Array) -> Vector2i: return Vector2i(int(pair[0]), int(pair[1])))

## Each VNL entrant's squad for the coming matches, from its registered list (C5.3.1).
func _call_up_registered(world: SimulationWorldState, state: Dictionary) -> void:
	var registered: Dictionary = state["registered"]
	for nation_id in state["teams"]:
		NationalCallUps.call_up_registered(world, str(nation_id), registered.get(nation_id, []))

## W1.3: Great Britain isn't ranked, and nobody gains or loses points against it.
func _rank(results: Array, kind: String) -> void:
	ranking.apply_all(results.filter(func(result: Dictionary) -> bool:
		return str(result["home"]) != GREAT_BRITAIN and str(result["away"]) != GREAT_BRITAIN), kind)

## W1.3: a save from before may have Great Britain in the VNL; the best-ranked nation outside
## it takes its place.
func _drop_olympics_only(world: SimulationWorldState) -> void:
	if not vnl_members.has(GREAT_BRITAIN):
		return
	vnl_members.erase(GREAT_BRITAIN)
	for team in _ranked_nations(world):
		if not vnl_members.has(team):
			vnl_members.append(team)
			return

## After the year's last competition: the VNL's last place makes way.
func finish_year(world: SimulationWorldState, year: int) -> void:
	_relegate_and_promote(world, year)

## Who plays `competition` in `year`, in seeding order (best ranked first).
func entrants(world: SimulationWorldState, competition: Dictionary, year: int, host: String = "") -> Array[String]:
	var ranked := _ranked_nations(world)
	var chosen: Array[String] = []
	match str(competition["id"]):
		"vnl":
			chosen.assign(vnl_members.filter(func(id: String) -> bool: return ranked.has(id)))
		"olympics":
			_add(chosen, host, ranked)
			# C5.2: each confederation's place goes to its qualifier's winner; to its
			# continental champion from two years before when none was played (a save
			# from before C5.2, or a confederation with too few teams).
			for confederation in NationCatalogue.CONFEDERATIONS:
				var qualifier := "%d|%s%s" % [year, OLYMPIC_QUALIFIER_PREFIX, confederation]
				_add(chosen, champion_of(year, OLYMPIC_QUALIFIER_PREFIX + confederation) if history.has(qualifier)
					else champion_of(year - 2, "continental_%s" % confederation), ranked)
			for team in top_of(year - 1, "world_championship", 3):
				_add(chosen, team, ranked)
			var from_ranking := 0
			for team in ranked:
				if from_ranking >= 3:
					break
				if not chosen.has(team):
					chosen.append(team)
					from_ranking += 1
			_fill(chosen, ranked, OLYMPICS_SIZE)
			chosen = _with_great_britain(chosen, ranked)
		"world_championship":
			_add(chosen, host, ranked)
			_add(chosen, champion_of(year - 2, "world_championship"), ranked)
			for confederation in NationCatalogue.CONFEDERATIONS:
				for team in top_of(year - 1, "continental_%s" % confederation, 3):
					_add(chosen, team, ranked)
			_fill(chosen, ranked, WORLD_CHAMPIONSHIP_SIZE)
		var qualifier when qualifier.begins_with(CONTINENTAL_QUALIFIER_PREFIX):
			# The confederation's best-ranked nations after those going straight in.
			var direct := _continental_direct(world, competition, year + 1)
			var shape := _shape(competition)
			var members := ranked.filter(func(id: String) -> bool:
				return _eligible(world, competition, id) and not direct.has(id))
			_fill(chosen, members, int(shape["pools"]) * int(shape["pool_size"]))
		var championship when championship.begins_with("continental_") \
				and history.has("%d|%s%s" % [year - 1, CONTINENTAL_QUALIFIER_PREFIX, competition.get("confederation", "")]):
			# The host, those who went straight in, then the qualifier's pool winners and best
			# runners-up, then the ranking if places are left (a small world).
			var qualifier: Dictionary = history["%d|%s%s" % [year - 1, CONTINENTAL_QUALIFIER_PREFIX, competition["confederation"]]]
			var members := ranked.filter(func(id: String) -> bool: return _eligible(world, competition, id))
			_add(chosen, host, members)
			for team in qualifier.get("direct", []):
				_add(chosen, str(team), members)
			for team in qualifier.get("qualified", []):
				_add(chosen, str(team), members)
			_fill(chosen, members, _shape(competition).get("size", members.size()))
		var olympic_qualifier when olympic_qualifier.begins_with(OLYMPIC_QUALIFIER_PREFIX):
			# C5.2: the confederation's best-ranked nations not already at the Olympics.
			var qualified := olympic_qualified_before(year)
			var members := ranked.filter(func(id: String) -> bool:
				return _eligible(world, competition, id) and not qualified.has(id))
			_fill(chosen, members, int(_shape(competition).get("size", members.size())))
		_:
			var members := ranked.filter(func(id: String) -> bool: return _eligible(world, competition, id))
			_add(chosen, host, members)
			_fill(chosen, members, _shape(competition).get("size", members.size()))
	chosen = chosen.slice(0, _size_cap(str(competition["id"]), chosen.size()))
	# Seeding follows the ranking; Great Britain is seeded as its best home nation.
	chosen.sort_custom(func(a: String, b: String) -> bool: return _seed_of(a, ranked) < _seed_of(b, ranked))
	return chosen

## W1.3: the Olympic entrants `chosen` with its home nations, if any, replaced by one Great
## Britain place (where the first of them was), and the places they leave filled from the
## ranking by nations that aren't home nations.
static func _with_great_britain(chosen: Array[String], ranked: Array) -> Array[String]:
	var out: Array[String] = []
	for team in chosen:
		if HOME_NATIONS.has(team):
			if not out.has(GREAT_BRITAIN):
				out.append(GREAT_BRITAIN)
		elif not out.has(team):
			out.append(team)
	if out.size() == chosen.size():
		return out
	_fill(out, ranked.filter(func(id: String) -> bool: return not HOME_NATIONS.has(id)), OLYMPICS_SIZE)
	return out

## Where `team` is in `ranked` for seeding: Great Britain at its best home nation's place.
static func _seed_of(team: String, ranked: Array) -> int:
	if team != GREAT_BRITAIN:
		return ranked.find(team)
	var best := ranked.size()
	for nation_id in HOME_NATIONS:
		var index := ranked.find(nation_id)
		if index >= 0:
			best = mini(best, index)
	return best

## W1.3: Great Britain's Olympic squad, picked like a national team (WorldGenerator) from the
## home nations' players, and Great Britain's own in a world made before W1.3, best first,
## less any who declined the call-up (declined_now). Null if there aren't six.
static func great_britain_team(world: SimulationWorldState) -> TeamData:
	var nation: NationData = world.nations.get_nation(GREAT_BRITAIN) if world.nations != null else null
	if nation == null:
		nation = NationData.new()
		nation.id = GREAT_BRITAIN
		nation.name = "Great Britain"
	var taken: Dictionary = world.international_circuit.declined_now if world.international_circuit != null else {}
	var pool: Array = world.players.filter(func(a: AthleteData) -> bool:
		return (HOME_NATIONS.has(a.nationality_id) or a.nationality_id == GREAT_BRITAIN) and not taken.has(a))
	if pool.size() < 6:
		return null
	pool.sort_custom(func(x: AthleteData, y: AthleteData) -> bool:
		return x.overall() > y.overall() or (x.overall() == y.overall() and x.athlete_id < y.athlete_id))
	var squad_size := world.generation_settings.national_squad_size if world.generation_settings != null else 14
	var team := WorldGenerator.select_national_team(nation, pool, squad_size)
	return team if team.court_players.size() >= 6 else null

## C5.2: `year`'s Olympic host, drawn (as any host, from the best-ranked nations) the first
## time it is asked for and kept.
func olympic_host(world: SimulationWorldState, year: int, rng: RandomNumberGenerator) -> String:
	var key := str(year)
	if not olympic_hosts.has(key):
		olympic_hosts[key] = _pick_host(world, competition_in(year, "olympics"), rng)
	return str(olympic_hosts[key])

## C5.2: the nations already at `year`'s Olympics before its qualifiers (nation id -> true):
## the host, if drawn, and the previous year's World Championship top three. A home nation
## among them puts Great Britain in, so every home nation stays home (W1.3).
func olympic_qualified_before(year: int) -> Dictionary:
	var qualified := {}
	var host := str(olympic_hosts.get(str(year), ""))
	if host != "":
		qualified[host] = true
	for team in top_of(year - 1, "world_championship", 3):
		qualified[str(team)] = true
	for team in qualified.keys():
		if HOME_NATIONS.has(team) or team == GREAT_BRITAIN:
			for nation_id in HOME_NATIONS:
				qualified[nation_id] = true
	return qualified

## The nations that go straight into `confederation`'s championship of `year` without
## playing its qualifier: the previous edition's top `direct`, or the confederation's best
## ranked when there was none (a new world).
func _continental_direct(world: SimulationWorldState, qualifier: Dictionary, year: int) -> Array[String]:
	var confederation := str(qualifier["confederation"])
	var count := int(CONTINENTAL_QUALIFIERS[confederation]["direct"])
	var members := _ranked_nations(world).filter(func(id: String) -> bool: return _eligible(world, qualifier, id))
	var direct: Array[String] = []
	for team in top_of(year - 2, "continental_%s" % confederation, count):
		_add(direct, str(team), members)
	_fill(direct, members, count)
	return direct

func champion_of(year: int, id: String) -> String:
	return str(history.get("%d|%s" % [year, id], {}).get("champion", ""))

func top_of(year: int, id: String, count: int) -> Array:
	var final: Array = history.get("%d|%s" % [year, id], {}).get("ranking", [])
	return final.slice(0, count)

## Gives every national team starting points from its strength, if the ranking is empty.
func seed_ranking(world: SimulationWorldState) -> void:
	if not ranking.points.is_empty():
		return
	var strengths := {}
	var total := 0.0
	for nation_id in world.national_team_by_nation:
		if NationCatalogue.is_olympics_only(nation_id):
			continue
		var strength := _strength(world.national_team_by_nation[nation_id])
		strengths[nation_id] = strength
		total += strength
	if strengths.is_empty():
		return
	var mean := total / strengths.size()
	for nation_id in strengths:
		ranking.points[nation_id] = maxf(STARTING_POINTS_BASE + STARTING_POINTS_PER_RATING * (float(strengths[nation_id]) - mean), 0.0)

## A play Callable for national teams by nation id with the quick model (M11), seeded per
## game. Used for every international match until the play policy covers national teams.
## M11b.1 (decision 71): a match that a club in `watched` (club id -> true: the clubs an
## observer's staff follow) has an interest in, because one of its players is in either
## squad, is played with a box score for `on_result` (home, away, game key, MatchResult;
## maybe on a worker thread). Other matches, and every match when nobody watches, get none.
## The set scores are the same either way.
static func quick_play(world: SimulationWorldState, circuit_seed: int, watched: Dictionary = {},
		on_result: Callable = Callable()) -> Callable:
	var teams: Dictionary = world.national_team_by_nation
	var rules := RulesProfile.fivb_senior_event(_gender(world))
	# The watched clubs' players (athlete -> true). Club squads don't change while a
	# competition is played, so this is built once; the national squads are read per match,
	# as they are called up when the competition starts (C5.4).
	var followed := {}
	if on_result.is_valid():
		for club in world.clubs:
			if watched.has(club.id):
				for athlete in club.team.match_players:
					followed[athlete] = true
	var interested := func(team: TeamData) -> bool:
		for athlete in team.match_players:
			if followed.has(athlete):
				return true
		return false
	# Second teams ("<nation>/B", decision 54) are built on first use and kept for this
	# Callable; the same world gives the same second team as the circuit's.
	# Round robins may play on worker threads (P2), so the cache is locked.
	var seconds := {}
	var lock := Mutex.new()
	var team_for := func(id: String) -> TeamData:
		if teams.has(id) and id != GREAT_BRITAIN:
			return teams[id]
		lock.lock()
		if not seconds.has(id):
			# W1.3: Great Britain's Olympic squad comes from the home nations' players.
			seconds[id] = great_britain_team(world) if id == GREAT_BRITAIN else second_team(world, id.trim_suffix(SECOND_TEAM_SUFFIX))
		var team: TeamData = seconds[id]
		lock.unlock()
		return team
	return func(home: String, away: String, game_key: String) -> Array:
		var home_team: TeamData = team_for.call(home)
		var away_team: TeamData = team_for.call(away)
		var match_seed := absi(hash("%d|%s" % [circuit_seed, game_key]))
		if not followed.is_empty() and (interested.call(home_team) or interested.call(away_team)):
			var result := QuickMatchModel.play_result(home_team, away_team, rules, match_seed)
			on_result.call(home, away, game_key, result)
			return Array(result.set_scores)
		return QuickMatchModel.play(home_team, away_team, rules, match_seed)

func to_dict() -> Dictionary:
	return {"ranking": ranking.to_dict(), "vnl_members": vnl_members.duplicate(), "history": history.duplicate(true),
		"olympic_hosts": olympic_hosts.duplicate(), "vnl_live": vnl_live.duplicate(true)}

static func from_dict(data: Dictionary) -> InternationalCircuit:
	var circuit := InternationalCircuit.new()
	circuit.ranking = WorldRanking.from_dict(data.get("ranking", {}))
	# W1.3: a save from before had Great Britain ranked; it no longer is.
	circuit.ranking.points.erase(GREAT_BRITAIN)
	circuit.vnl_members.assign(data.get("vnl_members", []))
	circuit.history = (data.get("history", {}) as Dictionary).duplicate(true)
	circuit.olympic_hosts = (data.get("olympic_hosts", {}) as Dictionary).duplicate()
	circuit.vnl_live = (data.get("vnl_live", {}) as Dictionary).duplicate(true)
	return circuit

# --- internals ---------------------------------------------------------------

## `teams` with each VNL member replaced by its second team, when `competition` is a
## multi-sport games whose span overlaps the year's VNL (decision 54); unchanged otherwise.
## A nation without six more players keeps its national team.
func _with_second_teams(world: SimulationWorldState, competition: Dictionary, year: int, teams: Array[String]) -> Array[String]:
	second_teams.clear()
	if not MULTI_SPORT.has(str(competition["id"])):
		return teams
	var games := CalendarClashes.span_of(competition)
	var vnl := CalendarClashes.span_of(competition_in(year, "vnl"))
	if games.x > vnl.y or vnl.x > games.y:
		return teams
	var out: Array[String] = []
	for nation_id in teams:
		var team := second_team(world, nation_id) if vnl_members.has(nation_id) else null
		if team == null:
			out.append(nation_id)
			continue
		second_teams[nation_id + SECOND_TEAM_SUFFIX] = team
		out.append(nation_id + SECOND_TEAM_SUFFIX)
	return out

## A nation's second team: chosen like the national team (WorldGenerator) from its players
## outside the national squad, best first. Null when there aren't six of them.
static func second_team(world: SimulationWorldState, nation_id: String) -> TeamData:
	var first: TeamData = world.national_team_by_nation.get(nation_id)
	# C5.4: whoever declined the competition's call-up isn't in its second team either.
	var taken: Dictionary = world.international_circuit.declined_now.duplicate() if world.international_circuit != null else {}
	if first != null:
		for athlete in first.match_players:
			taken[athlete] = true
	var pool: Array = world.players.filter(func(a: AthleteData) -> bool:
		return a.nationality_id == nation_id and not taken.has(a))
	if pool.size() < 6:
		return null
	pool.sort_custom(func(x: AthleteData, y: AthleteData) -> bool:
		return x.overall() > y.overall() or (x.overall() == y.overall() and x.athlete_id < y.athlete_id))
	var squad_size := world.generation_settings.national_squad_size if world.generation_settings != null else 14
	var team := WorldGenerator.select_national_team(world.nations.get_nation(nation_id), pool, squad_size)
	if team.court_players.size() < 6:
		return null
	team.team_name += " B"
	return team

static func _competition(id: String, kind: String, year: int, start: Vector2i) -> Dictionary:
	return {"id": id, "kind": kind, "start_day": GameDate.from_ymd(year, start.x, start.y), "confederation": ""}

## Nations with a national team that can field six, best ranked first.
func _ranked_nations(world: SimulationWorldState) -> Array[String]:
	var nations: Array[String] = []
	for nation_id in world.national_team_by_nation:
		var team: TeamData = world.national_team_by_nation[nation_id]
		# W1.3: Great Britain (a world made before it still has a team) enters only through
		# its home nations, at the Olympics.
		if team.court_players.size() >= 6 and not NationCatalogue.is_olympics_only(nation_id):
			nations.append(nation_id)
	nations.sort_custom(func(a: String, b: String) -> bool:
		var x := ranking.points_of(a)
		var y := ranking.points_of(b)
		if not is_equal_approx(x, y):
			return x > y
		return a < b)
	return nations

## C5.3: the VNL entry's "weeks" (dates, pools and each pool's host) and "finals" (dates),
## when its preliminary round was played in weekly pools.
func _add_vnl_weeks(entry: Dictionary, world: SimulationWorldState, year: int, rng: RandomNumberGenerator) -> void:
	var teams: Array = entry["entrants"]
	var pools_by_week := Fixtures.weekly_pools(teams)
	if pools_by_week.is_empty():
		return
	var dates := vnl_schedule(year)
	var hosted := {}
	var weeks: Array = []
	for week_index in range(pools_by_week.size()):
		var span: Vector2i = dates["weeks"][week_index]
		var pools: Array = []
		for pool in pools_by_week[week_index]:
			var host := _pick_pool_host(world, pool, hosted, rng)
			hosted[host] = true
			pools.append({"host": host, "teams": (pool as Array).duplicate()})
		weeks.append({"start_day": span.x, "end_day": span.y, "pools": pools})
	entry["weeks"] = weeks
	var finals: Vector2i = dates["finals"]
	entry["finals"] = {"start_day": finals.x, "end_day": finals.y}

## A VNL pool's host (C5.3): one of its members, as in the real tournament, drawn from the
## best-ranked HOST_POOL_SHARE of those that haven't hosted a pool this year (any member,
## if all have).
func _pick_pool_host(world: SimulationWorldState, pool: Array, hosted: Dictionary, rng: RandomNumberGenerator) -> String:
	var ranked := _ranked_nations(world)
	var candidates: Array = pool.filter(func(id: String) -> bool: return not hosted.has(id))
	if candidates.is_empty():
		candidates = pool.duplicate()
	candidates.sort_custom(func(a: String, b: String) -> bool:
		var x := ranked.find(a)
		var y := ranked.find(b)
		x = ranked.size() if x < 0 else x
		y = ranked.size() if y < 0 else y
		return x < y or (x == y and a < b))
	var best := candidates.slice(0, maxi(ceili(candidates.size() * HOST_POOL_SHARE), 1))
	return best[rng.randi_range(0, best.size() - 1)]

## The VNL Final Eight's host: one of the best-ranked members (HOST_POOL_SHARE of them).
func _pick_vnl_host(world: SimulationWorldState, rng: RandomNumberGenerator) -> String:
	var members := _ranked_nations(world).filter(func(id: String) -> bool: return vnl_members.has(id))
	if members.is_empty():
		return ""
	var pool := members.slice(0, maxi(ceili(members.size() * HOST_POOL_SHARE), 1))
	return pool[rng.randi_range(0, pool.size() - 1)]

func _pick_host(world: SimulationWorldState, competition: Dictionary, rng: RandomNumberGenerator) -> String:
	return _pick_from_best(_ranked_nations(world).filter(func(id: String) -> bool:
		return _eligible(world, competition, id)), rng)

## One of the best-ranked HOST_POOL_SHARE of `ranked` (best first), or "" if it is empty.
static func _pick_from_best(ranked: Array, rng: RandomNumberGenerator) -> String:
	if ranked.is_empty():
		return ""
	var pool := ranked.slice(0, maxi(ceili(ranked.size() * HOST_POOL_SHARE), 1))
	return pool[rng.randi_range(0, pool.size() - 1)]

func _relegate_and_promote(world: SimulationWorldState, year: int) -> void:
	var final: Array = history.get("%d|vnl" % year, {}).get("ranking", [])
	if final.is_empty():
		return
	var last := str(final[final.size() - 1])
	for team in _ranked_nations(world):
		if not vnl_members.has(team):
			vnl_members.erase(last)
			vnl_members.append(team)
			return

static func _format_for(competition: Dictionary, teams: int, gender: RulesProfile.Gender) -> CompetitionFormat:
	match str(competition["kind"]):
		"nations_league":
			return CompetitionFormat.nations_league(gender)
		"olympics":
			return CompetitionFormat.olympics(gender)
		"world_championship":
			return CompetitionFormat.world_championship(gender)
	var shape := _shape(competition)
	var id := str(competition["id"])
	if id.begins_with(CONTINENTAL_QUALIFIER_PREFIX):
		return CompetitionFormat.championship_qualifier(id, title_of(id), teams, int(shape["pools"]),
			int(shape["best_runners_up"]), gender)
	if id.begins_with(OLYMPIC_QUALIFIER_PREFIX):
		return CompetitionFormat.olympic_qualifier(id, title_of(id), teams, int(shape["pools"]), gender)
	var name: String = str(MULTI_SPORT[id]["name"]) if MULTI_SPORT.has(id) else "Continental Championship"
	return CompetitionFormat.pools_then_knockout(id if MULTI_SPORT.has(id) else "continental_championship", name,
		teams, int(shape.get("pools", 1)), int(shape.get("advance", 2)), gender)

## The size and shape of a continental championship or multi-sport games.
static func _shape(competition: Dictionary) -> Dictionary:
	var id := str(competition["id"])
	if MULTI_SPORT.has(id):
		return MULTI_SPORT[id]
	if id.begins_with(CONTINENTAL_QUALIFIER_PREFIX):
		return CONTINENTAL_QUALIFIERS.get(id.trim_prefix(CONTINENTAL_QUALIFIER_PREFIX), {})
	if id.begins_with(OLYMPIC_QUALIFIER_PREFIX):
		return OLYMPIC_QUALIFIERS.get(id.trim_prefix(OLYMPIC_QUALIFIER_PREFIX), {})
	return CONTINENTAL.get(str(competition.get("confederation", "")), {})

## The confederations whose nations may enter (and host) `competition`; [] for worldwide.
static func _confederations(competition: Dictionary) -> Array:
	if competition.has("confederations"):
		return competition["confederations"]
	var confederation := str(competition.get("confederation", ""))
	return [] if confederation == "" else [confederation]

## Whether `nation_id` may enter (and host) `competition`: any nation for a worldwide one; a
## member of its confederations otherwise, narrowed by a multi-sport games' "nations" and
## "exclude" (C5.1).
static func _eligible(world: SimulationWorldState, competition: Dictionary, nation_id: String) -> bool:
	if NationCatalogue.is_olympics_only(nation_id):
		return false
	var confederations := _confederations(competition)
	if not confederations.is_empty() and not confederations.has(_confederation_of(world, nation_id)):
		return false
	var games: Dictionary = MULTI_SPORT.get(str(competition.get("id", "")), {})
	if games.has("nations") and not (games["nations"] as Array).has(nation_id):
		return false
	return not (games.get("exclude", []) as Array).has(nation_id)

func _size_cap(id: String, current: int) -> int:
	match id:
		"vnl":
			return VNL_SIZE
		"olympics":
			return OLYMPICS_SIZE
		"world_championship":
			return WORLD_CHAMPIONSHIP_SIZE
		_:
			return current

static func _add(chosen: Array[String], team: String, eligible: Array) -> void:
	if team != "" and eligible.has(team) and not chosen.has(team):
		chosen.append(team)

static func _fill(chosen: Array[String], ranked: Array, size: int) -> void:
	for team in ranked:
		if chosen.size() >= size:
			return
		if not chosen.has(team):
			chosen.append(team)

static func _confederation_of(world: SimulationWorldState, nation_id: String) -> String:
	var nation: NationData = world.nations.get_nation(nation_id) if world.nations != null else null
	return nation.confederation if nation != null else ""

static func _gender(world: SimulationWorldState) -> RulesProfile.Gender:
	return world.generation_settings.gender if world.generation_settings != null else world.gender

## The mean overall of a team's starting six.
static func _strength(team: TeamData) -> float:
	if team.court_players.is_empty():
		return 0.0
	var total := 0.0
	for athlete in team.court_players:
		total += athlete.overall()
	return total / team.court_players.size()
