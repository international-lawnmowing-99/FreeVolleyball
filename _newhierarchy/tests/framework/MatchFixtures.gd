extends RefCounted

## Shared helpers for match tests (not a test file: the runner only runs *_test.gd).
##
## A full match at the FIVB format takes 4–8 s in detail, so a test that only needs a
## *complete* match (sets, set ends, lineups, a deciding set, the match end) plays a short
## format instead: same rules otherwise, fewer points.

## The match's own rules, cut down: `sets_to_win` sets of `points` points, a deciding set
## of `deciding` points with its side switch at the halfway mark.
static func short_rules(sets_to_win: int = 2, points: int = 7, deciding: int = 5) -> RulesProfile:
	var rules := RulesProfile.fivb_men()
	rules.profile_id = "test_short"
	rules.sets_to_win = sets_to_win
	rules.points_per_set = points
	rules.points_deciding_set = deciding
	rules.deciding_set_switch_at = ceili(deciding / 2.0)
	return rules
