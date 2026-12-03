class_name CareerLoop
extends RefCounted

## The career's day-to-day loop (G2, headless core): a calendar from 1 July, each domestic
## season scheduled on it (SeasonSchedule), an inbox of news, and `continue_to_next_stop()`
## for the hub's "continue" button, which advances until a stop: a human club's match day
## or the season's end. At the season's end the athletes' year is played (A4) and the next
## season is scheduled. The hub's screens (G2's UI) read `inbox`, `calendar` and `schedule`.
##
## Placeholders: matches are played ahead and revealed on their day (a human club's too,
## until G5's match day plays it live); seasons run 1 July to 30 June; the international
## and club calendars aren't on it yet. News items are plain data with an English line for
## the debug views.

const SEASON_START := Vector2i(7, 1)
const SEASON_END := Vector2i(6, 30)

var world: SimulationWorldState
var calendar: Calendar
var schedule := SeasonSchedule.new()
var inbox: Array[Dictionary] = []
var human_clubs: Array = []
var season_year: int = 0
var career_seed: int = 0
## Plays the human clubs' leagues in full detail (decision 39); off makes every match quick,
## for tests and previews.
var detailed_human_leagues: bool = true
var _rng := RandomNumberGenerator.new()
var _club_names: Dictionary = {}

func start(career_world: SimulationWorldState, human_club_ids: Array, year: int, seed_value: int) -> void:
	world = career_world
	human_clubs = human_club_ids.duplicate()
	career_seed = seed_value
	_rng.seed = hash([seed_value, "career"])
	for club in world.clubs:
		_club_names[club.id] = club.name
		club.team.is_human = human_clubs.has(club.id)
	calendar = Calendar.new(GameDate.from_ymd(year, SEASON_START.x, SEASON_START.y))
	calendar.on(SeasonSchedule.EVENT_KIND, _on_result)
	calendar.on("season_end", _on_season_end)
	_start_season(year)

## Advances to the next stop and returns the news that came in on the way.
func continue_to_next_stop(max_days: int = 400) -> Array[Dictionary]:
	var before := inbox.size()
	calendar.advance_until_stop(max_days)
	return inbox.slice(before)

func _start_season(year: int) -> void:
	season_year = year
	var season_seed := hash([career_seed, "season", year])
	var play := SeasonRunner.policy_play(world, season_seed) if detailed_human_leagues else SeasonRunner.quick_play(world, season_seed)
	var outcomes := SeasonRunner.new().run(world, play).duplicate(true)
	var count := schedule.schedule(calendar, world, outcomes, year, human_clubs)
	calendar.schedule(GameDate.from_ymd(year + 1, SEASON_END.x, SEASON_END.y), "season_end",
		{"year": year, "outcomes": _summary(outcomes)}, [Calendar.FLAG_YOUTH], true)
	_news("season_start", "The %d/%02d season starts: %d matches on the calendar." % [year, (year + 1) % 100, count], {"year": year})

func _on_result(event: Dictionary, _calendar: Calendar) -> void:
	var data: Dictionary = event["data"]
	if not (human_clubs.has(data["home"]) or human_clubs.has(data["away"])):
		return
	var sets: Array = data["sets"]
	var home_sets := 0
	for set_score in sets:
		home_sets += 1 if set_score.x > set_score.y else 0
	var away_sets := sets.size() - home_sets
	_news("result", "%s %d-%d %s (%s, %s)" % [_name(data["home"]), home_sets, away_sets, _name(data["away"]),
		data["competition"], data["round"]], {"competition": data["competition"], "home": data["home"], "away": data["away"]})

func _on_season_end(event: Dictionary, _calendar: Calendar) -> void:
	var summary: Dictionary = event["data"]["outcomes"]
	for club_id in human_clubs:
		var nation := _nation_of(club_id)
		var entry: Dictionary = summary.get(nation, {})
		if entry.is_empty():
			continue
		_news("champions", "%s are the %s champions; %s won the cup." % [_name(entry["champion"]), nation, _name(entry["cup"])],
			{"nation": nation, "champion": entry["champion"], "cup": entry["cup"]})
		if (entry["promoted"] as Array).has(club_id):
			_news("promotion", "%s are promoted!" % _name(club_id), {"club": club_id})
		elif (entry["relegated"] as Array).has(club_id):
			_news("relegation", "%s are relegated." % _name(club_id), {"club": club_id})
	var year := int(event["data"]["year"])
	var report := AthleteLifecycle.run_year(world, year + 1, _rng)
	_news("year_end", "The athletes' year is done: %d retired, %d new." % [int(report.get("retired", 0)), int(report.get("entered", 0))], {})
	_start_season(year + 1)

func _summary(outcomes: Dictionary) -> Dictionary:
	var summary := {}
	for nation_id in outcomes:
		var outcome: Dictionary = outcomes[nation_id]
		summary[nation_id] = {"champion": outcome["leagues"][0]["champion"], "cup": outcome["cup"]["champion"],
			"promoted": outcome["promoted"], "relegated": outcome["relegated"]}
	return summary

func _news(kind: String, text: String, data: Dictionary) -> void:
	inbox.append({"day": calendar.today, "kind": kind, "text": text, "data": data})

func _name(club_id: String) -> String:
	return str(_club_names.get(club_id, club_id))

func _nation_of(club_id: String) -> String:
	for club in world.clubs:
		if club.id == club_id:
			return club.nation_id
	return ""
