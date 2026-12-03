extends "res://_newhierarchy/tests/framework/TestCase.gd"

## R1 and R1b: a seeded match produces a versioned timeline of every touch, point, set,
## lineup, coin toss and between-rally decision, the same timeline for the same seed, and
## the text printer prints all of it.

const Fixtures := preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

var _first: MatchSimulation

func before_each() -> void:
	if _first == null:
		_first = _play(51)

func test_the_timeline_covers_the_match() -> void:
	var sim := _first
	var timeline := sim.timeline
	check_eq(timeline.events[0].type, "coin_toss", "starts with the coin toss")
	check_eq(timeline.of_type("rally_start").size(), sim.rally_number, "a rally_start per rally")
	check_eq(timeline.of_type("point").size(), sim.rally_number, "a point per rally")
	var sets_played := sim.score.previous_set_scores.size()
	check_eq(timeline.of_type("set_end").size(), sets_played, "a set_end per set")
	check_eq(timeline.of_type("lineup").size(), sets_played * 2, "both lineups every set")
	check_eq(timeline.of_type("match_end").size(), 1, "one match end")
	check_eq(timeline.events.back().type, "match_end", "and it is last")
	check_eq(timeline.of_type("serve").size() + _positional_faults(timeline), sim.rally_number, "every rally has a serve")
	check(timeline.of_type("libero_replacement").size() > 0, "libero replacements are on it")
	var last_time := -1.0
	var ordered := true
	for event in timeline.events:
		ordered = ordered and event.time >= last_time - 0.0001
		last_time = event.time
		check(MatchTimeline.EVENT_TYPES.has(event.type), "known type '%s'" % event.type)
	check(ordered, "the clock never runs backwards")

func test_touches_carry_the_ball_and_the_players() -> void:
	var serve: TimelineEvent = _first.timeline.of_type("serve")[0]
	check(not serve.ball.is_empty(), "the serve has a trajectory")
	check(float(serve.ball["duration"]) > 0.3, "with a flight time")
	check_eq(serve.players.size(), 12, "all twelve players")
	for player in serve.players:
		check(not str(player["athlete"]).is_empty(), "players are named by athlete key")
	var start: TimelineEvent = _first.timeline.of_type("rally_start")[0]
	check_eq(start.players.size(), 12, "the line-up for the serve")
	# The serve's flight starts at the server's hand, above the floor behind the end line.
	var origin: Vector3 = serve.ball["origin"]
	check(absf(origin.x) > CourtGeometry.HALF_LENGTH - 1.0 and origin.y >= 0.9, "from the server's hand: %s" % str(origin))

func test_same_seed_same_timeline_and_it_round_trips() -> void:
	var again := _play(51)
	check_eq(again.timeline.content_hash(), _first.timeline.content_hash(), "same seed, same timeline")
	# Binary, as saves are: text rounds floats.
	var rebuilt := MatchTimeline.from_dict(bytes_to_var(var_to_bytes(_first.timeline.to_dict())))
	check_not_null(rebuilt, "rebuilt")
	if rebuilt != null:
		check_eq(rebuilt.content_hash(), _first.timeline.content_hash(), "to_dict/from_dict round trip")
	check(MatchTimeline.from_dict({"schema_version": MatchTimeline.SCHEMA_VERSION + 1}) == null, "a newer schema is refused")

func test_the_printer_prints_a_full_match() -> void:
	var printer := TimelineTextPrinter.new()
	var lines := printer.print_lines(_first.timeline)
	check(lines.size() > _first.rally_number * 4, "a line per event and the players (%d lines)" % lines.size())
	var text := "\n".join(lines)
	for needle in ["COIN TOSS", "LINEUP Alpha", "RALLY 1:", "SERVE", "POINT", "SET 1 to", "MATCH to", "LIBERO"]:
		check(text.contains(needle), "prints %s" % needle)
	printer.show_players = false
	check(printer.print_lines(_first.timeline).size() < lines.size(), "players can be left out")

static func _positional_faults(timeline: MatchTimeline) -> int:
	var count := 0
	for event in timeline.of_type("fault"):
		if event.cause == AttemptResults.FAULT_POSITIONAL:
			count += 1
	return count

func _play(seed_value: int) -> MatchSimulation:
	var a := _team("Alpha", seed_value)
	var b := _team("Bravo", seed_value + 100)
	# A short format: every kind of event still happens, in a third of the time.
	var sim := MatchSimulation.new(a, b, seed_value, null, Fixtures.short_rules())
	sim.play_match()
	return sim

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
