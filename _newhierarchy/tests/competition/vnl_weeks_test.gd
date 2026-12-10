extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C5.3.1: the VNL played week by week, as the career plays it: each preliminary week and the
## Final Eight on its own day, a squad called up for each from the registered list, nothing
## played before its week, and the same VNL as one played whole, saved between weeks or not.

const NATIONS: Array[String] = [
	"ITA", "POL", "FRA", "SVN", "SRB", "GER", "NED", "TUR", "BEL", "BUL", "CZE", "UKR",
	"JPN", "IRI", "CHN", "KOR", "AUS", "QAT", "IND", "PAK", "KAZ", "THA",
	"EGY", "TUN", "ALG", "CMR", "NGA", "KEN", "MAR", "RWA",
	"USA", "CAN", "CUB", "MEX", "PUR", "DOM", "GUA", "PAN",
	"BRA", "ARG", "CHI", "COL", "VEN", "PER",
]

var _world: SimulationWorldState
var _squads := {}

func before_each() -> void:
	if _world == null:
		_world = SimulationWorldState.new()
		_world.generation_settings = WorldGenerationSettings.new()
		_world.generation_settings.nation_ids.assign(NATIONS)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		SimulationDirector.new().generate_game_world(_world, rng)
		for nation_id in _world.national_team_by_nation:
			_squads[nation_id] = (_world.national_team_by_nation[nation_id] as TeamData).match_players.duplicate()
	# Call-ups change the national squads, so each test starts from the same ones.
	for nation_id in _squads:
		var team: TeamData = _world.national_team_by_nation[nation_id]
		team.match_players.assign(_squads[nation_id])
		team.select_starting_lineup()

func test_four_events_on_their_days() -> void:
	var calendar := Calendar.new(GameDate.from_ymd(2026, 7, 1))
	InternationalCircuit.schedule(calendar, 2027)
	var dates := InternationalCircuit.vnl_schedule(2027)
	var days: Array = (dates["weeks"] as Array).map(func(span: Vector2i) -> int: return span.x) + [(dates["finals"] as Vector2i).x]
	var parts: Array = []
	for day in days:
		for event in calendar.events_on(day):
			if str(event["data"].get("id", "")) == "vnl":
				parts.append("%s %d" % [event["data"]["part"], int(event["data"].get("week", -1))])
	check_eq(parts, ["week 0", "week 1", "week 2", "finals -1"], "three weeks and the Final Eight, each on its first day")
	var vnl_events := 0
	for day in range(GameDate.from_ymd(2027, 1, 1), GameDate.from_ymd(2027, 12, 31)):
		for event in calendar.events_on(day):
			if str(event["data"].get("id", "")) == "vnl":
				vnl_events += 1
	check_eq(vnl_events, 4, "and no other VNL event")

func test_a_week_is_played_on_its_day() -> void:
	var circuit := InternationalCircuit.new()
	var rng := _rng()
	var play := InternationalCircuit.quick_play(_world, 2027)
	var first := circuit.play_on_day(_world, 2027, _part("week", 0), play, rng)
	check_eq(first.get("part", ""), "week", "a week, not the whole VNL")
	check_eq((first.get("table", []) as Array).size(), 18, "with the table so far")
	check_eq(circuit.vnl_live["results"].size(), 36, "only week 1's 36 matches are played")
	check_false(circuit.history.has("2027|vnl"), "no result in the history yet")
	check(circuit.play_on_day(_world, 2027, _part("week", 2), play, rng).is_empty(), "week 3 can't come before week 2")
	circuit.play_on_day(_world, 2027, _part("week", 1), play, rng)
	check_eq(circuit.vnl_live["results"].size(), 72, "week 2's are played on its day")
	circuit.play_on_day(_world, 2027, _part("week", 2), play, rng)
	var entry := circuit.play_on_day(_world, 2027, _part("finals"), play, rng)
	check_eq(entry.get("id", ""), "vnl", "the Final Eight finishes it")
	check(str(entry.get("champion", "")) != "", "with a champion")
	check(circuit.vnl_live.is_empty(), "and nothing left in play")
	check_eq((entry.get("weeks", []) as Array).size(), 3, "its weeks are in the history")

func test_the_same_vnl_as_played_whole() -> void:
	var whole := InternationalCircuit.new()
	var entry := whole.play_competition(_world, 2027, _part(""), InternationalCircuit.quick_play(_world, 2027), _rng())
	before_each()
	var weekly := InternationalCircuit.new()
	var in_parts := _play_parts(weekly, _rng(), 0, null)
	check_eq(in_parts["ranking"], entry["ranking"], "the same final order")
	check_eq(in_parts["stages"], entry["stages"], "the same tables and bracket")
	check_eq(weekly.ranking.to_dict(), whole.ranking.to_dict(), "and the same world ranking")

