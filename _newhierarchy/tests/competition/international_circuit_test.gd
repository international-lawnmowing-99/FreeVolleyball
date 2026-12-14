extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C5: the international calendar. The cycle of competitions by year, the GDD's
## qualification rules for the Olympics and the World Championship, the VNL's relegation
## and promotion, and a few seasons played with the quick model: every competition has a
## champion, the ranking stays zero-sum, and the same seed gives the same history.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_seasons_play_out_and_the_vnl_moves", "test_same_seed_same_history"]

const NATIONS: Array[String] = [
	"ITA", "POL", "FRA", "SVN", "SRB", "GER", "NED", "TUR", "BEL", "BUL", "CZE", "UKR",
	"JPN", "IRI", "CHN", "KOR", "AUS", "QAT", "IND", "PAK", "KAZ", "THA",
	"EGY", "TUN", "ALG", "CMR", "NGA", "KEN", "MAR", "RWA",
	"USA", "CAN", "CUB", "MEX", "PUR", "DOM", "GUA", "PAN",
	"BRA", "ARG", "CHI", "COL", "VEN", "PER",
]

var _world: SimulationWorldState

func before_each() -> void:
	if _world == null:
		_world = SimulationWorldState.new()
		_world.generation_settings = WorldGenerationSettings.new()
		_world.generation_settings.nation_ids.assign(NATIONS)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		SimulationDirector.new().generate_game_world(_world, rng)

func test_the_cycle_of_years() -> void:
	check(InternationalCircuit.is_olympic_year(2028) and InternationalCircuit.is_olympic_year(2024), "Olympics every four years")
	check(not InternationalCircuit.is_olympic_year(2026), "not in between")
	# LA28's route: no Olympic qualifiers (C5.2's are off).
	check_eq(_ids(2028), ["vnl", "olympics", "continental_AVC", "continental_CEV", "continental_NORCECA",
		"continental_CAVB", "continental_CSV"], "then the VNL, Olympics, continental championships")
	check_eq(_ids(2027), ["vnl", "european_games", "arab_games", "pacific_games", "pan_american_games",
		"continental_qualifier_CEV", "african_games", "world_championship"],
		"the year before: VNL, the European, Arab, Pacific and Pan American Games, Europe's championship qualifier, the African Games, the World Championship")
	check_eq(_ids(2026), ["vnl", "continental_AVC", "continental_CEV", "continental_NORCECA",
		"continental_CAVB", "continental_CSV", "asian_games"],
		"two years before: continental championships, then the Asian Games (no Commonwealth volleyball before 2034)")
	check(_ids(2034).has("commonwealth_games"), "the Commonwealth Games from 2034 (decision 82)")
	check_false(_ids(2030).has("commonwealth_games"), "not in 2030")
	check_eq(GameDate.to_ymd(int(InternationalCircuit.competitions_in(2026)[0]["start_day"])), {"year": 2026, "month": 6, "day": 10},
		"the VNL from 10 June")
	check_eq(GameDate.to_ymd(int(InternationalCircuit.competition_in(2028, "olympics")["start_day"])), {"year": 2028, "month": 7, "day": 15},
		"LA28 from 15 July")
	for year in [2026, 2027, 2028]:
		var last := 0
		for competition in InternationalCircuit.competitions_in(year):
			var day := int(competition["start_day"])
			check(day >= last, "%d: in date order" % year)
			last = day
			var date := GameDate.to_ymd(day)
			# C5.2: the Olympic qualifiers alone are in the club season, in January.
			if str(competition["kind"]) == "olympic_qualification":
				check(int(date["year"]) == year and int(date["month"]) == 1, "%d: %s in January" % [year, competition["id"]])
				continue
			check(int(date["year"]) == year and int(date["month"]) >= 5 and int(date["month"]) <= 9,
				"%d: between the club seasons (May to September)" % year)

