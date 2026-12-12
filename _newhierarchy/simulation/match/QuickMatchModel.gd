class_name QuickMatchModel
extends RefCounted

## A fast match for the matches nobody watches (M11; decision 2026-12-02: only the
## leagues with a human manager's club are simulated in detail, everything else is
## approximated). Point by point and rotation-aware: each rally's side-out chance comes
## from the receiving team in its current rotation (passing and front-row attack) against
## the serving team (the server, the front-row block and back-court defence), through a
## logistic curve fitted to the detailed engine (tools/calibration/fit_quick_model.gd).
## Scores follow the match's RulesProfile. Deterministic for a seed.
##
## About a thousand times faster than MatchSimulation. It keeps no timeline; play_result()
## also counts a box score (M11b, QuickMatchStats) for the matches someone watches.

## Logistic side-out curve: logit(P(side-out)) = SIDE_OUT_BIAS + SIDE_OUT_SLOPE × gap,
## gap being receiving strength − serving strength in rating points. Refitted 2026-12-04
## after M10b to 3,344 detailed rallies (20 matches): side-out 64.5 % at an even gap (it
## was 49 % before M10b's tuning, bias -0.0255, slope 0.0201). Refit with the tool
## whenever the engine's balance changes.
static var SIDE_OUT_BIAS: float = 0.5993
static var SIDE_OUT_SLOPE: float = 0.0084

## Weights of each side's strength (sum to 1).
const RECEIVE_PASS_WEIGHT := 0.4
const RECEIVE_ATTACK_WEIGHT := 0.6
const SERVE_WEIGHT := 0.35
const BLOCK_WEIGHT := 0.35
const DEFENCE_WEIGHT := 0.3

## Plays a match between two teams' starting sixes (and their liberos, if named).
## Returns the set scores, team a first, as Vector2i.
static func play(team_a: TeamData, team_b: TeamData, rules: RulesProfile, seed_value: int) -> Array:
	return _play(team_a, team_b, rules, seed_value, false)[0]

## The same match as play() (the same set scores for the same seed) with a box score:
## a MatchResult whose player lines scouts can count (M11b). Its statistics draw from
## their own random numbers, so they never change the score.
static func play_result(team_a: TeamData, team_b: TeamData, rules: RulesProfile, seed_value: int) -> MatchResult:
	var played := _play(team_a, team_b, rules, seed_value, true)
	var stats: QuickMatchStats = played[1]
	return stats.finish(played[0], rules.sets_to_win)

## [set scores, QuickMatchStats or null].
static func _play(team_a: TeamData, team_b: TeamData, rules: RulesProfile, seed_value: int, with_stats: bool) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var sixes := [_six(team_a), _six(team_b)]
	var stats: QuickMatchStats = QuickMatchStats.new(team_a, team_b, sixes, rules, hash([seed_value, "stats"])) if with_stats else null
	var rotation := [0, 0]
	var sets: Array = []
	var sets_won := [0, 0]
	var serving := rng.randi() % 2
	var first_server := serving
	var set_number := 1
	while sets_won[0] < rules.sets_to_win and sets_won[1] < rules.sets_to_win:
		var points := [0, 0]
		var target := rules.points_for_set(set_number)
		if stats != null:
			stats.begin_set(set_number)
		while true:
			var receiving := 1 - serving
			var gap := receive_strength(sixes[receiving], rotation[receiving]) - serve_strength(sixes[serving], rotation[serving])
			var side_out := side_out_chance(gap)
			var winner := receiving if rng.randf() < side_out else serving
			if stats != null:
				stats.rally(serving, rotation, winner)
			points[winner] += 1
			if winner != serving:
				rotation[winner] = (rotation[winner] + 1) % 6
				serving = winner
			if points[winner] >= target and points[winner] - points[1 - winner] >= rules.lead_needed:
				sets_won[winner] += 1
				sets.append(Vector2i(points[0], points[1]))
				break
		set_number += 1
		first_server = 1 - first_server
		serving = first_server if not rules.is_deciding_set(set_number) else rng.randi() % 2
	return [sets, stats]

static func side_out_chance(gap: float) -> float:
	return 1.0 / (1.0 + exp(-(SIDE_OUT_BIAS + SIDE_OUT_SLOPE * gap)))

## Passing and attacking strength of a team receiving in a rotation (0 = the starting six
## as listed, position 1 first).
static func receive_strength(six: Array, rotation: int) -> float:
	var front := _positions(six, rotation, [2, 3, 4])
	var back := _positions(six, rotation, [1, 5, 6])
	var passers := back.duplicate()
	passers.append_array(front)
	passers.sort_custom(func(x: AthleteData, y: AthleteData) -> bool: return float(x.reception) > float(y.reception))
	var passing := _mean(passers.slice(0, 3), "reception")
	var attacking := _mean_top(front, "spike", 2) + 10.0 * (_mean(front, "spike_height") - 3.0)
	return RECEIVE_PASS_WEIGHT * passing + RECEIVE_ATTACK_WEIGHT * attacking

## Serving, blocking and defending strength of a team serving in a rotation.
static func serve_strength(six: Array, rotation: int) -> float:
	var server: AthleteData = _positions(six, rotation, [1])[0]
	var front := _positions(six, rotation, [2, 3, 4])
	var back := _positions(six, rotation, [1, 5, 6])
	var blocking := _mean(front, "block") + 10.0 * (_mean(front, "block_height") - 2.9)
	return SERVE_WEIGHT * float(server.serve) + BLOCK_WEIGHT * blocking + DEFENCE_WEIGHT * _mean(back, "reception")

## The starting six in rotation order (a niggled player as InjuryModel.match_copy). The
## libero isn't modelled separately: their effect is on passing, which the three best
## passers already capture.
static func _six(team: TeamData) -> Array:
	if team.court_players.size() < 6:
		team.select_starting_lineup()
	var six := team.court_players.duplicate()
	# A3.1: a niggled player plays with his match ratings (a copy; none without a niggle).
	for i in range(six.size()):
		six[i] = InjuryModel.match_copy(six[i])
	return six

## The athletes at rotation positions `positions` when the team has rotated `rotation` times.
static func _positions(six: Array, rotation: int, positions: Array) -> Array:
	var found: Array = []
	for position in positions:
		found.append(six[(int(position) - 1 + rotation) % 6])
	return found

static func _mean(athletes: Array, field: String) -> float:
	if athletes.is_empty():
		return 0.0
	var total := 0.0
	for athlete in athletes:
		total += float(athlete.get(field))
	return total / athletes.size()

static func _mean_top(athletes: Array, field: String, count: int) -> float:
	var sorted := athletes.duplicate()
	sorted.sort_custom(func(x: AthleteData, y: AthleteData) -> bool: return float(x.get(field)) > float(y.get(field)))
	return _mean(sorted.slice(0, count), field)
