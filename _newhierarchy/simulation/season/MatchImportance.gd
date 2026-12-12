class_name MatchImportance
extends RefCounted

## E5/A3.2: how much a match matters to a club, 0–1, from its competition and table. Pure
## functions; LiveSeason.importance_for gathers the inputs. An AI manager rests players more
## readily the less a match matters (RestRotation). All numbers are first guesses (decision 64).
##
## A knockout match matters more the nearer the final: a cup's final is 1, each round before
## it CUP_STEP less (never below CUP_MIN); a league's play-offs PLAYOFF_STEP less a round.
## A league match starts the season at LEAGUE_EARLY and, as the season goes on, rises with
## the tightest race the club is still in (a "line" in the table: first place, the play-off
## places, promotion, relegation), weighted by what the line is worth and how close the club
## is to it. A league match with every line already settled for the club is a dead rubber.

## A league match early in the season, or one whose races are all still far off.
const LEAGUE_EARLY := 0.4
## A league match with nothing left to play for (every line settled for the club).
const DEAD_RUBBER := 0.1
## What each line in the table is worth (the tightest live one counts).
const LINE_TITLE := 1.0
const LINE_TOP_SEED := 0.5
const LINE_PLAYOFF := 0.9
const LINE_PROMOTION := 1.0
const LINE_RELEGATION := 1.0
## Knockouts: the final is 1; each round before it is this much less.
const FINAL := 1.0
const CUP_STEP := 0.2
const CUP_MIN := 0.2
const PLAYOFF_STEP := 0.05
## The most match points a win is worth (FIVB: 3 for 3–0 or 3–1).
const POINTS_PER_WIN := 3

## A knockout match `rounds_from_final` rounds before the final (0: the final).
static func knockout(rounds_from_final: int, step: float, minimum: float) -> float:
	return clampf(FINAL - step * float(maxi(rounds_from_final, 0)), minimum, FINAL)

static func cup(rounds_from_final: int) -> float:
	return knockout(rounds_from_final, CUP_STEP, CUP_MIN)

static func playoff(rounds_from_final: int) -> float:
	return knockout(rounds_from_final, PLAYOFF_STEP, LEAGUE_EARLY)

## The lines that matter in a league of `teams` clubs: [{"after": places above the line,
## "weight"}]. `playoff_teams` 0 means no play-offs (first place is the title); `promotion`
## and `relegation` are the places that go up or down (0: none, the top or bottom tier).
static func league_lines(teams: int, playoff_teams: int, promotion: int, relegation: int) -> Array:
	var lines: Array = [{"after": 1, "weight": LINE_TITLE if playoff_teams < 2 else LINE_TOP_SEED}]
	if playoff_teams >= 2 and playoff_teams < teams:
		lines.append({"after": playoff_teams, "weight": LINE_PLAYOFF})
	if promotion > 0:
		lines.append({"after": promotion, "weight": LINE_PROMOTION})
	if relegation > 0 and relegation < teams:
		lines.append({"after": teams - relegation, "weight": LINE_RELEGATION})
	return lines

## A regular-season league match for `club_id`, before it is played. `table` is Standings'
## ranked rows so far ("team", "played", "match_points"); each club plays `games_per_club`.
## A line is still live for the club while the points between it and the club on the other
## side of the line could be made up in the games left (everyone has about as many left).
static func league(table: Array, club_id: String, games_per_club: int, lines: Array) -> float:
	var index := -1
	for i in range(table.size()):
		if str(table[i]["team"]) == club_id:
			index = i
	if index < 0 or games_per_club <= 0:
		return LEAGUE_EARLY
	var row: Dictionary = table[index]
	var played := int(row.get("played", 0))
	var left := games_per_club - played
	if left <= 0:
		return DEAD_RUBBER
	var points := int(row.get("match_points", 0))
	var reach := POINTS_PER_WIN * left
	var lateness := clampf(float(played) / float(maxi(games_per_club - 1, 1)), 0.0, 1.0)
	var stake := 0.0
	var live := false
	for line in lines:
		var after := int(line["after"])
		if after < 1 or after >= table.size():
			continue
		# The club on the other side of the line: the first below it, or the last above it.
		var gap: int
		if index < after:
			gap = points - int(table[after].get("match_points", 0))
		else:
			gap = int(table[after - 1].get("match_points", 0)) - points
		if gap > reach:
			continue
		live = true
		var closeness := 1.0 - float(maxi(gap, 0)) / float(reach + 1)
		stake = maxf(stake, float(line["weight"]) * closeness)
	if not live:
		return DEAD_RUBBER
	return LEAGUE_EARLY + (1.0 - LEAGUE_EARLY) * lateness * stake