func test_olympic_qualification_follows_the_gdd() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	var ranked := circuit._ranked_nations(_world)
	# Continental champions two years before, and a World Championship the year before.
	var champions := {"CAVB": "KEN", "AVC": "THA", "CEV": "CZE", "NORCECA": "GUA", "CSV": "PER"}
	for confederation in champions:
		circuit.history["2026|continental_%s" % confederation] = {"champion": champions[confederation], "ranking": [champions[confederation]]}
	circuit.history["2027|world_championship"] = {"champion": "MAR", "ranking": ["MAR", "PAN", "PAK", "ITA"]}
	# No qualifier played (a save from before C5.2): the continental champions take their places.
	var olympics := InternationalCircuit.competition_in(2028, "olympics")
	var teams := circuit.entrants(_world, olympics, 2028, "RWA")
	check_eq(teams.size(), InternationalCircuit.OLYMPICS_SIZE, "twelve teams")
	for team in ["RWA"] + champions.values() + ["MAR", "PAN", "PAK"]:
		check(teams.has(team), "%s qualifies" % team)
	var by_ranking := ranked.filter(func(id: String) -> bool:
		return not (["RWA", "MAR", "PAN", "PAK"] + champions.values()).has(id)).slice(0, 3)
	for team in by_ranking:
		check(teams.has(team), "%s qualifies by ranking" % team)
	_check_unique_and_seeded(teams, ranked)

func test_world_championship_qualification_follows_the_gdd() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	var ranked := circuit._ranked_nations(_world)
	var podiums := {"CAVB": ["KEN", "MAR", "RWA"], "AVC": ["THA", "PAK", "IND"], "CEV": ["CZE", "UKR", "BUL"],
		"NORCECA": ["GUA", "PAN", "DOM"], "CSV": ["PER", "VEN", "COL"]}
	for confederation in podiums:
		circuit.history["2026|continental_%s" % confederation] = {"champion": podiums[confederation][0], "ranking": podiums[confederation]}
	circuit.history["2025|world_championship"] = {"champion": "CMR", "ranking": ["CMR"]}
	var championship: Dictionary = InternationalCircuit.competitions_in(2027).filter(func(c: Dictionary) -> bool:
		return c["id"] == "world_championship")[0]
	var teams := circuit.entrants(_world, championship, 2027, "EGY")
	check_eq(teams.size(), InternationalCircuit.WORLD_CHAMPIONSHIP_SIZE, "32 teams")
	for team in ["EGY", "CMR"]:
		check(teams.has(team), "%s qualifies (host and holder)" % team)
	for confederation in podiums:
		for team in podiums[confederation]:
			check(teams.has(team), "%s qualifies from the %s podium" % [team, confederation])
	_check_unique_and_seeded(teams, ranked)

func test_continental_shapes_follow_the_2026_editions() -> void:
	var europe := InternationalCircuit._format_for({"id": "continental_CEV", "kind": "continental_championship",
		"confederation": "CEV"}, 24, RulesProfile.Gender.MEN)
	check_eq(europe.stages[0]["pools"], 4, "EuroVolley: four pools")
	check_eq(europe.stages[0]["advance_per_pool"], 4, "of six, the top four to a round of 16")
	var small := InternationalCircuit._format_for({"id": "continental_CEV", "kind": "continental_championship",
		"confederation": "CEV"}, 7, RulesProfile.Gender.MEN)
	check_eq(small.stages[0]["pools"], 2, "fewer teams, fewer pools (at least three a pool)")
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	var pan_am: Dictionary = InternationalCircuit.competitions_in(2027).filter(func(c: Dictionary) -> bool:
		return c["id"] == "pan_american_games")[0]
	var teams := circuit.entrants(_world, pan_am, 2027, "")
	check_eq(teams.size(), 8, "the Pan American Games: eight")
	for team in teams:
		check(InternationalCircuit._confederation_of(_world, team) in ["NORCECA", "CSV"], "%s is from the Americas" % team)

func test_the_vnl_plays_twelve_each() -> void:
	var circuit := InternationalCircuit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var entry := circuit.play_competition(_world, 2026, InternationalCircuit.competitions_in(2026)[0],
		InternationalCircuit.quick_play(_world, 3), rng)
	check_eq((entry["entrants"] as Array).size(), InternationalCircuit.VNL_SIZE, "eighteen teams")
	check((entry["entrants"] as Array).has(entry["host"]), "the Final Eight's host is a member")
	var host_rank := (entry["ranking"] as Array).find(entry["host"])
	check(host_rank >= 0 and host_rank < 8, "and plays the Final Eight (finished %d)" % (host_rank + 1))
	var played := {}
	for team in entry["entrants"]:
		played[team] = 0
	var preliminary := 0
	var format := CompetitionFormat.nations_league()
	var outcome := CompetitionRunner.run(format, entry["entrants"], InternationalCircuit.quick_play(_world, 3))
	for result in outcome["results"]:
		if int(result.get("stage", 0)) == 0:
			preliminary += 1
			played[result["home"]] += 1
			played[result["away"]] += 1
	check_eq(preliminary, 108, "108 preliminary matches, as in the real VNL")
	check(played.values().all(func(n: int) -> bool: return n == 12), "twelve each")

