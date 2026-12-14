class_name CompetitionFormat
extends Resource

## A competition as data (C2): its stages, how a result scores in a table, how ties are
## broken, and the RulesProfile every match is played under (F8; squad size included).
##
## Stages run in order, each taking the teams the last one sent through:
##   {"type": "round_robin", "double": bool, "advance": n (0: everyone),
##    "rounds": r (optional: only the first r rounds, a partial round robin),
##    "host": id (optional: through whatever its place, taking the last place through),
##    "weekly_pools": bool (optional: eighteen teams play the VNL's three weeks of pools of
##    six instead, Fixtures.weekly_pools; one table all the same)}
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

## A league: a single or double round robin, then play-offs for the top `playoff_teams`,
## every round best of five, as in the Italian SuperLega (real-world data, 2026-12-03).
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
			best_of.append(5)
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

## The Volleyball Nations League (C5), as since 2025: eighteen teams play twelve matches
## each in the preliminary round, in three weeks of three pools of six, four matches each a
## week (C5.3, Fixtures.weekly_pools), all in one table; then the top eight play
## single-match quarter-finals (1 v 8, …), semi-finals and medal matches. With other than
## eighteen teams (a small world, a custom tournament) the preliminary round is the first
## twelve rounds of a round robin instead.
static func nations_league(gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = "nations_league"
	format.display_name = "Nations League"
	format.rules_profile = RulesProfile.fivb_senior_event(gender)
	format.rules_profile.profile_id = "nations_league"
	format.stages = [
		{"type": "round_robin", "double": false, "advance": 8, "rounds": VNL_MATCHES, "weekly_pools": true},
		{"type": "knockout", "best_of": 1, "third_place": true},
	]
	return format

const VNL_MATCHES := 12

## Pools of round robins, then a single-match knockout with a bronze-medal match: the shape
## of every continental championship and multi-sport tournament (C5). `pools` and
## `advance_per_pool` shrink to fit fewer teams than planned (a small world), at least
## three to a pool. 14 on the score sheet.
static func pools_then_knockout(id: String, name: String, teams: int, pools: int, advance_per_pool: int,
		gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = id
	format.display_name = name
	format.rules_profile = RulesProfile.fivb_senior_event(gender)
	format.rules_profile.profile_id = id
	var pool_count := clampi(pools, 1, maxi(teams / 3, 1))
	var advance := clampi(advance_per_pool, 1, maxi(teams / pool_count, 1))
	format.stages = [
		{"type": "pools", "pools": pool_count, "double": false, "advance_per_pool": advance},
		{"type": "knockout", "best_of": 1, "third_place": true},
	]
	return format

## A continental Olympic qualifier (C5.2): with two or more pools, pools of four and the top
## two of each to semi-finals and a final (Tokyo 2020's European and Asian qualifiers); with
## one, a single round robin whose top team wins (the African, NORCECA and South American
## ones). 14 on the score sheet.
static func olympic_qualifier(id: String, name: String, teams: int, pools: int,
		gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	if pools >= 2 and teams >= 6:
		var format := pools_then_knockout(id, name, teams, pools, 2, gender)
		format.stages[1]["third_place"] = false
		return format
	var single := CompetitionFormat.new()
	single.id = id
	single.display_name = name
	single.rules_profile = RulesProfile.fivb_senior_event(gender)
	single.rules_profile.profile_id = id
	single.stages = [{"type": "round_robin", "double": false, "advance": 0}]
	return single

## A continental championship qualifier: pools of three, home and away (a double round
## robin), the pool winners and the `best_runners_up` best second places through, as for
## EuroVolley 2026. No knockout: the pools stage's "through" are the qualified. Pools shrink
## to fit fewer teams (a small world), at least three to a pool. 14 on the score sheet.
static func championship_qualifier(id: String, name: String, teams: int, pools: int, best_runners_up: int,
		gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := CompetitionFormat.new()
	format.id = id
	format.display_name = name
	format.rules_profile = RulesProfile.fivb_senior_event(gender)
	format.rules_profile.profile_id = id
	var pool_count := clampi(pools, 1, maxi(teams / 3, 1))
	format.stages = [{"type": "pools", "pools": pool_count, "double": true, "advance_per_pool": 1,
		"best_count": clampi(best_runners_up, 0, pool_count - 1), "best_of_rank": 2}]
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

## A continental club competition or the Club World Championship (C4): pools, then a
## knockout with a bronze-medal match, played by clubs under the club game's rules (12 on
## the score sheet, not a senior event's 14). `best_third` more go through as the best
## third-placed clubs; `best_of` is the knockout's series lengths (a number, or one per
## round, first round first). Pools shrink to fit fewer clubs, at least three to a pool.
static func club_competition(id: String, name: String, teams: int, pools: int, advance_per_pool: int,
		best_third: int = 0, best_of: Variant = 1, gender: RulesProfile.Gender = RulesProfile.Gender.MEN) -> CompetitionFormat:
	var format := pools_then_knockout(id, name, teams, pools, advance_per_pool, gender)
	format.rules_profile = RulesProfile.for_gender(gender)
	format.rules_profile.profile_id = "club_championship"
	if best_third > 0 and teams > int(format.stages[0]["pools"]) * 3 - 1:
		format.stages[0]["best_of_rank"] = 3
		format.stages[0]["best_count"] = best_third
	format.stages[1]["best_of"] = best_of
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
