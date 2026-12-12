extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M2b: every attempt returns exactly one result from the process flow's outcome set
## (`AttemptResults`), and the rally is routed on it.

## Left out of a quick run (run_all.gd --quick): they share one long seeded match.
const SLOW_TESTS := [
	"test_every_event_has_an_allowed_result",
	"test_only_the_last_event_of_a_rally_is_terminal",
	"test_main_outcomes_all_occur",
	"test_ball_over_the_net_is_played_by_the_other_team",
]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const RALLIES := 200
## Seeded matches, pooled, from FIRST_SEED on. Spike errors (an attack into the net or
## outside the antennae; an attack that lands out is "landing/out") come in about 0.3 % of
## rallies (M2.1 measured 0.2-0.3 % of attacks from M10b to now, with attack errors of all
## kinds inside their M10b band), so a fixed three matches saw none about one time in five
## that anything upstream reshuffled them (A1.1's teenage heights did). So the pool plays at
## least MIN_MATCHES and then more, one at a time, until every outcome in MAIN_OUTCOMES and
## an overpass in play have shown up, up to MAX_MATCHES: at about half a spike error a
## match, missing one in fifteen matches is about a one-in-1,500 chance.
const FIRST_SEED := 21
const MIN_MATCHES := 3
const MAX_MATCHES := 15
const MAIN_OUTCOMES: Array[String] = [
	"serve/in_play", "serve/fault",
	"receive/perfect", "receive/playable",
	"set/perfect", "set/imperfect_own_side",
	"spike/in_play", "spike/error",
	"block/no_touch", "block/deflection", "block/reflection", "block/kill_block",
	"dig/playable", "dig/not_reached",
	"landing/in", "landing/out",
]

var _played: Dictionary = {}

# --- seeded rallies ---

func test_every_event_has_an_allowed_result() -> void:
	var played := _seeded_rallies()
	check(played.events > 0, "expected some events")
	check_eq(played.disallowed, [], "results outside the outcome sets")

func test_only_the_last_event_of_a_rally_is_terminal() -> void:
	var played := _seeded_rallies()
	check_eq(played.bad_terminal, 0, "a rally must end on its one terminal event")

func test_main_outcomes_all_occur() -> void:
	var played := _seeded_rallies()
	var seen: Dictionary = played.seen
	for key in MAIN_OUTCOMES:
		check(seen.has(key), "never saw %s in %d matches: %s" % [key, played.matches, str(seen.keys())])

func test_ball_over_the_net_is_played_by_the_other_team() -> void:
	var played := _seeded_rallies()
	check(played.over_net_checked > 0, "expected at least one overpass in play")
	check_eq(played.over_net_wrong, 0, "after an overpass the other team must dig the ball or leave it")

# --- pass classification ---

func test_pass_classification() -> void:
	check_eq(PassAttempt.classify(Vector3(1.0, 2.5, 0.0), 0.1, false), "perfect", "within 0.25 m")
	check_eq(PassAttempt.classify(Vector3(2.5, 2.5, 1.0), 1.8, false), "playable", "off target, own side")
	check_eq(PassAttempt.classify(Vector3(4.0, 2.5, 0.0), 6.0, false), "shank", "too far off to chase")
	check_eq(PassAttempt.classify(Vector3(9.0 + 3.0, 2.5, 0.0), 4.0, false), "shank", "past the free zone")
	check_eq(PassAttempt.classify(Vector3(1.0, 2.5, 0.0), 0.1, true), "fault", "a fault wins over placement")
	check_eq(PassAttempt.classify(Vector3(-1.0, 2.5, 0.0), 2.0, false), "attackable_overpass", "just over the net")
	check_eq(PassAttempt.classify(Vector3(-5.0, 2.5, 0.0), 6.0, false), "free_ball_overpass", "deep on the far side")
	check_eq(PassAttempt.classify(Vector3(-10.0, 2.5, 0.0), 9.0, false), "overpass_out", "over and out")
	check_eq(PassAttempt.classify(Vector3(-3.0, 2.5, 5.0), 6.0, false), "overpass_out", "over and wide")

func test_pass_classification_is_in_team_space() -> void:
	# The same team-relative landing spot gives the same result on either end, and +z (the
	# team's left) is treated the same as -z.
	check_eq(PassAttempt.classify(Vector3(-1.0, 2.5, 3.0), 2.0, false), PassAttempt.classify(Vector3(-1.0, 2.5, -3.0), 2.0, false), "left and right")

func test_reception_grades() -> void:
	check_eq(PassAttempt.reception_grade_for("perfect", 0.1), "perfect", "perfect")
	check_eq(PassAttempt.reception_grade_for("playable", 1.0), "good", "close playable")
	check_eq(PassAttempt.reception_grade_for("playable", 3.0), "poor", "far playable")
	check_eq(PassAttempt.reception_grade_for("free_ball_overpass", 4.0), "poor", "overpass in play")
	for result in ["shank", "fault", "overpass_out"]:
		check_eq(PassAttempt.reception_grade_for(result, 6.0), "error", result)

func test_miss_distance_grows_as_the_margin_falls() -> void:
	check_eq(PassAttempt.miss_distance_for(PassAttempt.PERFECT_MARGIN + 5.0), 0.0, "good margin hits the target")
	check(PassAttempt.miss_distance_for(-50.0) > PassAttempt.miss_distance_for(0.0), "worse margin misses further")

# --- other attempts ---

func test_attack_error_spread_grows_with_worse_sets_and_weaker_hitters() -> void:
	check(AttackAttempt.error_factor_for(90.0, 0.3) < AttackAttempt.error_factor_for(40.0, 0.3), "better hitters err less")
	check(AttackAttempt.error_factor_for(70.0, 0.9) > AttackAttempt.error_factor_for(70.0, 0.1), "harder sets cause more errors")
	check(AttackAttempt.error_factor_for(200.0, 0.0) > 0.0, "nobody is perfect")