## C5.3: the VNL's weeks on their dates, each pool hosted by one of its members.
func test_the_vnl_has_weeks_with_hosts() -> void:
	var circuit := InternationalCircuit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var entry := circuit.play_competition(_world, 2027, InternationalCircuit.competitions_in(2027)[0],
		InternationalCircuit.quick_play(_world, 4), rng)
	var weeks: Array = entry.get("weeks", [])
	check_eq(weeks.size(), 3, "three weeks")
	check_eq(int(weeks[0]["start_day"]), GameDate.from_ymd(2027, 6, 10), "the first from the VNL's start")
	check_eq(int(weeks[2]["end_day"]) - int(weeks[2]["start_day"]) + 1, InternationalCircuit.VNL_WEEK_DAYS, "five days a week")
	check(int(entry["finals"]["start_day"]) > int(weeks[2]["end_day"]), "the Final Eight after the last week")
	var hosts := {}
	for week in weeks:
		for pool in week["pools"]:
			check((pool["teams"] as Array).has(pool["host"]), "a pool's host plays in it")
			check(not hosts.has(pool["host"]), "nobody hosts twice")
			hosts[pool["host"]] = true
	var lines := CompetitionsView.vnl_week_lines(entry, func(team: String) -> String: return team)
	check_eq(lines.size(), 13, "the Competitions page lists three weeks of three pools and the Final Eight")
	var olympic := InternationalCircuit.vnl_schedule(2028)
	check_eq((olympic["weeks"][2] as Vector2i).x - (olympic["weeks"][0] as Vector2i).x, 28,
		"an Olympic year's weeks follow one another more closely")
	check(CalendarClashes.span_of(InternationalCircuit.competition_in(2028, "vnl")).y == (olympic["finals"] as Vector2i).y,
		"the VNL's span ends with its Final Eight")

func test_seasons_play_out_and_the_vnl_moves() -> void:
	var circuit := _played(4)
	for year in range(2025, 2029):
		for competition in InternationalCircuit.competitions_in(year):
			var entry: Dictionary = circuit.history.get("%d|%s" % [year, competition["id"]], {})
			# C5.1: the Pacific Games have no nation in this world, so they aren't played.
			# Europe's championship qualifier, when the twelve that go straight in are all there are.
			var members := circuit._ranked_nations(_world).filter(func(id: String) -> bool:
					return InternationalCircuit._eligible(_world, competition, id)).size()
			if str(competition["kind"]) == "continental_qualification":
				members -= int(InternationalCircuit.CONTINENTAL_QUALIFIERS[competition["confederation"]]["direct"])
			if members < 2:
				check(entry.is_empty(), "%d %s: no members, not played" % [year, competition["id"]])
				continue
			check(not entry.is_empty() and str(entry["champion"]) != "", "%d %s has a champion" % [year, competition["id"]])
			if str(competition["kind"]) == "continental_qualification":
				check(not (entry["qualified"] as Array).is_empty(), "%d %s: some qualify" % [year, competition["id"]])
	# The 2028 Olympics took the 2026 continental champions (LA28's route) and the 2027 podium.
	var olympians: Array = circuit.history["2028|olympics"]["entrants"]
	for confederation in NationCatalogue.CONFEDERATIONS:
		var champion := circuit.champion_of(2026, "continental_%s" % confederation)
		check(champion != "" and olympians.has(champion), "%s's 2026 champion at the Olympics" % confederation)
	for team in circuit.top_of(2027, "world_championship", 3):
		check(olympians.has(team), "%s from the World Championship podium" % team)
	# VNL: 2028's last place is out, and the best-ranked outsider is in.
	var final: Array = circuit.history["2028|vnl"]["ranking"]
	check(not circuit.vnl_members.has(final.back()), "the VNL's last place is relegated")
	check_eq(circuit.vnl_members.size(), InternationalCircuit.VNL_SIZE, "the VNL keeps its size")
	# The ranking only moves points between teams.
	var total := 0.0
	for team in circuit.ranking.points:
		total += float(circuit.ranking.points[team])
	var fresh := InternationalCircuit.new()
	fresh.seed_ranking(_world)
	var start := 0.0
	for team in fresh.ranking.points:
		start += float(fresh.ranking.points[team])
	check(absf(total - start) < 0.01, "the ranking is zero-sum (%.2f vs %.2f)" % [total, start])

