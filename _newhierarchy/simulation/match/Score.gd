extends RefCounted
class_name Score

## The match score: points in the current set, sets won and the finished sets. The
## targets come from the match's RulesProfile (F8): by default sets 1–4 go to 25 and the
## fifth to 15, each won by 2, and the first to 3 sets wins the match. Moved here from
## the legacy `Scenes/Score.gd` (decision 2026-12-01). Side switches live in `RallyState`.

var previous_set_scores := []

var team_a: TeamData
var team_b: TeamData
var rules: RulesProfile

var points := {}
var sets_won := {}

func _init(a: TeamData, b: TeamData, _rules: RulesProfile = null) -> void:
	team_a = a
	team_b = b
	rules = _rules if _rules != null else RulesProfile.new()

	points[team_a] = 0
	points[team_b] = 0

	sets_won[team_a] = 0
	sets_won[team_b] = 0


## Gives `team` a point. Returns {"type": "point"}, or "set_over" / "match_over" with
## the "winner".
func award_point(team: TeamData) -> Dictionary:
	if not points.has(team):
		push_error("Score received unknown team")
		return {}

	var other = team_b if team == team_a else team_a

	points[team] += 1

	var target := rules.points_for_set(current_set_number())
	if points[team] >= target and points[team] >= points[other] + rules.lead_needed:
		return _win_set(team)

	return {"type": "point"}

## The other team is given what it needs to win the current set because `team` is
## incomplete (rules 6.4.3, 7.3.1): the points to reach the target with the lead; `team`
## keeps the points it had. Returns the same event as award_point().
func concede_set(team: TeamData) -> Dictionary:
	var other := team_b if team == team_a else team_a
	var target := rules.points_for_set(current_set_number())
	points[other] = maxi(maxi(target, int(points[team]) + rules.lead_needed), int(points[other]))
	return _win_set(other)

## The other team is given the points and sets it needs to win the match (an incomplete
## team that can't go on, or a default at the start, rule 6.4). Each remaining set after
## the current one is recorded as a set to nil.
func concede_match(team: TeamData) -> Dictionary:
	var event := concede_set(team)
	while event.get("type", "") != "match_over":
		event = concede_set(team)
	return event

func _win_set(team: TeamData) -> Dictionary:
	var other := team_b if team == team_a else team_a

	previous_set_scores.append({
		team_a: points[team_a],
		team_b: points[team_b]
	})

	sets_won[team] += 1
	points[team_a] = 0
	points[team_b] = 0

	if sets_won[team] >= rules.sets_to_win:
		return {
			"type": "match_over",
			"winner": team
		}

	return {
		"type": "set_over",
		"winner": team
	}

## The set being played (1-based).
func current_set_number() -> int:
	return previous_set_scores.size() + 1

func get_match_winner() -> TeamData:
	if sets_won[team_a] >= rules.sets_to_win:
		return team_a
	elif sets_won[team_b] >= rules.sets_to_win:
		return team_b
	else:
		push_error("no winner, but queried")
		return null

## Plain-data snapshot for saves (MatchSimulation.create_save_data). Keys are
## "a"/"b" rather than team objects so the result is safe to store.
func serialise() -> Dictionary:
	var set_scores: Array = []
	for set_score in previous_set_scores:
		set_scores.append({"a": set_score[team_a], "b": set_score[team_b]})
	return {
		"points": {"a": points[team_a], "b": points[team_b]},
		"sets_won": {"a": sets_won[team_a], "b": sets_won[team_b]},
		"previous_set_scores": set_scores,
		"sets_to_win": rules.sets_to_win
	}