func test_a_save_between_weeks_changes_nothing() -> void:
	var circuit := InternationalCircuit.new()
	var rng := _rng()
	var play := InternationalCircuit.quick_play(_world, 2027)
	circuit.play_on_day(_world, 2027, _part("week", 0), play, rng)
	circuit.play_on_day(_world, 2027, _part("week", 1), play, rng)
	var saved := circuit.to_dict()
	var rng_state := rng.state
	var straight := _play_parts(circuit, rng, 2, play)
	var loaded := InternationalCircuit.from_dict(saved)
	rng.state = rng_state
	var after_load := _play_parts(loaded, rng, 2, InternationalCircuit.quick_play(_world, 2027))
	check_eq(after_load["ranking"], straight["ranking"], "the same final order after a load")
	check_eq(after_load["stages"], straight["stages"], "the same matches")
	check_eq(loaded.ranking.to_dict(), circuit.ranking.to_dict(), "the same ranking")
	check(InternationalCircuit.from_dict({}).vnl_live.is_empty(), "a save from before has no VNL in play")

func test_each_week_squad_comes_from_the_list() -> void:
	var circuit := InternationalCircuit.new()
	var rng := _rng()
	var play := InternationalCircuit.quick_play(_world, 2027)
	circuit.play_on_day(_world, 2027, _part("week", 0), play, rng)
	var nation_id: String = circuit.vnl_live["teams"][0]
	var listed: Array = circuit.vnl_live["registered"][nation_id]
	var team: TeamData = _world.national_team_by_nation[nation_id]
	check_eq(listed.size(), NationalCallUps.REGISTERED, "thirty registered")
	check(team.match_players.all(func(a: AthleteData) -> bool: return listed.has(a.athlete_id)), "the week's squad is on the list")
	# A starter retires before week 2 (as at the year end, 30 June).
	var gone: AthleteData = team.court_players[0]
	_world.players.erase(gone)
	team.match_players.erase(gone)
	team.select_starting_lineup()
	# Meanwhile another competition calls the squad up afresh (here: anyone off the list).
	var outsider: AthleteData = _world.players.filter(func(a: AthleteData) -> bool:
		return a.nationality_id == nation_id and not listed.has(a.athlete_id))[0]
	team.match_players.append(outsider)
	circuit.play_on_day(_world, 2027, _part("week", 1), play, rng)
	_world.players.append(gone)
	check_false(team.match_players.has(gone), "who retired isn't called up")
	check_false(team.match_players.has(outsider), "nor anyone off the list")
	check_eq(team.match_players.size(), mini(listed.size() - 1, _world.generation_settings.national_squad_size), "a full squad from the list")

func test_without_weeks_the_first_plays_it_whole() -> void:
	var small := SimulationWorldState.new()
	small.generation_settings = WorldGenerationSettings.new()
	small.generation_settings.nation_ids.assign(["ITA", "BRA", "USA", "VAT"])
	var rng := _rng()
	SimulationDirector.new().generate_game_world(small, rng)
	var circuit := InternationalCircuit.new()
	var play := InternationalCircuit.quick_play(small, 2027)
	var entry := circuit.play_on_day(small, 2027, _part("week", 0), play, rng)
	check(str(entry.get("champion", "")) != "", "four teams: the whole VNL in its first week")
	check(circuit.play_on_day(small, 2027, _part("week", 1), play, rng).is_empty(), "nothing in week 2")
	check(circuit.play_on_day(small, 2027, _part("finals"), play, rng).is_empty(), "nor at the Final Eight")

## Plays `circuit`'s 2027 VNL from week `from` to the Final Eight, returning the entry.
func _play_parts(circuit: InternationalCircuit, rng: RandomNumberGenerator, from: int, play: Variant) -> Dictionary:
	var callable: Callable = play if play != null else InternationalCircuit.quick_play(_world, 2027)
	for week in range(from, 3):
		circuit.play_on_day(_world, 2027, _part("week", week), callable, rng)
	return circuit.play_on_day(_world, 2027, _part("finals"), callable, rng)

func _part(part: String, week: int = -1) -> Dictionary:
	var competition := InternationalCircuit.competition_in(2027, "vnl").duplicate()
	if part != "":
		competition["part"] = part
	if week >= 0:
		competition["week"] = week
	return competition

func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	return rng