func test_same_seed_same_history() -> void:
	# C5.4: call-ups change the national squads, so each run starts from the same squads.
	var squads := {}
	for nation_id in _world.national_team_by_nation:
		squads[nation_id] = (_world.national_team_by_nation[nation_id] as TeamData).match_players.duplicate()
	var first := _played(2).to_dict()
	for nation_id in squads:
		var team: TeamData = _world.national_team_by_nation[nation_id]
		team.match_players.assign(squads[nation_id])
		team.select_starting_lineup()
	check_eq(_played(2).to_dict(), first, "same seed, same years")

func _played(years: int) -> InternationalCircuit:
	var circuit := InternationalCircuit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for year in range(2025, 2025 + years):
		circuit.run_year(_world, year, InternationalCircuit.quick_play(_world, year), rng)
	return circuit

## C5.4 (decision 66): squads are called up afresh for each competition, older players
## sometimes decline (never kept out of a second team's place either), and the history says who.
func test_call_ups_and_declines() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var nation_id: String = NATIONS[0]
	var team: TeamData = _world.national_team_by_nation[nation_id]
	var competition: Dictionary = InternationalCircuit.competitions_in(2025)[0]
	var old := AthleteData.new()
	old.birth_date = GameDate.from_ymd(1975, 1, 1)
	check_eq(NationalCallUps.decline_chance(old, "nations_league", 2025), NationalCallUps.DECLINE_CAP, "a veteran often skips the VNL")
	check(NationalCallUps.decline_chance(old, "olympics", 2025) < NationalCallUps.decline_chance(old, "nations_league", 2025),
		"less often the Olympics")
	var young := AthleteData.new()
	young.birth_date = GameDate.from_ymd(2003, 1, 1)
	check_eq(NationalCallUps.decline_chance(young, "nations_league", 2025), 0.0, "a young player never declines")
	var declined: Array[AthleteData] = []
	for _try in range(20):
		declined = NationalCallUps.call_up(_world, nation_id, competition, 2025, rng)
		if not declined.is_empty():
			break
	if check(not declined.is_empty(), "someone declines in 20 call-ups"):
		for athlete in declined:
			check_false(team.match_players.has(athlete), "%s isn't in the squad" % athlete.last_name)
	check(team.court_players.size() == 6, "the squad can field six")
	check(team.match_players.all(func(a: AthleteData) -> bool: return a.nationality_id == nation_id), "all of the nation's")
	var circuit := InternationalCircuit.new()
	var entry := circuit.play_competition(_world, 2025, competition, InternationalCircuit.quick_play(_world, 2025), rng)
	check(entry.has("declined"), "the history keeps who declined")

func _ids(year: int) -> Array:
	return InternationalCircuit.competitions_in(year).map(func(c: Dictionary) -> String: return c["id"])

func _check_unique_and_seeded(teams: Array, ranked: Array) -> void:
	var seen := {}
	for team in teams:
		check(not seen.has(team), "%s entered once" % team)
		seen[team] = true
	var in_order := true
	for i in range(1, teams.size()):
		in_order = in_order and ranked.find(teams[i - 1]) < ranked.find(teams[i])
	check(in_order, "seeded by ranking")

