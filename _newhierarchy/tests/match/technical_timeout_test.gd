extends "res://_newhierarchy/tests/framework/TestCase.gd"

## F8.1: technical timeouts from the RulesProfile (once a set at each listed score of the
## leading team, never in the deciding set, on the timeline with their length on the clock),
## and timeouts and set breaks resting the players for the profile's times.

const Fixtures := preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const FIRST_NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran", "Gia", "Hana"]
const LAST_NAMES: Array[String] = ["Alves", "Brandt", "Costa", "Dubois", "Egonu", "Fujii", "Gray"]

var _sim: MatchSimulation

func before_each() -> void:
	if _sim != null:
		return
	var rules := Fixtures.short_rules(2, 9, 7)
	rules.technical_timeouts_at.assign([3, 6])
	_sim = MatchSimulation.new(_team("Alpha", 3), _team("Bravo", 4), 77, null, rules)
	_sim.record_detail = false
	_sim.play_match()

func test_technical_timeouts_come_at_the_listed_scores() -> void:
	var events := _sim.timeline.events
	var taken := {}
	var deciding := _sim.rules.deciding_set_number()
	for i in range(events.size()):
		var event: TimelineEvent = events[i]
		if event.type != "technical_timeout":
			continue
		var at := int(event.details["at"])
		check(event.set_number != deciding, "none in the deciding set")
		check_eq(maxi(int(event.score[0]), int(event.score[1])), at, "taken when the leader reaches %d" % at)
		var key := "%d|%d" % [event.set_number, at]
		check(not taken.has(key), "once a set at each score")
		taken[key] = true
		if i + 1 < events.size():
			check(events[i + 1].time >= event.time + _sim.rules.technical_timeout_seconds,
				"its %d s are on the clock" % int(_sim.rules.technical_timeout_seconds))
	var sets_before_deciding := mini(_sim.score.previous_set_scores.size(), deciding - 1)
	check_eq(taken.size(), sets_before_deciding * 2, "two in each set but the deciding one")
	check(TimelineTextPrinter.new().describe(events.filter(func(e: TimelineEvent) -> bool:
		return e.type == "technical_timeout")[0]).contains("TECHNICAL TIMEOUT at 3"), "the printer names it")

func test_no_technical_timeouts_by_default() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 3), _team("Bravo", 4), 77, null, Fixtures.short_rules())
	sim.record_detail = false
	sim.play_match()
	check(not sim.timeline.events.any(func(e: TimelineEvent) -> bool: return e.type == "technical_timeout"),
		"the FIVB profile has none")

func test_profile_times_are_validated() -> void:
	var rules := RulesProfile.new()
	check_eq(rules.validate(), "", "the default profile is valid")
	rules.technical_timeouts_at.assign([0])
	check(rules.validate() != "", "a technical timeout at 0 is refused")
	rules = RulesProfile.new()
	rules.set_interval_seconds = -1.0
	check(rules.validate() != "", "a negative set interval is refused")

func test_longer_breaks_rest_players_more() -> void:
	var short_break := _rested_after_set_break(60.0)
	var long_break := _rested_after_set_break(600.0)
	check(long_break > short_break, "a longer set interval recovers more (%.2f vs %.2f)" % [long_break, short_break])

## Minus the load left on every player at the second set's first rally, with
## the profile's set interval.
func _rested_after_set_break(interval: float) -> float:
	var rules := Fixtures.short_rules(2, 9, 7)
	rules.set_interval_seconds = interval
	var sim := MatchSimulation.new(_team("Alpha", 3), _team("Bravo", 4), 77, null, rules)
	sim.record_detail = false
	while sim.current_set_number() == 1 and not sim.match_over:
		sim.play_point()
	sim.play_point()
	var total := 0.0
	for slot in ["a", "b"]:
		for athlete in sim.match_data_for_slot(slot).team.match_players:
			total += sim.condition_tracker.load_of(MatchStatsRecorder.athlete_key(athlete))
	return -total

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, FIRST_NAMES, LAST_NAMES)
	return team
