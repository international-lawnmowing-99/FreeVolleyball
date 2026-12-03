class_name CompetitionFormat
extends Resource

## A competition as data (C2): its stages, how a result scores in a table, how ties are
## broken, and the RulesProfile every match is played under (F8; squad size included).
##
## Stages run in order, each taking the teams the last one sent through:
##   {"type": "round_robin", "double": bool, "advance": n (0: everyone)}
##   {"type": "pools", "pools": n, "double": bool, "advance_per_pool": k,
##    "best_of_rank": r, "best_count": m}   (the best m teams placed r-th also go through)
##   {"type": "knockout", "best_of": [games per round, first round first],
##    "third_place": bool}   (a single number applies to every round)

@export var id: String = ""
@export var display_name: String = ""
@export var stages: Array[Dictionary] = []
@export var points_rule: PointsRule = PointsRule.fivb()
@export var tiebreakers: Array[String] = Standings.TIEBREAKERS_FIVB.duplicate()
@export var rules_profile: RulesProfile = RulesProfile.new()

## A league: a single or double round robin, then play-offs for the top `playoff_teams`
## (best of 3 until the final, which is best of 5).
static func league(double: bool = true, playoff_teams: int = 8, gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = "league"
	format.display_name = "League"
	format.tiebreakers = Standings.TIEBREAKERS_LEAGUE.duplicate()
	format.rules_profile = RulesProfile.for_gender(gender)
	format.stages = [{"type": "round_robin", "double": double, "advance": playoff_teams}]
	if playoff_teams >= 2:
		var rounds := 0
		var size := 1
		while size < playoff_teams:
			size *= 2
			rounds += 1
		var best_of: Array = []
		for i in range(rounds):
			best_of.append(5 if i == rounds - 1 else 3)
		format.stages.append({"type": "knockout", "best_of": best_of, "third_place": false})
	return format

## A national cup: every club, single-match knockout (byes for the top seeds).
static func cup(gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = "cup"
	format.display_name = "Cup"
	format.rules_profile = RulesProfile.for_gender(gender)
	format.stages = [{"type": "knockout", "best_of": 1, "third_place": false}]
	return format

## The Olympic tournament: 12 teams in three pools of four, the top two of each pool and the
## two best third places to single-match quarter-finals, and a bronze-medal match.
## Twelve on the score sheet (an injury replacement 13th is a squad rule for later).
static func olympics(gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = "olympics"
	format.display_name = "Olympic Games"
	format.rules_profile = RulesProfile.for_gender(gender)
	format.rules_profile.profile_id = "olympics"
	format.stages = [
		{"type": "pools", "pools": 3, "double": false, "advance_per_pool": 2, "best_of_rank": 3, "best_count": 2},
		{"type": "knockout", "best_of": 1, "third_place": true},
	]
	return format

## A 32-team world championship: eight pools of four, the top two to a knockout from the
## round of 16, and a bronze-medal match. 14 on the score sheet.
static func world_championship(gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = "world_championship"
	format.display_name = "World Championship"
	format.rules_profile = RulesProfile.fivb_senior_event(gender)
	format.stages = [
		{"type": "pools", "pools": 8, "double": false, "advance_per_pool": 2},
		{"type": "knockout", "best_of": 1, "third_place": true},
	]
	return format

## The Volleyball Nations League (C5): every team plays every other once, then the top
## eight play single-match quarter-finals, semi-finals and medal matches. A placeholder:
## the real VNL plays twelve matches each over three weeks of pools, which needs dates
## per week (section 6).
static func nations_league(gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = "nations_league"
	format.display_name = "Nations League"
	format.rules_profile = RulesProfile.fivb_senior_event(gender)
	format.rules_profile.profile_id = "nations_league"
	format.stages = [
		{"type": "round_robin", "double": false, "advance": 8},
		{"type": "knockout", "best_of": 1, "third_place": true},
	]
	return format

## A continental championship for `teams` teams (C5): pools of four, the top two of each
## to a single-match knockout (byes for the best seeds when the number isn't a power of
## two), and a bronze-medal match. One pool of four goes straight to semi-finals.
static func continental_championship(teams: int, gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = "continental_championship"
	format.display_name = "Continental Championship"
	format.rules_profile = RulesProfile.fivb_senior_event(gender)
	format.rules_profile.profile_id = "continental_championship"
	format.stages = [
		{"type": "pools", "pools": maxi(teams / 4, 1), "double": false, "advance_per_pool": 2 if teams > 4 else 4},
		{"type": "knockout", "best_of": 1, "third_place": true},
	]
	return format

## A continental club competition or the Club World Championship (C4): the continental
## championship's pools of four and knockout, played by clubs under the club game's rules
## (12 on the score sheet, not a senior event's 14).
static func club_championship(teams: int, gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := continental_championship(teams, gender)
	format.id = "club_championship"
	format.display_name = "Club Championship"
	format.rules_profile = RulesProfile.for_gender(gender)
	format.rules_profile.profile_id = "club_championship"
	return format

## The Pan American Games: two pools, semi-finals and medal matches, 14 on the score sheet.
static func pan_american_games(gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = "pan_american_games"
	format.display_name = "Pan American Games"
	format.rules_profile = RulesProfile.fivb_senior_event(gender)
	format.rules_profile.profile_id = "pan_american_games"
	format.stages = [
		{"type": "pools", "pools": 2, "double": false, "advance_per_pool": 2},
		{"type": "knockout", "best_of": 1, "third_place": true},
	]
	return format