func test_allowed_results_lookup() -> void:
	check(AttemptResults.is_allowed("serve", "fault"), "serve fault")
	check(AttemptResults.is_allowed("dig", "not_reached"), "dig not reached")
	# One first-contact action (M2d): a serve the receiver can't reach is "not_reached" too.
	check(AttemptResults.is_allowed("receive", "not_reached"), "a reception can miss the ball like a dig")
	check(AttemptResults.is_allowed("net_cord", "over"), "net cord")
	check_false(AttemptResults.is_allowed("spike", "kill"), "a kill isn't a spike result")
	check_false(AttemptResults.is_allowed("unknown", "in_play"), "unknown action")

# --- box score ---

func test_blocking_error_is_an_error_not_a_kill() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally({"serving_team": "a", "point_winner": "b", "events": [
		_ev("serve", "a1", "a", {"result": "in_play"}),
		_ev("receive", "b1", "b", {"result": "playable", "reception_grade": "good"}),
		_ev("set", "b2", "b", {"result": "perfect"}),
		_ev("spike", "b3", "b", {"result": "in_play"}),
		_ev("block", "a4", "a", {"result": "blocking_error", "success": false, "terminal": true}),
	]})
	var result := recorder.result
	check_eq(result.team_a.player_for("a4").blocking_errors, 1, "blocking error")
	check_eq(result.team_b.player_for("b3").kills, 0, "no kill for the attacker")
	check_eq(result.team_b.points_from_opponent_errors, 1, "point from an opponent error")

func test_overpass_out_on_reception_is_an_ace() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally({"serving_team": "a", "point_winner": "a", "events": [
		_ev("serve", "a1", "a", {"result": "in_play"}),
		_ev("receive", "b1", "b", {"result": "overpass_out", "reception_grade": "error", "success": false, "terminal": true}),
	]})
	check_eq(recorder.result.team_a.player_for("a1").aces, 1, "ace")
	check_eq(recorder.result.team_b.player_for("b1").reception_errors, 1, "reception error")

# --- helpers ---

func _seeded_rallies() -> Dictionary:
	if _played.is_empty():
		var matches := 0
		while matches < MIN_MATCHES or (matches < MAX_MATCHES and not _pool_complete()):
			var played := _play(FIRST_SEED + matches, RALLIES)
			matches += 1
			if _played.is_empty():
				_played = played
				continue
			_played.seen.merge(played.seen)
			_played.disallowed.append_array(played.disallowed)
			for key in ["events", "bad_terminal", "over_net_checked", "over_net_wrong"]:
				_played[key] += played[key]
		_played["matches"] = matches
	return _played

## Whether the pool so far has every main outcome and an overpass in play to check.
func _pool_complete() -> bool:
	if _played.is_empty() or int(_played.over_net_checked) == 0:
		return false
	for key in MAIN_OUTCOMES:
		if not _played.seen.has(key):
			return false
	return true

func _play(seed_value: int, rally_count: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var team_a := TeamData.new()
	team_a.team_name = "A"
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.team_name = "B"
	team_b.populate_squad(rng, NAMES, NAMES)
	# Background mode (about 3x faster): the timeline's touch events carry each touch's
	# action, result, terminal flag and team, the same as the detailed replay's events.
	var sim := MatchSimulation.new(team_a, team_b, seed_value + 1)
	sim.record_detail = false
	var seen := {}
	var disallowed: Array[String] = []
	var events_total := 0
	var bad_terminal := 0
	var over_net_checked := 0
	var over_net_wrong := 0
	for _i in range(rally_count):
		if sim.match_over:
			break
		sim.play_point()
	var rallies := {}
	for timeline_event in sim.timeline.events:
		if timeline_event.details.has("terminal"):
			if not rallies.has(timeline_event.rally):
				rallies[timeline_event.rally] = []
			rallies[timeline_event.rally].append(timeline_event)
	for rally in rallies:
		var events: Array = rallies[rally]
		for index in range(events.size()):
			var event: TimelineEvent = events[index]
			var action := event.type
			var result := event.cause
			events_total += 1
			seen["%s/%s" % [action, result]] = true
			if not AttemptResults.is_allowed(action, result):
				disallowed.append("%s/%s" % [action, result])
			var is_last := index == events.size() - 1
			if bool(event.details.get("terminal", false)) != is_last:
				bad_terminal += 1
			var crossed: bool = (action in ["receive", "dig"] and result in AttemptResults.OVERPASS_IN_PLAY) \
				or (action == "set" and result == AttemptResults.SET_IMPERFECT_OVER_NET)
			if crossed and index + 1 < events.size():
				over_net_checked += 1
				var next: TimelineEvent = events[index + 1]
				var same_team: bool = next.team == event.team
				# The other team plays it (a dig, or an attack on it: M3), reaches over the
				# net for it too early (a fault: M6b, rule 13.3.1), or leaves it to land.
				if next.type == "landing":
					pass
				elif same_team or not next.type in ["dig", "spike", "fault"]:
					over_net_wrong += 1
	return {
		"seen": seen,
		"disallowed": disallowed,
		"events": events_total,
		"bad_terminal": bad_terminal,
		"over_net_checked": over_net_checked,
		"over_net_wrong": over_net_wrong,
	}

func _ev(action: String, actor_id: String, team: String, extra: Dictionary = {}) -> Dictionary:
	var event := {"action": action, "actor_id": actor_id, "actor_name": actor_id, "team": team,
		"success": true, "terminal": false}
	event.merge(extra, true)
	return event