## C5.5, decision 54: the Pan American Games overlap the VNL, so VNL members send second
## teams; the Asian Games don't overlap it, so nobody does there. Neither gives ranking points.
func test_vnl_members_send_second_teams_to_the_pan_american_games() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	_world.international_circuit = circuit
	circuit.vnl_members.assign(["USA", "BRA", "ARG", "CAN", "CUB", "ITA"])
	var pan_am: Dictionary = InternationalCircuit.competitions_in(2027).filter(func(c: Dictionary) -> bool:
		return c["id"] == "pan_american_games")[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var points_before := circuit.ranking.points.duplicate()
	var entry := circuit.play_competition(_world, 2027, pan_am, InternationalCircuit.quick_play(_world, 9), rng)
	var entrants: Array = entry["entrants"]
	var second := entrants.filter(func(t: String) -> bool: return t.ends_with(InternationalCircuit.SECOND_TEAM_SUFFIX))
	check(not second.is_empty(), "VNL members send second teams (%s)" % str(entrants))
	for team in second:
		var nation := str(team).trim_suffix(InternationalCircuit.SECOND_TEAM_SUFFIX)
		check(circuit.vnl_members.has(nation), "%s is a VNL member" % nation)
		var b: TeamData = circuit.second_teams[team]
		var a: TeamData = _world.national_team_by_nation[nation]
		check(not b.match_players.any(func(x: AthleteData) -> bool: return a.match_players.has(x)),
			"%s's second team has none of the national squad" % nation)
	for team in entrants:
		if not str(team).ends_with(InternationalCircuit.SECOND_TEAM_SUFFIX):
			check(not circuit.vnl_members.has(team), "%s isn't in the VNL, so it sends its national team" % team)
	check_eq(circuit.ranking.points, points_before, "the Games give no ranking points")
	var asian: Dictionary = InternationalCircuit.competitions_in(2026).filter(func(c: Dictionary) -> bool:
		return c["id"] == "asian_games")[0]
	circuit.vnl_members.assign(["JPN", "CHN", "IRI"])
	var asia := circuit.play_competition(_world, 2026, asian, InternationalCircuit.quick_play(_world, 9), rng)
	check(not (asia["entrants"] as Array).any(func(t: String) -> bool: return t.ends_with("/B")),
		"the Asian Games (September) don't overlap the VNL: national teams")
	_world.international_circuit = null

## C5.1: who may play the other multi-sport games. Memberships that aren't a confederation
## (the Commonwealth, the Arab League, the Pacific Games), and the home nations, never Great
## Britain, at the European and Commonwealth Games (decision 68, W1.3).
func test_the_other_multi_sport_games_take_their_members() -> void:
	var catalogue := NationCatalogue.load_default()
	for id in InternationalCircuit.MULTI_SPORT:
		var games: Dictionary = InternationalCircuit.MULTI_SPORT[id]
		for nation_id in games.get("nations", []) + games.get("exclude", []):
			var nation := catalogue.get_nation(nation_id)
			check(nation != null, "%s: %s is in the nation data" % [id, nation_id])
			if nation != null and games.has("nations"):
				check((games["confederations"] as Array).has(nation.confederation),
					"%s: %s's confederation is among the games'" % [id, nation_id])
	var expect := {
		"commonwealth_games": {"ENG": true, "SCO": true, "GBR": false, "AUS": true, "IND": true, "CAN": true, "FRA": false},
		"european_games": {"GBR": false, "ENG": true, "WAL": true, "ITA": true, "ISR": true, "KAZ": false},
		"arab_games": {"TUN": true, "EGY": true, "QAT": true, "IRI": false, "ISR": false, "NGA": false},
		"pacific_games": {"FIJ": true, "TAH": true, "AUS": false, "NZL": false, "JPN": false},
		"african_games": {"EGY": true, "KEN": true, "QAT": false},
	}
	var world := SimulationWorldState.new()
	world.nations = catalogue
	for id in expect:
		var games := _games(id)
		for nation_id in expect[id]:
			check_eq(InternationalCircuit._eligible(world, games, nation_id), expect[id][nation_id],
				"%s: %s may enter" % [id, nation_id])

## C5.1: each games plays out with its own nations, seeded, and gives no ranking points; the
## European Games overlap the VNL, so VNL members send second teams (decision 54).
func test_the_other_multi_sport_games_play_out() -> void:
	var circuit := InternationalCircuit.new()
	circuit.seed_ranking(_world)
	_world.international_circuit = circuit
	circuit.vnl_members.assign(["ITA", "POL", "FRA", "TUR", "EGY"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var points_before := circuit.ranking.points.duplicate()
	for id in ["commonwealth_games", "european_games", "arab_games", "african_games"]:
		var games := _games(id)
		var year := int(GameDate.to_ymd(int(games["start_day"]))["year"])
		var entry := circuit.play_competition(_world, year, games, InternationalCircuit.quick_play(_world, 11), rng)
		check(not entry.is_empty() and str(entry["champion"]) != "", "%s has a champion" % id)
		var entrants: Array = entry.get("entrants", [])
		var size := int(InternationalCircuit.MULTI_SPORT[id]["size"])
		check(entrants.size() >= 2 and entrants.size() <= size, "%s: %d entrants, at most %d" % [id, entrants.size(), size])
		for team in entrants:
			var nation := str(team).trim_suffix(InternationalCircuit.SECOND_TEAM_SUFFIX)
			check(InternationalCircuit._eligible(_world, games, nation), "%s: %s may enter" % [id, nation])
		var host := str(entry["host"])
		check(host == "" or InternationalCircuit._eligible(_world, games, host), "%s: host %s is a member" % [id, host])
		if id == "european_games":
			check(entrants.has("ITA/B") and entrants.has("POL/B"), "VNL members send second teams to Baku-style Games (%s)" % str(entrants))
		if id == "african_games":
			check(entrants.has("EGY"), "the African Games (late August) don't overlap the VNL: Egypt's national team")
	check_eq(circuit.ranking.points, points_before, "the games give no ranking points")
	_world.international_circuit = null

func _games(id: String) -> Dictionary:
	# The Commonwealth Games have volleyball only from 2034 (decision 82).
	for year in [2026, 2027, 2034]:
		for competition in InternationalCircuit.competitions_in(year):
			if competition["id"] == id:
				return competition
	return {}

## M11b.1 (decision 71): a national-team match gets a box score when a watched club has a
## player in either squad, none otherwise, and none at all when nobody watches; the scores
## are the same either way.
func test_box_scores_for_matches_a_watched_club_follows() -> void:
	var italy: TeamData = _world.national_team_by_nation["ITA"]
	var club: ClubData = null
	var player: AthleteData = null
	for athlete in italy.match_players:
		club = Economy.club_of(_world, athlete)
		if club != null:
			player = athlete
			break
	check(club != null, "an Italian international plays for a club")
	if club == null:
		return
	# Nations with no player of that club in their squads.
	var others: Array[String] = []
	for nation_id in ["POL", "FRA", "BRA", "USA", "JPN", "EGY"]:
		var team: TeamData = _world.national_team_by_nation[nation_id]
		if not team.match_players.any(func(a: AthleteData) -> bool: return club.team.match_players.has(a)):
			others.append(nation_id)
	check(others.size() >= 2, "some national teams have none of the club's players")
	var seen: Array = []
	var keep := func(home: String, away: String, key: String, result: MatchResult) -> void:
		seen.append([home, away, key, result])
	var watched := InternationalCircuit.quick_play(_world, 21, {club.id: true}, keep)
	var plain := InternationalCircuit.quick_play(_world, 21)
	var nobody := InternationalCircuit.quick_play(_world, 21, {}, keep)
	for nation_id in others:
		check_eq(watched.call("ITA", nation_id, "g|ITA|" + nation_id), plain.call("ITA", nation_id, "g|ITA|" + nation_id),
			"the same score with a box score")
	check_eq(seen.size(), others.size(), "a box score for each match Italy plays")
	var counted := false
	for entry in seen:
		counted = counted or Scouting.lines_from(entry[3]).has(player.athlete_id)
	check(counted, "the club's player is counted")
	seen.clear()
	watched.call(others[0], others[1], "g|other")
	check(seen.is_empty(), "no box score for a match no watched club has a player in")
	nobody.call("ITA", others[0], "g|nobody")
	check(seen.is_empty(), "none when nobody watches")
	# Second teams too: the same score whether or not the match is watched.
	var everyone := {}
	for each in _world.clubs:
		everyone[each.id] = true
	var all_watched := InternationalCircuit.quick_play(_world, 21, everyone, keep)
	check_eq(all_watched.call("ITA/B", "POL/B", "g|seconds"), plain.call("ITA/B", "POL/B", "g|seconds"),
		"a second teams' match keeps its score")
	check_eq(seen.size(), 1, "and, watched, has a box score")
