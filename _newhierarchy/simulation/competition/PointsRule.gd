class_name PointsRule
extends Resource

## How many table points a match result is worth (C2), as data: a set score from the
## team's point of view ("3-1" = won three sets, lost one) maps to points. A result with no
## entry is worth nothing.

@export var id: String = "fivb"
@export var points: Dictionary = {"3-0": 3, "3-1": 3, "3-2": 2, "2-3": 1, "1-3": 0, "0-3": 0}

## FIVB senior: 3 for a 3-0 or 3-1 win, 2 for a 3-2 win, 1 for a 2-3 loss.
static func fivb() -> PointsRule:
	return PointsRule.new()

## The same idea for best-of-three matches.
static func fivb_best_of_three() -> PointsRule:
	var rule := PointsRule.new()
	rule.id = "fivb_best_of_three"
	rule.points = {"2-0": 3, "2-1": 2, "1-2": 1, "0-2": 0}
	return rule

## One point per win, whatever the score.
static func wins_only(sets_to_win: int = 3) -> PointsRule:
	var rule := PointsRule.new()
	rule.id = "wins_only"
	rule.points = {}
	for lost in range(sets_to_win):
		rule.points["%d-%d" % [sets_to_win, lost]] = 1
		rule.points["%d-%d" % [lost, sets_to_win]] = 0
	return rule

func points_for(sets_won: int, sets_lost: int) -> int:
	return int(points.get("%d-%d" % [sets_won, sets_lost], 0))
