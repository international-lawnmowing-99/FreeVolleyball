class_name Board
extends RefCounted

## E6, first version: each club's board sets a league target before the season, judges the
## manager against it at the end, and sacks one whose confidence runs out. Pure functions
## over plain data; CareerLoop keeps the targets and confidences and does the hiring and
## firing. The numbers are first guesses.

## Every new manager starts with this much of the board's confidence (0..1).
const START_CONFIDENCE := 0.6
## A manager is sacked when the board's confidence falls below this.
const SACK_BELOW := 0.3
## Confidence gained per place better than the target, as a share of the league's size
## (a manager who finishes a quarter of the table below target loses 0.15).
const PLACE_WEIGHT := 0.6
const PROMOTION_BOOST := 0.25
const RELEGATION_HIT := 0.35
## Lost when the club ends the season in debt.
const DEBT_HIT := 0.15
## The board gives one place of slack below the squad's strength rank, except at the top,
## where the strongest two squads are expected to finish where they rank.
const SLACK := 1
## Reputation (0..1) a manager gains per place better than the target, as a share of the
## league's size, and for promotion, a title or relegation.
const REPUTATION_PER_PLACE := 0.1
const REPUTATION_PROMOTION := 0.05
const REPUTATION_TITLE := 0.05
const REPUTATION_RELEGATION := -0.08

## The board's target for every club in `league`, from the squads' strength (the mean
## overall of each starting six) ranked within the league: club id -> {"league", "tier",
## "target", "size", "text"}. `relegation_places` is how many go down (0 in the bottom tier).
static func expectations_for(league: LeagueData, relegation_places: int) -> Dictionary:
	var ranked: Array = league.clubs.duplicate()
	ranked.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		var strength_a := strength(a.team)
		var strength_b := strength(b.team)
		return strength_a > strength_b if strength_a != strength_b else a.id < b.id)
	var size := ranked.size()
	var result := {}
	for index in range(size):
		var rank := index + 1
		var target := rank if rank <= 2 else mini(rank + SLACK, size)
		var safe := size - relegation_places
		if relegation_places > 0 and target > safe:
			target = safe
		result[(ranked[index] as ClubData).id] = {"league": league.id, "tier": league.tier, "target": target, "size": size,
			"text": target_text(target, size, relegation_places)}
	return result

## "Win the league", "Finish in the top 4", "Avoid relegation" or "Finish 7th or better".
static func target_text(target: int, size: int, relegation_places: int) -> String:
	if target == 1:
		return "Win the league"
	if relegation_places > 0 and target >= size - relegation_places:
		return "Avoid relegation"
	if target <= maxi(size / 3, 2):
		return "Finish in the top %d" % target
	return "Finish %s or better" % ordinal(target)

static func ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		suffix = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
	return "%d%s" % [n, suffix]

## The mean overall of a team's starting six.
static func strength(team: TeamData) -> float:
	if team == null or team.court_players.is_empty():
		return 0.0
	var total := 0.0
	for athlete in team.court_players:
		total += athlete.overall()
	return total / team.court_players.size()

## The board's verdict on a season: {"confidence" (new, 0..1), "change", "sacked", "text"}.
## `finish` is [tier, rank, league size]; `moved` is "promoted", "relegated" or "".
static func judge(confidence: float, expectation: Dictionary, finish: Array, moved: String, balance: float) -> Dictionary:
	var change := 0.0
	var reasons: PackedStringArray = []
	if moved == "promoted":
		change += PROMOTION_BOOST
		reasons.append("promotion")
	elif moved == "relegated":
		change -= RELEGATION_HIT
		reasons.append("relegation")
	if not expectation.is_empty() and not finish.is_empty():
		var rank := int(finish[1])
		var target := int(expectation["target"])
		change += float(target - rank) / maxf(float(finish[2]), 1.0) * PLACE_WEIGHT
		if rank < target:
			reasons.append("finishing %s against a target of %s" % [ordinal(rank), ordinal(target)])
		elif rank > target:
			reasons.append("finishing %s, short of %s" % [ordinal(rank), ordinal(target)])
		else:
			reasons.append("finishing %s, as asked" % ordinal(rank))
	if balance < 0.0:
		change -= DEBT_HIT
		reasons.append("the debt")
	var after := clampf(confidence + change, 0.0, 1.0)
	return {"confidence": after, "change": change, "sacked": after < SACK_BELOW,
		"text": "The board's confidence is %d %% (%s%d) after %s." % [roundi(after * 100.0), "+" if change >= 0.0 else "",
			roundi(change * 100.0), ", ".join(reasons) if not reasons.is_empty() else "a quiet season"]}

## A manager's reputation after a season, as judge's inputs plus whether they won the league.
static func reputation_after(reputation: float, expectation: Dictionary, finish: Array, moved: String, title: bool) -> float:
	var change := 0.0
	if not expectation.is_empty() and not finish.is_empty():
		change += float(int(expectation["target"]) - int(finish[1])) / maxf(float(finish[2]), 1.0) * REPUTATION_PER_PLACE
	if moved == "promoted":
		change += REPUTATION_PROMOTION
	elif moved == "relegated":
		change += REPUTATION_RELEGATION
	if title:
		change += REPUTATION_TITLE
	return clampf(reputation + change, 0.0, 1.0)

## Up to `count` clubs from `vacancies` (club ids) that would hire a manager of
## `reputation`: those whose reputation is at most `reach` above it, best first.
static func offers_for(world: SimulationWorldState, vacancies: Array, reputation: float, reach: float, count: int,
		excluding: String = "") -> Array:
	var fitting: Array = []
	for club in world.clubs:
		if vacancies.has(club.id) and club.id != excluding and club.reputation <= reputation + reach:
			fitting.append(club)
	fitting.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	return fitting.slice(0, count).map(func(club: ClubData) -> String: return club.id)
